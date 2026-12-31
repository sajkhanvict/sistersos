import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:http/http.dart' as http;

/// A readable error from the SisterSOS API (or a network failure).
class ApiException implements Exception {
  final String message;
  final int? statusCode;
  final bool isNetwork;

  const ApiException(this.message, {this.statusCode, this.isNetwork = false});

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// Result of an API call: a message, an optional id, and usually a fresh sync snapshot.
class ApiResult {
  final String message;
  final String? id;
  final Map<String, dynamic>? sync;
  final Map<String, dynamic> raw;

  const ApiResult({required this.message, this.id, this.sync, this.raw = const {}});
}

/// HTTP + WebSocket client for the SisterSOS API server (Neon Postgres backend).
class ApiClient {
  ApiClient({http.Client? httpClient, bool realtime = true})
      : _http = httpClient ?? http.Client(),
        _realtime = realtime;

  /// The live SisterSOS API. For local development only, override it at build
  /// time with --dart-define=SISTERSOS_API_URL=http://10.0.2.2:8787.
  static const String defaultBaseUrl = String.fromEnvironment(
    'SISTERSOS_API_URL',
    defaultValue: 'https://sistersos-api.onrender.com',
  );

  final http.Client _http;
  final bool _realtime;
  final String _baseUrl = defaultBaseUrl;
  String? _token;
  WebSocket? _socket;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  bool _disposed = false;
  int _reconnectAttempt = 0;

  /// Called when another device changed something this account can see.
  void Function()? onSyncSignal;

  /// Called when the realtime socket opens or closes.
  void Function(bool connected)? onConnectionChanged;

  String get baseUrl => _baseUrl;
  String? get token => _token;
  bool get realtimeConnected => _socket != null;

  void setToken(String? value) {
    _token = value;
  }

  void dispose() {
    _disposed = true;
    disconnectRealtime();
    _http.close();
  }

  Map<String, String> _headers() => <String, String>{
        'Content-Type': 'application/json',
        'Accept': 'application/json',
        if (_token != null && _token!.isNotEmpty) 'Authorization': 'Bearer $_token',
      };

  Future<Map<String, dynamic>> _send(String method, String path, [Map<String, dynamic>? body]) async {
    final uri = Uri.parse('$_baseUrl$path');
    http.Response response;
    try {
      Future<http.Response> future;
      switch (method) {
        case 'GET':
          future = _http.get(uri, headers: _headers());
          break;
        case 'DELETE':
          future = _http.delete(uri, headers: _headers());
          break;
        default:
          future = _http.post(uri, headers: _headers(), body: jsonEncode(body ?? const <String, dynamic>{}));
      }
      response = await future.timeout(const Duration(seconds: 15));
    } on TimeoutException {
      throw const ApiException(
        "The server didn't answer. Check your connection and try again.",
        isNetwork: true,
      );
    } on SocketException {
      throw const ApiException(
        "Can't reach the SisterSOS server. Check your connection and try again.",
        isNetwork: true,
      );
    } on HandshakeException {
      throw const ApiException('A secure connection to the server failed. Try again.', isNetwork: true);
    } on HttpException {
      throw const ApiException(
        "Can't reach the SisterSOS server. Check your connection and try again.",
        isNetwork: true,
      );
    } on http.ClientException {
      throw const ApiException(
        "Can't reach the SisterSOS server. Check your connection and try again.",
        isNetwork: true,
      );
    }

    Map<String, dynamic> json = const <String, dynamic>{};
    if (response.body.isNotEmpty) {
      try {
        final decoded = jsonDecode(response.body);
        if (decoded is Map) json = Map<String, dynamic>.from(decoded);
      } catch (_) {
        // Non-JSON error body; handled below.
      }
    }
    if (response.statusCode < 200 || response.statusCode >= 300 || json['ok'] == false) {
      final rawMessage = json['message'];
      final message = rawMessage is String && rawMessage.isNotEmpty
          ? rawMessage
          : response.statusCode >= 500
              ? 'The server had a problem. Try again.'
              : 'Something went wrong. Try again.';
      throw ApiException(message, statusCode: response.statusCode);
    }
    return json;
  }

