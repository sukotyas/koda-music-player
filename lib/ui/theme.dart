import 'package:cupertino_ui/cupertino_ui.dart'
    show CupertinoPageTransitionsBuilder;
import 'package:material_ui/material_ui.dart';

/// Koda's look: a dark petrol room lit by one marigold lamp.
abstract final class KodaColors {
  static const background = Color(0xFF0D1719);
  static const surface = Color(0xFF142225);
  static const raised = Color(0xFF1D2F33);
  static const line = Color(0xFF27393D);
  static const accent = Color(0xFFF5B73D);
  static const onAccent = Color(0xFF241803);
  static const text = Color(0xFFEDF3F1);
  static const muted = Color(0xFF9BB0B1);
  static const error = Color(0xFFF08A78);
}

/// Numbers that keep their width, for times that tick.
const tabularFigures = [FontFeature.tabularFigures()];

ThemeData kodaTheme() {
  const scheme = ColorScheme.dark(
    primary: KodaColors.accent,
    onPrimary: KodaColors.onAccent,
    secondary: KodaColors.accent,
    onSecondary: KodaColors.onAccent,
    surface: KodaColors.background,
    onSurface: KodaColors.text,
    onSurfaceVariant: KodaColors.muted,
    surfaceContainerLowest: KodaColors.background,
    surfaceContainerLow: KodaColors.surface,
    surfaceContainer: KodaColors.surface,
    surfaceContainerHigh: KodaColors.raised,
    surfaceContainerHighest: KodaColors.raised,
    outline: KodaColors.muted,
    outlineVariant: KodaColors.line,
    error: KodaColors.error,
    onError: KodaColors.background,
  );
  final base = ThemeData(colorScheme: scheme);
  final text = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: KodaColors.background,
    textTheme: text.copyWith(
      headlineLarge: text.headlineLarge!.copyWith(
        fontSize: 34,
        height: 1.1,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.8,
      ),
      headlineSmall: text.headlineSmall!.copyWith(
        fontSize: 24,
        height: 1.15,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.4,
      ),
      titleLarge: text.titleLarge!.copyWith(
        fontSize: 19,
        fontWeight: FontWeight.w700,
        letterSpacing: -0.2,
      ),
      titleMedium: text.titleMedium!.copyWith(
        fontSize: 15,
        fontWeight: FontWeight.w600,
        letterSpacing: 0,
      ),
      bodyMedium: text.bodyMedium!.copyWith(fontSize: 14, letterSpacing: 0),
      bodySmall: text.bodySmall!.copyWith(
        fontSize: 13,
        letterSpacing: 0,
        color: KodaColors.muted,
      ),
    ),
    iconTheme: const IconThemeData(color: KodaColors.muted, size: 22),
    iconButtonTheme: IconButtonThemeData(
      style: IconButton.styleFrom(foregroundColor: KodaColors.muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 44),
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
      ),
    ),
    sliderTheme: const SliderThemeData(
      trackHeight: 4,
      activeTrackColor: KodaColors.accent,
      inactiveTrackColor: KodaColors.line,
      secondaryActiveTrackColor: Color(0xFF3C5358),
      thumbColor: KodaColors.accent,
      overlayColor: Color(0x22F5B73D),
      thumbShape: RoundSliderThumbShape(enabledThumbRadius: 6),
      overlayShape: RoundSliderOverlayShape(overlayRadius: 14),
      trackShape: RoundedRectSliderTrackShape(),
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 60,
      backgroundColor: KodaColors.surface,
      indicatorColor: Colors.transparent,
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          size: 26,
          color: states.contains(WidgetState.selected)
              ? KodaColors.accent
              : KodaColors.muted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: states.contains(WidgetState.selected)
              ? KodaColors.accent
              : KodaColors.muted,
        ),
      ),
    ),
    dividerTheme: const DividerThemeData(color: KodaColors.line, space: 1),
    snackBarTheme: const SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: KodaColors.raised,
      contentTextStyle: TextStyle(color: KodaColors.text, fontSize: 14),
      actionTextColor: KodaColors.accent,
    ),
    bottomSheetTheme: const BottomSheetThemeData(
      backgroundColor: KodaColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    popupMenuTheme: const PopupMenuThemeData(
      color: KodaColors.raised,
      surfaceTintColor: Colors.transparent,
    ),
    dialogTheme: const DialogThemeData(
      backgroundColor: KodaColors.surface,
      surfaceTintColor: Colors.transparent,
    ),
    inputDecorationTheme: InputDecorationTheme(
      filled: true,
      fillColor: KodaColors.raised,
      hintStyle: const TextStyle(color: KodaColors.muted),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: BorderSide.none,
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(8),
        borderSide: const BorderSide(color: KodaColors.accent, width: 2),
      ),
    ),
    pageTransitionsTheme: const PageTransitionsTheme(
      builders: {
        TargetPlatform.android: PredictiveBackPageTransitionsBuilder(),
        TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
        TargetPlatform.macOS: _QuickFade(),
        TargetPlatform.windows: _QuickFade(),
      },
    ),
  );
}

/// Sliding pages feel heavy in a desktop window, so there they just fade.
class _QuickFade extends PageTransitionsBuilder {
  const _QuickFade();

  @override
  Duration get transitionDuration => const Duration(milliseconds: 120);

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => FadeTransition(opacity: animation, child: child);
}
