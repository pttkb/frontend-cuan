// payment_detail_page.dart
import 'dart:async';

import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/data/model/payment_method.dart';
import 'package:cuan_app/pages/payments/payment_status_page.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/styles/market_colors.dart';
import 'package:cuan_app/utils/currency.dart';
import 'package:cuan_app/utils/qr_export.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

/// Halaman detail pembayaran.
/// - Jika [method.group] == PaymentGroup.qris → layout QRIS. QR, nomor
///   invoice, nominal, dan batas bayar diambil dari [QrisProvider.current],
///   jadi ikut berganti saat user menekan "Buat QR baru".
/// - Selain itu → layout Bank/VA/E-Wallet (belum dipakai, lihat E24).
class PaymentDetailPage extends StatefulWidget {
  const PaymentDetailPage({
    super.key,
    required this.method,
    required this.invoiceId,
    this.amount = 100000,
    this.accountNumber, // wajib untuk Bank/VA
    this.timeLimit = const Duration(minutes: 20, seconds: 20), // Bank/VA saja
    this.planTitle = 'Membership',
    this.isJournal = false,
  });

  final PaymentMethod method;
  final String invoiceId;
  final int amount;
  final String? accountNumber;
  final Duration timeLimit;

  /// Yang dibeli: "Membership" / judul journal (tampil di atas QR dan di struk).
  final String planTitle;
  final bool isJournal; // beli satu journal, bukan membership

  @override
  State<PaymentDetailPage> createState() => _PaymentDetailPageState();
}

