import 'dart:typed_data';

import 'package:cuan_app/data/services/news_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Server tiruan: satu jawaban untuk semua permintaan.
class _Reply implements HttpClientAdapter {
  _Reply(this.body);
  final String body;

  /// Alamat terakhir yang diminta, dengan query-nya.
  late Uri asked;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    asked = options.uri;
    return ResponseBody.fromString(
      body,
      200,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

NewsService _service(_Reply reply) => NewsService.withDio(
  Dio(BaseOptions(baseUrl: 'http://x'))..httpClientAdapter = reply,
);

const _page =
    '{"items":['
    '{"id":"n1","kind":"disclosure","source":"Keterbukaan IDX","title":"Pengumuman RUPS",'
    '"published_at":"2026-12-30T03:30:00Z","tickers":["BUMI"],"url":"https://www.idx.id/f/1.pdf"},'
    '{"id":"n2","kind":"news","source":"Invezgo","title":"Bank besar bagikan dividen",'
    '"published_at":"2026-12-30T03:00:00Z","tickers":[],"url":null}],'
    '"next_cursor":"2026-12-30T03:00:00|n2","updated_at":"2026-12-30T04:00:00Z","refreshing":true}';
const _empty =
    '{"items":[],"next_cursor":null,"updated_at":null,"refreshing":false}';

void main() {
  test('isi berita terbaca; Invezgo tanpa link', () async {
    final r = await _service(_Reply(_page)).list();
    final [idx, invezgo] = r.items;
    expect(
      [idx.id, idx.isDisclosure, idx.source, idx.title],
      ['n1', true, 'Keterbukaan IDX', 'Pengumuman RUPS'],
    );
    expect(idx.publishedAt, DateTime.utc(2026, 12, 30, 3, 30));
    expect(idx.tickers, ['BUMI']);
    expect(idx.url, 'https://www.idx.id/f/1.pdf');
    expect(
      [invezgo.isDisclosure, invezgo.tickers, invezgo.url],
      [false, isEmpty, null],
    );
    expect(r.nextCursor, '2026-12-30T03:00:00|n2');
    expect(r.updatedAt, DateTime.utc(2026, 12, 30, 4));
    expect(r.refreshing, isTrue);
  });

  test('belum ada berita', () async {
    final r = await _service(_Reply(_empty)).list();
    expect(
      [r.items, r.nextCursor, r.updatedAt, r.refreshing],
      [isEmpty, null, null, false],
    );
  });

  test('yang diminta: jenis, kode, banyaknya, dan halaman berikutnya', () async {
    final reply = _Reply(_empty);
    await _service(reply).list();
    expect(reply.asked.path, '/news');
    expect(reply.asked.queryParameters, {'kind': 'all', 'limit': '20'});
    await _service(reply).list(
      kind: 'disclosure',
      ticker: 'BBCA',
      limit: 2,
      cursor: '2026-12-30T03:00:00|n2',
    );
    expect(reply.asked.queryParameters, {
      'kind': 'disclosure',
      'ticker': 'BBCA',
      'limit': '2',
      'cursor': '2026-12-30T03:00:00|n2',
    });
  });
}
