import 'dart:async';

import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
import '../services/places_service.dart';
import '../state/app_state.dart';
import 'journey_detail_screen.dart';
import 'plans_screen.dart';

class StartJourneyScreen extends StatefulWidget {
  const StartJourneyScreen({Key? key}) : super(key: key);

  @override
  State<StartJourneyScreen> createState() => _StartJourneyScreenState();
}

class _StartJourneyScreenState extends State<StartJourneyScreen> {
  final TextEditingController _titleController = TextEditingController();
  bool _didInit = false;
  PlaceResult? _destination;
  String _circleId = '';
  int _interval = 10;
  bool _shareRoute = true;
  bool _autoSos = false;
  String _lastAutoTitle = '';
  String? _error;

  static const List<int> _intervals = [1, 5, 10, 15, 30];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInit) return;
    _didInit = true;
    final state = AppScope.of(context);
    final me = state.user;
    _lastAutoTitle = '';
    _titleController.text = '';
    _titleController.addListener(_onTitleChanged);
    if (state.circles.isNotEmpty) _circleId = state.circles.first.id;
    _autoSos = me.plan == PlanTier.premium;
    if (state.isLive) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        AppScope.of(context).refreshMyLocation(askPermission: true);
      });
    }
  }

  @override
  void dispose() {
    _titleController.removeListener(_onTitleChanged);
    _titleController.dispose();
    super.dispose();
  }

  void _onTitleChanged() {
    if (mounted) setState(() {});
  }

  String _defaultTitle(PlaceResult place) {
    final label = place.name.trim().isEmpty ? 'my destination' : place.name.trim();
    final title = 'Heading to $label';
    if (title.length <= 40) return title;
    return '${title.substring(0, 39).trim()}…';
  }

  PlaceResult _placeFromFavourite(FavouritePlace favourite) =>
      PlaceResult(name: favourite.name, address: favourite.address, point: favourite.point);

  void _selectDestination(PlaceResult place) {
    setState(() {
      _destination = place;
      _error = null;
      final current = _titleController.text.trim();
      if (current.isEmpty || current == _lastAutoTitle) {
        _lastAutoTitle = _defaultTitle(place);
        _titleController.text = _lastAutoTitle;
      }
    });
  }

  Future<void> _openPlaceSearch() async {
    final place = await showAppSheet<PlaceResult>(
      context,
      builder: (_) => const AppSheet(
        title: 'Search places',
        subtitle: 'Real addresses and landmarks from OpenStreetMap',
        padding: EdgeInsets.fromLTRB(20, 4, 20, 16),
        child: _PlaceSearchSheet(),
      ),
    );
    if (place != null && mounted) _selectDestination(place);
  }

  Future<void> _toggleFavourite(AppState state, PlaceResult place) async {
    final existing = state.favouriteAt(place.point);
    final result = existing == null
        ? await state.addFavourite(place)
        : await state.removeFavourite(existing.id);
    if (!mounted || result.ok) return;
    showAppSnack(context, result.message, icon: Icons.info_outline_rounded, color: AppColors.warning);
  }

  Future<void> _removeFavourite(AppState state, FavouritePlace favourite) async {
    final result = await state.removeFavourite(favourite.id);
    if (!mounted || result.ok) return;
    showAppSnack(context, result.message, icon: Icons.info_outline_rounded, color: AppColors.warning);
  }

  Future<void> _openAutoSosUpsell() async {
    final goPremium = await showAppSheet<bool>(
      context,
      builder: (sheetContext) => AppSheet(
        title: 'Auto-SOS is Premium',
        subtitle: 'For the moments you can\'t reach your phone.',
        child: Column(
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: AppColors.violetGradient,
                boxShadow: [BoxShadow(color: AppColors.violet.withOpacity(0.35), blurRadius: 26)],
              ),
              alignment: Alignment.center,
              child: const Icon(Icons.sos_rounded, size: 32, color: Colors.white),
            ),
            const SizedBox(height: 16),
            Text(
              'If you miss a journey check-in, SisterSOS escalates automatically.',
              textAlign: TextAlign.center,
              style: appText(size: 15, weight: FontWeight.w800, height: 1.35),
            ),
            const SizedBox(height: 8),
            Text(
              'Guardians get the missed check-in alert first. Moments later, an SOS starts with your live location and the Command Center opens — even if silent mode is on.',
              textAlign: TextAlign.center,
              style: appText(size: 12.5, color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 18),
            GradientButton(
              label: 'See Premium',
              icon: Icons.auto_awesome_rounded,
              style: AppButtonStyle.violet,
              onPressed: () => Navigator.of(sheetContext).pop(true),
            ),
            const SizedBox(height: 8),
            GradientButton(
              label: 'Not now',
              style: AppButtonStyle.ghost,
              height: 44,
              onPressed: () => Navigator.of(sheetContext).pop(false),
            ),
          ],
        ),
      ),
    );
    if (goPremium != true || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => const PlansScreen()),
    );
    if (!mounted) return;
    final premium = AppScope.of(context).user.plan == PlanTier.premium;
    if (premium && !_autoSos) setState(() => _autoSos = true);
  }

  Future<void> _start(AppState state, Circle circle, PlaceResult place) async {
    FocusScope.of(context).unfocus();
    final result = await state.startJourney(
      title: _titleController.text,
      destinationName: place.name,
      destinationPoint: place.point,
      destinationPresetId: 'custom',
      circleId: circle.id,
      intervalMinutes: _interval,
      autoSosOnMiss: _autoSos && state.user.plan == PlanTier.premium,
      shareRoute: _shareRoute,
    );
    if (!mounted) return;
    if (!result.ok) {
      setState(() => _error = result.message);
      return;
    }
    setState(() => _error = null);
    showAppSnack(context, result.message, icon: Icons.route_rounded, color: AppColors.safe);
    if (result.id != null) {
      Navigator.of(context).pushReplacement(
        MaterialPageRoute<void>(builder: (_) => JourneyDetailScreen(journeyId: result.id!)),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final user = state.user;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final circles = state.circles.where((c) => c.hasMember(user.id)).toList();
    final Circle? selectedCircle = circles.isEmpty
        ? null
        : circles.firstWhere(
            (c) => c.id == _circleId,
            orElse: () => circles.first,
          );
    final place = _destination;
    final double? km = place == null ? null : distanceKm(user.point, place.point);
    final tooClose = km != null && km < 0.2;
    final favourite = place == null ? null : state.favouriteAt(place.point);

    return Scaffold(
      body: AmbientBackground(
        child: SafeArea(
          child: Column(
            children: [
              AppPageHeader(
                title: 'Plan a journey',
                subtitle: 'Your Circle watches until you arrive',
                onBack: () => Navigator.of(context).pop(),
              ),
              Expanded(
                child: selectedCircle == null
                    ? EmptyState(
                        icon: Icons.diversity_3_rounded,
                        title: 'Join a Circle first',
                        message: 'A journey needs a Circle to watch over you. Create or join one, then plan your trip.',
                        action: GradientButton(
                          label: 'Go to Circles',
                          icon: Icons.diversity_3_rounded,
                          expand: false,
                          onPressed: () {
                            Navigator.of(context).pop();
                            state.setTabIndex(1);
                          },
                        ),
                      )
                    : SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(20, 4, 20, 34 + bottomInset),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            _label('WHERE ARE YOU GOING?'),
                            const SizedBox(height: 9),
                            _DestinationPicker(
                              destination: place,
                              isFavourite: favourite != null,
                              onTap: _openPlaceSearch,
                              onToggleFavourite:
                                  place == null ? null : () => _toggleFavourite(state, place),
                              onClear: place == null
                                  ? null
                                  : () {
                                      setState(() {
                                        _destination = null;
                                        _error = null;
                                        if (_titleController.text.trim() == _lastAutoTitle) {
                                          _titleController.text = '';
                                          _lastAutoTitle = '';
                                        }
                                      });
                                    },
                            ),
                            if (tooClose) ...[
                              const SizedBox(height: 9),
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Padding(
                                    padding: EdgeInsets.only(top: 1),
                                    child: Icon(Icons.info_outline_rounded, size: 14, color: AppColors.warning),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      'You\'re already close to ${place!.name}. Pick a farther destination to start a journey.',
                                      style: appText(size: 11.3, color: AppColors.warning, height: 1.4),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            const SizedBox(height: 16),
                            _label('FAVOURITE PLACES'),
                            const SizedBox(height: 9),
                            if (state.favourites.isEmpty)
                              Text(
                                'Search for an address and tap the star to save it here for next time.',
                                style: appText(size: 11.6, color: AppColors.muted, height: 1.45),
                              )
                            else
                              SizedBox(
                                height: 86,
                                child: ListView.separated(
                                  scrollDirection: Axis.horizontal,
                                  physics: const BouncingScrollPhysics(),
                                  itemCount: state.favourites.length,
                                  separatorBuilder: (_, __) => const SizedBox(width: 9),
                                  itemBuilder: (context, index) {
                                    final item = state.favourites[index];
                                    final selected = place != null && distanceKm(place.point, item.point) < 0.03;
                                    return _FavouritePlaceCard(
                                      favourite: item,
                                      selected: selected,
                                      onTap: () => _selectDestination(_placeFromFavourite(item)),
                                      onRemove: () => _removeFavourite(state, item),
                                    );
                                  },
                                ),
                              ),
                            if (!state.isLive && place == null) ...[
                              const SizedBox(height: 9),
                              Text(
                                'Local preview starts every journey from Soho, London.',
                                style: appText(size: 10.8, color: AppColors.mutedDark, height: 1.4),
                              ),
                            ],
                            const SizedBox(height: 20),
                            _label('NAME THIS JOURNEY'),
                            const SizedBox(height: 9),
                            TextField(
                              controller: _titleController,
                              textCapitalization: TextCapitalization.sentences,
                              maxLength: 40,
                              style: appText(size: 14, weight: FontWeight.w700),
                              decoration: const InputDecoration(
                                hintText: 'e.g. Evening walk home',
                                prefixIcon: Icon(Icons.edit_rounded, color: AppColors.muted),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 20),
                            _label('WHO WATCHES YOUR JOURNEY?'),
                            const SizedBox(height: 9),
                            SizedBox(
                              height: 78,
                              child: ListView.separated(
                                scrollDirection: Axis.horizontal,
                                physics: const BouncingScrollPhysics(),
                                itemCount: circles.length,
                                separatorBuilder: (_, __) => const SizedBox(width: 9),
                                itemBuilder: (context, index) {
                                  final circle = circles[index];
                                  return _CircleChoiceCard(
                                    circle: circle,
                                    selected: circle.id == selectedCircle.id,
                                    onTap: () => setState(() => _circleId = circle.id),
                                  );
                                },
                              ),
                            ),
                            const SizedBox(height: 20),
                            _label('CHECK-IN FREQUENCY'),
                            const SizedBox(height: 9),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                for (final minutes in _intervals)
                                  _IntervalChip(
                                    label: 'Every $minutes min',
                                    selected: _interval == minutes,
                                    onTap: () => setState(() => _interval = minutes),
                                  ),
                              ],
                            ),
                            const SizedBox(height: 9),
                            Text(
                              _interval <= 5
                                  ? 'Close check-ins. Best for unfamiliar routes or late travel.'
                                  : 'Relaxed check-ins. You can always check in early.',
                              style: appText(size: 11.4, color: AppColors.muted, height: 1.42),
                            ),
                            const SizedBox(height: 20),
                            _label('SAFETY OPTIONS'),
                            const SizedBox(height: 9),
                            _OptionSwitch(
                              icon: Icons.timeline_rounded,
                              color: AppColors.violet,
                              title: 'Share live route',
                              subtitle: 'Guardians see your path and progress in real time. When off, they still see check-in positions.',
                              value: _shareRoute,
                              onChanged: (value) => setState(() => _shareRoute = value),
                            ),
                            const SizedBox(height: 9),
                            _OptionSwitch(
                              icon: Icons.sos_rounded,
                              color: AppColors.coral,
                              title: 'Auto-SOS if I miss a check-in',
                              subtitle: 'One missed check-in escalates to an SOS with live location and the Command Center.',
                              value: _autoSos && user.plan == PlanTier.premium,
                              premiumLocked: user.plan != PlanTier.premium,
                              onChanged: (value) => setState(() => _autoSos = value),
                              onLockedTap: _openAutoSosUpsell,
                            ),
                            const SizedBox(height: 20),
                            _label('JOURNEY PREVIEW'),
                            const SizedBox(height: 9),
                            if (place == null)
                              Container(
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: BorderRadius.circular(20),
                                  border: Border.all(color: AppColors.border),
                                ),
                                child: Row(
                                  children: [
                                    const IconBadge(
                                      icon: Icons.travel_explore_rounded,
                                      color: AppColors.violet,
                                      size: 36,
                                      iconSize: 18,
                                      radius: 12,
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Text(
                                        'Pick a destination above to see distance, walk time and arrival estimate.',
                                        style: appText(size: 11.8, color: AppColors.muted, height: 1.42),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            else
                              NowBuilder(
                                builder: (context, now) {
                                  final walkMin = walkingMinutes(km!);
                                  final arrival = now.add(Duration(minutes: walkMin + 2));
                                  return AppCard(
                                    padding: const EdgeInsets.all(15),
                                    radius: 22,
                                    gradient: const LinearGradient(
                                      colors: [Color(0xFF1F1829), Color(0xFF15111C)],
                                      begin: Alignment.topLeft,
                                      end: Alignment.bottomRight,
                                    ),
                                    borderColor: AppColors.violet.withOpacity(0.24),
                                    child: Column(
                                      children: [
                                        Row(
                                          children: [
                                            const IconBadge(
                                              icon: Icons.place_rounded,
                                              color: AppColors.coral,
                                              size: 40,
                                              iconSize: 19,
                                              radius: 13,
                                            ),
                                            const SizedBox(width: 11),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment: CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    '${_titleController.text.trim().isEmpty ? 'My journey' : _titleController.text.trim()} → ${place.name}',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: appText(size: 13.5, weight: FontWeight.w800),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '${selectedCircle.name} · checking in every $_interval min',
                                                    maxLines: 1,
                                                    overflow: TextOverflow.ellipsis,
                                                    style: appText(size: 11, color: AppColors.muted),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 13),
                                        Row(
                                          children: [
                                            Expanded(
                                              child: _PreviewMetric(
                                                value: formatDistanceKm(km),
                                                label: 'Distance',
                                                icon: Icons.straighten_rounded,
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Expanded(
                                              child: _PreviewMetric(
                                                value: '$walkMin min',
                                                label: 'Walk time',
                                                icon: Icons.directions_walk_rounded,
                                              ),
                                            ),
                                            const SizedBox(width: 7),
                                            Expanded(
                                              child: _PreviewMetric(
                                                value: formatClock(arrival),
                                                label: 'Est. arrival',
                                                icon: Icons.schedule_rounded,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  );
                                },
                              ),
                            if (_error != null) ...[
                              const SizedBox(height: 12),
                              Container(
                                padding: const EdgeInsets.all(12),
                                decoration: BoxDecoration(
                                  color: AppColors.danger.withOpacity(0.1),
                                  borderRadius: BorderRadius.circular(15),
                                  border: Border.all(color: AppColors.danger.withOpacity(0.3)),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Padding(
                                      padding: EdgeInsets.only(top: 1),
                                      child: Icon(Icons.error_outline_rounded, size: 17, color: AppColors.coralBright),
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Text(_error!, style: appText(size: 12.2, color: AppColors.coralBright, height: 1.42)),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                            const SizedBox(height: 16),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Padding(
                                  padding: EdgeInsets.only(top: 1),
                                  child: Icon(Icons.shield_rounded, size: 15, color: AppColors.safe),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    'Notifies ${selectedCircle.name}. You can check in, mark yourself arrived or end the journey at any time.',
                                    style: appText(size: 11.5, color: AppColors.muted, height: 1.45),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            GradientButton(
                              label: 'Start monitored journey',
                              icon: Icons.play_arrow_rounded,
                              onPressed: place == null || tooClose ? null : () => _start(state, selectedCircle, place),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              state.isLive
                                  ? 'Live journey: your phone shares its real location and your Circle follows your progress. They get alerted if you miss a check-in.'
                                  : 'Local preview: travel along the route is simulated from Soho, London.',
                              textAlign: TextAlign.center,
                              style: appText(size: 10.5, color: AppColors.mutedDark, height: 1.45),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _label(String text) => Text(
        text,
        style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9),
      );
}

class _DestinationPicker extends StatelessWidget {
  final PlaceResult? destination;
  final bool isFavourite;
  final VoidCallback onTap;
  final VoidCallback? onToggleFavourite;
  final VoidCallback? onClear;

  const _DestinationPicker({
    required this.destination,
    required this.isFavourite,
    required this.onTap,
    this.onToggleFavourite,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final place = destination;
    final hasPlace = place != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: EdgeInsets.fromLTRB(12, 11, hasPlace ? 4 : 10, 11),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: hasPlace ? AppColors.coral.withOpacity(0.65) : AppColors.border,
            width: hasPlace ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            IconBadge(
              icon: hasPlace ? Icons.place_rounded : Icons.search_rounded,
              color: hasPlace ? AppColors.coral : AppColors.violet,
              size: 38,
              iconSize: 18,
              radius: 12,
              filled: hasPlace,
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    hasPlace ? place.name : 'Search an address or place',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(
                      size: 13.6,
                      weight: FontWeight.w800,
                      color: hasPlace ? AppColors.text : AppColors.textSoft,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    hasPlace
                        ? (place.address.isEmpty ? 'Real address' : place.address)
                        : 'Street, landmark or postcode',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 10.8, color: AppColors.muted, height: 1.35),
                  ),
                ],
              ),
            ),
            if (hasPlace) ...[
              IconButton(
                tooltip: isFavourite ? 'Remove from favourites' : 'Save to favourites',
                visualDensity: VisualDensity.compact,
                onPressed: onToggleFavourite,
                icon: Icon(
                  isFavourite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: isFavourite ? AppColors.warning : AppColors.muted,
                ),
              ),
              IconButton(
                tooltip: 'Clear destination',
                visualDensity: VisualDensity.compact,
                onPressed: onClear,
                icon: const Icon(Icons.close_rounded, color: AppColors.muted),
              ),
            ] else
              const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
          ],
        ),
      ),
    );
  }
}

class _FavouritePlaceCard extends StatelessWidget {
  final FavouritePlace favourite;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onRemove;

  const _FavouritePlaceCard({
    required this.favourite,
    required this.selected,
    required this.onTap,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    final color = selected ? AppColors.coral : AppColors.violet;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 214,
        padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.coral.withOpacity(0.12) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.coral.withOpacity(0.7) : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            IconBadge(icon: Icons.star_rounded, color: color, size: 32, iconSize: 16, radius: 11),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    favourite.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 12.5, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    favourite.address.isEmpty ? 'Saved place' : favourite.address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 9.8, color: AppColors.muted, height: 1.3),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Remove favourite',
              visualDensity: VisualDensity.compact,
              onPressed: onRemove,
              icon: const Icon(Icons.close_rounded, size: 16, color: AppColors.muted),
            ),
          ],
        ),
      ),
    );
  }
}

class _PlaceSearchSheet extends StatefulWidget {
  const _PlaceSearchSheet();

  @override
  State<_PlaceSearchSheet> createState() => _PlaceSearchSheetState();
}

class _PlaceSearchSheetState extends State<_PlaceSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  int _requestId = 0;
  bool _loading = false;
  bool _searched = false;
  String? _error;
  List<PlaceResult> _results = const [];
  String _lastQuery = '';

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _resetResults() {
    _requestId++;
    setState(() {
      _results = const [];
      _loading = false;
      _error = null;
      _searched = false;
      _lastQuery = '';
    });
  }

  void _onChanged(String raw) {
    final query = raw.trim();
    _debounce?.cancel();
    if (query == _lastQuery && query.isNotEmpty) return;
    if (query.length < 3) {
      _resetResults();
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
    });
    _debounce = Timer(const Duration(milliseconds: 650), () => _search(query));
  }

  Future<void> _search(String query) async {
    final trimmed = query.trim();
    if (trimmed.length < 3) return;
    final state = AppScope.of(context);
    final id = ++_requestId;
    setState(() {
      _loading = true;
      _error = null;
      _lastQuery = trimmed;
    });
    try {
      final results = await state.searchPlaces(trimmed);
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = results;
        _loading = false;
        _searched = true;
      });
    } on PlacesException catch (error) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = const [];
        _loading = false;
        _searched = true;
        _error = error.message;
      });
    } catch (_) {
      if (!mounted || id != _requestId) return;
      setState(() {
        _results = const [];
        _loading = false;
        _searched = true;
        _error = 'Address search is not available right now. Try again.';
      });
    }
  }

  Future<void> _toggleFavourite(AppState state, PlaceResult place) async {
    final existing = state.favouriteAt(place.point);
    final result = existing == null
        ? await state.addFavourite(place)
        : await state.removeFavourite(existing.id);
    if (!mounted) return;
    if (!result.ok) {
      showAppSnack(context, result.message, icon: Icons.info_outline_rounded, color: AppColors.warning);
      return;
    }
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onChanged,
          onSubmitted: (value) {
            _debounce?.cancel();
            final query = value.trim();
            if (query.length >= 3) _search(query);
          },
          style: appText(size: 14, weight: FontWeight.w700),
          decoration: InputDecoration(
            hintText: 'Street, landmark or postcode',
            prefixIcon: const Icon(Icons.search_rounded, color: AppColors.muted),
            suffixIcon: _controller.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    icon: const Icon(Icons.close_rounded, size: 18, color: AppColors.muted),
                    onPressed: () {
                      _debounce?.cancel();
                      _controller.clear();
                      _resetResults();
                    },
                  ),
          ),
        ),
        const SizedBox(height: 12),
        if (_loading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 28),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(strokeWidth: 2.4, color: AppColors.coral),
              ),
            ),
          )
        else if (_error != null)
          Container(
            padding: const EdgeInsets.all(13),
            decoration: BoxDecoration(
              color: AppColors.warning.withOpacity(0.1),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: AppColors.warning.withOpacity(0.3)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 1),
                  child: Icon(Icons.info_outline_rounded, size: 16, color: AppColors.warning),
                ),
                const SizedBox(width: 8),
                Expanded(child: Text(_error!, style: appText(size: 12, color: AppColors.textSoft, height: 1.42))),
              ],
            ),
          )
        else if (!_searched)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'Type at least 3 characters and choose the right address. Tap the star to save it to your favourites.',
              style: appText(size: 12, color: AppColors.muted, height: 1.5),
            ),
          )
        else if (_results.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 16),
            child: Text(
              'No places matched "${_controller.text.trim()}". Try a street name, postcode or landmark.',
              style: appText(size: 12, color: AppColors.muted, height: 1.5),
            ),
          )
        else
          for (final place in _results) ...[
            _PlaceResultTile(
              place: place,
              favourite: state.favouriteAt(place.point) != null,
              onTap: () => Navigator.of(context).pop(place),
              onToggleFavourite: () => _toggleFavourite(state, place),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 6),
        Text(
          'Search by OpenStreetMap Nominatim. Check the address before you choose it.',
          style: appText(size: 10.2, color: AppColors.mutedDark, height: 1.4),
        ),
      ],
    );
  }
}

