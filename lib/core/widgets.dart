import 'dart:ui';

import 'package:flutter/material.dart';

import '../models/models.dart';
import '../state/app_state.dart';
import 'theme.dart';
import 'utils.dart';

class AppScope extends InheritedNotifier<AppState> {
  const AppScope({Key? key, required AppState state, required Widget child})
      : super(key: key, notifier: state, child: child);

  static AppState of(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<AppScope>();
    assert(scope != null, 'AppScope is missing above this context');
    return scope!.notifier!;
  }
}

class NowBuilder extends StatelessWidget {
  final Widget Function(BuildContext context, DateTime now) builder;

  const NowBuilder({Key? key, required this.builder}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    return ValueListenableBuilder<DateTime>(
      valueListenable: state.now,
      builder: (context, now, _) => builder(context, now),
    );
  }
}

class LogoMark extends StatelessWidget {
  final double size;

  const LogoMark({Key? key, this.size = 38}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        gradient: AppColors.coralGradient,
        borderRadius: BorderRadius.circular(size * 0.32),
        boxShadow: [
          BoxShadow(
            color: AppColors.coral.withOpacity(0.32),
            blurRadius: size * 0.42,
            offset: Offset(0, size * 0.14),
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Text(
            'S',
            style: appText(
              size: size * 0.56,
              weight: FontWeight.w800,
              color: Colors.white,
              height: 1.05,
            ),
          ),
          Positioned(
            right: size * 0.21,
            top: size * 0.2,
            child: Container(
              width: size * 0.1,
              height: size * 0.1,
              decoration: const BoxDecoration(color: Colors.white, shape: BoxShape.circle),
            ),
          ),
        ],
      ),
    );
  }
}

class BrandLockup extends StatelessWidget {
  final double markSize;
  final double fontSize;

  const BrandLockup({Key? key, this.markSize = 34, this.fontSize = 19}) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        LogoMark(size: markSize),
        SizedBox(width: markSize * 0.28),
        RichText(
          text: TextSpan(
            style: appText(size: fontSize, weight: FontWeight.w800, letterSpacing: -0.3),
            children: const [
              TextSpan(text: 'Sister'),
              TextSpan(text: 'SOS', style: TextStyle(color: AppColors.coral)),
            ],
          ),
        ),
      ],
    );
  }
}

class Avatar extends StatelessWidget {
  final String name;
  final int colorValue;
  final double size;
  final bool? online;
  final Color? ringColor;
  final double ringWidth;

