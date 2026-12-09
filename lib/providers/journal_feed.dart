import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/model/journal_models.dart';
import 'package:cuan_app/data/services/journals_service.dart';
import 'package:flutter/foundation.dart';

/// Kriteria daftar journal: tab (`filter`), gratis/premium (`paid`), kata kunci.
@immutable
class JournalQuery {
  const JournalQuery({this.filter = 'all', this.paid, this.search});

  /// `all` | `research` | `knowledge`
  final String filter;

  /// `true` premium saja, `false` gratis saja, `null` semua.
  final bool? paid;
  final String? search;
}

/// Daftar journal berhalaman dari server (hasil cari dan "Lihat semua").
///
/// Setiap permintaan diberi nomor urut; hasil yang datang setelah query
/// berganti (atau setelah [clear]) dibuang, jadi kata kunci lama tidak pernah
/// menimpa yang baru.
class JournalFeed extends ChangeNotifier {
  JournalFeed(this._svc, {this.pageSize = 20});

  final JournalsService _svc;
  final int pageSize;

  JournalQuery? _query;
  List<JournalListItem> _items = const [];
  String? _next;
  bool _loading = false;
  bool _loadingMore = false;
  String? _error;
  int _seq = 0;

  JournalQuery? get query => _query;
  List<JournalListItem> get items => _items;
  bool get loading => _loading;
  bool get loadingMore => _loadingMore;
  String? get error => _error;
  bool get hasMore => _next != null;

  Future<JournalListResponse> _fetch(
    JournalQuery q,
    String? cursor, {
    int? limit,
  }) => _svc.list(
    filter: q.filter,
    search: q.search,
    paid: q.paid,
    limit: limit ?? pageSize,
    cursor: cursor,
  );

  /// Reset lalu muat halaman pertama untuk [q].
  Future<void> load(JournalQuery q) async {
    final seq = ++_seq;
    _query = q;
    _items = const [];
    _next = null;
    _error = null;
    _loading = true;
    _loadingMore = false;
    notifyListeners();
    try {
      final r = await _fetch(q, null);
      if (seq != _seq) return;
      _items = r.items;
      _next = r.nextCursor;
    } catch (e) {
      if (seq != _seq) return;
      _error = friendlyError(e, fallback: 'Gagal memuat journal.');
    } finally {
      if (seq == _seq) {
        _loading = false;
        notifyListeners();
      }
    }
  }

  /// Halaman berikutnya. Tidak melakukan apa pun bila sudah habis atau sedang memuat.
  Future<void> loadMore() async {
    final q = _query;
    final cursor = _next;
    if (q == null || cursor == null || _loading || _loadingMore) return;
    final seq = _seq;
    _loadingMore = true;
    _error = null;
    notifyListeners();
    try {
      final r = await _fetch(q, cursor);
      if (seq != _seq) return;
      _items = [..._items, ...r.items];
      _next = r.nextCursor;
    } catch (e) {
      if (seq != _seq) return;
      _error = friendlyError(e, fallback: 'Gagal memuat journal.');
    } finally {
      if (seq == _seq) {
        _loadingMore = false;
        notifyListeners();
      }
    }
  }

  /// Muat ulang query yang sedang tampil dari halaman pertama.
  Future<void> reload() async {
    final q = _query;
    if (q != null) await load(q);
  }

  /// Perbarui item yang sedang tampil tanpa mengosongkan daftar (mis. kembali
  /// dari isi journal, mungkin habis beli): posisi gulir dan halaman yang
  /// sudah dimuat tetap. Gagal → diam, daftar lama tetap.
  Future<void> refresh() async {
    final q = _query;
    if (q == null || _loading) return;
    final seq = _seq;
    final limit = _items.length.clamp(pageSize, 100); // batas backend 100
    try {
      final r = await _fetch(q, null, limit: limit);
      if (seq != _seq) return;
      final fresh = {for (final it in r.items) it.journalId: it};
      _items = [for (final it in _items) fresh[it.journalId] ?? it];
      notifyListeners();
    } catch (_) {
      // daftar lama tetap tampil; status kunci diperbarui saat muat berikutnya
    }
  }

  /// Kosongkan daftar; permintaan yang masih berjalan dibuang.
  void clear() {
    _seq++;
    _query = null;
    _items = const [];
    _next = null;
    _error = null;
    _loading = false;
    _loadingMore = false;
    notifyListeners();
  }
}
