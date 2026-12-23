import 'package:flutter/material.dart';

/// Every colour in the app. Widgets never use a hex.
class AppColors {
  AppColors._();

  static const base = Color(0xFF0A0608);
  static const mid = Color(0xFF140C11);
  static const top = Color(0xFF21141C);
  static const card1 = Color(0xFF191115);
  static const card2 = Color(0xFF110B0E);
  static const line = Color(0xFF2B2027);
  static const edge = Color(0xFF40313A);
  static const track = Color(0xFF231920);
  static const skeleton = Color(0xFF2C2027);
  static const raised = Color(0xFF33252D);
  static const avatar = Color(0xFF2A1F26);
  static const text = Color(0xFFF5EDEF);
  static const muted = Color(0xFFAC9BA3);

  /// Future calendar days only.
  static const future = Color(0xFF85757D);
  static const accent = Color(0xFFF0A8B8);
  static const onAccent = Color(0xFF2A1620);

  /// Money in, owed to me, success. Always with a sign or words.
  static const income = Color(0xFFA9D8C0);

  /// Over a budget or an account limit only.
  static const over = Color(0xFFF07C6C);

  static const bar = Color(0xFF4A3842);
  static const chartLine = Color(0xFF8D7A84);
  static const discTop = Color(0xFF1B1217);
  static const dayCell = Color(0xFF1C1318);
  static const scrim = Color(0xB8040203);

  static const catEducation = Color(0xFFA34F74);
  static const catFood = Color(0xFFC08A2E);
  static const catTools = Color(0xFF118F7D);
  static const catShopping = Color(0xFFBC5A3E);
  static const catTransport = Color(0xFF5A76BC);
  static const catSubscriptions = Color(0xFF86903A);
  static const catEntertainment = Color(0xFF8A62B8);
  static const catHealth = Color(0xFF4F9455);
  static const catIncome = Color(0xFF5FA88A);
  static const catBills = Color(0xFF85709E);
}

class AppRadius {
  AppRadius._();
  static const card = 16.0;
  static const sheet = 20.0;
  static const control = 12.0;
  static const chip = 10.0;
  static const cell = 9.0;
}

class AppSpace {
  AppSpace._();
  static const side = 20.0;
  static const section = 32.0;
  static const heading = 12.0;
  static const card = 16.0;
}

/// Type styles. Both fonts are variable, so weight and optical size are set
/// as axes as well as through [TextStyle.fontWeight].
class AppText {
  AppText._();

  static const _figures = [
    FontFeature.tabularFigures(),
    FontFeature.liningFigures(),
  ];

  static const hero = TextStyle(
    fontFamily: 'SourceSerif4',
    fontSize: 60,
    height: 68 / 60,
    letterSpacing: -1.5,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('opsz', 60), FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.text,
  );
  static const heroSmall = TextStyle(
    fontFamily: 'SourceSerif4',
    fontSize: 40,
    height: 48 / 40,
    letterSpacing: -1,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('opsz', 40), FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.text,
  );
  static const brand = TextStyle(
    fontFamily: 'SourceSerif4',
    fontSize: 40,
    height: 48 / 40,
    letterSpacing: -0.4,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('opsz', 40), FontVariation('wght', 400)],
    color: AppColors.text,
  );
  static const title = TextStyle(
    fontFamily: 'SourceSerif4',
    fontSize: 28,
    height: 36 / 28,
    letterSpacing: -0.28,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('opsz', 28), FontVariation('wght', 400)],
    color: AppColors.text,
  );
  static const titleSmall = TextStyle(
    fontFamily: 'SourceSerif4',
    fontSize: 24,
    height: 32 / 24,
    letterSpacing: -0.24,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('opsz', 24), FontVariation('wght', 400)],
    color: AppColors.text,
  );
  static const section = TextStyle(
    fontFamily: 'Geist',
    fontSize: 16,
    height: 24 / 16,
    letterSpacing: 0,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontFeatures: _figures,
    color: AppColors.text,
  );
  static const body = TextStyle(
    fontFamily: 'Geist',
    fontSize: 15,
    height: 22 / 15,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.text,
  );

  /// Names and list amounts.
  static const bodyStrong = TextStyle(
    fontFamily: 'Geist',
    fontSize: 15,
    height: 22 / 15,
    letterSpacing: 0,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    fontFeatures: _figures,
    color: AppColors.text,
  );

  /// The text box on Add.
  static const entry = TextStyle(
    fontFamily: 'Geist',
    fontSize: 18,
    height: 26 / 18,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.text,
  );
  static const support = TextStyle(
    fontFamily: 'Geist',
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.muted,
  );
  static const link = TextStyle(
    fontFamily: 'Geist',
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0,
    fontWeight: FontWeight.w500,
    fontVariations: [FontVariation('wght', 500)],
    fontFeatures: _figures,
    color: AppColors.accent,
  );
  static const button = TextStyle(
    fontFamily: 'Geist',
    fontSize: 14,
    height: 20 / 14,
    letterSpacing: 0,
    fontWeight: FontWeight.w600,
    fontVariations: [FontVariation('wght', 600)],
    fontFeatures: _figures,
  );
  static const small = TextStyle(
    fontFamily: 'Geist',
    fontSize: 13,
    height: 18 / 13,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.muted,
  );

  /// Nav and chart labels only.
  static const tiny = TextStyle(
    fontFamily: 'Geist',
    fontSize: 12,
    height: 16 / 12,
    letterSpacing: 0,
    fontWeight: FontWeight.w400,
    fontVariations: [FontVariation('wght', 400)],
    fontFeatures: _figures,
    color: AppColors.muted,
  );
}