class _PaymentDetailPageState extends State<PaymentDetailPage>
    with WidgetsBindingObserver {
  late final DateTime _bankEndAt;
  Timer? _timer;
  bool _handledSuccess = false;
  late final QrisProvider _qrisProvider;

  /// QR yang hitung mundurnya sudah habis dan sudah dicek terakhir kali.
  String? _expiryCheckedRef;

  bool get _isQris => widget.method.group == PaymentGroup.qris;

  @override
  void initState() {
    super.initState();
    _qrisProvider = context.read<QrisProvider>();
    _bankEndAt = DateTime.now().add(widget.timeLimit);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    WidgetsBinding.instance.addObserver(this);
    // QR sudah dibuat sebelum halaman ini dibuka (startCheckout); di sini
    // hanya menampilkan dan memantau statusnya.
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Kembali dari aplikasi bank/e-wallet: langsung cek, jangan tunggu
    // polling berikutnya.
    if (state == AppLifecycleState.resumed && _isQris) {
      final q = _qrisProvider;
      if (q.current != null && !q.paid && !q.expired) q.refreshOnce();
    }
  }

  /// Sisa waktu QR; null kalau backend tidak mengirim batas bayar.
  Duration? get _remain {
    final end = _isQris ? _qrisProvider.current?.expiresAt : _bankEndAt;
    if (end == null) return null;
    final left = end.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  void _tick() {
    if (!mounted) return;
    setState(() {});
    final q = _qrisProvider;
    final ref = q.current?.partnerRefNo;
    if (_isQris &&
        _remain == Duration.zero &&
        ref != null &&
        _expiryCheckedRef != ref) {
      _expiryCheckedRef = ref;
      q.expireIfUnpaid();
    }
  }

  Future<void> _handlePaid() async {
    if (_handledSuccess || !mounted) return;
    _handledSuccess = true;

    final q = context.read<QrisProvider>();
    await q.stopPolling();
    final cur = q.current;

    if (!mounted) return;
    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => PaymentStatusPage(
          receipt: PaymentReceipt(
            amount: _amount(q),
            methodLabel: widget.method.label,
            status: PaymentState.success,
            transTime: DateTime.now(),
            planTitle: widget.planTitle,
            itemLabel: widget.isJournal ? 'Journal' : 'Paket',
            invoiceNumber: cur?.invoiceNumber,
            orderId: cur?.invoiceId ?? widget.invoiceId,
          ),
          subtitleOverride: widget.isJournal
              ? 'Journal sudah bisa dibaca.'
              : null,
        ),
      ),
    );
    if (!mounted) return;
    Navigator.pop(context, result ?? true);
  }

  int _amount(QrisProvider q) {
    final a = double.tryParse(q.current?.amount ?? '');
    return a == null ? widget.amount : a.round();
  }

  Future<void> _checkPaid() async {
    final q = context.read<QrisProvider>();
    final r = await q.refreshOnce();
    if (!mounted) return;
    final msg = switch (r) {
      QrisCheckResult.pending =>
        'Pembayaran belum terdeteksi. Kami cek otomatis tiap 5 detik.',
      QrisCheckResult.failed =>
        'Status belum bisa dicek. Periksa koneksi; kami coba lagi otomatis.',
      _ => null, // berhasil / kedaluwarsa: tampil di halaman
    };
    if (msg == null) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    // Halaman ditutup: jangan biarkan cek status QRIS jalan terus di background.
    _qrisProvider.stopPolling();
    super.dispose();
  }

  static String _two(int v) => v.toString().padLeft(2, '0');

  static String _fmtRemain(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60);
    final s = d.inSeconds.remainder(60);
    if (h > 0) return '${_two(h)}:${_two(m)}:${_two(s)}';
    return '${_two(m)}:${_two(s)}';
  }

  void _copy(String text, String done) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final q = context.watch<QrisProvider>();
    final remain = _remain;

    if (_isQris && q.paid && !_handledSuccess) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _handlePaid());
    }

    // QR masih menunggu dibayar: tanya dulu sebelum keluar, supaya user yang
    // sudah transfer tidak menutup halaman sebelum status berhasil muncul.
    final confirmLeave =
        _isQris &&
        q.current != null &&
        !q.paid &&
        !q.expired &&
        remain != Duration.zero;

    return PopScope(
      canPop: !confirmLeave,
      onPopInvokedWithResult: (bool didPop, Object? result) async {
        if (didPop) return;
        final leave = await _confirmLeave(remain);
        if (leave && mounted) Navigator.of(this.context).pop();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          title: Text(_isQris ? 'Bayar dengan QRIS' : widget.method.label),
          centerTitle: false,
        ),
        body: ListView(
          // + inset bawah: app digambar edge-to-edge (Android 15+), tanpa ini konten paling
          // bawah ketutup navigation bar HP. Sama seperti payment_status_page.dart.
          padding: EdgeInsets.fromLTRB(
            16,
            12,
            16,
            20 + MediaQuery.paddingOf(context).bottom,
          ),
          children: [
            if (_isQris)
              _QrisSection(
                planTitle: widget.planTitle,
                amountText: formatRupiah(_amount(q)),
                remain: remain,
                remainText: remain == null ? null : _fmtRemain(remain),
                onCheck: _checkPaid,
                onCopyInvoice: (n) => _copy(n, 'Nomor invoice disalin'),
              )
            else
              _BankSection(
                amountText: formatRupiah(widget.amount),
                remainText: _fmtRemain(remain ?? Duration.zero),
                accountNumber: widget.accountNumber ?? '0000000000',
                onCopy: (n) => _copy(n, 'Disalin ke papan klip'),
                onPayNow: () {
                  // TODO: cek invoice ke server
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<bool> _confirmLeave(Duration? remain) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Keluar dari pembayaran?'),
        content: Text(
          '${remain == null ? 'QR masih berlaku.' : 'QR masih berlaku ${_fmtRemain(remain)} lagi.'} '
          'Kalau kamu sudah membayar, tunggu di halaman ini sampai status '
          'berhasil muncul.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Keluar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Tetap di sini'),
          ),
        ],
      ),
    );
    return ok == true;
  }
}

/* ================= QRIS ================= */

class _QrisSection extends StatelessWidget {
  const _QrisSection({
    required this.planTitle,
    required this.amountText,
    required this.remain,
    required this.remainText,
    required this.onCheck,
    required this.onCopyInvoice,
  });

  final String planTitle;
  final String amountText;
  final Duration? remain;
  final String? remainText;
  final VoidCallback onCheck;
  final ValueChanged<String> onCopyInvoice;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final q = context.watch<QrisProvider>();
    final cur = q.current;
    final invoice = cur?.invoiceNumber ?? '';
    final expiresAt = cur?.expiresAt;
    final reduce = MediaQuery.disableAnimationsOf(context);

