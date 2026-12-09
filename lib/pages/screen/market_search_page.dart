import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/stock_list_item.dart';
import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Buka halaman saham dari hasil search.
///
/// [backToHome] = true (search dibuka dari halaman detail saham): tumpukan halaman di atas Home
/// (detail saham sebelumnya + halaman search ini) dibuang dan diganti halaman baru, jadi tombol
/// back dari saham yang baru dibuka langsung ke Home, bukan ke saham sebelumnya atau ke search.
/// Penjaga `isFirst` mencegah tumpukan terkosongkan seandainya rute `/main` tidak ada.
Future<T?> pushStockFromSearch<T>(
  BuildContext context,
  Route<T> route, {
  required bool backToHome,
}) {
  final navigator = Navigator.of(context);
  if (!backToHome) return navigator.push(route);
  return navigator.pushAndRemoveUntil(
    route,
    (Route<dynamic> r) => r.settings.name == AppRoutes.main || r.isFirst,
  );
}

/// Rute halaman pencarian. Android: memudar sambil turun sedikit (260 ms),
/// kembali lebih cepat (200 ms). iOS/macOS: transisi bawaan, supaya geser
/// dari tepi kiri untuk kembali tetap jalan. "Kurangi animasi" → langsung.
Route<T> searchRoute<T>({bool backToHome = false}) =>
    _SearchRoute<T>(builder: (_) => MarketSearchPage(backToHome: backToHome));

class _SearchRoute<T> extends MaterialPageRoute<T> {
  _SearchRoute({required super.builder})
    : super(settings: const RouteSettings(name: 'search'));

  static bool _cupertino(TargetPlatform p) =>
      p == TargetPlatform.iOS || p == TargetPlatform.macOS;

  @override
  Duration get transitionDuration => _cupertino(defaultTargetPlatform)
      ? super.transitionDuration
      : const Duration(milliseconds: 260);

  @override
  Duration get reverseTransitionDuration => _cupertino(defaultTargetPlatform)
      ? super.reverseTransitionDuration
      : const Duration(milliseconds: 200);

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (_cupertino(Theme.of(context).platform)) {
      return super.buildTransitions(
        context,
        animation,
        secondaryAnimation,
        child,
      );
    }
    if (MediaQuery.disableAnimationsOf(context)) return child;
    return FadeTransition(
      opacity: animation.drive(CurveTween(curve: Curves.easeOut)),
      child: SlideTransition(
        position: animation.drive(
          Tween(
            begin: const Offset(0, -0.03),
            end: Offset.zero,
          ).chain(CurveTween(curve: Curves.easeOutCubic)),
        ),
        child: child,
      ),
    );
  }
}

/// Saham yang dibuka saat tombol cari di keyboard ditekan: hanya kalau
/// kodenya persis sama atau hasilnya tinggal satu. Selain itu null (keyboard
/// cukup ditutup, user memilih sendiri dari daftar).
StockListItem? stockForSubmit(List<StockListItem> results, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty || results.isEmpty) return null;
  if (results.first.ticker.toLowerCase() == q) return results.first;
  return results.length == 1 ? results.first : null;
}

/// Saring dan urutkan hasil: kode persis, kode berawalan, nama berawalan
/// (atau salah satu katanya), lalu sisanya yang memuat kata kunci. Di dalam
/// kelompok yang sama urutan asal (A–Z) dipertahankan.
List<StockListItem> searchStocks(List<StockListItem> all, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty) return all;
  final scored = <(int, int, StockListItem)>[];
  for (var i = 0; i < all.length; i++) {
    final s = all[i];
    final code = s.ticker.toLowerCase();
    final name = s.companyName.toLowerCase();
    int? score;
    if (code == q) {
      score = 0;
    } else if (code.startsWith(q)) {
      score = 1;
    } else if (name.startsWith(q) || name.contains(' $q')) {
      // Berawalan di salah satu kata nama perusahaan.
      score = 2;
    } else if (code.contains(q)) {
      score = 3;
    } else if (name.contains(q)) {
      score = 4;
    }
    if (score != null) scored.add((score, i, s));
  }
  scored.sort((a, b) => a.$1 != b.$1 ? a.$1 - b.$1 : a.$2 - b.$2);
  return [for (final e in scored) e.$3];
}

