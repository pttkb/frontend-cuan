import 'package:cuan_app/data/model/community_models.dart';
import 'package:cuan_app/data/services/community_service.dart';
import 'package:cuan_app/providers/community_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

/// Service palsu: mengembalikan [result] kalau berupa TelegramStartResponse, selain itu melemparnya.
class _FakeService implements CommunityService {
  _FakeService(this.result);
  final Object result;
  int calls = 0;

  @override
  Future<TelegramStartResponse> startTelegramJoin() async {
    calls++;
    final r = result;
    if (r is TelegramStartResponse) return r;
    throw r;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

DioException _http(int status, String detail) {
  final req = RequestOptions(path: '/community/telegram/start');
  return DioException(
    requestOptions: req,
    type: DioExceptionType.badResponse,
    response: Response(
      requestOptions: req,
      statusCode: status,
      data: {'detail': detail},
    ),
  );
}

final _ok = TelegramStartResponse(
  botLink: 'https://t.me/CuanTesBot?start=kodeTes_123',
  expiresIn: 300,
);

void main() {
  test('TelegramStartResponse membaca bot_link dan expires_in', () {
    final r = TelegramStartResponse.fromJson({
      'bot_link': 'https://t.me/CuanTesBot?start=abc',
      'expires_in': 300,
    });
    expect(r.botLink, 'https://t.me/CuanTesBot?start=abc');
    expect(r.expiresIn, 300);
  });

  test('join_launches_bot_link: membuka link bot, hasil null', () async {
    final launched = <Uri>[];
    final p = CommunityProvider(
      _FakeService(_ok),
      launcher: (u) async {
        launched.add(u);
        return true;
      },
    );
    expect(await p.joinTelegram(), isNull);
    expect(launched, [Uri.parse(_ok.botLink)]);
  });

  test('join_409_returns_detail: pesan server diteruskan, Telegram tidak dibuka', () async {
    final launched = <Uri>[];
    final p = CommunityProvider(
      _FakeService(_http(409, 'Isi nomor HP di Profil dulu, lalu coba lagi.')),
      launcher: (u) async {
        launched.add(u);
        return true;
      },
    );
    expect(await p.joinTelegram(), 'Isi nomor HP di Profil dulu, lalu coba lagi.');
    expect(launched, isEmpty);
  });

  test('join_503_returns_detail: grup belum siap, bukan "server bermasalah"', () async {
    final p = CommunityProvider(
      _FakeService(_http(503, 'Grup Telegram belum siap. Coba lagi nanti.')),
      launcher: (_) async => true,
    );
    expect(await p.joinTelegram(), 'Grup Telegram belum siap. Coba lagi nanti.');
  });

  test('Telegram gagal dibuka: pesan bawaan', () async {
    final p = CommunityProvider(_FakeService(_ok), launcher: (_) async => false);
    expect(await p.joinTelegram(), 'Gagal membuka Telegram.');
  });

  test('joining_resets: true selama proses, false setelah selesai (juga saat galat)', () async {
    for (final result in <Object>[_ok, _http(403, 'Grup Telegram khusus member aktif.')]) {
      final p = CommunityProvider(_FakeService(result), launcher: (_) async => true);
      final seen = <bool>[];
      p.addListener(() => seen.add(p.joining));
      await p.joinTelegram();
      expect(seen, [true, false]);
      expect(p.joining, isFalse);
    }
  });
}
