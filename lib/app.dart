import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:google_fonts/google_fonts.dart';
import 'providers/water_motion.dart';
import 'screens/home_screen.dart';
import 'screens/alarm_fullscreen_screen.dart';
import 'screens/timer_fullscreen_screen.dart';
import 'services/alarm_notification_service.dart';

// ─────────────────────────────────────────────────────────────────────────────
// 战马闹钟 · Design System
// ─────────────────────────────────────────────────────────────────────────────

/// Display version shared by settings and the about page.
const kAppVersion = 'v2.0.13';

// Core brand colors
const kBrandCopper = Color(0xFF226D79);
const kBrandCopperDeep = Color(0xFF115560);
const kBrandBrown = Color(0xFF132D38);
const kBrandWarmBg = Color(0xFFF1F7F8);
const kBrandSurface = Color(0xFFFCFEFF);
const kBrandSurfaceAlt = Color(0xFFE7F0F3);
const kBrandTextPrimary = Color(0xFF132D38);
const kBrandTextSecondary = Color(0xFF3B5661);
const kBrandTextMuted = Color(0xFF4B6471);
const kBrandCopperAction = Color(0xFF166472);
const kBrandOutline = Color(0xFFABC4CC);
const kBrandOutlineVariant = Color(0xFFD7E6EA);

// Semantic
const kSemanticSuccess = Color(0xFF377050);
const kSemanticError = Color(0xFFE85A5A);
const kSemanticWarning = Color(0xFFF59E0B);

// Spacing scale (8px grid)
const kSpace1 = 4.0;
const kSpace2 = 8.0;
const kSpace3 = 12.0;
const kSpace4 = 16.0;
const kSpace5 = 20.0;
const kSpace6 = 24.0;
const kSpace8 = 32.0;
const kSpace10 = 40.0;
const kSpace12 = 48.0;

// Radii
const kRadiusSm = 10.0;
const kRadiusMd = 16.0;
const kRadiusLg = 20.0;
const kRadiusXl = 24.0;
const kRadiusPill = 999.0;

// ── Sunrise gradients — cool luminous surfaces ──────────────────
const kSunriseGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFE7FAFF), Color(0xFFCDEEE7)],
);
const kSunriseGradientSoft = LinearGradient(
  begin: Alignment.topCenter,
  end: Alignment.bottomCenter,
  colors: [Color(0xFFF9FDFF), kBrandWarmBg],
);
const kCopperGradient = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFF2D7D89), Color(0xFF155B6D)],
);
const kCopperGradientSoft = LinearGradient(
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
  colors: [Color(0xFFEFFFFF), Color(0xFFD3EEE9)],
);

// ── Elevation — soft, warm-tinted shadows (never pure black) ──────────────
const kShadowSoft = <BoxShadow>[
  BoxShadow(color: Color(0x12132D38), blurRadius: 16, offset: Offset(0, 5)),
];
const kShadowRaised = <BoxShadow>[
  BoxShadow(color: Color(0x1F132D38), blurRadius: 26, offset: Offset(0, 10)),
];
const kShadowGlow = <BoxShadow>[
  BoxShadow(color: Color(0x33257084), blurRadius: 24, offset: Offset(0, 8)),
];

// ── Motion — one rhythm across the whole app ──────────────────────────────
const kMotionFast = Duration(milliseconds: 150);
const kMotionBase = Duration(milliseconds: 240);
const kMotionSlow = Duration(milliseconds: 380);
const kCurveOut = Curves.easeOutCubic;
const kCurveInOut = Curves.easeInOutCubic;

class AlarmClockApp extends StatelessWidget {
  const AlarmClockApp({super.key});