class MarketSearchPage extends StatefulWidget {
  /// true bila dibuka dari halaman detail saham (back dari hasil pilihan langsung ke Home).
  final bool backToHome;
  const MarketSearchPage({super.key, this.backToHome = false});

  @override
  State<MarketSearchPage> createState() => _MarketSearchPageState();
}

class _MarketSearchPageState extends State<MarketSearchPage> {
  final _searchCtrl = TextEditingController();
  List<StockListItem> _allStocks = [];
  List<StockListItem> _results = [];
  bool _isLoading = true;
  String? _error;
  String _query = '';

  /// Baris pertama tiap hasil baru muncul bertahap (cepat, supaya mengetik
  /// tetap terasa ringan); baris yang tergulir belakangan tampil biasa.
  var _stagger = StaggerWindow(window: const Duration(milliseconds: 400));

  @override
  void initState() {
    super.initState();
    _searchCtrl.addListener(_onSearchChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _fetchAllStocks());
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchAllStocks() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final data = await context.read<StocksService>().list(
        filter: 'az',
        limit: 1000,
      );
      if (!mounted) return;
      setState(() {
        _allStocks = data;
        _results = searchStocks(data, _query);
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = friendlyError(e, fallback: 'Gagal memuat daftar saham.');
        _isLoading = false;
      });
    }
  }

  void _onSearchChanged() {
    final q = _searchCtrl.text.trim();
    if (q == _query) {
      setState(() {}); // tombol hapus ikut teks
      return;
    }
    setState(() {
      _query = q;
      _results = searchStocks(_allStocks, q);
      _stagger = StaggerWindow(window: const Duration(milliseconds: 400));
    });
  }

  void _open(StockListItem s) {
    FocusScope.of(context).unfocus();
    pushStockFromSearch(
      context,
      MaterialPageRoute(
        builder: (_) => StockDetailPage(
          ticker: s.ticker,
          company: s.companyName,
          price: (s.lastPrice ?? 0).toInt(),
          change: (s.changePoint ?? 0).toInt(),
          changePct: s.changePct ?? 0,
          logoUrl: s.logoUrl,
        ),
      ),
      backToHome: widget.backToHome,
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final fast = reduce ? Duration.zero : const Duration(milliseconds: 180);

    final Widget body;
    final String key;
    if (_isLoading) {
      key = 'loading';
      body = const SkeletonList(
        label: 'Memuat saham',
        item: ListTileSkeleton(),
      );
    } else if (_error != null) {
      key = 'error';
      body = ErrorState(
        title: 'Daftar saham belum bisa dimuat',
        message: _error!,
        onRetry: _fetchAllStocks,
      );
    } else if (_results.isEmpty) {
      key = 'empty';
      body = EmptyState(
        icon: Icons.search_off_rounded,
        title: 'Saham tidak ditemukan',
        message: _query.isEmpty
            ? 'Daftar saham masih kosong.'
            : 'Tidak ada kode atau nama saham yang cocok dengan "$_query".',
      );
    } else {
      key = 'list';
      body = _resultList(cs, t);
    }

    return Scaffold(
      appBar: AppBar(
        scrolledUnderElevation: 0,
        leading: IconButton(
          tooltip: 'Kembali',
          icon: Icon(Icons.arrow_back, color: cs.onSurface),
          onPressed: () => Navigator.pop(context),
        ),
        titleSpacing: 0,
        title: Padding(
          padding: const EdgeInsets.only(right: 12),
          child: TextField(
            controller: _searchCtrl,
            autofocus: true,
            autocorrect: false,
            textCapitalization: TextCapitalization.characters,
            textInputAction: TextInputAction.search,
            // Tombol cari di keyboard: buka saham hanya kalau kodenya persis
            // atau hasilnya tinggal satu; selain itu keyboard saja ditutup.
            onSubmitted: (_) {
              final s = stockForSubmit(_results, _query);
              if (s != null) _open(s);
            },
            style: t.titleMedium?.copyWith(fontWeight: FontWeight.w600),
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              fillColor: cs.surfaceContainerHighest.withValues(alpha: .6),
              hintText: 'Cari kode atau nama saham',
              hintStyle: t.bodyLarge?.copyWith(
                color: cs.onSurface.withValues(alpha: .5),
              ),
              prefixIcon: Icon(
                Icons.search,
                color: cs.onSurface.withValues(alpha: .6),
              ),
              suffixIcon: AnimatedSwitcher(
                duration: fast,
                transitionBuilder: (child, a) => ScaleTransition(
                  scale: a,
                  child: FadeTransition(opacity: a, child: child),
                ),
                child: _searchCtrl.text.isEmpty
                    ? const SizedBox.shrink(key: ValueKey('none'))
                    : IconButton(
                        key: const ValueKey('clear'),
                        tooltip: 'Hapus',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: _searchCtrl.clear,
                      ),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(999),
                borderSide: BorderSide(color: cs.primary, width: 1.5),
              ),
            ),
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(
            height: 1,
            thickness: 1,
            color: cs.outline.withValues(alpha: .12),
          ),
        ),
      ),
      body: AnimatedSwitcher(
        duration: reduce ? Duration.zero : const Duration(milliseconds: 220),
        child: KeyedSubtree(key: ValueKey(key), child: body),
      ),
    );
  }

  Widget _resultList(ColorScheme cs, TextTheme t) {
    _stagger.mark(hasData: true);
    final highlight = TextStyle(color: cs.primary, fontWeight: FontWeight.w800);
    return ListView.separated(
      // Kunci per kata kunci: hasil baru mulai dari atas dan muncul bertahap.
      key: ValueKey('q:$_query'),
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
      itemCount: _results.length,
      separatorBuilder: (_, _) =>
          Divider(height: 1, color: cs.outline.withValues(alpha: .06)),
      itemBuilder: (context, i) {
        final s = _results[i];
        return StaggerIn(
          index: i,
          animate: _stagger.shouldAnimate(i),
          step: const Duration(milliseconds: 18),
          duration: const Duration(milliseconds: 220),
          offset: 6,
          child: ListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 16,
              vertical: 4,
            ),
            leading: _StockLogo(url: s.logoUrl, ticker: s.ticker),
            title: _Highlighted(
              text: s.ticker,
              query: _query,
              style: t.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
              highlight: highlight,
            ),
            subtitle: _Highlighted(
              text: s.companyName,
              query: _query,
              style: t.bodySmall?.copyWith(
                color: cs.onSurface.withValues(alpha: .7),
              ),
              highlight: highlight.copyWith(fontWeight: FontWeight.w700),
            ),
            onTap: () => _open(s),
          ),
        );
      },
    );
  }
}

