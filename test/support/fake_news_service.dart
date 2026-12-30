import 'dart:async';

import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/data/services/news_service.dart';

/// Satu panggilan `list` yang direkam oleh [FakeNewsService].
class NewsCall {
  NewsCall(this.kind, this.ticker, this.limit, this.cursor);
  final String kind, ticker;
  final int limit;
  final String? cursor;
  final completer = Completer<NewsListResponse>();
}

NewsItem news(
  String id, {
  String? title,
  bool disclosure = false,
  String? source,
  DateTime? at,
  List<String> tickers = const [],
  String? url,
}) => NewsItem(
  id: id,
  isDisclosure: disclosure,
  source: source ?? (disclosure ? 'Keterbukaan IDX' : 'IDX Channel'),
  title: title ?? 'Berita $id',
  publishedAt: at ?? DateTime.utc(2026, 12, 1, 3, 30),
  tickers: tickers,
  url: url,
);

NewsListResponse newsPage(
  List<NewsItem> items, {
  String? next,
  DateTime? updatedAt,
  bool refreshing = false,
}) => NewsListResponse(
  items: items,
  nextCursor: next,
  updatedAt: updatedAt,
  refreshing: refreshing,
);

/// Service palsu: tiap `list` direkam dan baru selesai saat tes memanggil [reply]/[fail]
/// (atau langsung bila [autoReply] diisi).
class FakeNewsService implements NewsService {
  FakeNewsService([this.autoReply]);

  final calls = <NewsCall>[];
  NewsListResponse? Function(NewsCall call)? autoReply;

  @override
  Future<NewsListResponse> list({
    String kind = 'all',
    String ticker = '',
    int limit = 20,
    String? cursor,
  }) {
    final c = NewsCall(kind, ticker, limit, cursor);
    calls.add(c);
    final auto = autoReply?.call(c);
    if (auto != null) c.completer.complete(auto);
    return c.completer.future;
  }

  void reply(int i, NewsListResponse r) => calls[i].completer.complete(r);
  void fail(int i, [Object error = 'putus']) =>
      calls[i].completer.completeError(error);
}
