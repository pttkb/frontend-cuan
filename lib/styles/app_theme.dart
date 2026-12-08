// lib/styles/app_theme.dart
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_colors.dart';
import 'market_colors.dart';

/// Tema app (fondasi F5).
///
/// Skema warna dibuat dari `ColorScheme.fromSeed(brand)` supaya semua peran
/// Material 3 terisi, lalu warna merek dan permukaan netral ditimpa. Dulu
/// skema dibuat manual dengan peran yang kosong, sehingga mis.
/// `surfaceContainerHighest` sama dengan warna kartu (track progres, latar
/// chip, dan skeleton hilang) dan isian mode gelap berlatar abu terang.
class AppTheme {
  AppTheme._();

  /// Teal untuk teks kecil dan isi tombol di mode terang. #00A3A8 hanya
  /// ±3:1 di atas putih (dan putih di atasnya); ini ±5,3:1.
  static const brandOnLight = Color(0xFF00787C);

  static final ColorScheme lightScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.brand,
        brightness: Brightness.light,
      ).copyWith(
        primary: brandOnLight,
        onPrimary: AppColors.white,
        surfaceTint: brandOnLight,
        error: Colors.red.shade700,
        onError: AppColors.white,
        surface: Colors.white,
        onSurface: AppColors.font2,
        onSurfaceVariant: const Color(0xFF5F5F5F),
        surfaceDim: const Color(0xFFDEDEDE),
        surfaceBright: Colors.white,
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: const Color(0xFFF7F7F7),
        surfaceContainer: const Color(0xFFF2F2F2),
        surfaceContainerHigh: const Color(0xFFECECEC),
        surfaceContainerHighest: const Color(0xFFE3E3E3),
        outline: const Color(0xFF8A8A8A),
        outlineVariant: const Color(0xFFDADADA),
        inverseSurface: AppColors.secondary,
        onInverseSurface: const Color(0xFFF2F2F2),
        // ignore: deprecated_member_use
        background: Colors.white,
        // ignore: deprecated_member_use
        onBackground: AppColors.font2,
      );

  static final ColorScheme darkScheme =
      ColorScheme.fromSeed(
        seedColor: AppColors.brand,
        brightness: Brightness.dark,
      ).copyWith(
        primary: AppColors.brand,
        // Teks di atas isi teal: gelap (putih di atas #00A3A8 hanya ±3:1).
        onPrimary: const Color(0xFF0B1F20),
        surfaceTint: AppColors.brand,
        error: Colors.red.shade300,
        onError: AppColors.black,
        surface: AppColors.secondary, // panel/kartu
        onSurface: AppColors.font1,
        onSurfaceVariant: const Color(0xFFABABAB),
        surfaceDim: AppColors.background,
        surfaceBright: const Color(0xFF3A3A3A),
        surfaceContainerLowest: AppColors.background,
        surfaceContainerLow: const Color(0xFF1F1F1F),
        surfaceContainer: const Color(0xFF262626),
        surfaceContainerHigh: const Color(0xFF333333),
        surfaceContainerHighest: const Color(0xFF3D3D3D),
        outline: const Color(0xFF8C8C8C),
        outlineVariant: const Color(0xFF444444),
        inverseSurface: const Color(0xFFE6E6E6),
        onInverseSurface: const Color(0xFF1F1F1F),
        // ignore: deprecated_member_use
        background: AppColors.background,
        // ignore: deprecated_member_use
        onBackground: AppColors.font1,
      );

  /// Ikon status bar & navigasi sistem: gelap di tema terang, terang di
  /// tema gelap.
  static SystemUiOverlayStyle overlayFor(Brightness brightness) {
    final light = brightness == Brightness.light;
    return (light ? SystemUiOverlayStyle.dark : SystemUiOverlayStyle.light)
        .copyWith(
          statusBarColor: Colors.transparent,
          systemNavigationBarColor: Colors.transparent,
          systemNavigationBarIconBrightness: light
              ? Brightness.dark
              : Brightness.light,
          systemNavigationBarContrastEnforced: false,
        );
  }

  static ThemeData get light => _build(lightScheme, MarketColors.light);
  static ThemeData get dark => _build(darkScheme, MarketColors.dark);

  static ThemeData _build(ColorScheme cs, MarketColors market) {
    final isLight = cs.brightness == Brightness.light;
    // ignore: deprecated_member_use
    final pageBg = cs.background;

    return ThemeData(
      useMaterial3: true,
      colorScheme: cs,
      fontFamily: 'Inter',
      scaffoldBackgroundColor: pageBg,
      extensions: [market],
      textTheme: const TextTheme(
        displayLarge: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
        ),
        displayMedium: TextStyle(
          fontWeight: FontWeight.w700,
          letterSpacing: -0.25,
        ),
        headlineMedium: TextStyle(fontWeight: FontWeight.w600),
        titleLarge: TextStyle(fontWeight: FontWeight.w600),
        bodyLarge: TextStyle(fontWeight: FontWeight.w500),
        bodyMedium: TextStyle(fontWeight: FontWeight.w400),
        labelLarge: TextStyle(fontWeight: FontWeight.w600), // button
      ),
      appBarTheme: AppBarTheme(
        backgroundColor: pageBg,
        foregroundColor: cs.onSurface,
        elevation: 0,
        centerTitle: true,
        // Banyak AppBar memakai latar transparan; tanpa ini ikon status bar
        // ditebak dari warna transparan (dianggap gelap) jadi putih di mode
        // terang.
        systemOverlayStyle: overlayFor(cs.brightness),
      ),
      iconTheme: IconThemeData(color: cs.onSurface),
      listTileTheme: ListTileThemeData(
        iconColor: cs.onSurface,
        textColor: cs.onSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dividerTheme: DividerThemeData(color: cs.outlineVariant, thickness: 1),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: cs.inverseSurface,
        contentTextStyle: TextStyle(color: cs.onInverseSurface),
        actionTextColor: isLight ? const Color(0xFF4FD1D6) : brandOnLight,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: cs.surface,
        surfaceTintColor: cs.surface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: cs.primary,
        foregroundColor: cs.onPrimary,
        elevation: 2,
      ),
      // Menu bawah: CuanNavigationBar menurunkan tema ini (bukan menggantinya).
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
        indicatorColor: cs.primary.withValues(alpha: isLight ? .15 : .25),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            color: s.contains(WidgetState.selected)
                ? cs.onSurface
                : cs.onSurfaceVariant,
          ),
        ),
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => TextStyle(
            color: s.contains(WidgetState.selected)
                ? cs.onSurface
                : cs.onSurfaceVariant,
          ),
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: cs.surface,
        selectedItemColor: cs.primary,
        unselectedItemColor: cs.onSurfaceVariant,
        type: BottomNavigationBarType.fixed,
      ),
      checkboxTheme: CheckboxThemeData(
        // Hanya terisi saat dicentang; kotak kosong tampil sebagai garis.
        fillColor: WidgetStateProperty.resolveWith((s) {
          if (!s.contains(WidgetState.selected)) return Colors.transparent;
          if (s.contains(WidgetState.disabled)) {
            return cs.onSurface.withValues(alpha: .38);
          }
          if (s.contains(WidgetState.error)) return cs.error;
          return cs.primary;
        }),
        side: WidgetStateBorderSide.resolveWith((s) {
          if (s.contains(WidgetState.selected)) {
            return const BorderSide(width: 2, color: Colors.transparent);
          }
          final color = s.contains(WidgetState.disabled)
              ? cs.onSurface.withValues(alpha: .38)
              : s.contains(WidgetState.error)
              ? cs.error
              : cs.onSurfaceVariant;
          return BorderSide(width: 2, color: color);
        }),
        checkColor: WidgetStatePropertyAll(cs.onPrimary),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
      ),
      switchTheme: SwitchThemeData(
        trackColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? cs.primary.withValues(alpha: .5)
              : cs.surfaceContainerHighest,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? Colors.transparent
              : cs.outline,
        ),
        thumbColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected) ? cs.primary : cs.outline,
        ),
      ),
      radioTheme: RadioThemeData(
        fillColor: WidgetStateProperty.resolveWith(
          (s) => s.contains(WidgetState.selected)
              ? cs.primary
              : cs.onSurfaceVariant,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: cs.primary,
        // Dulu jatuh ke warna yang sama dengan latar → track tak terlihat.
        linearTrackColor: cs.surfaceContainerHighest,
        circularTrackColor: Colors.transparent,
      ),
      chipTheme: ChipThemeData(
        backgroundColor: cs.surfaceContainerHigh,
        selectedColor: cs.primary.withValues(alpha: isLight ? .14 : .24),
        side: BorderSide(color: cs.outlineVariant),
        labelStyle: TextStyle(color: cs.onSurface),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        // Dulu abu terang (#D9D9D9) juga di mode gelap, dengan teks terang.
        fillColor: cs.surfaceContainerHigh,
        hintStyle: TextStyle(color: cs.onSurfaceVariant),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 14,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: cs.primary, width: 1.5),
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: cs.primary,
          foregroundColor: cs.onPrimary,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          foregroundColor: cs.primary,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: cs.primary,
          side: BorderSide(color: cs.primary),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      ),
      cardTheme: CardThemeData(
        color: cs.surface,
        elevation: 0,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