    Widget enter(int i, Widget child) => StaggerIn(
      index: i,
      step: const Duration(milliseconds: 50),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    // Isi kotak QR: memuat / QR / kedaluwarsa / gagal, berganti halus.
    final Widget qrChild;
    if (q.loading) {
      qrChild = const Center(
        key: ValueKey('loading'),
        child: CuanSpinner(size: 40),
      );
    } else if (q.expired) {
      qrChild = _QrMessage(
        key: const ValueKey('expired'),
        icon: Icons.timer_off_outlined,
        title: 'QR kedaluwarsa',
        body: 'Buat QR baru untuk melanjutkan pembayaran.',
        action: 'Buat QR baru',
        onAction: q.renew,
      );
    } else if (q.error != null || cur == null || cur.qrContent.isEmpty) {
      qrChild = _QrMessage(
        key: const ValueKey('error'),
        icon: Icons.error_outline_rounded,
        title: 'QR belum tersedia',
        body: q.error ?? 'Coba buat ulang QR-nya.',
        action: 'Coba lagi',
        onAction: q.renew,
      );
    } else {
      qrChild = Center(
        key: ValueKey('qr ${cur.partnerRefNo}'),
        child: Semantics(
          label: 'Kode QRIS untuk dibayar',
          image: true,
          child: QrImageView(
            data: cur.qrContent,
            version: QrVersions.auto,
            size: 208,
            backgroundColor: Colors.white,
            eyeStyle: const QrEyeStyle(
              eyeShape: QrEyeShape.square,
              color: Colors.black,
            ),
            dataModuleStyle: const QrDataModuleStyle(
              dataModuleShape: QrDataModuleShape.square,
              color: Colors.black,
            ),
          ),
        ),
      );
    }

    final active = cur != null && !q.loading && !q.expired && q.error == null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Ringkasan: apa yang dibayar, nomornya, dan nominalnya.
        enter(
          0,
          Container(
            padding: const EdgeInsets.fromLTRB(14, 12, 4, 12),
            decoration: BoxDecoration(
              color: cs.surfaceContainerLow,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: cs.outlineVariant),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        planTitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      AnimatedSwitcher(
                        duration: reduce
                            ? Duration.zero
                            : const Duration(milliseconds: 220),
                        child: Text(
                          invoice.isEmpty ? ' ' : invoice,
                          key: ValueKey(invoice),
                          style: t.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        amountText,
                        style: t.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                if (invoice.isNotEmpty)
                  IconButton(
                    tooltip: 'Salin nomor invoice',
                    icon: const Icon(Icons.copy_rounded, size: 20),
                    onPressed: () => onCopyInvoice(invoice),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),

        // QR + batas bayar.
        enter(
          1,
          Column(
            children: [
              Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: AnimatedSwitcher(
                  duration: reduce
                      ? Duration.zero
                      : const Duration(milliseconds: 320),
                  switchInCurve: Curves.easeOutCubic,
                  switchOutCurve: Curves.easeIn,
                  transitionBuilder: (child, a) => FadeTransition(
                    opacity: a,
                    child: ScaleTransition(
                      scale: Tween(begin: .92, end: 1.0).animate(a),
                      child: child,
                    ),
                  ),
                  child: qrChild,
                ),
              ),
              const SizedBox(height: 10),
              AnimatedSize(
                duration: reduce
                    ? Duration.zero
                    : const Duration(milliseconds: 200),
                child: (active && expiresAt != null && remainText != null)
                    ? Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text:
                                  'Bayar sebelum ${formatWibClock(expiresAt)}',
                            ),
                            const TextSpan(text: '  ·  sisa '),
                            TextSpan(
                              text: remainText,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color:
                                    (remain ?? Duration.zero) <
                                        const Duration(minutes: 2)
                                    ? cs.error
                                    : null,
                              ),
                            ),
                          ],
                        ),
                        textAlign: TextAlign.center,
                        style: t.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      )
                    : const SizedBox(width: double.infinity),
              ),
            ],
          ),
        ),
        // Simpan / Bagikan: untuk membayar dari HP yang sama.
        AnimatedSize(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 200),
          child: active
              ? Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: enter(
                    2,
                    _QrActions(
                      data: cur.qrContent,
                      title: planTitle,
                      amount: amountText,
                      invoice: invoice,
                      until: expiresAt == null
                          ? null
                          : 'Bayar sebelum ${formatWibClock(expiresAt)}',
                    ),
                  ),
                )
              : const SizedBox(width: double.infinity),
        ),
        const SizedBox(height: 16),

        enter(2, _StatusPill(status: q.status, hidden: !active && !q.expired)),
        const SizedBox(height: 16),

        enter(
          3,
          AppButton(
            label: 'Saya sudah bayar',
            loading: q.checking,
            loadingLabel: 'Mengecek pembayaran…',
            onPressed: active ? onCheck : null,
          ),
        ),
        const SizedBox(height: 24),

        enter(4, const _HowToPay()),
      ],
    );
  }
}

