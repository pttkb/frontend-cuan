import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/gradient_text.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:flutter/material.dart';

class LaunchPage extends StatelessWidget {
  const LaunchPage({super.key});

  /// Gradien teks “Cuan App”: kiri terang → kanan gelap (pp lebih gelap)
  static const cuanGradient = LinearGradient(
    begin: Alignment.centerLeft,
    end: Alignment.centerRight,
    colors: [
      Color(0xFF94F0F9), // terang (kiri)
      Color(0xFF00A3A8), // medium
      Color(0xFF006E72), // paling gelap (kanan)
    ],
    stops: [0.0, 0.58, 1.0],
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tt = theme.textTheme;
    final isLight = theme.brightness == Brightness.light;

    final welcomeStyle = tt.titleLarge?.copyWith(
      color: cs.onSurface.withValues(alpha: 0.95),
      fontWeight: FontWeight.w600,
    );

    final cuanAppStyle =
        (tt.headlineMedium ??
                const TextStyle(fontSize: 28, fontWeight: FontWeight.w800))
            .copyWith(
              fontSize: 32,
              fontWeight: FontWeight.w800,
              shadows: [
                Shadow(
                  color: isLight
                      ? Colors.black.withValues(alpha: 0.12)
                      : Colors.black.withValues(alpha: 0.35),
                  offset: const Offset(0, 1),
                  blurRadius: 2,
                ),
              ],
            );

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 60),
      duration: const Duration(milliseconds: 420),
      offset: 12,
      child: child,
    );

    return Scaffold(
      body: SafeArea(
        child: Stack(
          children: [
            // A23: di HP mendatar / layar pendek isinya bisa digulir.
            LayoutBuilder(
              builder: (context, box) => SingleChildScrollView(
                child: ConstrainedBox(
                  constraints: BoxConstraints(minHeight: box.maxHeight),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 440),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 40.0,
                          vertical: 56,
                        ),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            enter(
                              Image.asset(
                                "assets/splash/logo.png",
                                height: 120,
                                errorBuilder: (_, __, ___) =>
                                    const SizedBox(height: 120),
                              ),
                            ),
                            const SizedBox(height: 36),
                            enter(
                              Text(
                                "Selamat datang di",
                                textAlign: TextAlign.center,
                                style: welcomeStyle,
                              ),
                            ),
                            const SizedBox(height: 6),
                            enter(
                              GradientText(
                                "Cuan Mobile",
                                gradient: cuanGradient,
                                style: cuanAppStyle,
                              ),
                            ),
                            const SizedBox(height: 44),
                            enter(
                              AppButton(
                                label: "Masuk",
                                fontSize: 20,
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.login,
                                ),
                              ),
                            ),
                            const SizedBox(height: 18),
                            enter(
                              Row(
                                children: [
                                  const Expanded(
                                    child: Divider(indent: 50, endIndent: 10),
                                  ),
                                  Text(
                                    "atau",
                                    style: tt.bodyMedium?.copyWith(
                                      color: cs.onSurface.withValues(
                                        alpha: 0.6,
                                      ),
                                    ),
                                  ),
                                  const Expanded(
                                    child: Divider(indent: 10, endIndent: 50),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 18),
                            enter(
                              AppButton.secondary(
                                label: "Daftar",
                                fontSize: 20,
                                onPressed: () => Navigator.pushNamed(
                                  context,
                                  AppRoutes.register,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Settings & Help
            // Positioned(
            //   left: 16,
            //   top: 16,
            //   child: IconButton(
            //     tooltip: 'Pengaturan',
            //     icon: Icon(Icons.output, color: cs.onSurface),
            //     onPressed: () async {
            //       if (SplashOverlay.isShowing) return; // cegah double tap
            //       SplashOverlay.show(context);

            //       try {
            //         // prosesmu
            //         await Future.delayed(const Duration(milliseconds: 800));
            //         // tutup overlay DULU supaya transisi route bersih
            //         SplashOverlay.hide();
            //         if (context.mounted) {
            //           Navigator.pushNamed(context, AppRoutes.paymentLauncher);
            //         }
            //       } finally {
            //         // jaga-jaga kalau masih kepasang
            //         if (SplashOverlay.isShowing) SplashOverlay.hide();
            //       }
            //     },
            //   ),
            // ),
            Positioned(
              right: 16,
              top: 16,
              child: IconButton(
                tooltip: 'Bantuan',
                icon: Icon(Icons.help_outline, color: cs.onSurface),
                onPressed: () => Navigator.pushNamed(context, AppRoutes.help),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class SplashOverlay {
  static OverlayEntry? _entry;

  static bool get isShowing => _entry != null;

  static void show(BuildContext context, {bool dismissible = false}) {
    if (_entry != null) return;

    _entry = OverlayEntry(
      builder: (_) => Stack(
        children: [
          // Blok interaksi & back button
          ModalBarrier(
            dismissible: dismissible,
            color: const Color(0xFF121212), // samakan dengan YAML
          ),
          // Konten splash
          Positioned.fill(
            child: Center(
              child: Image.asset(
                'assets/splash/logo.png',
                width: 180,
                fit: BoxFit.contain,
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context, rootOverlay: true).insert(_entry!);
  }

  static void hide() {
    _entry?.remove();
    _entry = null;
  }
}
