import 'package:cuan_app/utils/wib_time.dart';
import 'package:cuan_app/components/html_content.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/journal_cover.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// pages
import 'package:cuan_app/pages/payments/payment_detail_page.dart';
import 'package:cuan_app/pages/payments/premium_agreement_page.dart';
import 'package:cuan_app/pages/screen/research_page.dart' show ResearchItem;

// payments
import 'package:cuan_app/data/model/payment_method.dart';

// provider & models
import 'package:cuan_app/providers/journals_provider.dart';
import 'package:cuan_app/data/services/journals_service.dart' show JournalPaywalled;

class ResearchContentPage extends StatefulWidget {
  const ResearchContentPage({
    super.key,
    required this.item,
    required this.index, // 1-based
    required this.total,
    this.content, // boleh diisi kalau sudah ada dari caller
    this.isSubscriber = false, // fallback hint; final akses tetap dari API
    this.previewRatio = 0.35, // 35% terlihat
    this.heroTag, // tag Hero cover dari kartu di halaman Journal
  });

  final ResearchItem item;
  final int index;
  final int total;
  final String? content;
  final bool isSubscriber;
  final double previewRatio;
  final String? heroTag;

  @override
  State<ResearchContentPage> createState() => _ResearchContentPageState();
}

class _ResearchContentPageState extends State<ResearchContentPage> {
  int? _selectedPlan;

  bool _loading = true;
  String? _err;
  String? _content; // isi markdown
  bool?
  _locked; // null = belum diketahui; true=premium terkunci, false=akses penuh
  int? _priceIdr; // harga unlock dari API (402); null = cuma bisa lewat membership

  // dummy plans
  late final List<_Plan> _plans = [
    _Plan(title: 'New', amount: 15000, tag: 'New'),
    _Plan(title: 'Good Deals', amount: 29000, tag: 'Good Deals'),
    _Plan(title: 'Good Deals', amount: 59000, tag: 'Good Deals'),
    _Plan(title: 'Recommended', amount: 99000, tag: 'Recommended'),
    _Plan(
      title: 'Best Value',
      amount: 149000,
      tag: 'Best Value',
      highlight: true,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _priceIdr = widget.item.priceIdr; // hint dari list, ditimpa hasil 402 detail
    // kalau caller sudah kirim content siap pakai, gunakan itu
    if (widget.content != null && widget.content!.trim().isNotEmpty) {
      _content = widget.content;
      _locked = widget.item.isPremium && !widget.isSubscriber; // hint
      _loading = false;
    } else {
      // fetch dari API
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadContent());
    }
  }

  Future<void> _loadContent() async {
    setState(() {
      _loading = true;
      _err = null;
    });

    final jp = context.read<JournalsProvider>();
    try {
      // 1) coba ambil konten penuh
      final d = await jp.fetchDetailOnce(widget.item.id);
      if (!mounted) return;
      setState(() {
        _content = d.contentMd;
        _locked = false;
        _loading = false;
      });
    } on JournalPaywalled catch (e) {
      // 2) 402: premium belum kebuka -> response-nya sudah bawa preview + harga unlock
      String preview = e.preview;
      if (preview.trim().isEmpty) {
        try {
          preview = (await jp.fetchPreview(widget.item.id)).previewMd;
        } catch (_) {}
      }
      if (!mounted) return;
      setState(() {
        _content = preview;
        _priceIdr = e.priceIdr;
        _locked = true; // tampil mode locked
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _err = 'Gagal memuat konten. Silakan coba lagi.';
        _loading = false;
      });
    }
  }

  String _rupiah(int n) {
    final s = n.toString();
    final buf = StringBuffer();
    for (int i = 0; i < s.length; i++) {
      final idxFromEnd = s.length - i;
      buf.write(s[i]);
      if (idxFromEnd > 1 && idxFromEnd % 3 == 1) buf.write('.');
    }
    return 'Rp ${buf.toString()}';
  }

  String _fmtDate(DateTime publishedAt) {
    final dt = toWib(publishedAt);
    final dd = dt.day.toString().padLeft(2, '0');
    final mm = dt.month.toString().padLeft(2, '0');
    final yyyy = dt.year.toString();
    return '$dd/$mm/$yyyy';
  }