  @override
  Widget build(BuildContext context) {
    final baseTheme = ThemeData(
      useMaterial3: true,
      brightness: Brightness.light,
    );

    final colorScheme = ColorScheme.fromSeed(
      seedColor: kBrandCopper,
      brightness: Brightness.light,
      primary: kBrandCopper,
      onPrimary: Colors.white,
      primaryContainer: const Color(0xFFE1F2F5),
      onPrimaryContainer: kBrandCopperDeep,
      secondary: const Color(0xFF3B5661),
      onSecondary: Colors.white,
      surface: kBrandSurface,
      surfaceContainerLowest: kBrandWarmBg,
      surfaceContainerLow: const Color(0xFFE7F0F3),
      onSurface: kBrandTextPrimary,
      onSurfaceVariant: kBrandTextSecondary,
      outline: kBrandOutline,
      outlineVariant: kBrandOutlineVariant,
      error: kSemanticError,
    );

    return MaterialApp(
      builder: (context, child) => WaterMotionScope(child: child!),
      title: '\u6218\u9a6c\u95f9\u949f',
      debugShowCheckedModeBanner: false,
      navigatorKey: alarmNavigatorKey,
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: const [Locale('zh', 'CN')],
      theme: baseTheme.copyWith(
        colorScheme: colorScheme,
        scaffoldBackgroundColor: kBrandWarmBg,
        textTheme: GoogleFonts.notoSansScTextTheme(baseTheme.textTheme)
            .copyWith(
              headlineLarge: GoogleFonts.notoSansSc(
                fontSize: 28,
                fontWeight: FontWeight.w700,
                color: kBrandTextPrimary,
              ),
              headlineMedium: GoogleFonts.notoSansSc(
                fontSize: 22,
                fontWeight: FontWeight.w600,
                color: kBrandTextPrimary,
              ),
              titleLarge: GoogleFonts.notoSansSc(
                fontSize: 18,
                fontWeight: FontWeight.w600,
                color: kBrandTextPrimary,
              ),
              titleMedium: GoogleFonts.notoSansSc(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: kBrandTextPrimary,
              ),
              bodyLarge: GoogleFonts.notoSansSc(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                color: kBrandTextPrimary,
              ),
              bodyMedium: GoogleFonts.notoSansSc(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: kBrandTextSecondary,
              ),
              bodySmall: GoogleFonts.notoSansSc(
                fontSize: 12,
                fontWeight: FontWeight.w400,
                color: kBrandTextSecondary,
              ),
            ),
        appBarTheme: AppBarTheme(
          backgroundColor: kBrandWarmBg,
          foregroundColor: kBrandTextPrimary,
          elevation: 0,
          scrolledUnderElevation: 0.5,
          centerTitle: true,
          titleTextStyle: GoogleFonts.notoSansSc(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: kBrandTextPrimary,
          ),
        ),
        cardTheme: CardThemeData(
          color: kBrandSurface,
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusLg),
          ),
          margin: EdgeInsets.zero,
        ),
        bottomNavigationBarTheme: BottomNavigationBarThemeData(
          selectedItemColor: kBrandCopperAction,
          unselectedItemColor: const Color(0xFF566F7B),
          type: BottomNavigationBarType.fixed,
          backgroundColor: kBrandSurface,
          elevation: 1,
          selectedLabelStyle: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
          unselectedLabelStyle: const TextStyle(fontSize: 11),
        ),
        elevatedButtonTheme: ElevatedButtonThemeData(
          style: ElevatedButton.styleFrom(
            backgroundColor: kBrandCopperAction,
            foregroundColor: Colors.white,
            elevation: 0,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kRadiusMd),
            ),
            textStyle: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        snackBarTheme: SnackBarThemeData(
          behavior: SnackBarBehavior.floating,
          backgroundColor: kBrandBrown,
          contentTextStyle: GoogleFonts.notoSansSc(
            fontSize: 14,
            color: Colors.white,
          ),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusMd),
          ),
          elevation: 0,
        ),
        dividerTheme: const DividerThemeData(
          color: kBrandOutlineVariant,
          thickness: 1,
          space: 1,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? Colors.white
                : kBrandSurface,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (states) => states.contains(WidgetState.selected)
                ? const Color(0xFF00AF65)
                : const Color(0x66536D83),
          ),
          trackOutlineColor: WidgetStateProperty.all(const Color(0xBBFFFFFF)),
          trackOutlineWidth: WidgetStateProperty.all(1),
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: kBrandSurfaceAlt,
          hintStyle: GoogleFonts.notoSansSc(
            fontSize: 15,
            color: kBrandTextMuted,
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: kSpace4,
            vertical: kSpace3,
          ),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(kRadiusMd),
            borderSide: BorderSide.none,
          ),
        ),
        textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
            foregroundColor: kBrandCopperAction,
            textStyle: GoogleFonts.notoSansSc(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            foregroundColor: kBrandCopperAction,
            side: const BorderSide(color: kBrandOutlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(kRadiusMd),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: kSpace4,
              vertical: kSpace3,
            ),
            textStyle: GoogleFonts.notoSansSc(
              fontSize: 14,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        dialogTheme: DialogThemeData(
          backgroundColor: kBrandSurface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(kRadiusXl),
          ),
          titleTextStyle: GoogleFonts.notoSansSc(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: kBrandTextPrimary,
          ),
          contentTextStyle: GoogleFonts.notoSansSc(
            fontSize: 14,
            color: kBrandTextSecondary,
          ),
        ),
        bottomSheetTheme: const BottomSheetThemeData(
          backgroundColor: kBrandSurface,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      routes: {
        '/alarm_ringing': (ctx) {
          final args =
              ModalRoute.of(ctx)!.settings.arguments as Map<String, dynamic>? ??
              {};
          return AlarmFullScreenScreen(
            alarmId: (args['alarmId'] as int?) ?? -1,
            label: (args['label'] as String?) ?? '\u6218\u9a6c\u95f9\u949f',
          );
        },
        '/timer_ringing': (ctx) => const TimerFullScreenScreen(),
      },
      home: const HomeScreen(),
    );
  }
}
