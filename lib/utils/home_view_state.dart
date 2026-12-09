/// Pilihan tampilan di Home yang bisa dites tanpa memasang Home utuh (terlalu banyak provider).
library;

/// Isi tab daftar saham di Home (Watchlist, Top Gainers, ...).
enum StockTabView {
  /// Kerangka berkedip: sedang memuat, atau tab dengan tampilan kosong khusus belum pernah dimuat.
  skeleton,

  /// Pesan gagal + "Coba lagi".
  error,

  /// Tampilan kosong khusus tab (mis. "Watchlist masih kosong").
  empty,

  /// Teks "Data kosong" (tab tanpa tampilan kosong khusus).
  plain,

  /// Daftar saham.
  list,
}

/// [loaded] = daftar sudah pernah diterima (data != null); [hasEmptyView] = tab punya tampilan
/// kosong khusus.
StockTabView stockTabView({
  required bool loading,
  required bool hasError,
  required bool loaded,
  required bool hasItems,
  required bool hasEmptyView,
}) {
  if (hasItems) return StockTabView.list;
  if (hasEmptyView && loaded && !loading && !hasError) {
    return StockTabView.empty;
  }
  // Belum dimuat = masih memuat: jangan sempat menampilkan "kosong" sebelum permintaan pertama.
  // Muat pertama yang gagal tidak termasuk: tampilkan galat + "Coba lagi".
  if (loading || (hasEmptyView && !loaded && !hasError)) {
    return StockTabView.skeleton;
  }
  if (hasError) return StockTabView.error;
  return StockTabView.plain;
}

/// Isi kanan header IHSG di Home (angka, perubahan, label kesegaran).
enum IhsgHeaderView { skeleton, error, value, none }

/// [hasCandles] = chart IHSG punya candle; [hasLive] = sudah ada nilai IHSG dari `/ws/ihsg`.
///
/// Chart yang gagal atau sedang memuat tidak menyembunyikan nilai IHSG asli yang sudah ada: header
/// tetap menampilkan nilai terakhir dengan jamnya (desain 09, "Data IHSG karangan").
IhsgHeaderView ihsgHeaderView({
  required bool loading,
  required bool hasError,
  required bool hasCandles,
  required bool hasLive,
}) {
  if (hasCandles || hasLive) return IhsgHeaderView.value;
  if (loading) return IhsgHeaderView.skeleton;
  if (hasError) return IhsgHeaderView.error;
  return IhsgHeaderView.none;
}