  static const String _lorem =
      'Lorem ipsum dolor sit amet, consectetur adipiscing elit. Nulla eu sodales mi, '
      'placerat venenatis felis. Integer sollicitudin massa in tristique sagittis. '
      'Aenean pretium erat vitae felis viverra, quis pretium lacus vestibulum. '
      'Vivamus et velit nulla. Donec nunc orci, tempus sit amet iaculis id, luctus '
      'faucibus dolor. Fusce non viverra metus. Aliquam aliquam mollis ipsum et '
      'varius. Duis porttitor commodo egestas. Aliquam sit amet mi consectetur, '
      'porttitor est sed, eleifend ante. Nunc mattis, ipsum eget iaculis consequat, '
      'leo ante pretium nisl, in mattis libero lectus faucibus orci. Mauris eget '
      'fermentum nunc, ut sodales neque.';

  static const _qrisMethod = PaymentMethod(
    id: 'qris',
    label: 'QRIS',
    logoAsset: 'assets/payments/qris.png',
    group: PaymentGroup.qris,
  );

  /// User regular: beli akses journal ini saja (berlaku selamanya).
  Future<void> _buyJournal() async {
    // T&C dulu; checkout baru jalan kalau user setuju
    final agreed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PremiumAgreementPage.journal()),
    );
    if (!mounted || agreed != true) return;

    final q = context.read<QrisProvider>();
    await q.startCheckout(journalId: widget.item.id);
    if (!mounted) return;

    final cur = q.current;
    if (cur == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(q.error ?? 'Gagal membuat invoice QRIS')),
      );
      return;
    }

    final amount = (double.tryParse(cur.amount) ?? 0).round();
    // countdown ikut batas bayar invoice dari backend
    final left = cur.expiresAt?.difference(DateTime.now());
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => left == null
            ? PaymentDetailPage(
                method: _qrisMethod,
                invoiceId: cur.invoiceId,
                amount: amount,
                planTitle: widget.item.title,
                isJournal: true,
              )
            : PaymentDetailPage(
                method: _qrisMethod,
                invoiceId: cur.invoiceId,
                amount: amount,
                planTitle: widget.item.title,
                isJournal: true,
                timeLimit: left.isNegative ? Duration.zero : left,
              ),
      ),
    );

    // Balik dari halaman bayar: kalau sudah paid, detail sekarang kebuka
    if (!mounted) return;
    await _loadContent();
  }

  /// Jadi member: semua journal premium + video kebuka. Pakai alur membership yang sama
  /// dengan halaman Community (persetujuan -> QRIS paket AppConfig.membershipPackageCode).
  Future<void> _becomeMember() async {
    final paid = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PremiumAgreementPage()),
    );
    if (!mounted) return;
    if (paid == true) {
      await context.read<AuthProvider>().refreshMe();
      if (!mounted) return;
    }
    await _loadContent();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    // fallback locked jika belum tahu (pakai hint dari list)
    final locked = _locked ?? (widget.item.isPremium && !widget.isSubscriber);
    final fullText = (_content ?? _lorem);

    final q = context.watch<QrisProvider>();

    // Cover, judul, dan tanggal sudah ada dari list, jadi langsung tampil
    // (dan jadi tujuan Hero). Yang menunggu API hanya bagian isi.
    final blur = locked ? 3.0 : 0.0;
    Widget cover = JournalCover(url: widget.item.cover, blur: blur);
    if (widget.heroTag != null) {
      cover = Hero(
        tag: widget.heroTag!,
        transitionOnUserGestures: true,
        flightShuttleBuilder: journalCoverFlight(
          url: widget.item.cover,
          toBlur: blur,
        ),
        child: cover,
      );
    }

    final Widget body;
    if (_loading) {
      body = Semantics(
        key: const ValueKey('loading'),
        label: 'Memuat isi',
        child: const Shimmer(child: ParagraphSkeleton(lines: 8)),
      );
    } else if (_err != null) {
      body = Padding(
        key: const ValueKey('error'),
        padding: const EdgeInsets.symmetric(vertical: 24),
        child: Column(
          children: [
            Text(
              _err!,
              textAlign: TextAlign.center,
              style: TextStyle(color: cs.error, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _loadContent,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    } else {
      body = Column(
        key: const ValueKey('content'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ===== CONTENT =====
          if (locked)
            HtmlTeaser(html: fullText, clearRatio: widget.previewRatio)
          else
            HtmlContent(html: fullText),

          // ===== PREMIUM OFFER =====
          if (locked) ...[
            const SizedBox(height: 20),
            _JoinPremiumCallout(canBuy: _priceIdr != null),
            const SizedBox(height: 16),

            // Opsi 1: beli journal ini saja (cuma kalau admin sudah atur harganya)
            if (_priceIdr != null) ...[
              SizedBox(
                width: double.infinity,
                height: 52,
                child: FilledButton(
                  onPressed: q.loading ? null : _buyJournal,
                  child: q.loading
                      ? const CuanSpinner.inline(size: 18)
                      : Text('Beli Journal Ini – ${_rupiah(_priceIdr!)}'),
                ),
              ),
              const SizedBox(height: 10),
            ],

            // Opsi 2: jadi member -> semua journal premium & video
            SizedBox(
              width: double.infinity,
              height: 52,
              child: OutlinedButton(
                onPressed: q.loading ? null : _becomeMember,
                child: const Text('Jadi Member – Akses Semua Konten'),
              ),
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: Text('${widget.index} of ${widget.total}'),
        centerTitle: true,
        actions: [
          IconButton(
            onPressed: () {},
            icon: const Icon(Icons.search),
            tooltip: 'Search',
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // ===== COVER =====
          AnimatedContainer(
            duration: const Duration(milliseconds: 250),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: locked ? cs.primary : Colors.transparent,
                width: 1.6,
              ),
            ),
            child: AspectRatio(
              aspectRatio: 4 / 3,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  cover,
                  if (locked)
                    Positioned(
                      right: 10,
                      bottom: 10,
                      child: RouteReveal(
                        start: .6,
                        offset: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: cs.surface.withValues(alpha: .9),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Row(
                            children: [
                              Icon(Icons.diamond, size: 16, color: cs.primary),
                              const SizedBox(width: 6),
                              Text(
                                'Premium',
                                style: TextStyle(
                                  color: cs.primary,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 16),

          // ===== TITLE =====
          RouteReveal(
            start: .4,
            end: .9,
            child: Text(
              widget.item.title.toUpperCase(),
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
                letterSpacing: .2,
                height: 1.2,
              ),
            ),
          ),
          const SizedBox(height: 6),

          // ===== DATE =====
          RouteReveal(
            start: .5,
            end: .95,
            child: Text(
              _fmtDate(widget.item.publishedAt),
              style: t.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 12),

          // ===== ISI (skeleton → konten / error) =====
          RouteReveal(
            start: .6,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: body,
            ),
          ),
        ],
      ),
    );
  }
}

/* ==================== WIDGETS ==================== */

class _JoinPremiumCallout extends StatelessWidget {
  const _JoinPremiumCallout({required this.canBuy});

  final bool canBuy; // journal ini punya harga -> bisa dibeli satuan

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: cs.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          canBuy
              ? 'Beli journal ini atau jadi member\nuntuk baca selengkapnya'
              : 'Jadi member untuk\nbaca selengkapnya',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurface,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
    );
  }
}

class _Plan {
  _Plan({
    required this.title,
    required this.amount, // dalam IDR
    this.period = '1 hari',
    this.tag,
    this.highlight = false,
  });

  final String title;
  final int amount;
  final String period;
  final String? tag;
  final bool highlight;
}

class _PlanTile extends StatelessWidget {
  const _PlanTile({
    required this.plan,
    required this.selected,
    required this.onTap,
  });
  final _Plan plan;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    String rupiah(int n) {
      final s = n.toString();
      final buf = StringBuffer();
      for (int i = 0; i < s.length; i++) {
        final idxFromEnd = s.length - i;
        buf.write(s[i]);
        if (idxFromEnd > 1 && idxFromEnd % 3 == 1) buf.write('.');
      }
      return 'Rp ${buf.toString()}';
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(
              color: selected
                  ? cs.primary
                  : cs.outlineVariant.withValues(alpha: .6),
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            child: Row(
              children: [
                // radio
                Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: selected ? cs.primary : cs.onSurfaceVariant,
                      width: 2,
                    ),
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    width: selected ? 10 : 0,
                    height: selected ? 10 : 0,
                    decoration: BoxDecoration(
                      color: cs.primary,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
                const SizedBox(width: 14),

                // texts
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (plan.tag != null)
                        Text(
                          plan.tag!,
                          style: t.labelSmall?.copyWith(
                            color: plan.highlight
                                ? cs.primary
                                : cs.onSurfaceVariant,
                            fontWeight: plan.highlight
                                ? FontWeight.w800
                                : FontWeight.w700,
                          ),
                        ),
                      Text(
                        '${rupiah(plan.amount)}/${plan.period}',
                        style: t.bodySmall?.copyWith(
                          color: cs.onSurface,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),

                if (plan.highlight)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Best',
                      style: TextStyle(
                        color: cs.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                        fontSize: 11,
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