  const Avatar({
    Key? key,
    required this.name,
    required this.colorValue,
    this.size = 44,
    this.online,
    this.ringColor,
    this.ringWidth = 2,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final base = Color(colorValue);
    final light = Color.lerp(base, Colors.white, 0.28) ?? base;
    final dark = Color.lerp(base, const Color(0xFF2A0E1A), 0.22) ?? base;
    final dotSize = (size * 0.28).clamp(9.0, 14.0);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [light, base, dark],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(
                color: ringColor ?? Colors.white.withOpacity(0.18),
                width: ringWidth,
              ),
            ),
            alignment: Alignment.center,
            child: Text(
              initialsOf(name),
              style: appText(
                size: size * 0.33,
                weight: FontWeight.w800,
                color: Colors.white,
                height: 1.05,
                letterSpacing: 0.2,
              ),
            ),
          ),
          if (online != null)
            Positioned(
              right: -1,
              bottom: -1,
              child: Container(
                width: dotSize,
                height: dotSize,
                decoration: BoxDecoration(
                  color: online! ? AppColors.safe : AppColors.mutedDark,
                  shape: BoxShape.circle,
                  border: Border.all(color: ringColor ?? AppColors.surface, width: ringWidth),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AvatarStack extends StatelessWidget {
  final List<CircleMember> members;
  final double size;
  final int maxVisible;

  const AvatarStack({Key? key, required this.members, this.size = 30, this.maxVisible = 4})
      : super(key: key);

  @override
  Widget build(BuildContext context) {
    final visible = members.take(maxVisible).toList();
    final extra = members.length - visible.length;
    final overlap = size * 0.68;
    final totalWidth = visible.isEmpty ? 0.0 : overlap * (visible.length - 1) + size + (extra > 0 ? 30 : 0);
    return SizedBox(
      width: totalWidth,
      height: size,
      child: Stack(
        children: [
          for (var i = 0; i < visible.length; i++)
            Positioned(
              left: i * overlap,
              child: Avatar(
                name: visible[i].name,
                colorValue: visible[i].colorValue,
                size: size,
                ringColor: AppColors.surface,
                ringWidth: 2,
              ),
            ),
          if (extra > 0)
            Positioned(
              left: visible.length * overlap,
              child: Container(
                height: size,
                padding: EdgeInsets.symmetric(horizontal: size * 0.24),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.surfaceHighest,
                  borderRadius: BorderRadius.circular(size / 2),
                  border: Border.all(color: AppColors.surface, width: 2),
                ),
                child: Text(
                  '+$extra',
                  style: appText(size: size * 0.3, weight: FontWeight.w700, color: AppColors.textSoft),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AppCard extends StatelessWidget {
  final Widget child;
  final EdgeInsetsGeometry padding;
  final EdgeInsetsGeometry? margin;
  final VoidCallback? onTap;
  final Gradient? gradient;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final double borderWidth;
  final List<BoxShadow>? boxShadow;

  const AppCard({
    Key? key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.margin,
    this.onTap,
    this.gradient,
    this.color,
    this.borderColor,
    this.radius = 24,
    this.borderWidth = 1,
    this.boxShadow,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(radius);
    final decorated = Container(
      decoration: BoxDecoration(
        color: gradient == null ? (color ?? AppColors.surface) : null,
        gradient: gradient,
        borderRadius: borderRadius,
        border: Border.all(color: borderColor ?? AppColors.border, width: borderWidth),
        boxShadow: boxShadow,
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: Colors.transparent,
        child: onTap == null
            ? Padding(padding: padding, child: child)
            : InkWell(
                borderRadius: borderRadius,
                onTap: onTap,
                child: Padding(padding: padding, child: child),
              ),
      ),
    );
    if (margin == null) return decorated;
    return Padding(padding: margin!, child: decorated);
  }
}

enum AppButtonStyle { primary, secondary, outline, softDanger, violet, success, ghost }

class GradientButton extends StatelessWidget {
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final IconData? trailingIcon;
  final AppButtonStyle style;
  final bool expand;
  final double height;
  final EdgeInsetsGeometry padding;
  final double fontSize;

  const GradientButton({
    Key? key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.trailingIcon,
    this.style = AppButtonStyle.primary,
    this.expand = true,
    this.height = 54,
    this.padding = const EdgeInsets.symmetric(horizontal: 20),
    this.fontSize = 15,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    Gradient? gradient;
    Color background = Colors.transparent;
    Color foreground = AppColors.text;
    Color border = Colors.transparent;
    switch (style) {
      case AppButtonStyle.primary:
        gradient = AppColors.coralGradient;
        foreground = Colors.white;
        break;
      case AppButtonStyle.secondary:
        background = AppColors.surfaceHigh;
        border = AppColors.border;
        foreground = AppColors.text;
        break;
      case AppButtonStyle.outline:
        background = Colors.transparent;
        border = AppColors.border;
        foreground = AppColors.text;
        break;
      case AppButtonStyle.softDanger:
        background = AppColors.coral.withOpacity(0.13);
        border = AppColors.coral.withOpacity(0.28);
        foreground = AppColors.coralBright;
        break;
      case AppButtonStyle.violet:
        gradient = AppColors.violetGradient;
        foreground = Colors.white;
        break;
      case AppButtonStyle.success:
        gradient = AppColors.safeGradient;
        foreground = const Color(0xFF06251B);
        break;
      case AppButtonStyle.ghost:
        background = Colors.transparent;
        foreground = AppColors.textSoft;
        break;
    }
    final radius = BorderRadius.circular(18);
    final content = Row(
      mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null) ...[
          Icon(icon, size: 19, color: foreground),
          const SizedBox(width: 9),
        ],
        Flexible(
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: appText(size: fontSize, weight: FontWeight.w700, color: foreground),
          ),
        ),
        if (trailingIcon != null) ...[
          const SizedBox(width: 7),
          Icon(trailingIcon, size: 18, color: foreground),
        ],
      ],
    );
    return Opacity(
      opacity: onPressed == null ? 0.42 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: gradient,
          borderRadius: radius,
          boxShadow: gradient != null && onPressed != null
              ? [
                  BoxShadow(
                    color: (style == AppButtonStyle.success ? AppColors.safe : style == AppButtonStyle.violet ? AppColors.violetDeep : AppColors.coral)
                        .withOpacity(0.24),
                    blurRadius: 22,
                    offset: const Offset(0, 9),
                  ),
                ]
              : null,
        ),
        child: Material(
          color: background,
          shape: RoundedRectangleBorder(
            borderRadius: radius,
            side: BorderSide(color: border),
          ),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onPressed,
            child: Container(
              height: height,
              width: expand ? double.infinity : null,
              padding: padding,
              alignment: Alignment.center,
              child: content,
            ),
          ),
        ),
      ),
    );
  }
}

class Pill extends StatelessWidget {
  final String label;
  final IconData? icon;
  final Color color;
  final Color? background;
  final Color? border;
  final double fontSize;
  final FontWeight fontWeight;
  final EdgeInsetsGeometry padding;

  const Pill({
    Key? key,
    required this.label,
    this.icon,
    this.color = AppColors.textSoft,
    this.background,
    this.border,
    this.fontSize = 11.5,
    this.fontWeight = FontWeight.w700,
    this.padding = const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: background ?? color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: border ?? color.withOpacity(0.22)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: fontSize + 2.5, color: color),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: appText(size: fontSize, weight: fontWeight, color: color, height: 1.2),
            ),
          ),
        ],
      ),
    );
  }
}

class IconBadge extends StatelessWidget {
  final IconData icon;
  final Color color;
  final double size;
  final double iconSize;
  final double radius;
  final bool filled;

  const IconBadge({
    Key? key,
    required this.icon,
    this.color = AppColors.coral,
    this.size = 44,
    this.iconSize = 21,
    this.radius = 15,
    this.filled = false,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: filled ? color : color.withOpacity(0.13),
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: color.withOpacity(filled ? 0.2 : 0.22)),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: iconSize, color: filled ? Colors.white : color),
    );
  }
}

class AppIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onPressed;
  final int? badgeCount;
  final Color? color;
  final double size;
  final String? tooltip;

  const AppIconButton({
    Key? key,
    required this.icon,
    this.onPressed,
    this.badgeCount,
    this.color,
    this.size = 44,
    this.tooltip,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final button = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: Material(
              color: AppColors.surfaceHigh,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(size * 0.34),
                side: const BorderSide(color: AppColors.border),
              ),
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onPressed,
                child: Icon(icon, size: size * 0.48, color: color ?? AppColors.text),
              ),
            ),
          ),
          if (badgeCount != null && badgeCount! > 0)
            Positioned(
              right: -3,
              top: -4,
              child: Container(
                constraints: const BoxConstraints(minWidth: 18, minHeight: 18),
                padding: const EdgeInsets.symmetric(horizontal: 5),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: AppColors.coral,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.bg, width: 2),
                ),
                child: Text(
                  badgeCount! > 9 ? '9+' : '$badgeCount',
                  style: appText(size: 9.5, weight: FontWeight.w800, color: Colors.white, height: 1.1),
                ),
              ),
            ),
        ],
      ),
    );
    if (tooltip != null) return Tooltip(message: tooltip!, child: button);
    return button;
  }
}

class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final EdgeInsetsGeometry padding;

  const SectionHeader({
    Key? key,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.padding = const EdgeInsets.fromLTRB(20, 26, 20, 12),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: padding,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: appText(size: 18, weight: FontWeight.w800, letterSpacing: -0.3)),
                if (subtitle != null) ...[
                  const SizedBox(height: 3),
                  Text(subtitle!, style: appText(size: 12.5, color: AppColors.muted, height: 1.4)),
                ],
              ],
            ),
          ),
          if (actionLabel != null && onAction != null)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onAction,
              child: Padding(
                padding: const EdgeInsets.only(left: 12, top: 6, bottom: 2),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(actionLabel!, style: appText(size: 12.5, weight: FontWeight.w700, color: AppColors.coralBright)),
                    const SizedBox(width: 2),
                    const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.coralBright),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class AppPageHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final VoidCallback? onBack;
  final Widget? trailing;
  final Widget? leadingOverride;

  const AppPageHeader({
    Key? key,
    required this.title,
    this.subtitle,
    this.onBack,
    this.trailing,
    this.leadingOverride,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 10),
      child: Row(
        children: [
          if (leadingOverride != null)
            leadingOverride!
          else if (onBack != null)
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: AppIconButton(icon: Icons.arrow_back_rounded, onPressed: onBack),
            ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: appText(size: 22, weight: FontWeight.w800, letterSpacing: -0.5)),
                if (subtitle != null) ...[
                  const SizedBox(height: 2),
                  Text(subtitle!, style: appText(size: 12.5, color: AppColors.muted)),
                ],
              ],
            ),
          ),
          if (trailing != null) ...[const SizedBox(width: 10), trailing!],
        ],
      ),
    );
  }
}