/// Pesan di dalam kotak QR (latar selalu putih) dengan satu tombol.
class _QrMessage extends StatelessWidget {
  const _QrMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.body,
    required this.action,
    required this.onAction,
  });

  final IconData icon;
  final String title;
  final String body;
  final String action;
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    // Kotak QR selalu putih, jadi warnanya tetap (tidak ikut mode gelap).
    const ink = Color(0xFF1F1F1F);
    // Mengecil sendiri kalau tidak muat (huruf HP besar), tidak meluap.
    return Padding(
      padding: const EdgeInsets.all(14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: SizedBox(
          width: 212,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 40, color: const Color(0xFF5F5F5F)),
              const SizedBox(height: 8),
              Text(
                title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  color: ink,
                  fontWeight: FontWeight.w800,
                  fontSize: 16,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                body,
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(color: Color(0xFF4A4A4A), fontSize: 13),
              ),
              const SizedBox(height: 12),
              Theme(
                data: Theme.of(context).copyWith(
                  colorScheme: Theme.of(context).colorScheme.copyWith(
                    primary: const Color(0xFF00787C),
                    onPrimary: Colors.white,
                  ),
                ),
                child: AppButton(
                  label: action,
                  height: 40,
                  fontSize: 14,
                  expand: false,
                  icon: Icons.refresh_rounded,
                  onPressed: onAction,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Tombol "Simpan QR" dan "Bagikan": gambar QR besar berlatar putih plus
/// nominal, invoice, dan batas bayar.
class _QrActions extends StatefulWidget {
  const _QrActions({
    required this.data,
    required this.title,
    required this.amount,
    required this.invoice,
    required this.until,
  });

  final String data;
  final String title;
  final String amount;
  final String invoice;
  final String? until;

  @override
  State<_QrActions> createState() => _QrActionsState();
}

class _QrActionsState extends State<_QrActions> {
  bool _saving = false;
  bool _sharing = false;

  String get _name =>
      widget.invoice.isEmpty ? 'QRIS-Cuan' : 'QRIS-${widget.invoice}';

  Future<Uint8List> _png() => QrExport.render(
    data: widget.data,
    title: widget.title,
    amount: widget.amount,
    invoice: widget.invoice,
    until: widget.until,
  );

  void _snack(String msg, {SnackBarAction? action}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg), action: action));
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    QrSaveResult r;
    try {
      r = await QrExport.save(await _png(), _name);
    } catch (_) {
      r = QrSaveResult.failed;
    }
    if (!mounted) return;
    setState(() => _saving = false);
    switch (r) {
      case QrSaveResult.saved:
        HapticFeedback.lightImpact();
        _snack(
          'QR tersimpan di galeri. Unggah di aplikasi bank atau e-wallet.',
          action: SnackBarAction(
            label: 'Lihat',
            onPressed: () => QrExport.openGallery(),
          ),
        );
      case QrSaveResult.permissionDenied:
        _snack(
          'Izin galeri ditolak. Izinkan di Pengaturan HP, atau pakai Bagikan.',
        );
      case QrSaveResult.failed:
        _snack('QR gagal disimpan. Coba Bagikan atau ambil tangkapan layar.');
    }
  }

  Future<void> _share() async {
    if (_sharing) return;
    setState(() => _sharing = true);
    try {
      await QrExport.share(
        await _png(),
        _name,
        [
          'QRIS ${widget.title} ${widget.amount}',
          if (widget.invoice.isNotEmpty) widget.invoice,
          ?widget.until,
        ].join(' · '),
      );
    } catch (_) {
      _snack('QR gagal dibagikan. Coba Simpan QR atau ambil tangkapan layar.');
    } finally {
      if (mounted) setState(() => _sharing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget button(String label, IconData icon, bool busy, VoidCallback onTap) =>
        Expanded(
          child: OutlinedButton.icon(
            onPressed: busy ? null : onTap,
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(48),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            icon: busy
                ? const CuanSpinner.inline(size: 16)
                : Icon(icon, size: 20),
            label: Text(label),
          ),
        );

    return Row(
      children: [
        button('Simpan QR', Icons.download_rounded, _saving, _save),
        const SizedBox(width: 12),
        button('Bagikan', Icons.share_rounded, _sharing, _share),
      ],
    );
  }
}

/// Status pembayaran: warna dan ikon per status, berganti halus.
class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status, this.hidden = false});

  final QrisStatus status;
  final bool hidden;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final market = MarketColors.of(context);
    final dark = Theme.of(context).brightness == Brightness.dark;
    final reduce = MediaQuery.disableAnimationsOf(context);
    if (hidden) return const SizedBox.shrink();

    final amber = dark ? const Color(0xFFFFB74D) : const Color(0xFF8A5300);
    final (Color color, Widget lead, String text) = switch (status) {
      QrisStatus.pending => (
        amber,
        const CuanSpinner.inline(size: 16),
        'Menunggu pembayaran · dicek otomatis',
      ),
      QrisStatus.unknown => (
        cs.onSurfaceVariant,
        Icon(Icons.sync_problem_rounded, size: 18, color: cs.onSurfaceVariant),
        'Status belum bisa dicek, kami coba lagi otomatis',
      ),
      QrisStatus.paid => (
        market.up,
        Icon(Icons.check_circle_rounded, size: 18, color: market.up),
        'Pembayaran berhasil',
      ),
      QrisStatus.expired => (
        cs.error,
        Icon(Icons.timer_off_outlined, size: 18, color: cs.error),
        'QR kedaluwarsa',
      ),
    };

    return Semantics(
      liveRegion: true,
      label: 'Status pembayaran: $text',
      child: AnimatedContainer(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: color.withValues(alpha: .12),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: .35)),
        ),
        child: ExcludeSemantics(
          child: AnimatedSwitcher(
            duration: reduce
                ? Duration.zero
                : const Duration(milliseconds: 220),
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.centerLeft,
              children: [...previous, ?current],
            ),
            child: Row(
              key: ValueKey(status),
              children: [
                SizedBox(width: 20, child: Center(child: lead)),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    text,
                    style: t.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Cara bayar: dari HP lain (pindai) dan dari HP yang sama (tangkapan layar).
class _HowToPay extends StatelessWidget {
  const _HowToPay();

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Cara bayar',
          style: t.titleMedium?.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 10),
        Text(
          'Dari HP lain',
          style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const _Bullet('Buka aplikasi bank atau e-wallet yang mendukung QRIS.'),
        const _Bullet('Pindai QR di atas, periksa nominal, lalu bayar.'),
        const SizedBox(height: 10),
        Text(
          'Dari HP ini',
          style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        const _Bullet('Tekan "Simpan QR" (atau ambil tangkapan layar).'),
        const _Bullet(
          'Di aplikasi bank atau e-wallet, pilih pindai QRIS lalu unggah '
          'gambar QR dari galeri.',
        ),
        const _Bullet('Kembali ke sini: status akan diperbarui otomatis.'),
      ],
    );
  }
}

class _Bullet extends StatelessWidget {
  const _Bullet(this.text);
  final String text;
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 5,
            height: 5,
            margin: const EdgeInsets.only(top: 8, right: 10),
            decoration: BoxDecoration(
              color: cs.onSurfaceVariant,
              shape: BoxShape.circle,
            ),
          ),
          Expanded(child: Text(text, style: t.bodyMedium)),
        ],
      ),
    );
  }
}

