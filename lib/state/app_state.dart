import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/utils.dart';
import '../data/demo_data.dart';
import '../models/models.dart';
import '../services/api_client.dart';
import '../services/location_service.dart';
import '../services/notification_service.dart';
import '../services/places_service.dart';

class _PendingReply {
  final String alertId;
  final DateTime dueAt;
  final String text;

  _PendingReply({required this.alertId, required this.dueAt, required this.text});
}

class _ResolvedLocation {
  final GeoPoint point;
  final String label;
  final double accuracyM;

  const _ResolvedLocation(this.point, this.label, this.accuracyM);
}

/// Single source of truth for SisterSOS.
///
/// Two modes share the same UI:
/// - **Live**: a signed-in account synced with the SisterSOS API server and
///   Neon Postgres. The server owns the data and the journey/safety loop; the
///   app re-fetches `/api/sync` on a WebSocket signal or every few seconds.
/// - **Local preview**: a device-only demo saved in SharedPreferences with a
///   one-second simulated safety engine.
class AppState extends ChangeNotifier {
  AppState({
    NotificationService? notificationService,
    ApiClient? apiClient,
    LocationService? locationService,
    PlacesService? placesService,
  })  : _notifications = notificationService ?? NotificationService(),
        _location = locationService ?? LocationService(),
        _places = placesService ?? PlacesService(),
        api = apiClient ?? ApiClient();

  static const String _storageKey = 'sistersos_snapshot_v1';
  static const String _liveCacheKey = 'sistersos_live_cache_v1';
  static const String _sessionKey = 'sistersos_live_session_v1';
  static const String _locationAskKey = 'sistersos_location_asked_v1';

  final NotificationService _notifications;
  final LocationService _location;
  final PlacesService _places;
  final ApiClient api;
  final Random _random = Random();
  final List<_PendingReply> _pendingReplies = [];

  SharedPreferences? _prefs;
  Timer? _timer;
  Timer? _pollTimer;
  Timer? _syncDebounce;
  Timer? _locationTimer;
  bool _initialized = false;
  bool _engineBusy = false;
  int _simCounter = 0;

  bool _live = false;
  bool _livePushEnabled = false;
  bool _syncing = false;
  bool _syncAgain = false;
  bool _locationBusy = false;
  bool _locationAsked = false;
  bool _locationDenied = false;
  bool restoringSession = false;
  bool liveRealtimeConnected = false;
  bool liveOffline = false;
  String? _lastActionError;
  String? _lastAuthError;
  Set<String> _knownNotificationIds = <String>{};
  GeoPoint? _lastPushedPoint;
  DateTime? _lastLocationPushAt;
  GeoPoint? _lastGeocodedPoint;
  String? _lastGeocodedLabel;
  DateTime? _lastGeocodeAt;

  UserProfile? profile;
  List<Circle> circles = [];
  List<SosAlert> alerts = [];
  List<Journey> journeys = [];
  List<AppNotification> notifications = [];
  List<JoinRequest> joinRequests = [];
  List<CircleInvite> invites = [];
  List<FavouritePlace> favourites = [];
  PrivacySettings settings = const PrivacySettings();

  final ValueNotifier<DateTime> now = ValueNotifier<DateTime>(DateTime.now());
  int tabIndex = 0;

  bool get initialized => _initialized;
  bool get isSignedIn => profile != null;
  bool get isDemo => profile?.isDemo ?? false;

  /// True when the current account is backed by the live server.
  bool get isLive => _live && profile != null && !isDemo;
  bool get livePushEnabled => _livePushEnabled;
  bool get isRestoringSession => restoringSession && profile == null;

  /// Pending Circle invites that other users sent to this account.
  List<CircleInvite> get incomingInvites => invites
      .where((i) => i.incoming && i.isPending)
      .toList()
    ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

  String? get lastActionError => _lastActionError;
  String? get lastAuthError => _lastAuthError;

  /// True when the phone refused or blocked location permission.
  bool get locationDenied => _locationDenied;

  UserProfile get user => profile!;