  ApiResult _result(Map<String, dynamic> json) => ApiResult(
        message: (json['message'] is String ? json['message'] as String : 'Done.'),
        id: json['id'] is String ? json['id'] as String : null,
        sync: json['sync'] is Map ? Map<String, dynamic>.from(json['sync'] as Map) : null,
        raw: json,
      );

  Future<ApiResult> _action(String path, [Map<String, dynamic>? body]) async =>
      _result(await _send('POST', path, body));

  // ---------------------------------------------------------------------------
  // Auth
  // ---------------------------------------------------------------------------

  Future<ApiResult> signUp({
    required String name,
    required String email,
    required String password,
    required String role,
    String? phone,
    String? circleName,
    String? joinCode,
  }) async {
    final json = await _send('POST', '/api/auth/signup', <String, dynamic>{
      'name': name,
      'email': email,
      'password': password,
      'role': role,
      if (phone != null) 'phone': phone,
      if (circleName != null) 'circleName': circleName,
      if (joinCode != null) 'joinCode': joinCode,
    });
    final token = json['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('The server did not return a session. Try again.');
    }
    _token = token;
    return _result(json);
  }

  Future<ApiResult> signIn({required String email, required String password}) async {
    final json = await _send('POST', '/api/auth/signin', <String, dynamic>{
      'email': email,
      'password': password,
    });
    final token = json['token'];
    if (token is! String || token.isEmpty) {
      throw const ApiException('The server did not return a session. Try again.');
    }
    _token = token;
    return _result(json);
  }

  Future<void> signOut() async {
    await _send('POST', '/api/auth/signout');
  }

  // ---------------------------------------------------------------------------
  // Sync + account
  // ---------------------------------------------------------------------------

  Future<ApiResult> sync() async => _result(await _send('GET', '/api/sync'));

  Future<ApiResult> updateProfile({required String name, required String phone, required String role}) =>
      _action('/api/profile', <String, dynamic>{'name': name, 'phone': phone, 'role': role});

