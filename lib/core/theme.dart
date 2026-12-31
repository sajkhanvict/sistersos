import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class AppColors {
  static const bg = Color(0xFF0B0910);
  static const bgDeep = Color(0xFF07060B);
  static const surface = Color(0xFF141019);
  static const surfaceHigh = Color(0xFF1C1723);
  static const surfaceHighest = Color(0xFF26202F);
  static const border = Color(0xFF2C2536);
  static const borderSoft = Color(0xFF211B2A);
  static const text = Color(0xFFF8F4FA);
  static const textSoft = Color(0xFFD8D0DE);
  static const muted = Color(0xFF9C93A8);
  static const mutedDark = Color(0xFF6F667B);
  static const coral = Color(0xFFFF6175);
  static const coralBright = Color(0xFFFF8A96);
  static const coralDeep = Color(0xFFD93D58);
  static const rose = Color(0xFFFFB0BA);
  static const violet = Color(0xFFA88BFF);
  static const violetDeep = Color(0xFF6E4BE8);
  static const safe = Color(0xFF48D6A4);
  static const warning = Color(0xFFFFB454);
  static const info = Color(0xFF6DB9FF);
  static const danger = Color(0xFFFF4458);
  static const white = Color(0xFFFFFFFF);

  static const coralGradient = LinearGradient(
    colors: [Color(0xFFFF7D8C), Color(0xFFFF4D6A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const violetGradient = LinearGradient(
    colors: [Color(0xFFB29BFF), Color(0xFF7656EE)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const safeGradient = LinearGradient(
    colors: [Color(0xFF63E3B6), Color(0xFF2BB98A)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  static const sosCardGradient = LinearGradient(
    colors: [Color(0xFF38141F), Color(0xFF1E1018)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

TextStyle appText({
  double size = 14,
  FontWeight weight = FontWeight.w500,
  Color color = AppColors.text,
  double? height,
  double? letterSpacing,
  TextDecoration? decoration,
  FontStyle? fontStyle,
}) {
  return TextStyle(
    fontFamily: 'PlusJakartaSans',
    fontSize: size,
    fontWeight: weight,
    color: color,
    height: height,
    letterSpacing: letterSpacing,
    decoration: decoration,
    fontStyle: fontStyle,
  );
}

ThemeData buildAppTheme() {
  final base = ThemeData(
    brightness: Brightness.dark,
    useMaterial3: true,
    scaffoldBackgroundColor: AppColors.bg,
    fontFamily: 'PlusJakartaSans',
    colorScheme: const ColorScheme.dark(
      primary: AppColors.coral,
      onPrimary: Colors.white,
      secondary: AppColors.violet,
      onSecondary: Colors.white,
      surface: AppColors.surface,
      onSurface: AppColors.text,
      background: AppColors.bg,
      onBackground: AppColors.text,
      error: AppColors.danger,
      onError: Colors.white,
    ),
    splashFactory: InkRipple.splashFactory,
    highlightColor: Colors.transparent,
    splashColor: Colors.white10,
  );

  return base.copyWith(
    textTheme: base.textTheme.apply(
      fontFamily: 'PlusJakartaSans',
      bodyColor: AppColors.text,
      displayColor: AppColors.text,
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      centerTitle: false,
      iconTheme: IconThemeData(color: AppColors.text),
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      titleTextStyle: TextStyle(
        fontFamily: 'PlusJakartaSans',
        fontSize: 18,
        fontWeight: FontWeight.w700,
        color: AppColors.text,
      ),
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: AppColors.surfaceHigh,
      hintStyle: appText(size: 14, color: AppColors.mutedDark),
      labelStyle: appText(size: 14, color: AppColors.muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.border),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.coral, width: 1.5),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(18),
        borderSide: const BorderSide(color: AppColors.danger, width: 1.5),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      backgroundColor: AppColors.surfaceHighest,
      contentTextStyle: appText(size: 13, weight: FontWeight.w600, height: 1.35),
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      elevation: 0,
      insetPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      modalBackgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
    ),
    dialogTheme: DialogTheme(
      backgroundColor: AppColors.surface,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(26)),
      titleTextStyle: appText(size: 18, weight: FontWeight.w800),
      contentTextStyle: appText(size: 14, color: AppColors.textSoft, height: 1.5),
    ),
    dividerTheme: const DividerThemeData(
      color: AppColors.borderSoft,
      thickness: 1,
      space: 1,
    ),
    switchTheme: SwitchThemeData(
      thumbColor: MaterialStateProperty.resolveWith((states) {
        if (states.contains(MaterialState.selected)) return Colors.white;
        return AppColors.muted;
      }),
      trackColor: MaterialStateProperty.resolveWith((states) {
        if (states.contains(MaterialState.selected)) return AppColors.coral;
        return AppColors.surfaceHighest;
      }),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: AppColors.coral,
      linearTrackColor: AppColors.surfaceHighest,
    ),
    textSelectionTheme: const TextSelectionThemeData(
      cursorColor: AppColors.coral,
      selectionColor: Color(0x55FF6175),
      selectionHandleColor: AppColors.coral,
    ),
  );
}