class _PlaceResultTile extends StatelessWidget {
  final PlaceResult place;
  final bool favourite;
  final VoidCallback onTap;
  final VoidCallback onToggleFavourite;

  const _PlaceResultTile({
    required this.place,
    required this.favourite,
    required this.onTap,
    required this.onToggleFavourite,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.surfaceHigh,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 4, 10),
          child: Row(
            children: [
              const IconBadge(icon: Icons.place_rounded, color: AppColors.coral, size: 36, iconSize: 17, radius: 12),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      place.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 13, weight: FontWeight.w800),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      place.address,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: appText(size: 10.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: favourite ? 'Remove from favourites' : 'Save to favourites',
                visualDensity: VisualDensity.compact,
                onPressed: onToggleFavourite,
                icon: Icon(
                  favourite ? Icons.star_rounded : Icons.star_border_rounded,
                  color: favourite ? AppColors.warning : AppColors.muted,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CircleChoiceCard extends StatelessWidget {
  final Circle circle;
  final bool selected;
  final VoidCallback onTap;

  const _CircleChoiceCard({required this.circle, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = Color(circle.colorValue);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        width: 202,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? color.withOpacity(0.12) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? color.withOpacity(0.7) : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Row(
          children: [
            IconBadge(icon: circleIconFor(circle.iconKey), color: color, size: 34, iconSize: 17, radius: 11),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    circle.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 12.8, weight: FontWeight.w800),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '${circle.responders.length} on watch · ${circle.members.length} members',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: appText(size: 10, color: AppColors.muted),
                  ),
                ],
              ),
            ),
            if (selected) ...[
              const SizedBox(width: 5),
              Icon(Icons.check_circle_rounded, size: 17, color: color),
            ],
          ],
        ),
      ),
    );
  }
}

