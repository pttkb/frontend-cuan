import 'dart:async';

import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/data/services/news_service.dart';
import 'package:flutter/foundation.dart';

/// Kriteria daftar News: jenis berita dan kode saham.
@immutable
class NewsQuery {
  const NewsQuery({this.kind = 'all', this.ticker = ''});

  /// `all` | `news` | `disclosure`
  final String kind;

  /// Kode saham atau awalannya; kosong = semua saham.
  final String ticker;
}

/// Daftar News berhalaman, dipakai kartu di Home dan halaman News.
///
/// - Tiap isi baru diberi nomor urut; balasan untuk filter atau halaman yang sudah berganti dibuang.
/// - Selama server mengambil berita baru ([refreshing]), halaman pertama dimuat ulang diam-diam tiap [pollEvery].
/// - Kalau daftar sedang digulir ([atTop] false), berita baru disimpan dulu supaya baris yang sedang dibaca tidak
///   meloncat, lalu dipasang begitu daftar kembali ke atas.
class NewsFeed extends ChangeNotifier {
  NewsFeed(
    this._svc, {
    this.pageSize = 20,
    this.pollEvery = const Duration(seconds: 4),
    DateTime Function() now = DateTime.now,
  }) : _now = now;

  /// Batas bertanya ulang, supaya app tidak bertanya terus kalau server tidak pernah selesai.
  static const maxPolls = 8;

  /// Umur daftar yang dianggap lama saat app atau Home dibuka lagi.
  static const staleAfter = Duration(minutes: 5);

  final NewsService _svc;
  final DateTime Function() _now;
  final int pageSize;
  final Duration pollEvery;

  NewsQuery _query = const NewsQuery();
  List<NewsItem> _items = const [];
  String? _next;
  DateTime? _updatedAt;
  bool _loading = false;
  bool _loadingMore = false;
  bool _refreshing = false;
  String? _error;
  NewsListResponse? _pending;
  bool _atTop = true;
  Timer? _poll;
  int _polls = 0;
  int _seq = 0;
  DateTime? _loadedAt;
  bool _disposed = false;

  NewsQuery get query => _query;
  List<NewsItem> get items => _items;
  bool get hasMore => _next != null;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;

  /// Pesan kalau halaman pertama atau berikutnya gagal dimuat.
  String? get error => _error;

  /// Terakhir kali berita di daftar ini diambil dari sumbernya.
  DateTime? get updatedAt => _updatedAt;

  /// Server sedang mengambil berita baru.
  bool get refreshing => _refreshing;

  /// Daftarnya sedang di posisi paling atas.
  set atTop(bool value) {
    _atTop = value;
    final r = _pending;
    if (!value || r == null) return;
    _show(r);
    notifyListeners();
  }

  Future<NewsListResponse> _fetch(String? cursor) => _svc.list(
    kind: _query.kind,
    ticker: _query.ticker,
    limit: pageSize,
    cursor: cursor,
  );

  /// Kosongkan daftar lalu muat halaman pertama untuk [q].
  Future<void> load(NewsQuery q) async {
    final seq = ++_seq;
    _poll?.cancel();
    _polls = 0;
    _query = q;
    _items = const [];
    _next = _updatedAt = _error = _pending = null;
    _loading = true;
    _loadingMore = _refreshing = false;
    notifyListeners();
    try {
      final r = await _fetch(null);
      if (_disposed || seq != _seq) return;
      _loadedAt = _now();
      _show(r);
      _pollWhile(r.refreshing);
    } catch (e) {
      if (_disposed || seq != _seq) return;
      _error = friendlyError(e, fallback: 'Berita belum bisa dimuat.');
    }
    _loading = false;
    notifyListeners();
  }

  /// Halaman berikutnya. Tidak melakukan apa pun bila sudah habis atau sedang memuat.
  Future<void> loadMore() async {
    final cursor = _next;
    if (cursor == null || _loading || _loadingMore) return;
    final seq = _seq;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final r = await _fetch(cursor);
      if (_disposed || seq != _seq) return;
      _items = [..._items, ...r.items];
      _next = r.nextCursor;
    } catch (e) {
      if (_disposed || seq != _seq) return;
      _error = friendlyError(e, fallback: 'Berita belum bisa dimuat.');
    }
    _loadingMore = false;
    notifyListeners();
  }

  /// Muat ulang halaman pertama selagi daftar lama tetap tampil. Kalau gagal, pesannya dikembalikan.
  Future<String?> refresh() {
    _polls = 0;
    return _reload();
  }

  /// Dipanggil saat app atau halamannya dibuka lagi: daftar yang sudah lama atau gagal dimuat, dimuat ulang diam-diam.
  void refreshIfStale() {
    final at = _loadedAt;
    if (at == null || _now().difference(at) >= staleAfter) unawaited(refresh());
  }

  Future<String?> _reload() async {
    if (_loading || _disposed) return null;
    _poll?.cancel();
    final seq = _seq;
    try {
      final r = await _fetch(null);
      if (_disposed || seq != _seq) return null;
      _loadedAt = _now();
      final first = [for (final n in r.items) n.id];
      final shown = [for (final n in _items.take(first.length)) n.id];
      if (listEquals(first, shown)) {
        // Tidak ada yang baru: halaman yang sudah dimuat tetap
        _updatedAt = r.updatedAt;
        _pending = null;
      } else if (_atTop) {
        _show(r);
      } else {
        _pending = r;
      }
      _pollWhile(r.refreshing);
      notifyListeners();
      return null;
    } catch (e) {
      if (_disposed || seq != _seq) return null;
      _refreshing = false;
      notifyListeners();
      return friendlyError(e, fallback: 'Berita belum bisa dimuat.');
    }
  }

  /// Jadikan [r] isi daftar. Halaman berikutnya yang masih dimuat dibuang: ia lanjutan dari daftar yang lama.
  void _show(NewsListResponse r) {
    _seq++;
    _items = r.items;
    _next = r.nextCursor;
    _updatedAt = r.updatedAt;
    _error = _pending = null;
    _loadingMore = false;
  }

  void _pollWhile(bool refreshing) {
    _refreshing = refreshing && _polls < maxPolls;
    if (!_refreshing) return;
    _poll = Timer(pollEvery, () {
      _polls++;
      _reload();
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _poll?.cancel();
    super.dispose();
  }
}