/* ================= BANK / VA / E-WALLET ================= */

class _BankSection extends StatelessWidget {
  const _BankSection({
    required this.amountText,
    required this.remainText,
    required this.accountNumber,
    required this.onCopy,
    required this.onPayNow,
  });

  final String amountText;
  final String remainText;
  final String accountNumber;
  final void Function(String) onCopy;
  final VoidCallback onPayNow;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    Widget label(String s) => Text(
      s,
      style: t.bodySmall?.copyWith(color: cs.onSurface.withOpacity(.75)),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Baris "Bayar Sebelum" + timer
        Row(
          children: [
            Expanded(child: label('Bayar Sebelum')),
            Text(
              remainText,
              style: t.bodyMedium?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),

        label('No Rekening'),
        const SizedBox(height: 6),
        _FieldShell(
          child: Row(
            children: [
              Expanded(
                child: Text(
                  accountNumber,
                  style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.copy),
                tooltip: 'Salin',
                onPressed: () => onCopy(accountNumber),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),

        label('Total yang harus dibayar'),
        const SizedBox(height: 6),
        _FieldShell(
          child: Text(
            amountText,
            style: t.bodyLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        const SizedBox(height: 14),

        label('Status Pembayaran'),
        const SizedBox(height: 6),
        const _StatusPill(status: QrisStatus.pending),
        const SizedBox(height: 18),

        SizedBox(
          height: 52,
          child: FilledButton(
            onPressed: onPayNow,
            style: FilledButton.styleFrom(
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
            child: const Text('Bayar Sekarang'),
          ),
        ),
      ],
    );
  }
}

/* ================= Small Reusable ================= */

class _FieldShell extends StatelessWidget {
  const _FieldShell({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 12),
      alignment: Alignment.centerLeft,
      decoration: BoxDecoration(
        color: cs.surfaceVariant.withOpacity(.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: cs.outline.withOpacity(.25)),
      ),
      child: child,
    );
  }
}
