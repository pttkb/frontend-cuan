import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/success_check.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/currency.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

enum PaymentState { success, pending, failed }

class PaymentReceipt {
  const PaymentReceipt({
    required this.amount,
    required this.methodLabel, // e.g. QRIS
    required this.status, // success / pending / failed
    required this.transTime, // waktu transaksi (ditampilkan dalam WIB)
    required this.planTitle, // nama yang dibeli: paket membership / judul journal
    this.itemLabel = 'Membership', // label baris planTitle di struk
    this.accountNumber, // tampil hanya untuk Bank/VA
    this.invoiceNumber, // "INV-…", sama dengan nomor di email invoice
    this.orderId, // cadangan kalau invoiceNumber kosong
  });

  final int amount;
  final String methodLabel;
  final PaymentState status;
  final DateTime transTime;
  final String planTitle;
  final String itemLabel;
  final String? accountNumber;
  final String? invoiceNumber;
  final String? orderId;
}

/// Struk pembayaran. Saat berhasil: centang tergambar, getar halus, lalu
/// judul dan struk muncul berurutan.
class PaymentStatusPage extends StatefulWidget {
  const PaymentStatusPage({
    super.key,
    required this.receipt,
    this.onDone, // tekan "Selesai"
    this.titleOverride,
    this.subtitleOverride,
    this.primaryButtonLabel,
  });

  final PaymentReceipt receipt;
  final VoidCallback? onDone;

  final String? titleOverride;
  final String? subtitleOverride;
  final String? primaryButtonLabel;

  @override
  State<PaymentStatusPage> createState() => _PaymentStatusPageState();
}

class _PaymentStatusPageState extends State<PaymentStatusPage> {
  @override
  void initState() {
    super.initState();
    if (widget.receipt.status == PaymentState.success) {
      HapticFeedback.mediumImpact();
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final market = MarketColors.of(context);
    final receipt = widget.receipt;
    final status = receipt.status;
    final isSuccess = status == PaymentState.success;

    final (titleDefault, subtitleDefault) = switch (status) {
      PaymentState.success => (
        'Pembayaran Berhasil',
        'Akses premium kamu sudah aktif.',
      ),
      PaymentState.pending => (
        'Menunggu Pembayaran',
        'Selesaikan pembayaran sebelum batas waktu.',
      ),
      PaymentState.failed => (
        'Pembayaran Gagal',
        'Pembayaran gagal atau kedaluwarsa. Silakan ulangi pembayaran.',
      ),
    };
    final dark = Theme.of(context).brightness == Brightness.dark;
    final color = switch (status) {
      PaymentState.success => market.up,
      PaymentState.pending =>
        dark ? const Color(0xFFFFB74D) : const Color(0xFF8A5300),
      PaymentState.failed => cs.error,
    };

    // Teks dan struk menyusul centang (yang tergambar ±900 ms).
    Widget enter(int i, Widget child) => StaggerIn(
      index: i,
      step: const Duration(milliseconds: 70),
      duration: const Duration(milliseconds: 360),
      offset: 12,
      child: child,
    );

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Status Pembayaran'),
        centerTitle: false,
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          16 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          Center(
            child: isSuccess
                ? SuccessCheck(
                    color: color,
                    // Di mode gelap hijau terang: centang gelap supaya kontras.
                    checkColor: dark ? const Color(0xFF0B1F20) : Colors.white,
                  )
                : enter(
                    0,
                    SizedBox(
                      width: 144,
                      height: 144,
                      child: Icon(
                        status == PaymentState.pending
                            ? Icons.schedule_rounded
                            : Icons.cancel_rounded,
                        size: 96,
                        color: color,
                      ),
                    ),
                  ),
          ),
          enter(
            3,
            Text(
              widget.titleOverride ?? titleDefault,
              textAlign: TextAlign.center,
              style: t.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(height: 6),
          enter(
            4,
            Text(
              widget.subtitleOverride ?? subtitleDefault,
              textAlign: TextAlign.center,
              style: t.bodyMedium?.copyWith(color: cs.onSurfaceVariant),
            ),
          ),
          const SizedBox(height: 20),
          enter(5, _ReceiptCard(receipt: receipt, statusColor: color)),
          const SizedBox(height: 20),
          enter(
            6,
            AppButton(
              label:
                  widget.primaryButtonLabel ??
                  (isSuccess ? 'Selesai' : 'Coba Lagi'),
              onPressed:
                  widget.onDone ?? () => Navigator.pop(context, isSuccess),
            ),
          ),
          const SizedBox(height: 8),
          enter(
            7,
            Center(
              child: TextButton.icon(
                onPressed: () => Navigator.pushNamed(context, AppRoutes.help),
                icon: const Icon(Icons.help_outline_rounded, size: 18),
                label: const Text('Butuh bantuan?'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/* ====================== UI bits ====================== */

class _ReceiptCard extends StatelessWidget {
  const _ReceiptCard({required this.receipt, required this.statusColor});

  final PaymentReceipt receipt;
  final Color statusColor;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final number = (receipt.invoiceNumber?.isNotEmpty == true)
        ? receipt.invoiceNumber
        : receipt.orderId;

    Widget row(String label, Widget value) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 10),
        // Label memakai lebar alaminya (maks 45% baris), nilai mengambil
        // sisanya dan turun baris kalau kepanjangan.
        child: LayoutBuilder(
          builder: (context, constraints) => Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: constraints.maxWidth * .45,
                ),
                child: Text(
                  label,
                  style: t.bodyMedium?.copyWith(
                    color: cs.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Align(alignment: Alignment.centerRight, child: value),
              ),
            ],
          ),
        ),
      );
    }

    Widget valueText(String s, {bool bold = true}) => Text(
      s,
      textAlign: TextAlign.right,
      style: t.bodyMedium?.copyWith(
        fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
      ),
    );

    final statusLabel = switch (receipt.status) {
      PaymentState.success => 'Berhasil',
      PaymentState.pending => 'Menunggu',
      PaymentState.failed => 'Gagal',
    };

    return Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 6, 6),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: Column(
              children: [
                row('Total', valueText(formatRupiah(receipt.amount))),
                row(
                  'Status',
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: .14),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      statusLabel,
                      style: t.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: statusColor,
                      ),
                    ),
                  ),
                ),
                row(receipt.itemLabel, valueText(receipt.planTitle)),
                row('Metode', valueText(receipt.methodLabel)),
                if (receipt.accountNumber != null)
                  row('No. Rekening', valueText(receipt.accountNumber!)),
                row(
                  'Waktu',
                  valueText(formatWibDateTime(receipt.transTime), bold: false),
                ),
              ],
            ),
          ),
          if (number != null && number.isNotEmpty)
            row(
              'No. Invoice',
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(child: valueText(number, bold: false)),
                  IconButton(
                    tooltip: 'Salin nomor invoice',
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: number));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Nomor invoice disalin')),
                      );
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
