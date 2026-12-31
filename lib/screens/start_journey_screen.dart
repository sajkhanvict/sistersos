import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/ui_helpers.dart';
import '../core/utils.dart';
import '../core/widgets.dart';
import '../models/models.dart';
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
  String _destinationId = kDestinations.first.id;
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
    DestinationPreset picked = kDestinations.first;
    for (final preset in kDestinations) {
      if (distanceKm(me.point, preset.point) >= 0.25) {
        picked = preset;
        break;
      }
    }
    _destinationId = picked.id;
    _lastAutoTitle = _defaultTitle(picked);
    _titleController.text = _lastAutoTitle;
    if (state.circles.isNotEmpty) _circleId = state.circles.first.id;
    _autoSos = me.plan == PlanTier.premium;
  }

  @override
  void dispose() {
    _titleController.dispose();
    super.dispose();
  }

  String _defaultTitle(DestinationPreset preset) {
    if (preset.id == 'home') return 'Heading home';
    return 'Heading to ${preset.name}';
  }

  DestinationPreset get _preset => destinationPresetById(_destinationId) ?? kDestinations.first;

  void _selectDestination(DestinationPreset preset) {
    setState(() {
      _destinationId = preset.id;
      _error = null;
      final current = _titleController.text.trim();
      if (current.isEmpty || current == _lastAutoTitle) {
        _lastAutoTitle = _defaultTitle(preset);
        _titleController.text = _lastAutoTitle;
      }
    });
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

  Future<void> _start(AppState state, Circle circle, DestinationPreset preset) async {
    FocusScope.of(context).unfocus();
    final result = await state.startJourney(
      title: _titleController.text,
      destinationName: preset.name,
      destinationPoint: preset.point,
      destinationPresetId: preset.id,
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
    final preset = _preset;
    final km = distanceKm(user.point, preset.point);
    final tooClose = km < 0.2;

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
                            GridView.builder(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              padding: EdgeInsets.zero,
                              itemCount: kDestinations.length,
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 9,
                                crossAxisSpacing: 9,
                                mainAxisExtent: 104,
                              ),
                              itemBuilder: (context, index) {
                                final option = kDestinations[index];
                                return _DestinationTile(
                                  preset: option,
                                  selected: option.id == _destinationId,
                                  startPoint: user.point,
                                  onTap: () => _selectDestination(option),
                                );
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
                                      'You\'re already close to ${preset.name}. Pick a farther destination to start a journey.',
                                      style: appText(size: 11.3, color: AppColors.warning, height: 1.4),
                                    ),
                                  ),
                                ],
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
                            NowBuilder(
                              builder: (context, now) {
                                final walkMin = walkingMinutes(km);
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
                                          IconBadge(
                                            icon: destinationIconFor(preset.iconKey),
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
                                                  '${_titleController.text.trim().isEmpty ? 'My journey' : _titleController.text.trim()} → ${preset.name}',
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
                              onPressed: tooClose ? null : () => _start(state, selectedCircle, preset),
                            ),
                            const SizedBox(height: 12),
                            Text(
                              state.isLive
                                  ? 'Live journey: your Circle can follow your progress and gets alerted if you miss a check-in.'
                                  : 'Local preview: travel along the route is simulated. Live GPS tracking arrives with the cloud backend.',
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

class _DestinationTile extends StatelessWidget {
  final DestinationPreset preset;
  final bool selected;
  final GeoPoint startPoint;
  final VoidCallback onTap;

  const _DestinationTile({
    required this.preset,
    required this.selected,
    required this.startPoint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final km = distanceKm(startPoint, preset.point);
    final minutes = walkingMinutes(km);
    final color = selected ? AppColors.coral : AppColors.violet;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.all(11),
        decoration: BoxDecoration(
          color: selected ? AppColors.coral.withOpacity(0.12) : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected ? AppColors.coral.withOpacity(0.75) : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
          boxShadow: selected
              ? [BoxShadow(color: AppColors.coral.withOpacity(0.16), blurRadius: 18, offset: const Offset(0, 8))]
              : null,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                IconBadge(
                  icon: destinationIconFor(preset.iconKey),
                  color: color,
                  size: 34,
                  iconSize: 17,
                  radius: 11,
                  filled: selected,
                ),
                const Spacer(),
                if (selected)
                  Container(
                    width: 19,
                    height: 19,
                    decoration: const BoxDecoration(color: AppColors.coral, shape: BoxShape.circle),
                    alignment: Alignment.center,
                    child: const Icon(Icons.check_rounded, size: 13, color: Colors.white),
                  ),
              ],
            ),
            const Spacer(),
            Text(
              preset.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appText(size: 13.5, weight: FontWeight.w800, letterSpacing: -0.1),
            ),
            const SizedBox(height: 1),
            Text(
              '${preset.subtitle} · ${formatDistanceKm(km)} · $minutes min',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appText(size: 10, color: AppColors.muted),
            ),
          ],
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
