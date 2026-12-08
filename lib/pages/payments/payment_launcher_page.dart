import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/config/app_config.dart';
import 'package:cuan_app/data/model/payment_method.dart';
import 'package:cuan_app/pages/payments/payment_detail_page.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Membuat invoice + QRIS membership lalu membuka halaman QRIS.
///
/// Kalau gagal (mis. gateway timeout), pesan dan tombol "Coba lagi" tampil
/// di sini. Dulu user langsung dilempar mundur dua layar dan harus mencentang
/// persetujuan lagi.
class PaymentLauncherPage extends StatefulWidget {
  const PaymentLauncherPage({super.key});

  @override
  State<PaymentLauncherPage> createState() => _PaymentLauncherPageState();
}

class _PaymentLauncherPageState extends State<PaymentLauncherPage> {
  static const _method = PaymentMethod(
    id: 'qris',
    label: 'QRIS',
    logoAsset: 'assets/payments/qris.png',
    group: PaymentGroup.qris,
  );

  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _start();
    });
  }

  Future<void> _start() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    final q = context.read<QrisProvider>();
    await q.startCheckout(packageCode: AppConfig.membershipPackageCode);
    if (!mounted) return;

    final cur = q.current;
    if (cur == null) {
      setState(() {
        _loading = false;
        _error = q.error ?? 'Gagal menyiapkan pembayaran. Coba lagi.';
      });
      return;
    }

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentDetailPage(
          method: _method,
          amount: (double.tryParse(cur.amount) ?? 0).round(),
          invoiceId: cur.invoiceId,
          planTitle: 'Membership',
        ),
      ),
    );

    if (!mounted) return;
    Navigator.pop(context, result ?? false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final reduce = MediaQuery.disableAnimationsOf(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Menyiapkan Pembayaran')),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: AnimatedSwitcher(
              duration: reduce
                  ? Duration.zero
                  : const Duration(milliseconds: 260),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              child: _loading
                  ? Column(
                      key: const ValueKey('loading'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CuanSpinner(size: 44),
                        const SizedBox(height: 16),
                        Text('Menyiapkan QRIS…', style: t.bodyLarge),
                        const SizedBox(height: 4),
                        Text(
                          'Biasanya beberapa detik.',
                          style: t.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    )
                  : Column(
                      key: const ValueKey('error'),
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.error_outline_rounded,
                          size: 56,
                          color: cs.error,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Pembayaran belum bisa disiapkan',
                          textAlign: TextAlign.center,
                          style: t.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _error ?? '',
                          textAlign: TextAlign.center,
                          style: t.bodyMedium?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                        const SizedBox(height: 20),
                        AppButton(
                          label: 'Coba lagi',
                          icon: Icons.refresh_rounded,
                          onPressed: _start,
                        ),
                        const SizedBox(height: 8),
                        AppButton.secondary(
                          label: 'Kembali',
                          onPressed: () => Navigator.pop(context, false),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