  // ---------------------------------------------------------------------------
  // Lifecycle & persistence
  // ---------------------------------------------------------------------------

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _notifications.init();
    api.onSyncSignal = _handleRealtimeSignal;
    api.onConnectionChanged = _handleConnectionChanged;
    final raw = _prefs?.getString(_storageKey);
    if (raw != null && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map) {
          _applySnapshot(AppSnapshot.fromJson(Map<String, dynamic>.from(decoded)));
        }
      } catch (error) {
        debugPrint('SisterSOS could not restore saved state: $error');
      }
    }
    _initialized = true;
    _timer ??= Timer.periodic(const Duration(seconds: 1), _onTimer);
    final token = _prefs?.getString(_sessionKey);
    if (token != null && token.isNotEmpty) {
      api.setToken(token);
      final cached = _prefs?.getString(_liveCacheKey);
      if (cached != null && cached.isNotEmpty) {
        try {
          final decoded = jsonDecode(cached);
          if (decoded is Map) {
            _applyLiveSnapshot(Map<String, dynamic>.from(decoded), realtime: false);
          }
        } catch (error) {
          debugPrint('SisterSOS could not restore the live cache: $error');
        }
      }
      restoringSession = true;
      notifyListeners();
      unawaited(_restoreLiveSession(token));
      return;
    }
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pollTimer?.cancel();
    _syncDebounce?.cancel();
    _locationTimer?.cancel();
    api.onSyncSignal = null;
    api.onConnectionChanged = null;
    api.dispose();
    now.dispose();
    super.dispose();
  }

  void _onTimer(Timer timer) {
    final tick = DateTime.now();
    now.value = tick;
    if (_engineBusy || profile == null) return;
    _engineBusy = true;
    try {
      _engineTick(tick);
    } finally {
      _engineBusy = false;
    }
  }

  void _applySnapshot(AppSnapshot snapshot) {
    profile = snapshot.profile;
    circles = snapshot.circles;
    alerts = snapshot.alerts;
    journeys = snapshot.journeys;
    notifications = snapshot.notifications;
    joinRequests = snapshot.joinRequests;
    favourites = snapshot.favourites;
    invites = const [];
    settings = snapshot.settings;
    _live = false;
    _pendingReplies.clear();
  }

  void _persist() {
    if (!_initialized) return;
    final prefs = _prefs;
    if (prefs == null) return;
    final current = profile;
    if (current == null) {
      prefs.remove(_storageKey);
      prefs.remove(_liveCacheKey);
      return;
    }
    final snapshot = AppSnapshot(
      profile: current,
      circles: circles,
      alerts: alerts,
      journeys: journeys,
      favourites: favourites,
      notifications: notifications,
      joinRequests: joinRequests,
      invites: invites,
      settings: settings,
    );
    if (_live) {
      prefs.setString(_liveCacheKey, jsonEncode(snapshot.toJson()));
      prefs.remove(_storageKey);
      return;
    }
    prefs.setString(_storageKey, jsonEncode(snapshot.toJson()));
  }

  // ---------------------------------------------------------------------------
  // Live mode (Neon Postgres API + WebSocket sync)
  // ---------------------------------------------------------------------------

  void _applyLiveSnapshot(Map<String, dynamic> json, {required bool realtime}) {
    final snapshot = AppSnapshot.fromJson(json);
    final wasLive = _live;
    final wasPushing = _livePushEnabled;
    final known = _knownNotificationIds;
    final fresh = <AppNotification>[];
    if (wasLive) {
      for (final n in snapshot.notifications.reversed) {
        if (!known.contains(n.id)) fresh.add(n);
      }
    }
    profile = snapshot.profile.copyWith(isDemo: false);
    circles = snapshot.circles;
    alerts = snapshot.alerts;
    journeys = snapshot.journeys;
    favourites = snapshot.favourites;
    notifications = snapshot.notifications;
    joinRequests = snapshot.joinRequests;
    invites = snapshot.invites;
    settings = snapshot.settings;
    _live = true;
    _livePushEnabled = true;
    _pendingReplies.clear();
    _knownNotificationIds = notifications.map((n) => n.id).toSet();
    if (realtime && wasLive && wasPushing) {
      for (final n in fresh) {
        _pushLiveNotification(n);
      }
    }
    _persist();
    notifyListeners();
  }

  void _pushLiveNotification(AppNotification n) {
    var allowed = false;
    switch (n.type) {
      case NotificationType.sos:
        if (n.severity != AlertSeverity.critical) return;
        allowed = canRespondNow;
        final alertId = n.alertId;
        if (allowed && alertId != null) {
          final alert = alertById(alertId);
          if (alert != null && alert.isOwn(profile?.id)) allowed = false;
        }
        break;
      case NotificationType.response:
        allowed = settings.notifyGuardianResponses;
        break;
      case NotificationType.journey:
        allowed = settings.notifyJourneyReminders;
        break;
      case NotificationType.checkin:
        allowed = settings.notifyMissedCheckIns;
        break;
      case NotificationType.circle:
        allowed = settings.notifyCircleUpdates;
        break;
      case NotificationType.system:
        return;
    }
    if (!allowed) return;
    var silentPush = false;
    final alertId = n.alertId;
    if (alertId != null) {
      final alert = alertById(alertId);
      if (alert != null) silentPush = alert.silent;
    }
    final body = settings.messagePreviews ? n.body : 'Open SisterSOS to view this update.';
    unawaited(
      _notifications.show(
        title: n.title,
        body: body,
        critical: n.severity == AlertSeverity.critical,
        playSound: !silentPush && settings.soundEnabled,
        vibrate: !silentPush && settings.vibrationEnabled,
      ),
    );
  }

  Future<void> _restoreLiveSession(String token) async {
    try {
      final res = await api.sync();
      if (api.token != token) return;
      final sync = res.sync;
      if (sync != null) _applyLiveSnapshot(sync, realtime: false);
      restoringSession = false;
      liveOffline = false;
      _startLiveBackground();
      notifyListeners();
    } on ApiException catch (error) {
      if (api.token != token) return;
      restoringSession = false;
      if (error.isUnauthorized) {
        _clearLiveSession(message: 'Your session ended. Sign in again.');
      } else if (_live) {
        liveOffline = true;
        _startLiveBackground();
        notifyListeners();
      } else {
        _clearLiveSession();
      }
    } catch (_) {
      if (api.token != token) return;
      restoringSession = false;
      if (_live) {
        liveOffline = true;
        _startLiveBackground();
        notifyListeners();
      } else {
        _clearLiveSession();
      }
    }
  }

  void _startLiveBackground() {
    if (!_live || api.token == null) return;
    api.connectRealtime();
    _pollTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_live || _syncing || liveRealtimeConnected || api.token == null) return;
      unawaited(refreshLive(realtime: true));
    });
    _locationTimer ??= Timer.periodic(const Duration(seconds: 15), (_) {
      if (!_live || api.token == null) return;
      unawaited(syncMyLocation());
    });
    if (!_locationAsked) {
      _locationAsked = true;
      final askedBefore = _prefs?.getBool(_locationAskKey) ?? false;
      if (!askedBefore) _prefs?.setBool(_locationAskKey, true);
      unawaited(syncMyLocation(requestPermission: !askedBefore, force: true));
    }
  }

  void _stopLiveBackground() {
    _pollTimer?.cancel();
    _pollTimer = null;
    _syncDebounce?.cancel();
    _syncDebounce = null;
    _locationTimer?.cancel();
    _locationTimer = null;
    api.disconnectRealtime();
    liveRealtimeConnected = false;
  }

  void _handleConnectionChanged(bool connected) {
    liveRealtimeConnected = connected;
    if (connected) {
      liveOffline = false;
      unawaited(refreshLive(realtime: true));
    } else if (_live && api.token != null && !liveOffline && !_syncing) {
      // The socket dropped or was refused. Probe over HTTP: an expired session
      // signs out cleanly with a message, a network problem marks the app
      // offline until the socket reconnects.
      unawaited(refreshLive(realtime: true));
    }
    notifyListeners();
  }

  void _handleRealtimeSignal() {
    _syncDebounce?.cancel();
    _syncDebounce = Timer(const Duration(milliseconds: 120), () {
      unawaited(refreshLive(realtime: true));
    });
  }

  /// Fetches the latest snapshot from the server. Safe to call at any time.
  Future<void> refreshLive({bool realtime = false}) async {
    if (!_live || api.token == null) return;
    if (_syncing) {
      _syncAgain = true;
      return;
    }
    _syncing = true;
    try {
      final res = await api.sync();
      final sync = res.sync;
      if (sync != null && _live) {
        liveOffline = false;
        _applyLiveSnapshot(sync, realtime: realtime);
      }
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _clearLiveSession(message: 'Your session ended. Sign in again.');
      } else if (error.isNetwork && _live) {
        liveOffline = true;
        notifyListeners();
      }
    } catch (_) {
      // Keep the cached snapshot on unexpected errors.
    } finally {
      _syncing = false;
      if (_syncAgain) {
        _syncAgain = false;
        if (_live && api.token != null) unawaited(refreshLive(realtime: true));
      }
    }
  }

  void _clearLiveSession({String? message}) {
    _stopLiveBackground();
    _live = false;
    _livePushEnabled = false;
    _syncing = false;
    _syncAgain = false;
    restoringSession = false;
    liveOffline = false;
    _knownNotificationIds = <String>{};
    _lastActionError = null;
    _lastAuthError = message;
    api.setToken(null);
    _prefs?.remove(_sessionKey);
    _prefs?.remove(_liveCacheKey);
    _prefs?.remove(_storageKey);
    profile = null;
    circles = [];
    alerts = [];
    journeys = [];
    favourites = [];
    notifications = [];
    joinRequests = [];
    invites = [];
    settings = const PrivacySettings();
    _pendingReplies.clear();
    _locationBusy = false;
    _locationAsked = false;
    _locationDenied = false;
    _lastPushedPoint = null;
    _lastLocationPushAt = null;
    _lastGeocodedPoint = null;
    _lastGeocodedLabel = null;
    _lastGeocodeAt = null;
    tabIndex = 0;
    notifyListeners();
  }

  Future<ActionResult> _runLive(Future<ApiResult> Function() request) async {
    try {
      final res = await request();
      _lastActionError = null;
      final sync = res.sync;
      if (sync != null && _live) {
        liveOffline = false;
        _applyLiveSnapshot(sync, realtime: false);
      } else {
        notifyListeners();
      }
      return ActionResult.success(res.message, id: res.id);
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _clearLiveSession(message: 'Your session ended. Sign in again.');
      } else {
        if (error.isNetwork) liveOffline = true;
        _lastActionError = error.message;
        notifyListeners();
      }
      return ActionResult.failure(error.message);
    } catch (_) {
      _lastActionError = 'Something went wrong. Try again.';
      notifyListeners();
      return ActionResult.failure(_lastActionError!);
    }
  }

  void _silentApi(Future<ApiResult> Function() request) {
    if (!_live) return;
    unawaited(() async {
      try {
        final res = await request();
        final sync = res.sync;
        if (sync != null && _live) _applyLiveSnapshot(sync, realtime: false);
      } on ApiException catch (error) {
        if (error.isUnauthorized) {
          _clearLiveSession(message: 'Your session ended. Sign in again.');
        }
      } catch (_) {
        // Best-effort background update.
      }
    }());
  }

  String _newId(String prefix) =>
      '$prefix-${DateTime.now().microsecondsSinceEpoch}-${100 + _random.nextInt(900)}';

  // ---------------------------------------------------------------------------
  // Real phone location
  // ---------------------------------------------------------------------------

  Future<DeviceLocation?> _resolveDeviceLocation({bool requestPermission = false}) async {
    try {
      final fix = await _location.currentLocation(requestPermission: requestPermission);
      if (_locationDenied) {
        _locationDenied = false;
        notifyListeners();
      }
      return fix;
    } on LocationException catch (error) {
      if (error.permissionDenied && !_locationDenied) {
        _locationDenied = true;
        notifyListeners();
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  /// Turns a GPS point into a readable address label, with caching for nearby fixes.
  Future<String> _labelForLocation(GeoPoint point) async {
    final now = DateTime.now();
    final cachedPoint = _lastGeocodedPoint;
    final cachedLabel = _lastGeocodedLabel;
    final cachedAt = _lastGeocodeAt;
    if (cachedPoint != null && cachedLabel != null && cachedAt != null) {
      final away = distanceKm(cachedPoint, point);
      if (away < 0.06 && now.difference(cachedAt) < const Duration(minutes: 10)) return cachedLabel;
      if (away < 0.35 && now.difference(cachedAt) < const Duration(minutes: 3)) return cachedLabel;
    }
    final label = await _places.reverseLabel(point);
    if (label != null && label.isNotEmpty) {
      _lastGeocodedPoint = point;
      _lastGeocodedLabel = label;
      _lastGeocodeAt = now;
      return label;
    }
    if (cachedPoint != null && cachedLabel != null && distanceKm(cachedPoint, point) < 0.35) {
      return cachedLabel;
    }
    return '${point.lat.toStringAsFixed(4)}, ${point.lng.toStringAsFixed(4)}';
  }

  /// A ready label for an action: a nearby cached address, the last real address,
  /// or plain coordinates. Address lookup then finishes in the background sync.
  String _quickLabel(GeoPoint point) {
    final cachedPoint = _lastGeocodedPoint;
    final cachedLabel = _lastGeocodedLabel;
    if (cachedPoint != null && cachedLabel != null && distanceKm(cachedPoint, point) < 0.35) {
      return cachedLabel;
    }
    final me = profile;
    final lastPoint = _lastPushedPoint;
    if (me != null &&
        lastPoint != null &&
        distanceKm(lastPoint, point) < 0.06 &&
        me.locationLabel.isNotEmpty) {
      return me.locationLabel;
    }
    return '${point.lat.toStringAsFixed(5)}, ${point.lng.toStringAsFixed(5)}';
  }

  /// The last real fix sent this session, when it is still recent (under 3 minutes).
  _ResolvedLocation? _cachedRealLocation(UserProfile me) {
    final point = _lastPushedPoint;
    final at = _lastLocationPushAt;
    if (point == null || at == null) return null;
    if (DateTime.now().difference(at) > const Duration(minutes: 3)) return null;
    return _ResolvedLocation(point, _quickLabel(point), me.locationAccuracyM);
  }

  /// Fresh GPS fix for an action (SOS, journey, check-in), with a quick label.
  Future<_ResolvedLocation> _freshLocationFor({required UserProfile me}) async {
    final fix = await _resolveDeviceLocation();
    if (fix == null) {
      return _cachedRealLocation(me) ?? _ResolvedLocation(me.point, me.locationLabel, me.locationAccuracyM);
    }
    return _ResolvedLocation(fix.point, _quickLabel(fix.point), fix.accuracyM);
  }

  /// Sends the phone's real position to the server and saves a readable address label.
  Future<void> syncMyLocation({bool requestPermission = false, bool force = false}) async {
    if (!_live || api.token == null || _locationBusy) return;
    _locationBusy = true;
    try {
      final fix = await _resolveDeviceLocation(requestPermission: requestPermission);
      if (fix == null) return;
      final now = DateTime.now();
      final lastPoint = _lastPushedPoint;
      final lastAt = _lastLocationPushAt;
      if (!force &&
          lastPoint != null &&
          lastAt != null &&
          distanceKm(lastPoint, fix.point) < 0.015 &&
          now.difference(lastAt) < const Duration(seconds: 60)) {
        return;
      }
      final label = await _labelForLocation(fix.point);
      if (!_live || api.token == null) return;
      final res = await api.updateLocation(
        point: fix.point.toJson(),
        label: label,
        accuracyM: fix.accuracyM,
      );
      _lastPushedPoint = fix.point;
      _lastLocationPushAt = DateTime.now();
      final sync = res.sync;
      if (sync != null && _live) {
        liveOffline = false;
        _applyLiveSnapshot(sync, realtime: false);
      }
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _clearLiveSession(message: 'Your session ended. Sign in again.');
      } else if (error.isNetwork && _live) {
        liveOffline = true;
        notifyListeners();
      }
    } catch (_) {
      // Keep the last known location; the next tick tries again.
    } finally {
      _locationBusy = false;
    }
  }

  /// User-facing location retry, for example from the home location pill.
  Future<bool> refreshMyLocation({bool askPermission = true}) async {
    if (!_live) return false;
    var waited = 0;
    while (_locationBusy && waited < 30) {
      await Future<void>.delayed(const Duration(milliseconds: 150));
      waited++;
    }
    await syncMyLocation(requestPermission: askPermission, force: true);
    return !_locationDenied;
  }

  // ---------------------------------------------------------------------------
  // Favourite places & address search
  // ---------------------------------------------------------------------------

  /// Finds a saved place close to [point] (within about 30 m).
  FavouritePlace? favouriteAt(GeoPoint point) {
    for (final favourite in favourites) {
      if (distanceKm(favourite.point, point) < 0.03) return favourite;
    }
    return null;
  }

  Future<List<PlaceResult>> searchPlaces(String query) => _places.search(query);

  Future<ActionResult> addFavourite(PlaceResult place) async {
    final name = place.name.trim();
    if (name.isEmpty) return ActionResult.failure('Give this place a name.');
    if (!_live) {
      if (favouriteAt(place.point) != null) return ActionResult.success('Already in favourites.');
      if (favourites.length >= 50) return ActionResult.failure('You can save up to 50 favourite places.');
      favourites = [
        ...favourites,
        FavouritePlace(
          id: _newId('fav'),
          name: name.length > 80 ? name.substring(0, 80).trim() : name,
          address: place.address.length > 300 ? place.address.substring(0, 300).trim() : place.address,
          point: place.point,
          createdAt: DateTime.now(),
        ),
      ];
      _persist();
      notifyListeners();
      return ActionResult.success('Saved to favourites.');
    }
    return _runLive(
      () => api.addFavourite(name: name, address: place.address, point: place.point.toJson()),
    );
  }

  Future<ActionResult> removeFavourite(String favouriteId) async {
    if (_live) return _runLive(() => api.removeFavourite(favouriteId));
    final before = favourites.length;
    favourites = favourites.where((f) => f.id != favouriteId).toList();
    if (favourites.length == before) return ActionResult.failure('Favourite not found.');
    _persist();
    notifyListeners();
    return ActionResult.success('Removed from favourites.');
  }

  // ---------------------------------------------------------------------------
  // Journey position on the map
  // ---------------------------------------------------------------------------

  /// The traveler's real location in live mode, or the simulated route point in local preview.
  GeoPoint journeyPosition(Journey journey, DateTime now) {
    if (_live) {
      if (journey.status == JourneyStatus.arrived) return journey.destination;
      if (journey.isActive) {
        final me = profile;
        if (me != null && journey.isOwn(me.id) && (me.point.lat != 0 || me.point.lng != 0)) {
          return me.point;
        }
        final live = journey.livePoint;
        if (live != null && (live.lat != 0 || live.lng != 0)) return live;
        final member = circleById(journey.circleId)?.memberById(journey.travelerId);
        if (member != null && member.isSharingLocation && (member.point.lat != 0 || member.point.lng != 0)) {
          return member.point;
        }
      }
      // No real fix is available yet. Keep the last real journey point and never simulate in live mode.
      for (final event in journey.events.reversed) {
        final point = event.point;
        if (point != null && (point.lat != 0 || point.lng != 0)) return point;
      }
      if (journey.route.isNotEmpty) return journey.route.first;
      return journey.destination;
    }
    return journey.pointAt(now);
  }

  /// Progress along the planned route (0..1) for the real live position.
  double journeyProgress(Journey journey, DateTime now) {
    if (_live && journey.route.length > 1) {
      if (journey.status == JourneyStatus.arrived) return 1.0;
      if (journey.isActive || journey.status == JourneyStatus.cancelled) {
        return progressAlongRoute(journeyPosition(journey, now), journey.route);
      }
    }
    return journey.progressAt(now);
  }

  // ---------------------------------------------------------------------------
  // Getters
  // ---------------------------------------------------------------------------

  Circle? circleById(String id) {
    for (final circle in circles) {
      if (circle.id == id) return circle;
    }
    return null;
  }

  SosAlert? alertById(String id) {
    for (final alert in alerts) {
      if (alert.id == id) return alert;
    }
    return null;
  }

  Journey? journeyById(String id) {
    for (final journey in journeys) {
      if (journey.id == id) return journey;
    }
    return null;
  }

  Circle? get primaryCircle => circles.isEmpty ? null : circles.first;

  int get unreadNotificationCount => notifications.where((n) => !n.read).length;

  List<SosAlert> get activeAlerts => alerts.where((a) => a.isActive).toList();

  List<SosAlert> get resolvedAlerts =>
      alerts.where((a) => !a.isActive).toList()
        ..sort((a, b) => (b.endedAt ?? b.startedAt).compareTo(a.endedAt ?? a.startedAt));

  List<SosAlert> get incomingActiveAlerts {
    final me = profile;
    if (me == null) return [];
    // Guardians only hear about incoming SOS alerts while they are on watch.
    if (!canRespondNow) return [];
    final list = alerts.where((a) => a.isActive && a.triggeredById != me.id).toList();
    list.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }

  SosAlert? get ownActiveAlert {
    final me = profile;
    if (me == null) return null;
    for (final alert in alerts) {
      if (alert.isActive && alert.triggeredById == me.id) return alert;
    }
    return null;
  }

  /// The alert shown in the Command tab: your own SOS takes priority.
  SosAlert? get focusedAlert {
    final own = ownActiveAlert;
    if (own != null) return own;
    final incoming = incomingActiveAlerts;
    return incoming.isEmpty ? null : incoming.first;
  }

  List<JoinRequest> requestsForCircle(String circleId) =>
      joinRequests.where((r) => r.circleId == circleId).toList()
        ..sort((a, b) => b.requestedAt.compareTo(a.requestedAt));

  Journey? get activeOwnJourney {
    final me = profile;
    if (me == null) return null;
    for (final journey in journeys) {
      if (journey.travelerId == me.id && journey.isActive) return journey;
    }
    return null;
  }

  List<Journey> get ownJourneys {
    final me = profile;
    if (me == null) return [];
    final list = journeys.where((j) => j.travelerId == me.id).toList();
    list.sort((a, b) => b.startedAt.compareTo(a.startedAt));
    return list;
  }

  List<Journey> get otherActiveJourneys {
    final me = profile;
    if (me == null) return [];
    return journeys.where((j) => j.travelerId != me.id && j.isActive).toList()
      ..sort((a, b) => a.nextCheckInAt.compareTo(b.nextCheckInAt));
  }

  List<Journey> get otherJourneys {
    final me = profile;
    if (me == null) return [];
    return journeys.where((j) => j.travelerId != me.id).toList()
      ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  }

  String circleName(String id) => circleById(id)?.name ?? 'Circle';

  bool canResolveAlert(SosAlert alert) {
    final me = profile;
    if (me == null) return false;
    if (alert.triggeredById == me.id) return true;
    return circleById(alert.circleId)?.isAdmin(me.id) ?? false;
  }

  bool get canRespondNow {
    final me = profile;
    if (me == null) return false;
    return me.role.canRespond && me.onWatch;
  }

  // ---------------------------------------------------------------------------
  // Onboarding & account
  // ---------------------------------------------------------------------------

  void startDemo() {
    _stopLiveBackground();
    _live = false;
    _livePushEnabled = false;
    liveOffline = false;
    _lastActionError = null;
    _lastAuthError = null;
    _knownNotificationIds = <String>{};
    api.setToken(null);
    _prefs?.remove(_sessionKey);
    _prefs?.remove(_liveCacheKey);
    _applySnapshot(DemoData.build(DateTime.now()));
    tabIndex = 0;
    _persist();
    notifyListeners();
  }

  /// Creates a live account on the server and signs in.
  Future<ActionResult> signUp({
    required String name,
    required String email,
    required String password,
    required UserRole role,
    String? phone,
    String? circleName,
    String? joinCode,
  }) async {
    _lastAuthError = null;
    try {
      final res = await api.signUp(
        name: name.trim(),
        email: email.trim(),
        password: password,
        role: role.toString().split('.').last,
        phone: (phone != null && phone.trim().isNotEmpty) ? phone.trim() : null,
        circleName: (circleName != null && circleName.trim().length >= 2) ? circleName.trim() : null,
        joinCode: (joinCode != null && joinCode.trim().isNotEmpty) ? joinCode.trim() : null,
      );
      return _completeLiveAuth(res);
    } on ApiException catch (error) {
      _lastAuthError = error.message;
      notifyListeners();
      return ActionResult.failure(error.message);
    }
  }

  /// Signs in to an existing live account.
  Future<ActionResult> signIn({required String email, required String password}) async {
    _lastAuthError = null;
    try {
      final res = await api.signIn(email: email.trim(), password: password);
      return _completeLiveAuth(res);
    } on ApiException catch (error) {
      _lastAuthError = error.message;
      notifyListeners();
      return ActionResult.failure(error.message);
    }
  }

  ActionResult _completeLiveAuth(ApiResult res) {
    final token = api.token;
    final sync = res.sync;
    if (token == null || sync == null) {
      _lastAuthError = 'The server did not return your account. Try again.';
      notifyListeners();
      return ActionResult.failure(_lastAuthError!);
    }
    _prefs?.setString(_sessionKey, token);
    _prefs?.remove(_storageKey);
    _stopLiveBackground();
    _live = true;
    _livePushEnabled = true;
    _knownNotificationIds = <String>{};
    restoringSession = false;
    liveOffline = false;
    _lastAuthError = null;
    _applyLiveSnapshot(sync, realtime: false);
    _locationAsked = false;
    _startLiveBackground();
    return ActionResult.success(res.message);
  }

  bool isKnownCircleCode(String raw) {
    final code = parseInviteCode(raw);
    if (code == null) return false;
    if (circles.any((c) => c.inviteCode.toUpperCase() == code)) return true;
    return DemoData.directoryIndex.containsKey(code);
  }

  String? previewCircleNameForCode(String raw) {
    final code = parseInviteCode(raw);
    if (code == null) return null;
    for (final circle in circles) {
      if (circle.inviteCode.toUpperCase() == code) return circle.name;
    }
    return DemoData.directoryIndex[code];
  }

  /// Returns null on success, or a readable error.
  String? completeOnboarding({
    required String name,
    required UserRole role,
    String? createCircleName,
    String? joinCode,
    bool addSampleMembers = true,
  }) {
    final cleanName = name.trim();
    if (cleanName.length < 2) return 'Tell us your name so Guardians know who needs help.';
    final now = DateTime.now();
    final newProfile = UserProfile(
      id: DemoData.meId,
      name: cleanName,
      phone: '',
      role: role,
      mode: role == UserRole.guardian ? AppMode.respond : AppMode.protect,
      plan: PlanTier.free,
      isDemo: false,
      onWatch: true,
      colorValue: 0xFFFF6B7D,
      joinedAt: now,
      point: kSohoPoint,
      locationLabel: 'Soho, London',
      locationAccuracyM: 18,
      locationUpdatedAt: now,
    );

    profile = newProfile;
    circles = [];
    alerts = [];
    journeys = [];
    notifications = [];
    joinRequests = [];
    settings = const PrivacySettings();
    _pendingReplies.clear();

    if (joinCode != null && joinCode.trim().isNotEmpty) {
      final joined = _joinCircleByCodeInternal(joinCode);
      if (!joined.ok) {
        profile = null;
        circles = [];
        return joined.message;
      }
    } else {
      final circleName = (createCircleName == null || createCircleName.trim().length < 2)
          ? 'My Safety Circle'
          : createCircleName.trim();
      final circle = _buildOwnedCircle(
        name: circleName,
        description: 'A private circle for people I trust.',
        iconKey: 'shield',
        colorValue: 0xFFFF6B7D,
        routing: EmergencyRouting.allGuardians,
        addSampleMembers: addSampleMembers,
      );
      circles.add(circle);
    }

    _addNotification(
      type: NotificationType.system,
      title: 'Welcome to SisterSOS, ${firstNameOf(cleanName)}',
      body: 'This local preview places your network in central London. Invite real people when cloud sync is connected.',
      push: false,
    );
    tabIndex = 0;
    _persist();
    notifyListeners();
    return null;
  }

  Future<void> signOut() async {
    if (_live && api.token != null) {
      try {
        await api.signOut();
      } catch (_) {
        // Best effort: the device signs out even when the server is unreachable.
      }
    }
    if (_live || api.token != null || restoringSession) {
      _clearLiveSession();
      return;
    }
    profile = null;
    circles = [];
    alerts = [];
    journeys = [];
    favourites = [];
    notifications = [];
    joinRequests = [];
    invites = [];
    settings = const PrivacySettings();
    _pendingReplies.clear();
    _locationDenied = false;
    tabIndex = 0;
    _persist();
    notifyListeners();
  }

  Future<ActionResult> updateProfile({required String name, required String phone, required UserRole role}) async {
    final current = profile;
    if (current == null) return ActionResult.failure('No profile loaded.');
    final cleanName = name.trim();
    if (cleanName.length < 2) return ActionResult.failure('Enter your name.');
    if (_live) {
      return _runLive(() => api.updateProfile(
            name: cleanName,
            phone: phone.trim(),
            role: role.toString().split('.').last,
          ));
    }
    var mode = current.mode;
    if (role == UserRole.sister) mode = AppMode.protect;
    if (role == UserRole.guardian) mode = AppMode.respond;
    profile = current.copyWith(name: cleanName, phone: phone.trim(), role: role, mode: mode);
    circles = circles.map((circle) {
      final members = circle.members.map((m) {
        if (m.id != current.id) return m;
        return m.copyWith(name: cleanName, phone: phone.trim(), role: role);
      }).toList();
      return circle.copyWith(members: members);
    }).toList();
    _persist();
    notifyListeners();
    return ActionResult.success('Profile updated.');
  }

  Future<void> setMode(AppMode mode) async {
    final current = profile;
    if (current == null) return;
    if (mode == AppMode.protect && !current.role.canProtect) return;
    if (mode == AppMode.respond && !current.role.canRespond) return;
    if (current.mode == mode) return;
    if (_live) {
      await _runLive(() => api.setMode(mode.toString().split('.').last));
      return;
    }
    profile = current.copyWith(mode: mode);
    _persist();
    notifyListeners();
  }

  Future<void> setOnWatch(bool value) async {
    final current = profile;
    if (current == null) return;
    if (_live) {
      await _runLive(() => api.setOnWatch(value));
      return;
    }
    profile = current.copyWith(onWatch: value);
    _persist();
    notifyListeners();
  }

  Future<void> setPlan(PlanTier plan) async {
    final current = profile;
    if (current == null) return;
    if (current.plan == plan) return;
    if (_live) {
      await _runLive(() => api.setPlan(plan == PlanTier.premium ? 'premium' : 'free'));
      return;
    }
    profile = current.copyWith(plan: plan);
    if (plan != PlanTier.premium && settings.silentSosByDefault) {
      // Never leave a Free account stuck in a locked silent mode.
      settings = settings.copyWith(silentSosByDefault: false);
    }
    _addNotification(
      type: NotificationType.system,
      title: plan == PlanTier.premium ? 'Premium unlocked' : 'Switched to Free plan',
      body: plan == PlanTier.premium
          ? 'Silent SOS, auto-SOS escalation, unlimited Circles and analytics are now available.'
          : 'Your existing Circles stay active. New Circles and Premium features need Premium.',
      push: false,
    );
    _persist();
    notifyListeners();
  }

  Future<void> updateSettings(PrivacySettings next) async {
    final current = profile;
    if (current == null) return;
    if (_live) {
      final map = next.toJson();
      if (!current.plan.isPremium) map['silentSosByDefault'] = false;
      await _runLive(() => api.updateSettings(map));
      return;
    }
    final wasSharing = settings.shareLocationWithCircles;
    settings = next;
    final me = profile;
    if (me != null && wasSharing != next.shareLocationWithCircles) {
      circles = circles.map((circle) {
        if (!circle.hasMember(me.id)) return circle;
        return circle.copyWith(
          members: circle.members
              .map((m) => m.id == me.id ? m.copyWith(isSharingLocation: next.shareLocationWithCircles) : m)
              .toList(),
        );
      }).toList();
    }
    _persist();
    notifyListeners();
  }

  void setTabIndex(int index) {
    if (tabIndex == index) return;
    tabIndex = index;
    notifyListeners();
  }

  // ---------------------------------------------------------------------------
  // Circles
  // ---------------------------------------------------------------------------

  CircleMember _selfMember({bool isAdmin = false}) {
    final me = profile!;
    return CircleMember(
      id: me.id,
      name: me.name,
      phone: me.phone,
      relationship: 'You',
      role: me.role,
      isAdmin: isAdmin,
      colorValue: me.colorValue,
      point: me.point,
      locationLabel: me.locationLabel,
      accuracyM: me.locationAccuracyM,
      battery: 78,
      isOnline: true,
      isSharingLocation: settings.shareLocationWithCircles,
      isSample: false,
      lastSeenAt: DateTime.now(),
    );
  }

  String _generateInviteCode(String name) {
    final prefix = inviteCodeFromName(name);
    const chars = 'ABCDEFGHJKLMNPQRSTUVWXYZ23456789';
    for (var attempt = 0; attempt < 20; attempt++) {
      var suffix = '';
      for (var i = 0; i < 4; i++) {
        suffix += chars[_random.nextInt(chars.length)];
      }
      final code = '$prefix-$suffix';
      final taken = circles.any((c) => c.inviteCode.toUpperCase() == code) ||
          DemoData.directoryIndex.containsKey(code);
      if (!taken) return code;
    }
    final tail = DateTime.now().millisecondsSinceEpoch.toRadixString(36).toUpperCase();
    return '$prefix-${tail.substring(tail.length - 4)}';
  }

  Circle _buildOwnedCircle({
    required String name,
    required String description,
    required String iconKey,
    required int colorValue,
    required EmergencyRouting routing,
    bool addSampleMembers = true,
  }) {
    final now = DateTime.now();
    final members = <CircleMember>[_selfMember(isAdmin: true)];
    if (addSampleMembers) {
      members.addAll(DemoData.sampleMembers(now, profile!.point));
    }
    return Circle(
      id: _newId('circle'),
      name: name,
      description: description.isEmpty ? 'A private Circle for people I trust.' : description,
      iconKey: iconKey,
      colorValue: colorValue,
      inviteCode: _generateInviteCode(name),
      routing: routing,
      createdAt: now,
      members: members,
    );
  }

  Future<ActionResult> createCircle({
    required String name,
    String description = '',
    String iconKey = 'shield',
    int colorValue = 0xFFFF6B7D,
    EmergencyRouting routing = EmergencyRouting.allGuardians,
    bool addSampleMembers = true,
  }) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    final cleanName = name.trim();
    if (cleanName.length < 2) return ActionResult.failure('Give your Circle a name.');
    if (_live) {
      return _runLive(() => api.createCircle(
            name: cleanName,
            description: description.trim(),
            iconKey: iconKey,
            colorValue: colorValue,
            routing: routing.toString().split('.').last,
          ));
    }
    if (me.plan == PlanTier.free && circles.isNotEmpty) {
      return ActionResult.failure(
        'Free plan includes one Circle. Upgrade to Premium for unlimited Circles.',
      );
    }
    if (circles.any((c) => c.name.toLowerCase() == cleanName.toLowerCase())) {
      return ActionResult.failure('You already have a Circle called $cleanName.');
    }
    final circle = _buildOwnedCircle(
      name: cleanName,
      description: description.trim(),
      iconKey: iconKey,
      colorValue: colorValue,
      routing: routing,
      addSampleMembers: addSampleMembers,
    );
    circles.add(circle);
    _addNotification(
      type: NotificationType.circle,
      title: '$cleanName created',
      body: addSampleMembers
          ? 'Share your invite code to replace the sample members with real people you trust.'
          : 'Share your invite code so Guardians can join.',
      circleId: circle.id,
      push: false,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('$cleanName is ready.', id: circle.id);
  }

  Future<ActionResult> joinCircleByCode(String rawCode) async {
    if (_live) {
      final code = rawCode.trim();
      if (code.isEmpty) return ActionResult.failure('Enter an invite code.');
      return _runLive(() => api.joinCircleByCode(code));
    }
    final result = _joinCircleByCodeInternal(rawCode);
    if (result.ok) {
      _persist();
      notifyListeners();
    }
    return result;
  }

  ActionResult _joinCircleByCodeInternal(String rawCode) {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    final code = parseInviteCode(rawCode) ?? rawCode.trim().toUpperCase();
    if (code.isEmpty) return ActionResult.failure('Enter an invite code.');

    final existingIndex = circles.indexWhere((c) => c.inviteCode.toUpperCase() == code);
    if (existingIndex >= 0) {
      final existing = circles[existingIndex];
      if (existing.hasMember(me.id)) {
        return ActionResult.failure('You\'re already in ${existing.name}.');
      }
      if (me.plan == PlanTier.free && circles.isNotEmpty) {
        return ActionResult.failure(
          'Free plan includes one Circle. Upgrade to Premium for unlimited Circles.',
        );
      }
      circles[existingIndex] = existing.copyWith(
        members: [...existing.members, _selfMember()],
      );
      return ActionResult.success('Welcome to ${existing.name}.', id: existing.id);
    }

    final directory = DemoData.buildDirectoryCircle(code, me, DateTime.now());
    if (directory == null) {
      return ActionResult.failure(
        'That code doesn\'t match an active Circle. Check it and try again.',
      );
    }
    if (circles.any((c) => c.id == directory.id)) {
      return ActionResult.failure('You\'re already in ${directory.name}.');
    }
    if (me.plan == PlanTier.free && circles.isNotEmpty) {
      return ActionResult.failure(
        'Free plan includes one Circle. Upgrade to Premium for unlimited Circles.',
      );
    }
    circles.add(directory);
    _addNotification(
      type: NotificationType.circle,
      title: 'You joined ${directory.name}',
      body: 'You\'re a member now. An admin can promote you to help manage the Circle.',
      circleId: directory.id,
      push: false,
    );
    return ActionResult.success('Welcome to ${directory.name}.', id: directory.id);
  }

  ActionResult reviewJoinRequest(String requestId, bool approve) {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return ActionResult.failure('Join requests are not used in live mode.');
    final reqIndex = joinRequests.indexWhere((r) => r.id == requestId);
    if (reqIndex < 0) return ActionResult.failure('This request is no longer available.');
    final request = joinRequests[reqIndex];
    final circleIndex = circles.indexWhere((c) => c.id == request.circleId);
    if (circleIndex < 0) return ActionResult.failure('This Circle no longer exists.');
    final circle = circles[circleIndex];
    if (!circle.isAdmin(me.id)) {
      return ActionResult.failure('Only Circle admins can review join requests.');
    }
    joinRequests.removeAt(reqIndex);
    final now = DateTime.now();
    if (approve) {
      final anchor = circle.members.isNotEmpty ? circle.members.last.point : me.point;
      final offsetIndex = circle.members.length % 4;
      final point = DemoData.offsetGeo(
        anchor,
        0.5 + offsetIndex * 0.22,
        0.35 - offsetIndex * 0.18,
      );
      final member = CircleMember(
        id: 'member-${request.id}',
        name: request.name,
        phone: request.phone,
        relationship: request.relationship,
        role: request.role,
        isAdmin: false,
        colorValue: request.colorValue,
        point: point,
        locationLabel: 'Nearby',
        accuracyM: 20,
        battery: 80,
        isOnline: true,
        isSharingLocation: true,
        isSample: true,
        lastSeenAt: now,
      );
      circles[circleIndex] = circle.copyWith(members: [...circle.members, member]);
      _addNotification(
        type: NotificationType.circle,
        title: '${request.name} joined ${circle.name}',
        body: '${request.relationship} · ${request.role.label}. Say hello and share how you want alerts routed.',
        circleId: circle.id,
        push: false,
      );
      _persist();
      notifyListeners();
      return ActionResult.success('${request.name} joined ${circle.name}.');
    }
    _addNotification(
      type: NotificationType.circle,
      title: 'Request declined',
      body: '${request.name}\'s request to join ${circle.name} was declined.',
      circleId: circle.id,
      push: false,
      read: true,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Request declined.');
  }

  ActionResult simulateJoinRequest(String circleId) {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return ActionResult.failure('Sample join requests are only for the local preview.');
    final index = circles.indexWhere((c) => c.id == circleId);
    if (index < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[index];
    if (!circle.isAdmin(me.id)) {
      return ActionResult.failure('Only Circle admins can add a sample request.');
    }
    const pool = <List<String>>[
      ['Nadia Khan', 'Sister', 'University friend', 'sister'],
      ['Grace Adeyemi', 'Guardian', 'Neighbour', 'guardian'],
      ['Mia Thompson', 'Guardian', 'Colleague', 'guardian'],
      ['Aisha Bello', 'Sister', 'Cousin', 'sister'],
    ];
    final existingNames = <String>{
      ...circle.members.map((m) => m.name),
      ...joinRequests.where((r) => r.circleId == circleId).map((r) => r.name),
    };
    List<String>? picked;
    for (final candidate in pool) {
      if (!existingNames.contains(candidate[0])) {
        picked = candidate;
        break;
      }
    }
    if (picked == null) {
      return ActionResult.failure('All sample requesters are already in or waiting.');
    }
    final role = picked[3] == 'guardian' ? UserRole.guardian : UserRole.sister;
    final request = JoinRequest(
      id: _newId('req'),
      circleId: circleId,
      name: picked[0],
      phone: '+44 7700 900 ${820 + joinRequests.length}',
      role: role,
      note: 'I\'d like to help keep our Circle safe.',
      relationship: picked[2],
      colorValue: kAvatarPalette[(circle.members.length + joinRequests.length) % kAvatarPalette.length],
      requestedAt: DateTime.now(),
    );
    joinRequests.insert(0, request);
    _persist();
    notifyListeners();
    return ActionResult.success('${request.name} asked to join ${circle.name}.');
  }

  Future<ActionResult> setMemberAdmin(String circleId, String memberId, bool makeAdmin) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.setMemberAdmin(circleId, memberId, makeAdmin));
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.isAdmin(me.id)) return ActionResult.failure('Only admins can change roles.');
    final target = circle.memberById(memberId);
    if (target == null) return ActionResult.failure('Member not found.');
    if (target.id == me.id && !makeAdmin) {
      return ActionResult.failure('You can\'t remove your own admin access.');
    }
    if (!makeAdmin && !target.isAdmin) {
      return ActionResult.success('${target.name} is not an admin.');
    }
    if (!makeAdmin && circle.members.where((m) => m.isAdmin).length <= 1) {
      return ActionResult.failure('Every Circle needs at least one admin.');
    }
    final updated = circle.copyWith(
      members: circle.members
          .map((m) => m.id == memberId ? m.copyWith(isAdmin: makeAdmin) : m)
          .toList(),
    );
    circles[ci] = updated;
    _persist();
    notifyListeners();
    return ActionResult.success(
      makeAdmin ? '${target.name} is now an admin.' : '${target.name} is no longer an admin.',
    );
  }

  Future<ActionResult> setMemberRole(String circleId, String memberId, UserRole role) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) {
      return _runLive(() => api.setMemberRole(circleId, memberId, role.toString().split('.').last));
    }
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.isAdmin(me.id)) return ActionResult.failure('Only admins can change roles.');
    final target = circle.memberById(memberId);
    if (target == null) return ActionResult.failure('Member not found.');
    if (target.id == me.id) {
      return ActionResult.failure('Change your own role from your profile.');
    }
    circles[ci] = circle.copyWith(
      members: circle.members.map((m) => m.id == memberId ? m.copyWith(role: role) : m).toList(),
    );
    _persist();
    notifyListeners();
    return ActionResult.success('${target.name} is now a ${role.label}.');
  }

  Future<ActionResult> removeCircleMember(String circleId, String memberId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.removeCircleMember(circleId, memberId));
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.isAdmin(me.id)) return ActionResult.failure('Only admins can remove members.');
    if (memberId == me.id) return ActionResult.failure('Use Leave Circle to remove yourself.');
    final target = circle.memberById(memberId);
    if (target == null) return ActionResult.failure('Member not found.');
    final targetInActiveAlert = alerts.any((a) => a.isActive && a.triggeredById == memberId && a.circleId == circleId);
    if (targetInActiveAlert) {
      return ActionResult.failure('${target.name} has an active SOS in this Circle.');
    }
    circles[ci] = circle.copyWith(members: circle.members.where((m) => m.id != memberId).toList());
    _persist();
    notifyListeners();
    return ActionResult.success('${target.name} was removed from ${circle.name}.');
  }

  Future<ActionResult> leaveCircle(String circleId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.leaveCircle(circleId));
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.hasMember(me.id)) return ActionResult.failure('You\'re not in this Circle.');
    if (alerts.any((a) => a.isActive && a.circleId == circleId)) {
      return ActionResult.failure('An SOS is active in this Circle. Resolve it before leaving.');
    }
    if (journeys.any((j) => j.travelerId == me.id && j.isActive && j.circleId == circleId)) {
      return ActionResult.failure('End your active journey before leaving this Circle.');
    }
    final others = circle.members.where((m) => m.id != me.id).toList();
    if (circle.isAdmin(me.id) && circle.memberById(me.id)?.isAdmin == true) {
      final otherAdmins = others.where((m) => m.isAdmin).toList();
      if (others.isNotEmpty && otherAdmins.isEmpty) {
        return ActionResult.failure('Make another member an admin before you leave.');
      }
    }
    if (others.isEmpty) {
      circles.removeAt(ci);
      joinRequests.removeWhere((r) => r.circleId == circleId);
      _persist();
      notifyListeners();
      return ActionResult.success('You left and removed ${circle.name}.');
    }
    circles[ci] = circle.copyWith(members: others);
    _persist();
    notifyListeners();
    return ActionResult.success('You left ${circle.name}.');
  }

  Future<ActionResult> updateCircleRouting(String circleId, EmergencyRouting routing) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) {
      return _runLive(() => api.updateCircleRouting(circleId, routing.toString().split('.').last));
    }
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.isAdmin(me.id)) {
      return ActionResult.failure('Only Circle admins can change emergency routing.');
    }
    if (routing == EmergencyRouting.adminsFirst && me.plan != PlanTier.premium) {
      return ActionResult.failure(
        'Priority guardian routing is a Premium feature. Upgrade in Plans to alert admins first.',
      );
    }
    if (circle.routing == routing) {
      return ActionResult.success('Routing already set to ${routing.label}.');
    }
    circles[ci] = circle.copyWith(routing: routing);
    _persist();
    notifyListeners();
    return ActionResult.success('Emergency routing updated.');
  }

  Future<ActionResult> regenerateInviteCode(String circleId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.regenerateInviteCode(circleId));
    final ci = circles.indexWhere((c) => c.id == circleId);
    if (ci < 0) return ActionResult.failure('Circle not found.');
    final circle = circles[ci];
    if (!circle.isAdmin(me.id)) {
      return ActionResult.failure('Only Circle admins can reset the invite code.');
    }
    final code = _generateInviteCode(circle.name);
    circles[ci] = circle.copyWith(inviteCode: code);
    _persist();
    notifyListeners();
    return ActionResult.success('New invite code: $code', id: code);
  }

  // ---------------------------------------------------------------------------
  // SOS
  // ---------------------------------------------------------------------------

  Future<void> _safeSignal({required bool silent}) async {
    if (silent) return;
    try {
      if (settings.vibrationEnabled) await HapticFeedback.heavyImpact();
      if (settings.soundEnabled) await SystemSound.play(SystemSoundType.alert);
    } catch (_) {
      // Haptics and sound are best-effort on simulators and tests.
    }
  }

  SosMessage _systemMessage(String text, {DateTime? at}) {
    return SosMessage(
      id: _newId('msg'),
      senderId: 'system',
      senderName: 'SisterSOS',
      text: text,
      sentAt: at ?? DateTime.now(),
      isSystem: true,
    );
  }

  int _etaForPoints(GeoPoint from, GeoPoint to, ResponderStatus status) {
    if (status == ResponderStatus.arrived) return 0;
    if (status == ResponderStatus.unable) return 0;
    final mins = etaMinutes(distanceKm(from, to));
    if (status == ResponderStatus.checkingIn) {
      return max(1, (mins / 2).ceil());
    }
    return mins;
  }

  SosAlert _createOwnSos({
    required Circle circle,
    bool silent = false,
    String? message,
    SosKind kind = SosKind.manual,
    String? journeyId,
  }) {
    final me = profile!;
    final now = DateTime.now();
    var point = me.point;
    var label = me.locationLabel;
    if (journeyId != null) {
      final journey = journeyById(journeyId);
      if (journey != null) {
        point = journey.pointAt(now);
        label = 'En route · ${journey.title}';
      }
    }
    final defaultText = kind == SosKind.journey
        ? 'Missed journey check-in. Auto-SOS started — please check on me.'
        : silent
            ? 'Silent SOS sent. Please check on me discreetly.'
            : 'Emergency — I need help now. Please come to my location.';
    final text = (message != null && message.trim().isNotEmpty) ? message.trim() : defaultText;
    final messages = <SosMessage>[
      _systemMessage(
        '${silent ? 'Silent SOS' : 'SOS'} alert sent to ${circle.name}. Live location shared.',
        at: now,
      ),
      SosMessage(
        id: _newId('msg'),
        senderId: me.id,
        senderName: me.name,
        text: text,
        sentAt: now.add(const Duration(milliseconds: 2)),
      ),
    ];
    final guardians = circle.members
        .where((m) => m.id != me.id && m.isOnline && m.role.canRespond)
        .toList();
    if (guardians.isEmpty) {
      messages.add(
        _systemMessage(
          'No other Guardians are in ${circle.name} yet. Invite someone you trust.',
          at: now.add(const Duration(milliseconds: 4)),
        ),
      );
    }
    final alert = SosAlert(
      id: _newId('sos'),
      circleId: circle.id,
      triggeredById: me.id,
      triggeredByName: me.name,
      startedAt: now,
      status: SosStatus.active,
      silent: silent,
      kind: kind,
      message: text,
      point: point,
      label: label,
      accuracyM: me.locationAccuracyM,
      responders: const [],
      messages: messages,
      journeyId: journeyId,
      simStep: 0,
      nextSimAtMs: guardians.isNotEmpty
          ? now.add(const Duration(seconds: 5)).millisecondsSinceEpoch
          : 0,
    );
    alerts.insert(0, alert);
    _addNotification(
      type: NotificationType.sos,
      title: silent ? 'Silent SOS active' : 'SOS is active',
      body: '${circle.name} has your live location. Help is on the way.',
      severity: AlertSeverity.critical,
      alertId: alert.id,
      circleId: circle.id,
      push: false,
    );
    return alert;
  }

  Future<SosAlert?> triggerOwnSos({required String circleId, bool silent = false}) async {
    final me = profile;
    if (me == null) return null;
    if (_live) {
      _lastActionError = null;
      try {
        // Send SOS at once with the last real fix when it is recent; GPS and the address
        // label refresh in the background after the alert is on its way.
        final cached = _cachedRealLocation(me);
        final location = cached ?? await _freshLocationFor(me: me);
        final res = await api.triggerSos(
          circleId: circleId,
          silent: silent,
          point: location.point.toJson(),
          label: location.label,
          accuracyM: location.accuracyM,
        );
        _lastPushedPoint = location.point;
        _lastLocationPushAt = DateTime.now();
        if (cached != null) unawaited(syncMyLocation(force: true));
        final sync = res.sync;
        if (sync != null && _live) {
          liveOffline = false;
          _applyLiveSnapshot(sync, realtime: false);
        }
        final created = res.id != null ? alertById(res.id!) : null;
        return created ?? ownActiveAlert;
      } on ApiException catch (error) {
        if (error.isUnauthorized) {
          _clearLiveSession(message: 'Your session ended. Sign in again.');
        } else {
          if (error.isNetwork) liveOffline = true;
          _lastActionError = error.message;
          notifyListeners();
        }
        return null;
      } catch (_) {
        _lastActionError = 'Something went wrong. Try again.';
        notifyListeners();
        return null;
      }
    }
    final circle = circleById(circleId);
    if (circle == null || !circle.hasMember(me.id)) return null;
    final existing = ownActiveAlert;
    if (existing != null) return existing;
    // Never block an SOS: on Free, a silent request falls back to a normal alert.
    final useSilent = silent && me.plan == PlanTier.premium;
    unawaited(_safeSignal(silent: useSilent));
    final alert = _createOwnSos(circle: circle, silent: useSilent);
    _persist();
    notifyListeners();
    return alert;
  }

  SosAlert? triggerIncomingDemoSos({String? circleId}) {
    final me = profile;
    if (me == null) return null;
    if (_live) return null;
    if (!canRespondNow) return null;
    final existing = incomingActiveAlerts;
    if (existing.isNotEmpty) return existing.first;

    Circle? circle;
    if (circleId != null) {
      circle = circleById(circleId);
    } else {
      for (final c in circles) {
        if (c.members.any((m) => m.id != me.id)) {
          circle = c;
          break;
        }
      }
    }
    if (circle == null) return null;
    final others = circle.members.where((m) => m.id != me.id).toList();
    if (others.isEmpty) return null;

    CircleMember victim = others.first;
    for (final candidate in others) {
      if (candidate.id == 'maya') {
        victim = candidate;
        break;
      }
    }
    if (victim.id != 'maya') {
      for (final candidate in others) {
        if (candidate.role.canProtect) {
          victim = candidate;
          break;
        }
      }
    }

    final now = DateTime.now();
    final scenarios = [
      'Someone is following me near the station. I\'m heading into a busy shop.',
      'I\'ve fallen and hurt my ankle. I\'m alone and need help.',
      'My taxi driver won\'t stop at my address. I\'m sharing my live location.',
    ];
    final scenario = scenarios[_simCounter % scenarios.length];
    _simCounter++;

    final responders = <Responder>[];
    final messages = <SosMessage>[
      _systemMessage('SOS alert sent to ${circle.name}. Live location shared.', at: now),
      SosMessage(
        id: _newId('msg'),
        senderId: victim.id,
        senderName: victim.name,
        text: scenario,
        sentAt: now.add(const Duration(seconds: 1)),
      ),
    ];
    final otherGuardians = circle.members
        .where((m) => m.id != me.id && m.id != victim.id && m.role.canRespond)
        .toList();
    var seeded = 0;
    for (final guardian in otherGuardians) {
      final km = distanceKm(guardian.point, victim.point);
      final status = seeded == 0
          ? ResponderStatus.onMyWay
          : seeded == 1
              ? ResponderStatus.unable
              : null;
      if (status == null) break;
      final eta = status == ResponderStatus.onMyWay ? etaMinutes(km) : 0;
      responders.add(
        Responder(
          memberId: guardian.id,
          name: guardian.name,
          status: status,
          etaMinutes: eta,
          distanceKm: km,
          updatedAt: now.add(Duration(seconds: 4 + seeded * 3)),
          note: status == ResponderStatus.unable ? 'Can\'t get away right now.' : null,
        ),
      );
      if (status == ResponderStatus.onMyWay) {
        messages.add(
          SosMessage(
            id: _newId('msg'),
            senderId: guardian.id,
            senderName: guardian.name,
            text: 'I\'m on my way. Stay on the line.',
            sentAt: now.add(Duration(seconds: 4 + seeded * 3)),
          ),
        );
        messages.add(
          _systemMessage(
            '${guardian.name} is on the way · ETA $eta min.',
            at: now.add(Duration(seconds: 5 + seeded * 3)),
          ),
        );
      } else {
        messages.add(
          SosMessage(
            id: _newId('msg'),
            senderId: guardian.id,
            senderName: guardian.name,
            text: 'I can\'t get there yet — call someone closer.',
            sentAt: now.add(Duration(seconds: 4 + seeded * 3)),
          ),
        );
        messages.add(
          _systemMessage(
            '${guardian.name} is unable to respond right now.',
            at: now.add(Duration(seconds: 5 + seeded * 3)),
          ),
        );
      }
      seeded++;
    }

    final alert = SosAlert(
      id: _newId('sos'),
      circleId: circle.id,
      triggeredById: victim.id,
      triggeredByName: victim.name,
      startedAt: now,
      status: SosStatus.active,
      silent: false,
      kind: SosKind.drill,
      message: scenario,
      point: victim.point,
      label: victim.locationLabel,
      accuracyM: victim.accuracyM,
      responders: responders,
      messages: messages,
    );
    alerts.insert(0, alert);
    unawaited(_safeSignal(silent: false));
    _addNotification(
      type: NotificationType.sos,
      title: '${victim.name} needs help',
      body: 'SOS in ${circle.name} · ${victim.locationLabel}',
      severity: AlertSeverity.critical,
      alertId: alert.id,
      circleId: circle.id,
    );
    _persist();
    notifyListeners();
    return alert;
  }

  Future<ActionResult> setMyResponderStatus(String alertId, ResponderStatus status) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) {
      final sharePoint = status != ResponderStatus.unable;
      final location = sharePoint ? await _freshLocationFor(me: me) : null;
      final res = await _runLive(() => api.setResponderStatus(
            alertId,
            status.toString().split('.').last,
            point: location?.point.toJson(),
            label: location?.label,
            accuracyM: location?.accuracyM,
          ));
      if (res.ok && location != null) {
        _lastPushedPoint = location.point;
        _lastLocationPushAt = DateTime.now();
        unawaited(syncMyLocation(force: true));
      }
      return res;
    }
    final ai = alerts.indexWhere((a) => a.id == alertId);
    if (ai < 0) return ActionResult.failure('SOS not found.');
    final alert = alerts[ai];
    if (!alert.isActive) return ActionResult.failure('This SOS has ended.');
    if (alert.triggeredById == me.id) {
      return ActionResult.failure('You can\'t set a responder status on your own SOS.');
    }
    final circle = circleById(alert.circleId);
    if (circle == null || !circle.hasMember(me.id)) {
      return ActionResult.failure('You\'re not a member of this Circle.');
    }
    if (!me.role.canRespond) {
      return ActionResult.failure('Only Guardians can respond to an SOS.');
    }
    if (!me.onWatch) {
      return ActionResult.failure('Go on watch to respond to an SOS.');
    }
    final now = DateTime.now();
    final km = status == ResponderStatus.arrived ? 0.05 : distanceKm(me.point, alert.point);
    final eta = _etaForPoints(me.point, alert.point, status);
    final responder = Responder(
      memberId: me.id,
      name: me.name,
      status: status,
      etaMinutes: eta,
      distanceKm: km,
      updatedAt: now,
      note: status == ResponderStatus.unable ? 'Not able to respond right now.' : null,
    );
    final responders = [
      ...alert.responders.where((r) => r.memberId != me.id),
      responder,
    ];
    String systemText;
    switch (status) {
      case ResponderStatus.onMyWay:
        systemText = '${me.name} is on the way · ETA $eta min.';
        break;
      case ResponderStatus.checkingIn:
        systemText = '${me.name} is checking in · about $eta min away.';
        break;
      case ResponderStatus.arrived:
        systemText = '${me.name} has arrived on scene.';
        break;
      case ResponderStatus.unable:
        systemText = '${me.name} is unable to respond right now.';
        break;
    }
    alerts[ai] = alert.copyWith(
      responders: responders,
      messages: [...alert.messages, _systemMessage(systemText, at: now)],
    );
    _addNotification(
      type: NotificationType.response,
      title: status == ResponderStatus.unable
          ? 'You marked yourself unavailable'
          : 'You\'re marked "${status.shortLabel}"',
      body: status == ResponderStatus.onMyWay
          ? 'ETA $eta min to ${alert.label}. ${alert.triggeredByName} can see your update.'
          : '${alert.triggeredByName} and the Circle can see your update.',
      severity: AlertSeverity.info,
      alertId: alert.id,
      circleId: alert.circleId,
      push: false,
      read: true,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Response updated: ${status.label}.');
  }

  Future<ActionResult> sendSosMessage(
    String alertId, {
    String? text,
    bool quickReply = false,
    bool shareLocation = false,
  }) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) {
      final location = shareLocation ? await _freshLocationFor(me: me) : null;
      final res = await _runLive(() => api.sendSosMessage(
            alertId,
            text: text,
            quickReply: quickReply,
            shareLocation: shareLocation,
            point: location?.point.toJson(),
            label: location?.label,
            accuracyM: location?.accuracyM,
          ));
      if (res.ok && location != null) {
        _lastPushedPoint = location.point;
        _lastLocationPushAt = DateTime.now();
        unawaited(syncMyLocation(force: true));
      }
      return res;
    }
    final ai = alerts.indexWhere((a) => a.id == alertId);
    if (ai < 0) return ActionResult.failure('SOS not found.');
    final alert = alerts[ai];
    if (!alert.isActive) return ActionResult.failure('This chat is archived.');
    final circle = circleById(alert.circleId);
    if (circle == null || !circle.hasMember(me.id)) {
      return ActionResult.failure('You\'re not a member of this Circle.');
    }
    var body = (text ?? '').trim();
    if (shareLocation) {
      body = body.isEmpty ? 'Shared my live location · ${me.locationLabel}' : body;
    }
    if (body.isEmpty) return ActionResult.failure('Write a message first.');
    final now = DateTime.now();
    final message = SosMessage(
      id: _newId('msg'),
      senderId: me.id,
      senderName: me.name,
      text: body,
      sentAt: now,
      isQuickReply: quickReply,
      isLocation: shareLocation,
      point: shareLocation ? me.point : null,
      locationLabel: shareLocation ? me.locationLabel : null,
    );
    alerts[ai] = alert.copyWith(messages: [...alert.messages, message]);
    if (alert.triggeredById != me.id) {
      _scheduleBotReply(alert.id, body, now);
    }
    _persist();
    notifyListeners();
    return ActionResult.success('Message sent.');
  }

  void _scheduleBotReply(String alertId, String userText, DateTime now) {
    if (_pendingReplies.any((r) => r.alertId == alertId)) return;
    final lowered = userText.toLowerCase();
    String reply;
    if (lowered.contains('coming') || lowered.contains('on my way') || lowered.contains('omw')) {
      reply = 'Thank you. Please hurry — I can see you on the map.';
    } else if (lowered.contains('call')) {
      reply = 'Okay, calling you now.';
    } else if (lowered.contains('stay') || lowered.contains('where')) {
      reply = 'I\'m staying near the bright entrance. Please come quickly.';
    } else if (lowered.contains('999') || lowered.contains('112') || lowered.contains('police')) {
      reply = 'I\'ve called them. They\'re on the way.';
    } else {
      reply = 'Please stay on the line. I\'m scared.';
    }
    _pendingReplies.add(
      _PendingReply(
        alertId: alertId,
        dueAt: now.add(const Duration(milliseconds: 1800)),
        text: reply,
      ),
    );
  }

  Future<ActionResult> resolveAlert(String alertId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.resolveAlert(alertId));
    final ai = alerts.indexWhere((a) => a.id == alertId);
    if (ai < 0) return ActionResult.failure('SOS not found.');
    final alert = alerts[ai];
    if (!alert.isActive) return ActionResult.failure('This SOS is already closed.');
    if (!canResolveAlert(alert)) {
      return ActionResult.failure('Only the person who triggered this SOS or a Circle admin can close it.');
    }
    final now = DateTime.now();
    final isVictim = alert.triggeredById == me.id;
    final systemText = isVictim
        ? '${me.name} marked themselves safe. Chat archived.'
        : 'SOS closed by ${me.name} (Circle admin). Chat archived.';
    alerts[ai] = alert.copyWith(
      status: SosStatus.resolved,
      endedAt: now,
      nextSimAtMs: 0,
      messages: [...alert.messages, _systemMessage(systemText, at: now)],
    );
    _pendingReplies.removeWhere((r) => r.alertId == alertId);
    final cName = circleName(alert.circleId);
    _addNotification(
      type: NotificationType.sos,
      title: isVictim ? 'You marked yourself safe' : '${alert.triggeredByName}\'s SOS was closed',
      body: 'The alert in $cName has ended. The emergency chat is archived.',
      severity: AlertSeverity.info,
      alertId: alert.id,
      circleId: alert.circleId,
      push: false,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('SOS closed. Chat archived.');
  }

  Future<ActionResult> toggleAlertSilent(String alertId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.toggleAlertSilent(alertId));
    final ai = alerts.indexWhere((a) => a.id == alertId);
    if (ai < 0) return ActionResult.failure('SOS not found.');
    final alert = alerts[ai];
    if (!alert.isActive) return ActionResult.failure('This SOS has ended.');
    if (alert.triggeredById != me.id) {
      return ActionResult.failure('Only the person who triggered this SOS can change silent mode.');
    }
    final now = DateTime.now();
    final nextSilent = !alert.silent;
    alerts[ai] = alert.copyWith(
      silent: nextSilent,
      messages: [
        ...alert.messages,
        _systemMessage(
          nextSilent
              ? 'Alert sounds muted for this SOS. Guardians still receive alerts.'
              : 'Alert sounds are back on for this SOS.',
          at: now,
        ),
      ],
    );
    _persist();
    notifyListeners();
    return ActionResult.success(nextSilent ? 'Silent mode is on for this SOS.' : 'Alert sounds are back on.');
  }

  Future<ActionResult> nudgeResponders(String alertId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.nudgeResponders(alertId));
    final ai = alerts.indexWhere((a) => a.id == alertId);
    if (ai < 0) return ActionResult.failure('SOS not found.');
    final alert = alerts[ai];
    if (!alert.isActive) return ActionResult.failure('This SOS has ended.');
    if (alert.triggeredById != me.id) {
      return ActionResult.failure('Only the person who triggered this SOS can nudge responders.');
    }
    alerts[ai] = alert.copyWith(
      messages: [...alert.messages, _systemMessage('You asked everyone for an update.', at: DateTime.now())],
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Update request sent to responders.');
  }

  // ---------------------------------------------------------------------------
  // Journeys
  // ---------------------------------------------------------------------------

  Future<ActionResult> startJourney({
    required String title,
    required String destinationName,
    required GeoPoint destinationPoint,
    required String destinationPresetId,
    required String circleId,
    required int intervalMinutes,
    required bool autoSosOnMiss,
    required bool shareRoute,
  }) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (activeOwnJourney != null) {
      return ActionResult.failure('You already have an active journey. Check in or end it first.');
    }
    final circle = circleById(circleId);
    if (circle == null || !circle.hasMember(me.id)) {
      return ActionResult.failure('Choose a Circle you belong to.');
    }
    if (autoSosOnMiss && me.plan != PlanTier.premium) {
      return ActionResult.failure('Auto-SOS escalation is a Premium feature.');
    }
    final cleanTitle = title.trim().isEmpty ? 'My journey' : title.trim();
    final preset = destinationPresetById(destinationPresetId);
    final dest = preset?.point ?? destinationPoint;
    final destName = preset != null ? '${preset.name} · ${preset.subtitle}' : destinationName;
    final allowedIntervals = [1, 5, 10, 15, 30];
    final interval = allowedIntervals.contains(intervalMinutes) ? intervalMinutes : 10;
    final now = DateTime.now();
    if (_live) {
      final location = await _freshLocationFor(me: me);
      final start = location.point;
      final km = distanceKm(start, dest);
      if (km < 0.2) {
        return ActionResult.failure('Choose a destination farther from your current location.');
      }
      final route = preset != null
          ? buildCurvedRoute(start, dest, seed: preset.id.hashCode)
          : buildCurvedRoute(start, dest, seed: destName.hashCode);
      final minutes = walkingMinutes(km) + 2;
      final res = await _runLive(() => api.startJourney(
            title: cleanTitle,
            destinationName: destName,
            destinationPresetId: destinationPresetId,
            destination: dest.toJson(),
            circleId: circle.id,
            intervalMinutes: interval,
            autoSosOnMiss: autoSosOnMiss,
            shareRoute: shareRoute,
            estimatedMinutes: minutes,
            route: route.map((p) => p.toJson()).toList(),
            point: start.toJson(),
            label: location.label,
            accuracyM: location.accuracyM,
          ));
      if (res.ok) {
        _lastPushedPoint = start;
        _lastLocationPushAt = DateTime.now();
        unawaited(syncMyLocation(force: true));
      }
      return res;
    }
    final start = me.point;
    final km = distanceKm(start, dest);
    if (km < 0.2) {
      return ActionResult.failure('Choose a destination farther from your current location.');
    }
    final route = preset != null
        ? buildRouteForDestination(preset, start)
        : buildCurvedRoute(start, dest, seed: destName.hashCode);
    final minutes = walkingMinutes(km) + 2;
    final expected = now.add(Duration(minutes: minutes));
    final nextCheckIn = now.add(Duration(minutes: interval));
    final journey = Journey(
      id: _newId('journey'),
      travelerId: me.id,
      travelerName: me.name,
      title: cleanTitle,
      destinationName: destName,
      destinationPresetId: destinationPresetId,
      destination: dest,
      circleId: circle.id,
      startedAt: now,
      expectedArrivalAt: expected,
      checkInIntervalMinutes: interval,
      nextCheckInAt: nextCheckIn,
      lastCheckInAt: now,
      status: JourneyStatus.active,
      autoSosOnMiss: autoSosOnMiss,
      shareRoute: shareRoute,
      route: route,
      events: [
        JourneyEvent(
          id: _newId('evt'),
          kind: JourneyEventKind.started,
          at: now,
          label: 'Journey started',
          note: '${circle.name} notified. ${shareRoute ? 'Live route sharing is on.' : 'Route sharing is off; check-ins still share your position.'}',
          point: start,
        ),
      ],
    );
    journeys.insert(0, journey);
    _addNotification(
      type: NotificationType.journey,
      title: 'Journey started',
      body: '${circle.name} is watching your ${cleanTitle.toLowerCase()}.',
      severity: AlertSeverity.info,
      journeyId: journey.id,
      circleId: circle.id,
      push: false,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Journey started. ${circle.name} is watching.', id: journey.id);
  }

  void _updateSelfLocation(GeoPoint point, String label, DateTime now) {
    final me = profile;
    if (me == null) return;
    profile = me.copyWith(point: point, locationLabel: label, locationUpdatedAt: now);
    circles = circles.map((circle) {
      if (!circle.hasMember(me.id)) return circle;
      return circle.copyWith(
        members: circle.members
            .map((m) => m.id == me.id ? m.copyWith(point: point, locationLabel: label, lastSeenAt: now) : m)
            .toList(),
      );
    }).toList();
  }

  void _closeLinkedJourneySos({
    required String? alertId,
    required String systemText,
    required String notificationTitle,
    required String notificationBody,
    required DateTime now,
    bool notify = true,
  }) {
    if (alertId == null) return;
    final ai = alerts.indexWhere((a) => a.id == alertId && a.isActive);
    if (ai < 0) return;
    final alert = alerts[ai];
    alerts[ai] = alert.copyWith(
      status: SosStatus.resolved,
      endedAt: now,
      nextSimAtMs: 0,
      messages: [...alert.messages, _systemMessage(systemText, at: now)],
    );
    _pendingReplies.removeWhere((r) => r.alertId == alertId);
    if (notify) {
      _addNotification(
        type: NotificationType.sos,
        title: notificationTitle,
        body: notificationBody,
        severity: AlertSeverity.info,
        alertId: alertId,
        circleId: alert.circleId,
        push: false,
        read: true,
      );
    }
  }

  Future<ActionResult> checkInJourney(String journeyId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) {
      final location = await _freshLocationFor(me: me);
      final res = await _runLive(() => api.checkInJourney(
            journeyId,
            point: location.point.toJson(),
            label: location.label,
            accuracyM: location.accuracyM,
          ));
      if (res.ok) {
        _lastPushedPoint = location.point;
        _lastLocationPushAt = DateTime.now();
        unawaited(syncMyLocation(force: true));
      }
      return res;
    }
    final ji = journeys.indexWhere((j) => j.id == journeyId);
    if (ji < 0) return ActionResult.failure('Journey not found.');
    final journey = journeys[ji];
    if (!journey.isOwn(me.id)) return ActionResult.failure('Only the traveler can check in.');
    if (!journey.isActive) return ActionResult.failure('This journey has already ended.');
    final now = DateTime.now();
    final point = journey.pointAt(now);
    final next = now.add(Duration(minutes: journey.checkInIntervalMinutes));
    final circle = circleName(journey.circleId);
    final shareCheckIns = settings.shareCheckIns;
    final updated = journey.copyWith(
      status: JourneyStatus.active,
      lastCheckInAt: now,
      nextCheckInAt: next,
      events: [
        ...journey.events,
        JourneyEvent(
          id: _newId('evt'),
          kind: JourneyEventKind.checkIn,
          at: now,
          label: 'Checked in safely',
          note: shareCheckIns
              ? '$circle notified. Next check-in at ${formatClock(next)}.'
              : 'Check-in confirmed. Location stays private while check-in sharing is off.',
          point: point,
        ),
      ],
    );
    journeys[ji] = updated;
    if (shareCheckIns) {
      _updateSelfLocation(point, 'En route · ${journey.title}', now);
    }
    _closeLinkedJourneySos(
      alertId: journey.sosAlertId,
      systemText: '${me.name} checked in safely. Auto-SOS closed. Chat archived.',
      notificationTitle: 'Auto-SOS closed',
      notificationBody: 'Your check-in confirmed you\'re safe. $circle has been told.',
      now: now,
    );
    _addNotification(
      type: NotificationType.checkin,
      title: 'Check-in confirmed',
      body: '$circle knows you\'re safe. Next check-in at ${formatClock(next)}.',
      severity: AlertSeverity.info,
      journeyId: journey.id,
      circleId: journey.circleId,
      push: false,
      read: true,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Checked in. Next check-in at ${formatClock(next)}.');
  }

  Future<ActionResult> markJourneyArrived(String journeyId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.markJourneyArrived(journeyId));
    final ji = journeys.indexWhere((j) => j.id == journeyId);
    if (ji < 0) return ActionResult.failure('Journey not found.');
    final journey = journeys[ji];
    if (!journey.isOwn(me.id)) return ActionResult.failure('Only the traveler can end this journey.');
    if (!journey.isActive) return ActionResult.failure('This journey has already ended.');
    final now = DateTime.now();
    final circle = circleName(journey.circleId);
    journeys[ji] = journey.copyWith(
      status: JourneyStatus.arrived,
      endedAt: now,
      nextCheckInAt: now,
      lastCheckInAt: now,
      events: [
        ...journey.events,
        JourneyEvent(
          id: _newId('evt'),
          kind: JourneyEventKind.arrived,
          at: now,
          label: 'Arrived safely',
          note: '$circle was told you arrived at ${journey.destinationName}.',
          point: journey.destination,
        ),
      ],
    );
    _updateSelfLocation(journey.destination, journey.destinationName, now);
    _closeLinkedJourneySos(
      alertId: journey.sosAlertId,
      systemText: '${me.name} arrived safely. Auto-SOS closed. Chat archived.',
      notificationTitle: 'Auto-SOS closed',
      notificationBody: 'Your arrival confirmed you\'re safe. $circle has been told.',
      now: now,
    );
    _addNotification(
      type: NotificationType.journey,
      title: 'You\'ve arrived',
      body: '$circle has been told you arrived safely at ${journey.destinationName}.',
      severity: AlertSeverity.info,
      journeyId: journey.id,
      circleId: journey.circleId,
      push: false,
      read: true,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Arrival shared with $circle.');
  }

  Future<ActionResult> cancelJourney(String journeyId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.cancelJourney(journeyId));
    final ji = journeys.indexWhere((j) => j.id == journeyId);
    if (ji < 0) return ActionResult.failure('Journey not found.');
    final journey = journeys[ji];
    if (!journey.isOwn(me.id)) return ActionResult.failure('Only the traveler can end this journey.');
    if (!journey.isActive) return ActionResult.failure('This journey has already ended.');
    final now = DateTime.now();
    final circle = circleName(journey.circleId);
    journeys[ji] = journey.copyWith(
      status: JourneyStatus.cancelled,
      endedAt: now,
      nextCheckInAt: now,
      events: [
        ...journey.events,
        JourneyEvent(
          id: _newId('evt'),
          kind: JourneyEventKind.cancelled,
          at: now,
          label: 'Journey ended',
          note: 'You ended this journey. $circle was told tracking stopped.',
          point: journey.pointAt(now),
        ),
      ],
    );
    _closeLinkedJourneySos(
      alertId: journey.sosAlertId,
      systemText: '${me.name} cancelled the journey. Auto-SOS closed. Chat archived.',
      notificationTitle: 'Auto-SOS closed',
      notificationBody: 'You ended the journey. $circle has been told.',
      now: now,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Journey ended. $circle has been told.');
  }

  Future<ActionResult> simulateMissedCheckIn(String journeyId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.simulateMissedCheckIn(journeyId));
    final ji = journeys.indexWhere((j) => j.id == journeyId);
    if (ji < 0) return ActionResult.failure('Journey not found.');
    final journey = journeys[ji];
    if (!journey.isOwn(me.id)) return ActionResult.failure('Only the traveler can miss a check-in.');
    if (journey.status != JourneyStatus.active) {
      return ActionResult.failure('This journey is not waiting for a check-in.');
    }
    final now = DateTime.now();
    final changed = _processMissedJourney(ji, now);
    if (!changed) return ActionResult.failure('Check-in could not be processed.');
    _persist();
    notifyListeners();
    return ActionResult.success(
      journey.autoSosOnMiss
          ? 'Check-in missed. Auto-SOS is now active.'
          : 'Check-in missed. Guardians have been alerted.',
    );
  }

  Future<ActionResult> nudgeTraveler(String journeyId) async {
    final me = profile;
    if (me == null) return ActionResult.failure('No profile loaded.');
    if (_live) return _runLive(() => api.nudgeTraveler(journeyId));
    final journey = journeyById(journeyId);
    if (journey == null) return ActionResult.failure('Journey not found.');
    if (journey.travelerId == me.id) return ActionResult.failure('You can\'t nudge yourself.');
    if (!journey.isActive) return ActionResult.failure('This journey has ended.');
    _addNotification(
      type: NotificationType.journey,
      title: 'Reminder sent to ${firstNameOf(journey.travelerName)}',
      body: 'You nudged ${journey.travelerName} to check in on "${journey.title}".',
      severity: AlertSeverity.info,
      journeyId: journey.id,
      circleId: journey.circleId,
      push: false,
      read: true,
    );
    _persist();
    notifyListeners();
    return ActionResult.success('Reminder sent to ${firstNameOf(journey.travelerName)}.');
  }

  // ---------------------------------------------------------------------------
  // Contacts & invites (live mode)
  // ---------------------------------------------------------------------------

  /// Accepts or declines a Circle invite that another user sent to this account.
  Future<ActionResult> respondToInvite(String inviteId, bool accept) async {
    if (!_live) return ActionResult.failure('Invites need a live account.');
    return _runLive(() => api.respondInvite(inviteId, accept));
  }

  /// Sends a Circle invite to a matched contact. The other user must accept it.
  Future<ActionResult> inviteContactToCircle({
    required String toUserId,
    required String circleId,
  }) async {
    if (!_live) return ActionResult.failure('Contacts sync needs a live account.');
    return _runLive(() => api.inviteContact(toUserId: toUserId, circleId: circleId));
  }

  /// Matches private phone hashes against registered SisterSOS users.
  Future<List<ContactMatch>> findContacts({
    required String circleId,
    required List<String> hashes,
  }) async {
    if (!_live) return const [];
    try {
      final rows = await api.matchContacts(circleId: circleId, hashes: hashes);
      _lastActionError = null;
      return rows.map((row) => ContactMatch.fromJson(row)).toList();
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _clearLiveSession(message: 'Your session ended. Sign in again.');
      } else {
        if (error.isNetwork) liveOffline = true;
        _lastActionError = error.message;
        notifyListeners();
      }
      rethrow;
    }
  }

  // ---------------------------------------------------------------------------
  // Safety engine
  // ---------------------------------------------------------------------------

  void _engineTick(DateTime tick) {
    // In live mode the server runs the journey and auto-SOS loop.
    if (_live) return;
    var changed = false;

    for (var i = 0; i < journeys.length; i++) {
      final journey = journeys[i];
      if (journey.status == JourneyStatus.active && !tick.isBefore(journey.nextCheckInAt)) {
        if (_processMissedJourney(i, tick)) changed = true;
      }
    }

    for (var i = 0; i < alerts.length; i++) {
      final alert = alerts[i];
      if (alert.isActive &&
          alert.nextSimAtMs > 0 &&
          tick.millisecondsSinceEpoch >= alert.nextSimAtMs) {
        if (_simulateNextStep(i, tick)) changed = true;
      }
    }

    if (_pendingReplies.isNotEmpty) {
      final due = _pendingReplies.where((r) => !tick.isBefore(r.dueAt)).toList();
      if (due.isNotEmpty) {
        for (final reply in due) {
          _pendingReplies.remove(reply);
          final ai = alerts.indexWhere((a) => a.id == reply.alertId && a.isActive);
          if (ai < 0) continue;
          final alert = alerts[ai];
          alerts[ai] = alert.copyWith(
            messages: [
              ...alert.messages,
              SosMessage(
                id: _newId('msg'),
                senderId: alert.triggeredById,
                senderName: alert.triggeredByName,
                text: reply.text,
                sentAt: tick,
              ),
            ],
          );
          changed = true;
        }
      }
    }

    if (changed) {
      _persist();
      notifyListeners();
    }
  }

  bool _processMissedJourney(int index, DateTime tick) {
    final journey = journeys[index];
    if (journey.status != JourneyStatus.active) return false;
    final me = profile;
    if (me == null) return false;
    final circle = circleById(journey.circleId);
    final cName = circle?.name ?? 'your Circle';
    final point = journey.pointAt(tick);
    final own = journey.isOwn(me.id);
    final missedNote = own
        ? 'Guardians in $cName were alerted. Check in now or send an SOS.'
        : 'Guardians in $cName were alerted. Nudge ${firstNameOf(journey.travelerName)} now.';
    var updated = journey.copyWith(
      status: JourneyStatus.overdue,
      missedCount: journey.missedCount + 1,
      events: [
        ...journey.events,
        JourneyEvent(
          id: _newId('evt'),
          kind: JourneyEventKind.missed,
          at: tick,
          label: 'Check-in missed',
          note: missedNote,
          point: point,
        ),
      ],
    );

    if (own) {
      _addNotification(
        type: NotificationType.checkin,
        title: 'Check-in missed',
        body: '$cName has been alerted. Check in now or send an SOS.',
        severity: AlertSeverity.warning,
        journeyId: journey.id,
        circleId: journey.circleId,
        push: settings.notifyMissedCheckIns,
      );
    } else {
      _addNotification(
        type: NotificationType.checkin,
        title: '${firstNameOf(journey.travelerName)} missed a check-in',
        body: '${journey.title} · $cName. Nudge her or check on her now.',
        severity: AlertSeverity.critical,
        journeyId: journey.id,
        circleId: journey.circleId,
        push: settings.notifyMissedCheckIns,
      );
    }

    if (journey.autoSosOnMiss && circle != null) {
      SosAlert alert;
      if (own) {
        final existing = ownActiveAlert;
        if (existing != null) {
          alert = existing;
        } else {
          unawaited(_safeSignal(silent: false));
          alert = _createOwnSos(
            circle: circle,
            silent: false,
            kind: SosKind.journey,
            journeyId: journey.id,
            message: 'Missed journey check-in for "${journey.title}". Auto-SOS started — please check on me.',
          );
        }
      } else {
        final existing = alerts.where((a) => a.isActive && a.journeyId == journey.id).toList();
        alert = existing.isNotEmpty
            ? existing.first
            : _createOtherJourneySos(journey, circle, point, tick);
      }
      updated = updated.copyWith(
        sosAlertId: alert.id,
        events: [
          ...updated.events,
          JourneyEvent(
            id: _newId('evt'),
            kind: JourneyEventKind.sosTriggered,
            at: tick.add(const Duration(milliseconds: 2)),
            label: 'Auto-SOS started',
            note: '${circle.name} can now see live location and respond.',
            point: point,
          ),
        ],
      );
    }

    journeys[index] = updated;
    return true;
  }

  SosAlert _createOtherJourneySos(Journey journey, Circle circle, GeoPoint point, DateTime now) {
    final traveler = circle.memberById(journey.travelerId);
    final text = 'Missed journey check-in for "${journey.title}". Auto-SOS started — please check on me.';
    final messages = <SosMessage>[
      _systemMessage('SOS alert sent to ${circle.name}. Live location shared.', at: now),
      SosMessage(
        id: _newId('msg'),
        senderId: journey.travelerId,
        senderName: journey.travelerName,
        text: text,
        sentAt: now.add(const Duration(milliseconds: 1)),
      ),
    ];
    final alert = SosAlert(
      id: _newId('sos'),
      circleId: circle.id,
      triggeredById: journey.travelerId,
      triggeredByName: journey.travelerName,
      startedAt: now,
      status: SosStatus.active,
      silent: false,
      kind: SosKind.journey,
      message: text,
      point: point,
      label: 'En route · ${journey.title}',
      accuracyM: traveler?.accuracyM ?? 20,
      responders: const [],
      messages: messages,
      journeyId: journey.id,
    );
    alerts.insert(0, alert);
    _addNotification(
      type: NotificationType.sos,
      title: '${journey.travelerName} triggered an auto-SOS',
      body: 'Missed check-in on ${journey.title} · ${circle.name}',
      severity: AlertSeverity.critical,
      alertId: alert.id,
      circleId: circle.id,
    );
    return alert;
  }

  bool _simulateNextStep(int alertIndex, DateTime tick) {
    final alert = alerts[alertIndex];
    if (!alert.isActive) return false;
    if (alert.nextSimAtMs <= 0) return false;
    final circle = circleById(alert.circleId);
    if (circle == null) {
      alerts[alertIndex] = alert.copyWith(nextSimAtMs: 0);
      return true;
    }
    final guardians = circle.members
        .where((m) => m.id != alert.triggeredById && m.isOnline && m.role.canRespond)
        .toList();
    if (guardians.isEmpty) {
      alerts[alertIndex] = alert.copyWith(nextSimAtMs: 0);
      return true;
    }

    final first = guardians[0];
    final second = guardians.length > 1 ? guardians[1] : null;
    final third = guardians.length > 2 ? guardians[2] : null;
    final totalSteps = guardians.length == 1 ? 2 : (guardians.length == 2 ? 3 : 5);
    final step = alert.simStep;
    if (step >= totalSteps) {
      alerts[alertIndex] = alert.copyWith(nextSimAtMs: 0);
      return true;
    }

    CircleMember actor;
    ResponderStatus status;
    if (step == 0) {
      actor = first;
      status = ResponderStatus.onMyWay;
    } else if (step == 1) {
      if (second != null) {
        actor = second;
        status = ResponderStatus.onMyWay;
      } else {
        actor = first;
        status = ResponderStatus.arrived;
      }
    } else if (step == 2) {
      if (second != null && third == null) {
        actor = first;
        status = ResponderStatus.arrived;
      } else {
        actor = third ?? first;
        status = ResponderStatus.onMyWay;
      }
    } else if (step == 3) {
      actor = first;
      status = ResponderStatus.checkingIn;
    } else {
      actor = first;
      status = ResponderStatus.arrived;
    }

    final km = status == ResponderStatus.arrived ? 0.05 : distanceKm(actor.point, alert.point);
    final eta = _etaForPoints(actor.point, alert.point, status);
    final responder = Responder(
      memberId: actor.id,
      name: actor.name,
      status: status,
      etaMinutes: eta,
      distanceKm: km,
      updatedAt: tick,
    );
    final responders = [
      ...alert.responders.where((r) => r.memberId != actor.id),
      responder,
    ];

    final victimFirst = firstNameOf(alert.triggeredByName);
    final cName = circle.name;
    String guardianText;
    String systemText;
    String notifTitle;
    String notifBody;
    AlertSeverity severity = AlertSeverity.info;
    switch (status) {
      case ResponderStatus.onMyWay:
        final lines = [
          'I\'m on my way, $victimFirst. Stay on the line.',
          'Coming now. Keep your live location on.',
          'On my way. Head somewhere bright and busy.',
        ];
        guardianText = lines[(step + actor.id.hashCode.abs()) % lines.length];
        systemText = '${actor.name} is on the way · ETA $eta min.';
        notifTitle = '${actor.name} is on the way';
        notifBody = 'ETA $eta min · $cName';
        break;
      case ResponderStatus.checkingIn:
        guardianText = 'I\'m close — about $eta minutes away. Are you somewhere bright?';
        systemText = '${actor.name} is checking in · about $eta min away.';
        notifTitle = '${actor.name} is checking in';
        notifBody = 'About $eta min away · $cName';
        break;
      case ResponderStatus.arrived:
        guardianText = 'I\'m here. I can see you.';
        systemText = '${actor.name} has arrived on scene.';
        notifTitle = '${actor.name} has arrived';
        notifBody = 'A Guardian is with $victimFirst now.';
        severity = AlertSeverity.warning;
        break;
      case ResponderStatus.unable:
        guardianText = 'I can\'t get there right now.';
        systemText = '${actor.name} is unable to respond.';
        notifTitle = '${actor.name} can\'t respond';
        notifBody = 'Another Guardian is still responding.';
        severity = AlertSeverity.warning;
        break;
    }

    final messageTime = tick.add(const Duration(milliseconds: 1));
    final systemTime = tick.add(const Duration(milliseconds: 2));
    final nextStep = step + 1;
    final complete = nextStep >= totalSteps;
    final delaySeconds = complete ? 0 : (nextStep == 1 ? 5 : 6);
    final updated = alert.copyWith(
      responders: responders,
      messages: [
        ...alert.messages,
        SosMessage(
          id: _newId('msg'),
          senderId: actor.id,
          senderName: actor.name,
          text: guardianText,
          sentAt: messageTime,
        ),
        _systemMessage(systemText, at: systemTime),
      ],
      simStep: nextStep,
      nextSimAtMs: complete ? 0 : tick.add(Duration(seconds: delaySeconds)).millisecondsSinceEpoch,
    );
    final me = profile;
    final isOwnAlert = me != null && alert.triggeredById == me.id;
    alerts[alertIndex] = updated;
    _addNotification(
      type: NotificationType.response,
      title: notifTitle,
      body: notifBody,
      severity: severity,
      alertId: alert.id,
      circleId: alert.circleId,
      silentPush: alert.silent,
      push: (isOwnAlert || canRespondNow) ? null : false,
      read: false,
    );
    return true;
  }

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  bool _pushAllowed(NotificationType type) {
    switch (type) {
      case NotificationType.sos:
        return canRespondNow;
      case NotificationType.response:
        return settings.notifyGuardianResponses;
      case NotificationType.journey:
        return settings.notifyJourneyReminders;
      case NotificationType.checkin:
        return settings.notifyMissedCheckIns;
      case NotificationType.circle:
        return settings.notifyCircleUpdates;
      case NotificationType.system:
        return false;
    }
  }

  AppNotification _addNotification({
    required NotificationType type,
    required String title,
    required String body,
    AlertSeverity severity = AlertSeverity.info,
    String? alertId,
    String? journeyId,
    String? circleId,
    bool? push,
    bool read = false,
    bool silentPush = false,
  }) {
    final notification = AppNotification(
      id: _newId('notif'),
      type: type,
      title: title,
      body: body,
      at: DateTime.now(),
      read: read,
      severity: severity,
      alertId: alertId,
      journeyId: journeyId,
      circleId: circleId,
    );
    notifications.insert(0, notification);
    final shouldPush = push ?? _pushAllowed(type);
    if (shouldPush) {
      final preview = settings.messagePreviews ? body : 'Open SisterSOS to view this update.';
      unawaited(
        _notifications.show(
          title: title,
          body: preview,
          critical: severity == AlertSeverity.critical,
          playSound: !silentPush && settings.soundEnabled,
          vibrate: !silentPush && settings.vibrationEnabled,
        ),
      );
    }
    return notification;
  }

  void markNotificationRead(String id) {
    final index = notifications.indexWhere((n) => n.id == id);
    if (index < 0 || notifications[index].read) return;
    notifications[index] = notifications[index].copyWith(read: true);
    _persist();
    notifyListeners();
    if (_live) _silentApi(() => api.updateNotifications(id: id));
  }

  void markAllNotificationsRead() {
    if (notifications.every((n) => n.read)) return;
    notifications = notifications.map((n) => n.copyWith(read: true)).toList();
    _persist();
    notifyListeners();
    if (_live) _silentApi(() => api.updateNotifications(all: true));
  }

  void clearReadNotifications() {
    final before = notifications.length;
    notifications = notifications.where((n) => !n.read).toList();
    if (notifications.length == before) return;
    _persist();
    notifyListeners();
    if (_live) _silentApi(() => api.updateNotifications(clearRead: true));
  }
}