  Future<ApiResult> updateLocation({
    required Map<String, dynamic> point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/location', <String, dynamic>{
        'point': point,
        if (label != null) 'label': label,
        if (accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> addFavourite({
    required String name,
    required String address,
    required Map<String, dynamic> point,
  }) =>
      _action('/api/favourites', <String, dynamic>{
        'name': name,
        'address': address,
        'point': point,
      });

  Future<ApiResult> removeFavourite(String favouriteId) async =>
      _result(await _send('DELETE', '/api/favourites/$favouriteId'));

  Future<ApiResult> updateSettings(Map<String, dynamic> settings) =>
      _action('/api/settings', settings);

  Future<ApiResult> setPlan(String plan) => _action('/api/plan', <String, dynamic>{'plan': plan});

  Future<ApiResult> setOnWatch(bool onWatch) =>
      _action('/api/watch', <String, dynamic>{'onWatch': onWatch});

  Future<ApiResult> setMode(String mode) => _action('/api/mode', <String, dynamic>{'mode': mode});

  // ---------------------------------------------------------------------------
  // Circles
  // ---------------------------------------------------------------------------

  Future<ApiResult> createCircle({
    required String name,
    String description = '',
    String iconKey = 'shield',
    int colorValue = 0xFFFF6B7D,
    String routing = 'allGuardians',
  }) =>
      _action('/api/circles', <String, dynamic>{
        'name': name,
        'description': description,
        'iconKey': iconKey,
        'colorValue': colorValue,
        'routing': routing,
      });

  Future<ApiResult> joinCircleByCode(String code) =>
      _action('/api/circles/join', <String, dynamic>{'code': code});

  Future<ApiResult> updateCircleRouting(String circleId, String routing) =>
      _action('/api/circles/$circleId/routing', <String, dynamic>{'routing': routing});

  Future<ApiResult> regenerateInviteCode(String circleId) =>
      _action('/api/circles/$circleId/regenerate-code');

  Future<ApiResult> leaveCircle(String circleId) => _action('/api/circles/$circleId/leave');

  Future<ApiResult> setMemberRole(String circleId, String userId, String role) =>
      _action('/api/circles/$circleId/members/$userId/role', <String, dynamic>{'role': role});

  Future<ApiResult> setMemberAdmin(String circleId, String userId, bool makeAdmin) =>
      _action('/api/circles/$circleId/members/$userId/admin', <String, dynamic>{'makeAdmin': makeAdmin});

  Future<ApiResult> removeCircleMember(String circleId, String userId) async =>
      _result(await _send('DELETE', '/api/circles/$circleId/members/$userId'));

  // ---------------------------------------------------------------------------
  // Contacts and invites
  // ---------------------------------------------------------------------------

  Future<List<Map<String, dynamic>>> matchContacts({
    required String circleId,
    required List<String> hashes,
  }) async {
    final json = await _send('POST', '/api/contacts/match', <String, dynamic>{
      'circleId': circleId,
      'hashes': hashes,
    });
    final raw = json['matches'];
    if (raw is! List) return const [];
    return raw.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
  }

  Future<ApiResult> inviteContact({required String toUserId, required String circleId}) =>
      _action('/api/contacts/invite', <String, dynamic>{'toUserId': toUserId, 'circleId': circleId});

  Future<ApiResult> respondInvite(String inviteId, bool accept) =>
      _action('/api/invites/$inviteId/respond', <String, dynamic>{'accept': accept});

  // ---------------------------------------------------------------------------
  // SOS
  // ---------------------------------------------------------------------------

  Future<ApiResult> triggerSos({
    required String circleId,
    required bool silent,
    Map<String, dynamic>? point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/sos', <String, dynamic>{
        'circleId': circleId,
        'silent': silent,
        if (point != null) 'point': point,
        if (label != null) 'label': label,
        if (accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> setResponderStatus(
    String alertId,
    String status, {
    Map<String, dynamic>? point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/alerts/$alertId/respond', <String, dynamic>{
        'status': status,
        if (point != null) 'point': point,
        if (label != null) 'label': label,
        if (accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> sendSosMessage(
    String alertId, {
    String? text,
    bool quickReply = false,
    bool shareLocation = false,
    Map<String, dynamic>? point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/alerts/$alertId/messages', <String, dynamic>{
        'text': text ?? '',
        'quickReply': quickReply,
        'shareLocation': shareLocation,
        if (shareLocation && point != null) 'point': point,
        if (shareLocation && label != null) 'label': label,
        if (shareLocation && accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> resolveAlert(String alertId) => _action('/api/alerts/$alertId/resolve');

  Future<ApiResult> toggleAlertSilent(String alertId) => _action('/api/alerts/$alertId/silent');

  Future<ApiResult> nudgeResponders(String alertId) => _action('/api/alerts/$alertId/nudge');

  // ---------------------------------------------------------------------------
  // Journeys
  // ---------------------------------------------------------------------------

  Future<ApiResult> startJourney({
    required String title,
    required String destinationName,
    required String destinationPresetId,
    required Map<String, dynamic> destination,
    required String circleId,
    required int intervalMinutes,
    required bool autoSosOnMiss,
    required bool shareRoute,
    required int estimatedMinutes,
    required List<Map<String, dynamic>> route,
    Map<String, dynamic>? point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/journeys', <String, dynamic>{
        'title': title,
        'destinationName': destinationName,
        'destinationPresetId': destinationPresetId,
        'destination': destination,
        'circleId': circleId,
        'intervalMinutes': intervalMinutes,
        'autoSosOnMiss': autoSosOnMiss,
        'shareRoute': shareRoute,
        'estimatedMinutes': estimatedMinutes,
        'route': route,
        if (point != null) 'point': point,
        if (label != null) 'label': label,
        if (accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> checkInJourney(
    String journeyId, {
    Map<String, dynamic>? point,
    String? label,
    double? accuracyM,
  }) =>
      _action('/api/journeys/$journeyId/checkin', <String, dynamic>{
        if (point != null) 'point': point,
        if (label != null) 'label': label,
        if (accuracyM != null) 'accuracyM': accuracyM,
      });

  Future<ApiResult> markJourneyArrived(String journeyId) => _action('/api/journeys/$journeyId/arrive');

  Future<ApiResult> cancelJourney(String journeyId) => _action('/api/journeys/$journeyId/cancel');

  Future<ApiResult> nudgeTraveler(String journeyId) => _action('/api/journeys/$journeyId/nudge');

  Future<ApiResult> simulateMissedCheckIn(String journeyId) => _action('/api/journeys/$journeyId/miss');

  // ---------------------------------------------------------------------------
  // Notifications
  // ---------------------------------------------------------------------------

  Future<ApiResult> updateNotifications({String? id, bool all = false, bool clearRead = false}) =>
      _action('/api/notifications', <String, dynamic>{
        if (id != null) 'id': id,
        'all': all,
        'clearRead': clearRead,
      });

  // ---------------------------------------------------------------------------
  // Realtime (WebSocket). The server sends {"type":"sync"} when visible data changed.
  // ---------------------------------------------------------------------------

  void connectRealtime() {
    if (!_realtime) return;
    _disposed = false;
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    if (_socket != null) return;
    unawaited(_openSocket());
  }

  Future<void> _openSocket() async {
    if (_disposed || _token == null || _token!.isEmpty || _socket != null) return;
    final wsBase = _baseUrl.replaceFirst(RegExp(r'^http'), 'ws');
    final url = '$wsBase/ws?token=${Uri.encodeQueryComponent(_token!)}';
    try {
      final socket = await WebSocket.connect(url).timeout(const Duration(seconds: 10));
      if (_disposed || _token == null) {
        try {
          await socket.close();
        } catch (_) {}
        return;
      }
      _socket = socket;
      _reconnectAttempt = 0;
      onConnectionChanged?.call(true);
      _pingTimer?.cancel();
      _pingTimer = Timer.periodic(const Duration(seconds: 20), (_) {
        try {
          if (_socket != null && _socket!.readyState == WebSocket.open) {
            _socket!.add(jsonEncode(<String, String>{'type': 'ping'}));
          }
        } catch (_) {
          // The socket is closing; reconnect logic takes over.
        }
      });
      socket.listen(
        (data) {
          try {
            final message = jsonDecode(data as String);
            if (message is Map && message['type'] == 'sync') onSyncSignal?.call();
          } catch (_) {
            // Ignore non-JSON frames.
          }
        },
        onDone: _handleSocketClosed,
        onError: (_) => _handleSocketClosed(),
        cancelOnError: false,
      );
    } on WebSocketException {
      onConnectionChanged?.call(false);
      _scheduleReconnect();
    } catch (_) {
      _scheduleReconnect();
    }
  }

  void _handleSocketClosed() {
    _pingTimer?.cancel();
    _pingTimer = null;
    if (_socket == null) return;
    _socket = null;
    onConnectionChanged?.call(false);
    if (!_disposed && _token != null && _token!.isNotEmpty) _scheduleReconnect();
  }

  void _scheduleReconnect() {
    if (_disposed || _token == null || _token!.isEmpty) return;
    _reconnectTimer?.cancel();
    _reconnectAttempt = _reconnectAttempt >= 5 ? 5 : _reconnectAttempt + 1;
    final seconds = 1 << (_reconnectAttempt - 1);
    _reconnectTimer = Timer(Duration(seconds: seconds > 20 ? 20 : seconds), () {
      _reconnectTimer = null;
      unawaited(_openSocket());
    });
  }

  void disconnectRealtime() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
    _pingTimer?.cancel();
    _pingTimer = null;
    final socket = _socket;
    _socket = null;
    if (socket != null) {
      try {
        socket.close();
      } catch (_) {
        // Already closed.
      }
      onConnectionChanged?.call(false);
    }
  }
}
