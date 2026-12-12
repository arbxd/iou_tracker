import 'package:material_ui/material_ui.dart';

/// Semantic colours that Material's [ColorScheme] has no slot for. Every
/// foreground colour here meets WCAG AA (4.5:1) on the surface it is used on;
/// see HANDOFF.md for the measured ratios.
@immutable
class AppColors extends ThemeExtension<AppColors> {
  const AppColors({
    required this.positive,
    required this.negative,
    required this.positiveSoft,
    required this.negativeSoft,
    required this.warning,
    required this.hero,
    required this.onHero,
    required this.onHeroMuted,
    required this.avatars,
  });

  /// Money owed to the user.
  final Color positive;

  /// Money the user owes.
  final Color negative;
  final Color positiveSoft;
  final Color negativeSoft;

  /// Overdue debts.
  final Color warning;

  /// Background of the net balance card and its text colours.
  final Color hero;
  final Color onHero;
  final Color onHeroMuted;

  /// Avatar initials colours; avatars use them over a 14% tint of themselves.
  final List<Color> avatars;

  /// Colour for a signed balance: positive, negative, or muted for zero.
  Color forBalance(int paise, ColorScheme scheme) => paise > 0
      ? positive
      : paise < 0
      ? negative
      : scheme.onSurfaceVariant;

  @override
  AppColors copyWith() => this;

  @override
  AppColors lerp(AppColors? other, double t) {
    if (other == null) return this;
    Color mix(Color a, Color b) => Color.lerp(a, b, t)!;
    return AppColors(
      positive: mix(positive, other.positive),
      negative: mix(negative, other.negative),
      positiveSoft: mix(positiveSoft, other.positiveSoft),
      negativeSoft: mix(negativeSoft, other.negativeSoft),
      warning: mix(warning, other.warning),
      hero: mix(hero, other.hero),
      onHero: mix(onHero, other.onHero),
      onHeroMuted: mix(onHeroMuted, other.onHeroMuted),
      avatars: [
        for (var i = 0; i < avatars.length; i++)
          mix(avatars[i], other.avatars[i % other.avatars.length]),
      ],
    );
  }
}

extension AppThemeContext on BuildContext {
  /// The app palette; falls back to the default for the brightness when a
  /// theme without it is in effect (e.g. a bare MaterialApp in tests).
  AppColors get appColors {
    final theme = Theme.of(this);
    return theme.extension<AppColors>() ??
        (theme.brightness == Brightness.dark
            ? AppTheme._dark
            : AppTheme._light);
  }
}

/// Spacing, radii and text styles shared by every screen.
class Ui {
  static const double gutter = 20;
  static const double radius = 14;
  static const double radiusSmall = 10;

  /// Widest a form or list column grows on tablets and desktop browsers.
  static const double maxContentWidth = 640;

  /// Digits of equal width, so amounts line up in lists.
  static const tabular = [FontFeature.tabularFigures()];
}

class AppTheme {
  /// Brand purple, used where no theme is at hand (e.g. app icon tooling).
  static const Color brand = Color(0xFF5845D6);

  static const _light = AppColors(
    positive: Color(0xFF007A60),
    negative: Color(0xFFC93645),
    positiveSoft: Color(0xFFE2F3EE),
    negativeSoft: Color(0xFFFBE8EA),
    warning: Color(0xFF9A4D08),
    hero: Color(0xFF5845D6),
    onHero: Color(0xFFFFFFFF),
    onHeroMuted: Color(0xFFE4DEFF),
    avatars: [
      Color(0xFF5845D6),
      Color(0xFF00756F),
      Color(0xFFC93645),
      Color(0xFF9A4D08),
      Color(0xFF007A60),
      Color(0xFFB03C26),
      Color(0xFF1E62B8),
      Color(0xFF9C2A6B),
      Color(0xFF4A7311),
      Color(0xFF8A3BAD),
      Color(0xFF7D5800),
      Color(0xFF3D5A80),
    ],
  );

  static const _dark = AppColors(
    positive: Color(0xFF34D3AC),
    negative: Color(0xFFFF8585),
    positiveSoft: Color(0xFF0F3830),
    negativeSoft: Color(0xFF45191E),
    warning: Color(0xFFFFB070),
    hero: Color(0xFF2A2357),
    onHero: Color(0xFFF3F0FF),
    onHeroMuted: Color(0xFFC9C1F7),
    avatars: [
      Color(0xFFB9AEFF),
      Color(0xFF2DD4BF),
      Color(0xFFFF8585),
      Color(0xFFFFB070),
      Color(0xFF34D3AC),
      Color(0xFFFF9A80),
      Color(0xFF7DB4FF),
      Color(0xFFFF8CC6),
      Color(0xFFA6D86A),
      Color(0xFFD99BFF),
      Color(0xFFF5C842),
      Color(0xFF9DB8DC),
    ],
  );

  /// Number of avatar colours; new people get a random index below this.
  static int get avatarColorCount => _light.avatars.length;

