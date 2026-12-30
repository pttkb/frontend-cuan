import 'dart:async';

import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/lazy_tab_stack.dart';
import 'package:cuan_app/components/news_tile.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/sliding_segments.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/data/services/news_service.dart';
import 'package:cuan_app/providers/news_feed.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Tab News: berita terbaru untuk semua user, tanpa AI. Filter jenis, cari kode saham, 20 berita per muat.
class NewsPage extends StatefulWidget {
  const NewsPage({super.key});

  @override
  State<NewsPage> createState() => _NewsPageState();
}

class _NewsPageState extends State<NewsPage> {
  static const _labels = ['Semua', 'Berita', 'Keterbukaan IDX'];
  static const _kinds = ['all', 'news', 'disclosure'];

  late final NewsFeed _feed;
  late final AppLifecycleListener _lifecycle;
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _typing;

  /// Berita dulu: judul pengumuman IDX hanya nama formulirnya, kurang cocok sebagai isi pertama.
  int _kind = _kinds.indexOf('news');
  bool _tabActive = true;

  @override
  void initState() {
    super.initState();
    _feed = NewsFeed(context.read<NewsService>())
      ..load(NewsQuery(kind: _kinds[_kind]));
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_tabActive) _feed.refreshIfStale();
      },
    );
    _scroll.addListener(_onScroll);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = TabActive.of(context);
    if (active == _tabActive) return;
    _tabActive = active;
    if (active) _feed.refreshIfStale();
  }

  @override
  void dispose() {
    _typing?.cancel();
    _lifecycle.dispose();
    _search.dispose();
    _scroll.dispose();
    _feed.dispose();
    super.dispose();
  }

  /// Muat sesuai filter dan kode yang diketik. Satu huruf belum dicari: hasilnya terlalu luas.
  void _apply() {
    final code = _search.text;
    final ticker = code.length < 2 ? '' : code;
    final kind = _kinds[_kind];
    if (kind == _feed.query.kind && ticker == _feed.query.ticker) return;
    _feed.load(NewsQuery(kind: kind, ticker: ticker));
  }

  void _onTyped(String _) {
    _typing?.cancel();
    _typing = Timer(const Duration(milliseconds: 400), _apply);
    setState(() {}); // tombol hapus muncul atau hilang
  }

  /// Saat digulir, dan saat panjang daftar berubah: daftar pendek tidak bisa digulir, tapi tetap harus disambung.
  void _onScroll() {
    final p = _scroll.position;
    _feed.atTop = p.pixels <= 0;
    if (p.extentAfter < 600 && _feed.error == null) _feed.loadMore();
  }

  Future<void> _refresh() async {
    final failed = await _feed.refresh();
    if (failed != null && mounted) showRefreshFailed(context, failed);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    OutlineInputBorder border(Color color) => OutlineInputBorder(
      borderRadius: BorderRadius.circular(32),
      borderSide: BorderSide(color: color),
    );
    final line = cs.outlineVariant.withValues(alpha: .5);

    return Scaffold(
      appBar: AppBar(
        centerTitle: false,
        titleSpacing: 16,
        title: Text(
          'News',
          style: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
        ),
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: TextField(
              controller: _search,
              onChanged: _onTyped,
              onSubmitted: (_) => _apply(),
              textInputAction: TextInputAction.search,
              textCapitalization: TextCapitalization.characters,
              autocorrect: false,
              inputFormatters: [
                FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
                LengthLimitingTextInputFormatter(12),
                TextInputFormatter.withFunction(
                  (_, value) => value.copyWith(text: value.text.toUpperCase()),
                ),
              ],
              decoration: InputDecoration(
                hintText: 'Cari kode saham, misalnya BBCA',
                prefixIcon: const Icon(Icons.search),
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Hapus pencarian',
                        icon: const Icon(Icons.close),
                        onPressed: () {
                          setState(_search.clear);
                          _apply();
                        },
                      ),
                filled: true,
                fillColor: cs.surfaceContainerHighest,
                border: border(line),
                enabledBorder: border(line),
                focusedBorder: border(cs.primary),
                contentPadding: const EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: SlidingSegments(
              labels: _labels,
              index: _kind,
              onChanged: (i) {
                setState(() => _kind = i);
                _apply();
              },
            ),
          ),
          Expanded(
            child: ListenableBuilder(
              listenable: _feed,
              builder: (context, _) => Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _Freshness(_feed),
                  Expanded(
                    child: CuanRefresh(onRefresh: _refresh, child: _content()),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _content() {
    final items = _feed.items;
    final ticker = _feed.query.ticker;
    const side = EdgeInsets.symmetric(horizontal: 16);
    if (items.isEmpty) {
      // Pengambilan pertama belum selesai: beritanya sedang datang, bukan tidak ada.
      if (_feed.loading || (_feed.refreshing && ticker.isEmpty)) {
        return const SkeletonList(
          item: NewsTileSkeleton(),
          padding: side,
          label: 'Memuat berita',
        );
      }
      if (_feed.error != null) {
        return ErrorState(
          title: 'Gagal memuat',
          message: _feed.error!,
          onRetry: () => _feed.load(_feed.query),
        );
      }
      return ticker.isEmpty
          ? const EmptyState(
              icon: Icons.newspaper_outlined,
              title: 'Belum ada berita',
              message: 'Tarik ke bawah untuk memuat ulang.',
            )
          : EmptyState(
              icon: Icons.search_off_rounded,
              title: 'Belum ada berita $ticker',
              message: _feed.query.kind == 'all'
                  ? 'Periksa lagi kodenya.'
                  : 'Periksa lagi kodenya, atau coba filter Semua.',
            );
    }
    return NotificationListener<ScrollMetricsNotification>(
      onNotification: (_) {
        _onScroll();
        return false;
      },
      child: ListView.separated(
        key: ObjectKey(_feed.query), // filter baru mulai dari atas
        controller: _scroll,
        physics: const AlwaysScrollableScrollPhysics(),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: side.copyWith(
          bottom: 24 + MediaQuery.paddingOf(context).bottom,
        ),
        itemCount: items.length + 1,
        separatorBuilder: (_, _) => const Divider(height: 1),
        itemBuilder: (_, i) =>
            i < items.length ? NewsTile(item: items[i]) : _Footer(_feed),
      ),
    );
  }
}

/// Kapan berita terakhir diambil dari sumbernya.
class _Freshness extends StatelessWidget {
  const _Freshness(this.feed);
  final NewsFeed feed;

  @override
  Widget build(BuildContext context) {
    final at = feed.updatedAt;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 2),
      child: Text(
        feed.refreshing
            ? 'Memperbarui…'
            : at == null
            ? ''
            : 'Diperbarui ${formatWibRecent(at, DateTime.now())}',
        textAlign: TextAlign.right,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// Ujung bawah daftar: halaman berikutnya sedang dimuat, atau gagal dan bisa dicoba lagi.
class _Footer extends StatelessWidget {
  const _Footer(this.feed);
  final NewsFeed feed;

  @override
  Widget build(BuildContext context) {
    if (feed.error != null) {
      return Padding(
        padding: const EdgeInsets.only(top: 16),
        child: Column(
          children: [
            Text(feed.error!, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            AppButton.secondary(
              label: 'Coba lagi',
              expand: false,
              onPressed: feed.loadMore,
            ),
          ],
        ),
      );
    }
    if (!feed.loadingMore) return const SizedBox.shrink();
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 16),
      child: Center(child: CuanSpinner(size: 24)),
    );
  }
}
