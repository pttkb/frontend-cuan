import 'package:cuan_app/utils/home_view_state.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  group('stockTabView (tab daftar saham di Home)', () {
    StockTabView view({
      bool loading = false,
      bool hasError = false,
      bool loaded = false,
      bool hasItems = false,
      bool hasEmptyView = true,
    }) => stockTabView(
      loading: loading,
      hasError: hasError,
      loaded: loaded,
      hasItems: hasItems,
      hasEmptyView: hasEmptyView,
    );

    test('Watchlist belum dimuat: kerangka, bukan "kosong"', () {
      expect(view(), StockTabView.skeleton);
      expect(view(loading: true), StockTabView.skeleton);
    });

    test(
      'muat pertama Watchlist gagal: pesan gagal + Coba lagi, bukan kerangka selamanya',
      () {
        expect(view(hasError: true), StockTabView.error);
      },
    );

    test('Coba lagi ditekan (memuat lagi setelah gagal): kerangka', () {
      expect(view(loading: true, hasError: true), StockTabView.skeleton);
    });

    test('sudah dimuat dan kosong: tampilan kosong khusus', () {
      expect(view(loaded: true), StockTabView.empty);
    });

    test('ada saham: daftar, walau sedang memuat ulang atau tarik gagal', () {
      expect(
        view(loaded: true, hasItems: true, loading: true),
        StockTabView.list,
      );
      expect(
        view(loaded: true, hasItems: true, hasError: true),
        StockTabView.list,
      );
    });

    test('tab tanpa tampilan kosong khusus', () {
      expect(view(hasEmptyView: false), StockTabView.plain);
      expect(view(hasEmptyView: false, hasError: true), StockTabView.error);
      expect(view(hasEmptyView: false, loading: true), StockTabView.skeleton);
    });
  });

  group('ihsgHeaderView (angka IHSG di Home)', () {
    IhsgHeaderView view({
      bool loading = false,
      bool hasError = false,
      bool hasCandles = false,
      bool hasLive = false,
    }) => ihsgHeaderView(
      loading: loading,
      hasError: hasError,
      hasCandles: hasCandles,
      hasLive: hasLive,
    );

    test('chart gagal tapi nilai IHSG asli sudah ada: angka tetap tampil', () {
      expect(view(hasError: true, hasLive: true), IhsgHeaderView.value);
    });

    test(
      'ganti rentang sedang memuat tanpa candle, nilai IHSG ada: angka tetap tampil',
      () {
        expect(view(loading: true, hasLive: true), IhsgHeaderView.value);
      },
    );

    test('chart punya candle: angka tampil', () {
      expect(view(hasCandles: true), IhsgHeaderView.value);
      expect(view(hasCandles: true, hasError: true), IhsgHeaderView.value);
    });

    test('belum ada nilai sama sekali', () {
      expect(view(loading: true), IhsgHeaderView.skeleton);
      expect(view(hasError: true), IhsgHeaderView.error);
      expect(view(), IhsgHeaderView.none);
    });
  });
}
