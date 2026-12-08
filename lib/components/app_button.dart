import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/styles/app_gradients.dart';
import 'package:flutter/material.dart';

enum AppButtonVariant { primary, secondary, destructive }

/// Satu-satunya tombol aksi berbentuk pil di app (fondasi F6). Menggantikan
/// `GradientButton`, `GradientBorderButton`, dan `PrimaryGradientButton`.
///
/// - [AppButton] (primary): isi gradien teal, teks putih, di mode terang
///   maupun gelap (dulu di mode gelap tampil seperti tombol sekunder).
/// - [AppButton.secondary]: tepi gradien teal, isi warna permukaan.
/// - [AppButton.destructive]: isi warna `error`, untuk keluar/hapus.
///
/// [loading] true: spinner + [loadingLabel], tekan diabaikan (tidak bisa
/// terkirim dua kali), warna tetap seperti aktif. [onPressed] null: tampilan
/// nonaktif yang tetap terbaca di kedua mode.
///
/// Tinggi minimal 48 dp. Ripple terlihat karena gradien digambar dengan
/// [Ink] di bawah [InkWell] (dulu gradien menutupi ripple).
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.icon,
    this.height = 52,
    this.fontSize = 16,
    this.expand = true,
  }) : variant = AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.icon,
    this.height = 52,
    this.fontSize = 16,
    this.expand = true,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.loading = false,
    this.loadingLabel,
    this.icon,
    this.height = 52,
    this.fontSize = 16,
    this.expand = true,
  }) : variant = AppButtonVariant.destructive;

  final String label;
  final VoidCallback? onPressed;
  final bool loading;

  /// Teks selama [loading], mis. "Memeriksa…". Kosong: [label] tetap tampil.
  final String? loadingLabel;
  final IconData? icon;
  final double height;
  final double fontSize;

  /// true: selebar induk. false: selebar isinya (+ padding).
  final bool expand;
  final AppButtonVariant variant;

  static const minHeight = 48.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLight = theme.brightness == Brightness.light;
    final enabled = onPressed != null;
    final active = enabled || loading; // loading tetap berwarna aktif
    final h = height < minHeight ? minHeight : height;
    final radius = BorderRadius.circular(h / 2);

    final Color fg;
    final Decoration outer;
    List<BoxShadow>? shadow;
    Decoration? inner; // isi tombol sekunder (di dalam tepi gradien)
    if (!active) {
      fg = cs.onSurface.withValues(alpha: isLight ? .55 : .6);
      outer = BoxDecoration(
        color: cs.onSurface.withValues(alpha: isLight ? .10 : .14),
        borderRadius: radius,
      );
    } else {
      shadow = [
        BoxShadow(
          color: Colors.black.withValues(alpha: isLight ? .12 : .25),
          blurRadius: 14,
          offset: const Offset(0, 8),
        ),
      ];
      switch (variant) {
        case AppButtonVariant.primary:
          fg = Colors.white;
          outer = BoxDecoration(
            gradient: AppGradients.brand,
            borderRadius: radius,
          );
        case AppButtonVariant.secondary:
          fg = cs.onSurface;
          outer = BoxDecoration(
            gradient: AppGradients.brandBorder,
            borderRadius: radius,
          );
          inner = BoxDecoration(
            gradient: isLight
                ? AppGradients.surfaceLight
                : AppGradients.surfaceDark,
            borderRadius: BorderRadius.circular(h / 2 - 1.5),
          );
        case AppButtonVariant.destructive:
          fg = cs.onError;
          outer = BoxDecoration(color: cs.error, borderRadius: radius);
      }
    }

    final text = loading && loadingLabel != null ? loadingLabel! : label;
    final style = theme.textTheme.labelLarge?.copyWith(
      color: fg,
      fontWeight: FontWeight.w700,
      fontSize: fontSize,
    );

    final Widget lead = loading
        ? CuanSpinner.inline(key: const ValueKey('spin'), color: fg)
        : icon != null
        ? Icon(icon, key: ValueKey(icon), size: fontSize + 4, color: fg)
        : const SizedBox.shrink(key: ValueKey('none'));
    final showLead = loading || icon != null;

    Widget content = Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          AnimatedSize(
            duration: const Duration(milliseconds: 180),
            curve: Curves.easeOutCubic,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 180),
              child: showLead
                  ? Padding(
                      key: lead.key,
                      padding: const EdgeInsets.only(right: 10),
                      child: lead,
                    )
                  : lead,
            ),
          ),
          Flexible(
            child: Text(
              text,
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
        ],
      ),
    );

    if (inner != null) {
      content = Padding(
        padding: const EdgeInsets.all(1.5),
        child: Ink(
          decoration: inner,
          child: Center(child: content),
        ),
      );
    } else {
      content = Center(child: content);
    }

    // Bayangan di luar Material: kalau di dalam Ink, bayangan terpotong
    // kotak Material dan tampak bersudut tajam di belakang pil.
    final button = DecoratedBox(
      decoration: BoxDecoration(borderRadius: radius, boxShadow: shadow),
      child: Material(
        type: MaterialType.transparency,
        child: Ink(
          height: h,
          decoration: outer,
          child: InkWell(
            borderRadius: radius,
            // Selama loading tekan diabaikan, tapi tombol tidak tampil nonaktif.
            onTap: loading ? null : onPressed,
            splashColor: fg.withValues(alpha: .18),
            highlightColor: fg.withValues(alpha: .08),
            child: ExcludeSemantics(child: content),
          ),
        ),
      ),
    );

    return Semantics(
      container: true,
      button: true,
      enabled: enabled && !loading,
      label: loading ? '$text, sedang diproses' : label,
      child: expand
          ? SizedBox(width: double.infinity, child: button)
          : IntrinsicWidth(child: button),
    );
  }
}
