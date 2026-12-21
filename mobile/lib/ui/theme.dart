import 'package:material_ui/material_ui.dart';

abstract final class Kit {
  static const ink = Color(0xFF1D2023);
  static const graphite = Color(0xFF2C3135);
  static const secondary = Color(0xFF5C6470);
  static const mist = Color(0xFFF3F4F7);
  static const fog = Color(0xFFF7F8FA);
  static const white = Color(0xFFFFFFFF);
  static const stroke = Color(0xFFDBDEE7);
  static const accent = Color(0xFFD6002A);
  static const accentSoft = Color(0xFFFFEDF0);
  static const success = Color(0xFF147356);

  static const segmentTrack = BoxDecoration(
    color: Color(0xFFE7E9EF),
    borderRadius: control,
  );

  static ButtonStyle segmentStyle(bool selected) => TextButton.styleFrom(
    foregroundColor: selected ? ink : secondary,
    backgroundColor: selected ? white : Colors.transparent,
    elevation: selected ? 1 : 0,
    shadowColor: const Color(0x200E1628),
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
    minimumSize: const Size(48, 40),
    tapTargetSize: MaterialTapTargetSize.padded,
    visualDensity: VisualDensity.standard,
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(11)),
    textStyle: small.copyWith(fontWeight: FontWeight.w600),
  );

  static const control = BorderRadius.all(Radius.circular(14));
  static const card = BorderRadius.all(Radius.circular(16));
  static const sheet = BorderRadius.all(Radius.circular(24));
  static const lowShadow = [
    BoxShadow(color: Color(0x14000000), blurRadius: 6),
    BoxShadow(color: Color(0x14000000), blurRadius: 16, offset: Offset(0, 4)),
  ];

  static const display = TextStyle(
    fontFamily: 'Unbounded',
    fontSize: 32,
    height: 1.125,
    fontWeight: FontWeight.w500,
    letterSpacing: -0.5,
  );
  static const title = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 24,
    height: 1.167,
    fontWeight: FontWeight.w500,
  );
  static const heading = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 20,
    height: 1.2,
    fontWeight: FontWeight.w500,
  );
  static const body = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 17,
    height: 1.412,
  );
  static const small = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 14,
    height: 1.43,
  );
  static const caption = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 12,
    height: 1.333,
  );
  static const action = TextStyle(
    fontFamily: 'Golos Text',
    fontSize: 16,
    height: 1.25,
    fontWeight: FontWeight.w600,
  );

  static ThemeData get theme {
    final colorScheme = ColorScheme.fromSeed(
      seedColor: accent,
      primary: accent,
      onPrimary: white,
      primaryContainer: accentSoft,
      onPrimaryContainer: accent,
      error: accent,
      surface: white,
      onSurface: ink,
      onSurfaceVariant: secondary,
      outline: stroke,
    );
    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Golos Text',
      colorScheme: colorScheme,
      scaffoldBackgroundColor: mist,
      appBarTheme: const AppBarTheme(
        centerTitle: true,
        backgroundColor: white,
        shape: Border(bottom: BorderSide(color: stroke, width: 0)),
        surfaceTintColor: Colors.transparent,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        titleTextStyle: TextStyle(
          fontFamily: 'Golos Text',
          color: ink,
          fontSize: 18,
          fontWeight: FontWeight.w600,
        ),
      ),
      switchTheme: SwitchThemeData(
        trackOutlineColor: const WidgetStatePropertyAll(Colors.transparent),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? accent
              : const Color(0xFF858D98),
        ),
        thumbColor: const WidgetStatePropertyAll(white),
      ),
      navigationBarTheme: NavigationBarThemeData(
        elevation: 0,
        backgroundColor: white,
        indicatorColor: Colors.transparent,
        surfaceTintColor: Colors.transparent,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) {
          final current = states.contains(WidgetState.selected);
          return caption.copyWith(
            fontSize: 13,
            fontWeight: current ? FontWeight.w600 : FontWeight.w500,
            color: current ? accent : secondary,
          );
        }),
      ),
      chipTheme: ChipThemeData(
        shape: const StadiumBorder(),
        labelStyle: small.copyWith(fontWeight: FontWeight.w500, color: ink),
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        labelPadding: const EdgeInsets.symmetric(horizontal: 8),
      ),
      popupMenuTheme: const PopupMenuThemeData(
        color: white,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: card),
      ),
      snackBarTheme: const SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: graphite,
        contentTextStyle: TextStyle(
          fontFamily: 'Golos Text',
          fontSize: 15,
          color: white,
        ),
        shape: RoundedRectangleBorder(borderRadius: control),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: control),
          minimumSize: const Size(0, 52),
          textStyle: action,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: const RoundedRectangleBorder(borderRadius: control),
          minimumSize: const Size(0, 52),
          side: const BorderSide(color: stroke),
          foregroundColor: ink,
          textStyle: action,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          textStyle: action.copyWith(fontWeight: FontWeight.w500),
        ),
      ),
      inputDecorationTheme: const InputDecorationTheme(
        filled: true,
        errorMaxLines: 12,
        fillColor: fog,
        labelStyle: TextStyle(fontSize: 16, color: secondary),
        helperStyle: TextStyle(fontSize: 14, color: secondary),
        errorStyle: TextStyle(fontSize: 14, color: accent),
        contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        border: OutlineInputBorder(
          borderRadius: control,
          borderSide: BorderSide(color: stroke),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: control,
          borderSide: BorderSide(color: stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: control,
          borderSide: BorderSide(color: ink, width: 1.5),
        ),
        floatingLabelStyle: TextStyle(fontWeight: FontWeight.w500, color: ink),
        errorBorder: OutlineInputBorder(
          borderRadius: control,
          borderSide: BorderSide(color: accent),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: control,
          borderSide: BorderSide(color: accent, width: 1.5),
        ),
      ),
      dividerTheme: const DividerThemeData(color: stroke, space: 1),
      dialogTheme: const DialogThemeData(
        backgroundColor: white,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: TextStyle(
          fontFamily: 'Golos Text',
          fontSize: 22,
          fontWeight: FontWeight.w600,
          color: ink,
        ),
        contentTextStyle: TextStyle(
          fontFamily: 'Golos Text',
          fontSize: 16,
          height: 1.4,
          color: secondary,
        ),
        shape: RoundedRectangleBorder(borderRadius: sheet),
      ),
    );
  }

  static const desktopWidth = 880.0;
  static const pageWidth = 560.0;

  static double gutter(double viewportWidth) {
    if (viewportWidth >= 960) return 32;
    if (viewportWidth >= 640) return 24;
    return 16;
  }
}
