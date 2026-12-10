import 'package:flutter/foundation.dart';

import '../data/model/chart_payload.dart';
import '../data/model/chart_timeframe.dart';
import '../data/services/live_socket.dart';
import '../utils/price_freshness.dart';
import '../providers/stock_detail_provider.dart';
import '../providers/stocks_provider.dart';

/// Sumber data halaman TradingView: satu-satunya bagian yang beda antara chart saham & IHSG.
/// Listener diteruskan ke provider di belakangnya, jadi halaman cukup mendengarkan sumber ini.
abstract class ChartDataSource<P extends ChangeNotifier> implements Listenable {
  final P provider;

  const ChartDataSource(this.provider);

  String get symbol;
  ChartTimeframe get timeframe;
  ChartPayload? get payload;

  /// Timeframe [payload]: tertinggal dari [timeframe] selama timeframe baru dimuat.
  ChartTimeframe get payloadTimeframe;

  /// Harga live terakhir dari WebSocket; null kalau belum ada.
  double? get liveLast;

  /// Tanggal/jam [liveLast] (lihat `liveFitsLastBar`); null kalau belum ada.
  PriceStamp? get liveStamp;

  /// Status koneksi harga live (untuk label kesegaran).
  LiveStatus get liveStatus;

  /// Status muat candle chart layar penuh (untuk tampilan loading/gagal).
  bool get loading;
  String? get error;

  Future<void> fetchCandles();
  Future<void> setTimeframe(ChartTimeframe timeframe);

  @override
  void addListener(VoidCallback listener) => provider.addListener(listener);

  @override
  void removeListener(VoidCallback listener) =>
      provider.removeListener(listener);
}

class StockChartDataSource extends ChartDataSource<StockDetailProvider> {
  final String ticker;

  const StockChartDataSource(super.provider, this.ticker);

  @override
  String get symbol => ticker;

  @override
  ChartTimeframe get timeframe => provider.tvTimeframe;

  @override
  ChartPayload? get payload => provider.tvChartPayload;

  @override
  ChartTimeframe get payloadTimeframe => provider.tvPayloadTimeframe;

  @override
  double? get liveLast => provider.liveLast;

  @override
  PriceStamp? get liveStamp => provider.liveStamp;

  @override
  LiveStatus get liveStatus => provider.liveStatus;

  @override
  bool get loading => provider.loadingTv;

  @override
  String? get error => provider.errTv;

  @override
  Future<void> fetchCandles() => provider.fetchTvCandles(ticker);

  @override
  Future<void> setTimeframe(ChartTimeframe timeframe) =>
      provider.setTvTimeframe(ticker, timeframe);
}

class IhsgChartDataSource extends ChartDataSource<StocksProvider> {
  const IhsgChartDataSource(super.provider);

  @override
  String get symbol => 'IHSG';

  @override
  ChartTimeframe get timeframe => provider.tvTimeframe;

  @override
  ChartPayload? get payload => provider.tvChartPayload;

  @override
  ChartTimeframe get payloadTimeframe => provider.tvPayloadTimeframe;

  @override
  double? get liveLast => provider.ihsgLast;

  @override
  PriceStamp? get liveStamp => provider.ihsgStamp;

  @override
  LiveStatus get liveStatus => provider.ihsgStatus;

  @override
  bool get loading => provider.loadingTv;

  @override
  String? get error => provider.errTv;

  @override
  Future<void> fetchCandles() => provider.fetchTvCandles();

  @override
  Future<void> setTimeframe(ChartTimeframe timeframe) =>
      provider.setTvTimeframe(timeframe);
}