  static final ThemeData lightTheme = _build(
    const ColorScheme(
      brightness: Brightness.light,
      primary: Color(0xFF5845D6),
      onPrimary: Colors.white,
      primaryContainer: Color(0xFFE9E5FF),
      onPrimaryContainer: Color(0xFF221866),
      secondary: Color(0xFF007C7A),
      onSecondary: Colors.white,
      secondaryContainer: Color(0xFFD5F2F0),
      onSecondaryContainer: Color(0xFF00403F),
      error: Color(0xFFC93645),
      onError: Colors.white,
      surface: Color(0xFFF7F8FC),
      onSurface: Color(0xFF1F2430),
      onSurfaceVariant: Color(0xFF5B6270),
      surfaceContainerLowest: Colors.white,
      surfaceContainerLow: Colors.white,
      surfaceContainer: Color(0xFFF0F1F7),
      surfaceContainerHigh: Color(0xFFEBECF3),
      surfaceContainerHighest: Color(0xFFE4E6EE),
      outline: Color(0xFF8A909C),
      outlineVariant: Color(0xFFE3E5EC),
    ),
    _light,
  );

  static final ThemeData darkTheme = _build(
    const ColorScheme(
      brightness: Brightness.dark,
      primary: Color(0xFFA99BFF),
      onPrimary: Color(0xFF1B1530),
      primaryContainer: Color(0xFF2A2357),
      onPrimaryContainer: Color(0xFFE6E1FF),
      secondary: Color(0xFF2DD4BF),
      onSecondary: Color(0xFF002B27),
      secondaryContainer: Color(0xFF0F3A36),
      onSecondaryContainer: Color(0xFFB8F2EA),
      error: Color(0xFFFF8585),
      onError: Color(0xFF3B0A10),
      surface: Color(0xFF0D1117),
      onSurface: Color(0xFFE6EDF3),
      onSurfaceVariant: Color(0xFF9AA4B2),
      surfaceContainerLowest: Color(0xFF0A0D12),
      surfaceContainerLow: Color(0xFF161B22),
      surfaceContainer: Color(0xFF1B2129),
      surfaceContainerHigh: Color(0xFF21262D),
      surfaceContainerHighest: Color(0xFF2A3038),
      outline: Color(0xFF6E7681),
      outlineVariant: Color(0xFF2A313C),
    ),
    _dark,
  );

  static ThemeData _build(ColorScheme scheme, AppColors colors) {
    final base = ThemeData(
      useMaterial3: true,
      brightness: scheme.brightness,
      colorScheme: scheme,
      fontFamily: 'Inter',
    );
    final radius = BorderRadius.circular(Ui.radius);
    final fieldRadius = BorderRadius.circular(Ui.radiusSmall);
    return base.copyWith(
      extensions: [colors],
      scaffoldBackgroundColor: scheme.surface,
      cardColor: scheme.surfaceContainerLow,
      textTheme: base.textTheme.apply(
        fontFamily: 'Inter',
        bodyColor: scheme.onSurface,
        displayColor: scheme.onSurface,
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0.5,
        centerTitle: false,
        titleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 22,
          fontWeight: FontWeight.w700,
          color: scheme.onSurface,
        ),
      ),
      cardTheme: CardThemeData(
        color: scheme.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      listTileTheme: ListTileThemeData(
        iconColor: scheme.onSurfaceVariant,
        subtitleTextStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 13,
          color: scheme.onSurfaceVariant,
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: scheme.surfaceContainerHigh,
        hintStyle: TextStyle(
          fontFamily: 'Inter',
          color: scheme.onSurfaceVariant,
        ),
        border: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: scheme.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: scheme.error, width: 1.5),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: fieldRadius,
          borderSide: BorderSide(color: scheme.error, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 16,
          vertical: 14,
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 20),
          shape: RoundedRectangleBorder(borderRadius: fieldRadius),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 15,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: scheme.primary,
          foregroundColor: scheme.onPrimary,
          elevation: 0,
          minimumSize: const Size(64, 48),
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
          shape: RoundedRectangleBorder(borderRadius: fieldRadius),
          textStyle: const TextStyle(
            fontFamily: 'Inter',
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, 48),
          shape: RoundedRectangleBorder(borderRadius: fieldRadius),
          side: BorderSide(color: scheme.outlineVariant),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: 2,
        shape: RoundedRectangleBorder(borderRadius: radius),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
        surfaceTintColor: Colors.transparent,
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: scheme.surfaceContainerLow,
        indicatorColor: scheme.primaryContainer,
      ),
      // Selection reads as brand purple everywhere, like the nav indicator.
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: ButtonStyle(
          textStyle: const WidgetStatePropertyAll(
            TextStyle(
              fontFamily: 'Inter',
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? scheme.primaryContainer
                : Colors.transparent,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? scheme.onPrimaryContainer
                : scheme.onSurface,
          ),
          side: WidgetStatePropertyAll(BorderSide(color: scheme.outline)),
        ),
      ),
      chipTheme: base.chipTheme.copyWith(
        selectedColor: scheme.primaryContainer,
        checkmarkColor: scheme.onPrimaryContainer,
        labelStyle: TextStyle(
          fontFamily: 'Inter',
          fontSize: 14,
          color: scheme.onSurface,
        ),
        side: BorderSide(color: scheme.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Ui.radiusSmall),
        ),
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: 1,
        space: 1,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: fieldRadius),
      ),
    );
  }
}