class SegmentedPill extends StatelessWidget {
  final List<SegmentedOption> options;
  final String selectedId;
  final ValueChanged<String> onChanged;
  final bool expand;
  final EdgeInsetsGeometry padding;

  const SegmentedPill({
    Key? key,
    required this.options,
    required this.selectedId,
    required this.onChanged,
    this.expand = true,
    this.padding = const EdgeInsets.all(4),
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final children = options.map((option) {
      final selected = option.id == selectedId;
      final child = GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => onChanged(option.id),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeOut,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: selected ? AppColors.coral : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: AppColors.coral.withOpacity(0.28),
                      blurRadius: 14,
                      offset: const Offset(0, 4),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              if (option.icon != null) ...[
                Icon(
                  option.icon,
                  size: 15,
                  color: selected ? Colors.white : AppColors.muted,
                ),
                const SizedBox(width: 5),
              ],
              Flexible(
                child: Text(
                  option.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: appText(
                    size: 12.5,
                    weight: FontWeight.w700,
                    color: selected ? Colors.white : AppColors.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      if (expand) return Expanded(child: child);
      return child;
    }).toList();

    return Container(
      padding: padding,
      decoration: BoxDecoration(
        color: AppColors.surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: expand ? MainAxisSize.max : MainAxisSize.min,
        children: children,
      ),
    );
  }
}

class SegmentedOption {
  final String id;
  final String label;
  final IconData? icon;

  const SegmentedOption(this.id, this.label, {this.icon});
}

class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final Widget? action;
  final Color color;

  const EmptyState({
    Key? key,
    required this.icon,
    required this.title,
    required this.message,
    this.action,
    this.color = AppColors.violet,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 26),
      child: Column(
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: color.withOpacity(0.1),
              shape: BoxShape.circle,
              border: Border.all(color: color.withOpacity(0.2)),
            ),
            alignment: Alignment.center,
            child: Icon(icon, size: 32, color: color),
          ),
          const SizedBox(height: 16),
          Text(title, textAlign: TextAlign.center, style: appText(size: 17, weight: FontWeight.w800)),
          const SizedBox(height: 6),
          Text(
            message,
            textAlign: TextAlign.center,
            style: appText(size: 13, color: AppColors.muted, height: 1.5),
          ),
          if (action != null) ...[const SizedBox(height: 18), action!],
        ],
      ),
    );
  }
}

class AmbientBackground extends StatelessWidget {
  final Widget child;
  final bool coralGlow;
  final bool violetGlow;