class _IntervalChip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _IntervalChip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.violet.withOpacity(0.18) : AppColors.surface,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: selected ? AppColors.violet.withOpacity(0.75) : AppColors.border,
            width: selected ? 1.4 : 1,
          ),
        ),
        child: Text(
          label,
          style: appText(
            size: 12.5,
            weight: FontWeight.w700,
            color: selected ? AppColors.text : AppColors.textSoft,
          ),
        ),
      ),
    );
  }
}

class _OptionSwitch extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool value;
  final bool premiumLocked;
  final ValueChanged<bool> onChanged;
  final VoidCallback? onLockedTap;

  const _OptionSwitch({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.premiumLocked = false,
    this.onLockedTap,
  });

  @override
  Widget build(BuildContext context) {
    final content = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        IconBadge(icon: icon, color: color, size: 38, iconSize: 18, radius: 12),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(child: Text(title, style: appText(size: 13, weight: FontWeight.w800))),
                  if (premiumLocked) ...[
                    const SizedBox(width: 6),
                    const Pill(
                      label: 'PREMIUM',
                      icon: Icons.lock_rounded,
                      color: AppColors.violet,
                      fontSize: 8,
                      padding: EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(subtitle, style: appText(size: 11.4, color: AppColors.muted, height: 1.42)),
            ],
          ),
        ),
        const SizedBox(width: 6),
        if (premiumLocked)
          const Padding(
            padding: EdgeInsets.only(top: 6),
            child: Icon(Icons.lock_outline_rounded, size: 20, color: AppColors.violet),
          )
        else
          Switch(value: value, onChanged: onChanged),
      ],
    );
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: premiumLocked ? onLockedTap : null,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 11, 8, 11),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: premiumLocked ? AppColors.violet.withOpacity(0.28) : AppColors.border),
        ),
        child: content,
      ),
    );
  }
}

class _PreviewMetric extends StatelessWidget {
  final String value;
  final String label;
  final IconData icon;

  const _PreviewMetric({required this.value, required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 9),
      decoration: BoxDecoration(
        color: Colors.black.withOpacity(0.22),
        borderRadius: BorderRadius.circular(13),
        border: Border.all(color: Colors.white.withOpacity(0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 12, color: AppColors.violet),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(size: 9.3, color: AppColors.muted, weight: FontWeight.w600),
                ),
              ),
            ],
          ),
          const SizedBox(height: 3),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(value, style: appText(size: 14, weight: FontWeight.w800, letterSpacing: -0.2)),
          ),
        ],
      ),
    );
  }
}
