import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/widgets.dart';
import '../models/models.dart';

class SosSwipeCard extends StatelessWidget {
  final List<Circle> circles;
  final String? selectedCircleId;
  final ValueChanged<String> onCircleChanged;
  final bool silent;
  final ValueChanged<bool> onSilentChanged;
  final bool isPremium;
  final VoidCallback? onLockedSilent;
  final VoidCallback onTrigger;

  const SosSwipeCard({
    Key? key,
    required this.circles,
    required this.selectedCircleId,
    required this.onCircleChanged,
    required this.silent,
    required this.onSilentChanged,
    required this.isPremium,
    this.onLockedSilent,
    required this.onTrigger,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Circle? selected;
    for (final circle in circles) {
      if (circle.id == selectedCircleId) selected = circle;
    }
    selected ??= circles.isEmpty ? null : circles.first;

    return Container(
      decoration: BoxDecoration(
        gradient: AppColors.sosCardGradient,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: AppColors.coral.withOpacity(0.32)),
        boxShadow: [
          BoxShadow(
            color: AppColors.coral.withOpacity(0.12),
            blurRadius: 30,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const IconBadge(icon: Icons.sos_rounded, color: AppColors.coral, filled: true, size: 42),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Emergency SOS', style: appText(size: 17, weight: FontWeight.w800, letterSpacing: -0.2)),
                    const SizedBox(height: 2),
                    Text(
                      'Alerts your Circle and shares live location.',
                      style: appText(size: 11.5, color: AppColors.muted, height: 1.35),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              _SilentToggle(
                active: silent,
                locked: !isPremium,
                onTap: () {
                  if (!isPremium) {
                    onLockedSilent?.call();
                  } else {
                    onSilentChanged(!silent);
                  }
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text('ALERT CIRCLE', style: appText(size: 9.5, weight: FontWeight.w800, color: AppColors.muted, letterSpacing: 0.9)),
          const SizedBox(height: 8),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (final circle in circles) ...[
                  _CircleChoice(
                    circle: circle,
                    selected: circle.id == selected?.id,
                    onTap: () => onCircleChanged(circle.id),
                  ),
                  const SizedBox(width: 8),
                ],
              ],
            ),
          ),
          const SizedBox(height: 16),
          _SosSwipeSlider(
            key: ValueKey<String>('sos-slider-${selected?.id ?? 'none'}'),
            label: selected == null ? 'Create a Circle to send an SOS' : 'Slide to send SOS to ${selected.name}',
            enabled: selected != null,
            onTrigger: onTrigger,
          ),
          if (silent) ...[
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.visibility_off_rounded, size: 14, color: AppColors.violet),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Silent mode: no alarm, sound or vibration. Guardians still get the full alert.',
                    style: appText(size: 11, color: AppColors.textSoft, height: 1.35),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _SilentToggle extends StatelessWidget {
  final bool active;
  final bool locked;
  final VoidCallback onTap;

  const _SilentToggle({required this.active, required this.locked, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final color = active ? AppColors.violet : AppColors.muted;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: active ? AppColors.violet.withOpacity(0.16) : Colors.white.withOpacity(0.05),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: active ? AppColors.violet.withOpacity(0.55) : Colors.white.withOpacity(0.11)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              locked ? Icons.lock_rounded : (active ? Icons.visibility_off_rounded : Icons.notifications_off_outlined),
              size: 14,
              color: active ? AppColors.violet : AppColors.muted,
            ),
            const SizedBox(width: 5),
            Text(
              'Silent',
              style: appText(size: 11, weight: FontWeight.w700, color: active ? AppColors.violet : color),
            ),
          ],
        ),
      ),
    );
  }
}

class _CircleChoice extends StatelessWidget {
  final Circle circle;
  final bool selected;
  final VoidCallback onTap;

  const _CircleChoice({required this.circle, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? AppColors.coral.withOpacity(0.2) : Colors.white.withOpacity(0.04),
          borderRadius: BorderRadius.circular(13),
          border: Border.all(
            color: selected ? AppColors.coral.withOpacity(0.75) : Colors.white.withOpacity(0.09),
            width: selected ? 1.3 : 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 7,
              height: 7,
              decoration: BoxDecoration(
                color: selected ? AppColors.coralBright : AppColors.mutedDark,
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 7),
            Text(
              circle.name,
              style: appText(
                size: 12,
                weight: FontWeight.w700,
                color: selected ? AppColors.text : AppColors.muted,
              ),
            ),
            const SizedBox(width: 6),
            Text(
              '${circle.responders.where((m) => m.id != 'me').length}',
              style: appText(
                size: 10.5,
                weight: FontWeight.w800,
                color: selected ? AppColors.coralBright : AppColors.mutedDark,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SosSwipeSlider extends StatefulWidget {
  final String label;
  final bool enabled;
  final VoidCallback onTrigger;

  const _SosSwipeSlider({Key? key, required this.label, required this.enabled, required this.onTrigger})
      : super(key: key);

  @override
  State<_SosSwipeSlider> createState() => _SosSwipeSliderState();
}

class _SosSwipeSliderState extends State<_SosSwipeSlider> {
  static const double _trackHeight = 68;
  static const double _thumbSize = 58;
  static const double _inset = 5;
  static const double _threshold = 0.86;

  double _progress = 0;
  bool _dragging = false;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final dragRange = (width - _thumbSize - _inset * 2).clamp(1.0, double.infinity);
        final left = _inset + dragRange * _progress;
        final atEnd = _progress >= _threshold;
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: widget.enabled
              ? (_) => setState(() => _dragging = true)
              : null,
          onHorizontalDragUpdate: widget.enabled
              ? (details) {
                  setState(() {
                    _progress = (_progress + details.delta.dx / dragRange).clamp(0.0, 1.0);
                  });
                  if (_progress >= _threshold && !atEnd) {
                    HapticFeedback.selectionClick();
                  }
                }
              : null,
          onHorizontalDragEnd: widget.enabled
              ? (_) {
                  final shouldTrigger = _progress >= _threshold;
                  setState(() {
                    _dragging = false;
                    _progress = 0;
                  });
                  if (shouldTrigger) {
                    HapticFeedback.mediumImpact();
                    widget.onTrigger();
                  }
                }
              : null,
          onHorizontalDragCancel: widget.enabled
              ? () => setState(() {
                    _dragging = false;
                    _progress = 0;
                  })
              : null,
          child: Semantics(
            label: widget.label,
            slider: true,
            child: Container(
              height: _trackHeight,
              decoration: BoxDecoration(
                color: Colors.black.withOpacity(0.24),
                borderRadius: BorderRadius.circular(_trackHeight / 2),
                border: Border.all(
                  color: widget.enabled
                      ? AppColors.coral.withOpacity(atEnd ? 0.95 : 0.36)
                      : AppColors.border,
                  width: 1.3,
                ),
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Positioned(
                    left: _inset,
                    top: _inset,
                    bottom: _inset,
                    width: _thumbSize + dragRange * _progress,
                    child: AnimatedContainer(
                      duration: _dragging ? Duration.zero : const Duration(milliseconds: 240),
                      curve: Curves.easeOut,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(_trackHeight / 2),
                        gradient: LinearGradient(
                          colors: [
                            AppColors.coral.withOpacity(0.16 + 0.22 * _progress),
                            AppColors.coral.withOpacity(0.06 + 0.18 * _progress),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.only(left: _thumbSize + _inset + 6, right: 40),
                    child: Opacity(
                      opacity: (1 - _progress * 1.3).clamp(0.0, 1.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            widget.label,
                            textAlign: TextAlign.center,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: appText(
                              size: 13.5,
                              weight: FontWeight.w800,
                              color: widget.enabled ? AppColors.text : AppColors.muted,
                              height: 1.25,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.enabled ? 'Live location shared instantly' : 'Join or create one first',
                            style: appText(size: 10.5, color: AppColors.muted, weight: FontWeight.w500),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 15,
                    child: Opacity(
                      opacity: (1 - _progress * 1.5).clamp(0.0, 1.0),
                      child: Icon(
                        Icons.keyboard_double_arrow_right_rounded,
                        color: widget.enabled ? AppColors.coralBright.withOpacity(0.85) : AppColors.mutedDark,
                        size: 24,
                      ),
                    ),
                  ),
                  AnimatedPositioned(
                    duration: _dragging ? Duration.zero : const Duration(milliseconds: 280),
                    curve: Curves.easeOutBack,
                    left: left,
                    top: _inset,
                    child: Container(
                      width: _thumbSize,
                      height: _thumbSize,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        gradient: widget.enabled
                            ? AppColors.coralGradient
                            : const LinearGradient(colors: [Color(0xFF3A3344), Color(0xFF2A2433)]),
                        border: Border.all(color: Colors.white.withOpacity(0.45), width: 1.5),
                        boxShadow: widget.enabled
                            ? [
                                BoxShadow(
                                  color: AppColors.coral.withOpacity(0.45),
                                  blurRadius: 18,
                                  offset: const Offset(0, 5),
                                ),
                              ]
                            : null,
                      ),
                      alignment: Alignment.center,
                      child: Icon(
                        atEnd ? Icons.shield_rounded : Icons.bolt_rounded,
                        color: Colors.white,
                        size: 26,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