  const AmbientBackground({
    Key? key,
    required this.child,
    this.coralGlow = true,
    this.violetGlow = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(child: ColoredBox(color: AppColors.bg)),
        if (coralGlow)
          Positioned(
            top: -160,
            right: -140,
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 70, sigmaY: 70),
                child: Container(
                  width: 340,
                  height: 340,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.coral.withOpacity(0.16),
                  ),
                ),
              ),
            ),
          ),
        if (violetGlow)
          Positioned(
            top: 280,
            left: -200,
            child: IgnorePointer(
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 80, sigmaY: 80),
                child: Container(
                  width: 360,
                  height: 360,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.violetDeep.withOpacity(0.13),
                  ),
                ),
              ),
            ),
          ),
        Positioned.fill(child: child),
      ],
    );
  }
}

Future<void> showAppSnack(
  BuildContext context,
  String message, {
  IconData? icon,
  Color? color,
}) async {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      duration: const Duration(seconds: 3),
      content: Row(
        children: [
          Icon(icon ?? Icons.check_circle_rounded, color: color ?? AppColors.safe, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(message)),
        ],
      ),
    ),
  );
}

class AppSheet extends StatelessWidget {
  final String? title;
  final String? subtitle;
  final Widget child;
  final EdgeInsetsGeometry padding;
  final bool showClose;

  const AppSheet({
    Key? key,
    this.title,
    this.subtitle,
    required this.child,
    this.padding = const EdgeInsets.fromLTRB(20, 4, 20, 24),
    this.showClose = true,
  }) : super(key: key);

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.mutedDark,
              borderRadius: BorderRadius.circular(4),
            ),
          ),
          if (title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 12, 6),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(title!, style: appText(size: 21, weight: FontWeight.w800, letterSpacing: -0.4)),
                        if (subtitle != null) ...[
                          const SizedBox(height: 4),
                          Text(subtitle!, style: appText(size: 13, color: AppColors.muted, height: 1.45)),
                        ],
                      ],
                    ),
                  ),
                  if (showClose)
                    Padding(
                      padding: const EdgeInsets.only(left: 8, top: 2),
                      child: AppIconButton(
                        icon: Icons.close_rounded,
                        size: 38,
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ),
                ],
              ),
            ),
          Flexible(
            child: SingleChildScrollView(
              padding: padding,
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

Future<T?> showAppSheet<T>(BuildContext context, {required WidgetBuilder builder}) {
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: Colors.black.withOpacity(0.68),
    builder: (sheetContext) => Container(
      constraints: BoxConstraints(maxHeight: MediaQuery.of(sheetContext).size.height * 0.92),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.fromBorderSide(BorderSide(color: AppColors.border)),
      ),
      clipBehavior: Clip.antiAlias,
      child: SafeArea(top: false, child: builder(sheetContext)),
    ),
  );
}

Future<bool> showAppConfirm(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Confirm',
  String cancelLabel = 'Cancel',
  bool destructive = false,
  IconData icon = Icons.help_outline_rounded,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierColor: Colors.black.withOpacity(0.7),
    builder: (dialogContext) => Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 24),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(22, 24, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconBadge(
              icon: icon,
              color: destructive ? AppColors.coral : AppColors.violet,
              size: 52,
              iconSize: 25,
              radius: 18,
            ),
            const SizedBox(height: 16),
            Text(title, textAlign: TextAlign.center, style: appText(size: 19, weight: FontWeight.w800)),
            const SizedBox(height: 8),
            Text(
              message,
              textAlign: TextAlign.center,
              style: appText(size: 13.5, color: AppColors.muted, height: 1.5),
            ),
            const SizedBox(height: 22),
            Row(
              children: [
                Expanded(
                  child: GradientButton(
                    label: cancelLabel,
                    style: AppButtonStyle.secondary,
                    height: 48,
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: GradientButton(
                    label: confirmLabel,
                    style: destructive ? AppButtonStyle.primary : AppButtonStyle.violet,
                    height: 48,
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
  return result ?? false;
}