/// Teks dengan bagian yang cocok dengan kata kunci diberi warna tema.
class _Highlighted extends StatelessWidget {
  const _Highlighted({
    required this.text,
    required this.query,
    required this.style,
    required this.highlight,
  });
  final String text;
  final String query;
  final TextStyle? style;
  final TextStyle highlight;

  @override
  Widget build(BuildContext context) {
    // Dicocokkan langsung di teks asli (tanpa toLowerCase), supaya posisi
    // potongan tetap benar untuk huruf yang panjangnya berubah saat diubah
    // ke huruf kecil (mis. "İ").
    final m = query.isEmpty
        ? null
        : RegExp(RegExp.escape(query), caseSensitive: false).firstMatch(text);
    if (m == null) {
      return Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: style,
      );
    }
    final at = m.start;
    final end = m.end;
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(text: text.substring(0, at)),
          TextSpan(text: text.substring(at, end), style: highlight),
          TextSpan(text: text.substring(end)),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: style,
    );
  }
}

/// Logo emiten: memudar masuk saat termuat; tanpa logo atau gagal dimuat →
/// huruf pertama kode.
class _StockLogo extends StatelessWidget {
  const _StockLogo({required this.url, required this.ticker});
  final String? url;
  final String ticker;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final letter = Center(
      child: Text(
        ticker.isEmpty ? '?' : ticker.substring(0, 1),
        style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
    );
    final u = (url ?? '').trim();
    return Container(
      width: 36,
      height: 36,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: cs.surfaceContainerHighest,
        shape: BoxShape.circle,
      ),
      child: u.isEmpty
          ? letter
          : Image.network(
              u,
              fit: BoxFit.cover,
              cacheWidth: 108,
              errorBuilder: (_, _, _) => letter,
              frameBuilder: (context, child, frame, sync) => sync
                  ? child
                  : AnimatedOpacity(
                      opacity: frame == null ? 0 : 1,
                      duration: const Duration(milliseconds: 200),
                      child: child,
                    ),
            ),
    );
  }
}