/// Shared surfaces: the card and the screen gradient.
class AppSurface {
  AppSurface._();

  static const cardGradient = LinearGradient(
    begin: Alignment.topCenter,
    end: Alignment.bottomCenter,
    colors: [AppColors.card1, AppColors.card2],
  );

  /// Pixel distances, not fractions: 0, 200 and 480dp from the content's top.
  static const screenHeight = 480.0;
  static const screenColors = [AppColors.top, AppColors.mid, AppColors.base];
  static const screenStops = [0.0, 200 / 480, 1.0];
}

class AppTheme {
  AppTheme._();

  static OutlineInputBorder _inputBorder(Color color) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(AppRadius.control),
        borderSide: BorderSide(color: color),
      );

  static ThemeData get darkTheme => ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        fontFamily: 'Geist',
        scaffoldBackgroundColor: AppColors.base,
        canvasColor: AppColors.card1,
        splashFactory: NoSplash.splashFactory,
        highlightColor: Colors.transparent,
        colorScheme: const ColorScheme.dark(
          primary: AppColors.accent,
          onPrimary: AppColors.onAccent,
          secondary: AppColors.accent,
          onSecondary: AppColors.onAccent,
          surface: AppColors.card1,
          onSurface: AppColors.text,
          onSurfaceVariant: AppColors.muted,
          surfaceContainerHighest: AppColors.raised,
          outline: AppColors.edge,
          outlineVariant: AppColors.line,
          error: AppColors.text,
          onError: AppColors.base,
        ),
        textTheme: const TextTheme(
          titleLarge: AppText.titleSmall,
          titleMedium: AppText.section,
          bodyLarge: AppText.body,
          bodyMedium: AppText.body,
          bodySmall: AppText.small,
          labelLarge: AppText.button,
        ),
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: AppColors.accent,
          selectionHandleColor: AppColors.accent,
          selectionColor: AppColors.accent.withValues(alpha: 0.3),
        ),
        appBarTheme: const AppBarTheme(
          backgroundColor: AppColors.base,
          elevation: 0,
          centerTitle: false,
          titleTextStyle: AppText.titleSmall,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: AppColors.card1,
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 15),
          border: _inputBorder(AppColors.line),
          enabledBorder: _inputBorder(AppColors.line),
          focusedBorder: _inputBorder(AppColors.accent),
          errorBorder: _inputBorder(AppColors.edge),
          focusedErrorBorder: _inputBorder(AppColors.accent),
          hintStyle: AppText.body.copyWith(color: AppColors.muted),
          errorStyle: AppText.small.copyWith(color: AppColors.text),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.accent,
            foregroundColor: AppColors.onAccent,
            elevation: 0,
            minimumSize: const Size(48, 48),
            textStyle: AppText.button,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.control),
            ),
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: AppColors.accent,
            textStyle: AppText.link,
            minimumSize: const Size(48, 48),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: AppColors.card1,
          barrierColor: AppColors.scrim,
          elevation: 0,
          titleTextStyle: AppText.titleSmall,
          contentTextStyle: AppText.support,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: AppColors.edge),
            borderRadius: BorderRadius.circular(AppRadius.sheet),
          ),
        ),
        datePickerTheme: DatePickerThemeData(
          backgroundColor: AppColors.card1,
          elevation: 0,
          headerHeadlineStyle: AppText.titleSmall,
          shape: RoundedRectangleBorder(
            side: const BorderSide(color: AppColors.edge),
            borderRadius: BorderRadius.circular(AppRadius.sheet),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          // Clear of the raised Add button.
          insetPadding: const EdgeInsets.fromLTRB(16, 4, 16, 28),
          backgroundColor: AppColors.raised,
          elevation: 0,
          actionTextColor: AppColors.accent,
          // Material 3's default text colour assumes a light snackbar.
          contentTextStyle: AppText.support.copyWith(color: AppColors.text),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(AppRadius.control),
          ),
        ),
        progressIndicatorTheme:
            const ProgressIndicatorThemeData(color: AppColors.accent),
      );
}
