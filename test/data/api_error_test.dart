import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/services/screening_service.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';

final _req = RequestOptions(path: '/x');

DioException _type(DioExceptionType type) =>
    DioException(requestOptions: _req, type: type);

DioException _status(
  int code, {
  Object? data,
  Map<String, List<String>> headers = const {},
}) => DioException(
  requestOptions: _req,
  type: DioExceptionType.badResponse,
  response: Response(
    requestOptions: _req,
    statusCode: code,
    data: data,
    headers: Headers.fromMap(headers),
  ),
);

void main() {
  group('friendlyError: jaringan', () {
    test('timeout', () {
      for (final t in [
        DioExceptionType.connectionTimeout,
        DioExceptionType.sendTimeout,
        DioExceptionType.receiveTimeout,
      ]) {
        expect(friendlyError(_type(t)), contains('terlalu lama'));
      }
    });

    test('offline', () {
      expect(
        friendlyError(_type(DioExceptionType.connectionError)),
        contains('Tidak bisa terhubung'),
      );
      // unknown tanpa respons: koneksi putus di tengah jalan.
      expect(
        friendlyError(_type(DioExceptionType.unknown)),
        contains('Tidak bisa terhubung'),
      );
    });

    test('dibatalkan → fallback', () {
      expect(friendlyError(_type(DioExceptionType.cancel), fallback: 'F'), 'F');
    });
  });

  group('friendlyError: status', () {
    test('5xx tidak menampilkan detail mentah', () {
      final msg = friendlyError(
        _status(502, data: {'detail': 'Gagal menghubungi gateway: Traceback'}),
      );
      expect(msg, isNot(contains('Traceback')));
      expect(msg, contains('Server sedang bermasalah'));
    });

    test('4xx memakai detail dari backend', () {
      expect(
        friendlyError(_status(400, data: {'detail': 'Kode OTP salah'})),
        'Kode OTP salah',
      );
    });

    test('409 cooldown nomor HP: detail backend tampil apa adanya', () {
      expect(
        friendlyError(
          _status(
            409,
            data: {'detail': 'Nomor HP bisa diganti lagi mulai 31 Des 2026.'},
          ),
        ),
        'Nomor HP bisa diganti lagi mulai 31 Des 2026.',
      );
    });

    test('detail bawaan berbahasa Inggris diganti pesan per status', () {
      expect(
        friendlyError(_status(401, data: {'detail': 'Not authenticated'})),
        contains('Sesi kamu sudah berakhir'),
      );
      expect(
        friendlyError(_status(404, data: {'detail': 'Not Found'})),
        'Data tidak ditemukan.',
      );
      expect(
        friendlyError(_status(403)),
        'Kamu tidak punya akses ke fitur ini.',
      );
    });

    test('422 list: ambil msg pertama, tanpa input user', () {
      final msg = friendlyError(
        _status(
          422,
          data: {
            'detail': [
              {
                'msg': 'Value error, Password minimal 8 karakter',
                'input': 'rahasia123',
              },
            ],
          },
        ),
      );
      expect(msg, 'Password minimal 8 karakter');
      expect(msg, isNot(contains('rahasia')));
    });

    test('422 tanpa detail', () {
      expect(friendlyError(_status(422)), contains('belum sesuai'));
    });

    test('429 memakai Retry-After', () {
      expect(
        friendlyError(
          _status(
            429,
            headers: {
              'retry-after': ['30'],
            },
          ),
        ),
        contains('30 detik'),
      );
      expect(friendlyError(_status(429)), contains('Tunggu sebentar'));
    });

    test('status lain tanpa detail → fallback', () {
      expect(friendlyError(_status(418), fallback: 'F'), 'F');
    });
  });

  group('friendlyError: selain Dio', () {
    test("Exception('…') dari service → isinya", () {
      expect(
        friendlyError(Exception('Email sudah terdaftar')),
        'Email sudah terdaftar',
      );
    });

    test('pesan teknis tidak ditampilkan', () {
      expect(
        friendlyError(
          const FormatException('Unexpected character'),
          fallback: 'F',
        ),
        'F',
      );
      expect(friendlyError(StateError('Bad state'), fallback: 'F'), 'F');
      expect(friendlyError(null, fallback: 'F'), 'F');
      expect(friendlyError(Exception(''), fallback: 'F'), 'F');
    });
  });

  group('ScreeningService.messageOf', () {
    test('403 tanpa detail → khusus superadmin', () {
      expect(
        ScreeningService.messageOf(_status(403)),
        'Fitur ini khusus superadmin.',
      );
    });

    test('403 dengan detail → detail', () {
      expect(
        ScreeningService.messageOf(
          _status(403, data: {'detail': 'Akun dibekukan'}),
        ),
        'Akun dibekukan',
      );
    });

    test('error lain → fallback screening', () {
      expect(
        ScreeningService.messageOf(StateError('x')),
        contains('Gagal menghubungi server'),
      );
    });
  });
}
