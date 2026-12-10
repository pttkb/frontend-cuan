import 'package:cuan_app/data/model/checkout_response.dart';
import 'package:cuan_app/data/model/qris_query_response.dart';
import 'package:cuan_app/data/services/checkout_service.dart';
import 'package:cuan_app/data/services/qris_service.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';

class _FakeCheckout implements CheckoutService {
  int n = 0;
  String? lastJournalId;

  /// Diisi: checkout gagal dengan galat ini.
  Object? error;

  @override
  Future<CheckoutResponse> checkout({
    String? packageCode,
    String? journalId,
    int validTime = 9000,
    bool reuseIfPending = true,
  }) async {
    n++;
    lastJournalId = journalId;
    final Object? failure = error;
    if (failure != null) throw failure;
    return CheckoutResponse(
      ok: true,
      reusedInvoice: false,
      invoiceId: 'inv$n',
      invoiceNumber: 'INV-$n',
      amount: '501.00',
      paymentId: 'pay$n',
      partnerRefNo: 'ref$n',
      qrContent: 'qr',
    );
  }
}

/// Query palsu: butuh [latency] untuk menjawab, mencatat berapa yang berjalan bersamaan.
class _FakeQris implements QrisService {
  _FakeQris(this.latency, {this.paidAfterCalls = 1 << 30});
  final Duration latency;
  final int paidAfterCalls;
  int calls = 0;
  bool fail = false;
  int running = 0;
  int maxRunning = 0;

  @override
  Future<QrisQueryResponse> query({required String partnerRefNo}) async {
    calls++;
    running++;
    if (running > maxRunning) maxRunning = running;
    await Future<void>.delayed(latency);
    running--;
    if (fail) throw Exception('offline');
    final paid = calls >= paidAfterCalls;
    return QrisQueryResponse(
      ok: true,
      partnerRefNo: partnerRefNo,
      latestStatus: paid ? '00' : null,
      isPaid: paid,
      status: paid ? 'paid' : 'pending',
    );
  }
}

const String _lifetimeDetail =
    'Kamu sudah member seumur hidup. Tidak perlu membayar lagi.';

DioException _httpError(int status, String detail) {
  final RequestOptions request = RequestOptions(path: '/checkout');
  return DioException.badResponse(
    statusCode: status,
    requestOptions: request,
    response: Response<Object?>(
      requestOptions: request,
      statusCode: status,
      data: <String, dynamic>{'detail': detail},
    ),
  );
}

void main() {
  test('gateway lambat: polling tidak menumpuk, hanya satu query berjalan', () {
    fakeAsync((async) {
      final qris = _FakeQris(const Duration(seconds: 12));
      final p = QrisProvider(_FakeCheckout(), qris);

      p.startCheckout(packageCode: 'WEEK');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 30));

      expect(qris.maxRunning, 1);
      // tick 5s (selesai 17s), tick 10 & 15s dilewati, tick 20s (selesai 32s)
      expect(qris.calls, 2);
      p.dispose();
    });
  });

  test('sudah dibayar: status paid dan polling berhenti', () {
    fakeAsync((async) {
      final qris = _FakeQris(
        const Duration(milliseconds: 100),
        paidAfterCalls: 2,
      );
      final p = QrisProvider(_FakeCheckout(), qris);

      p.startCheckout(packageCode: 'WEEK');
      async.flushMicrotasks();
      async.elapse(const Duration(seconds: 30));

      expect(p.paid, isTrue);
      expect(qris.calls, 2, reason: 'tidak ada query lagi setelah paid');
      p.dispose();
    });
  });

  test(
    'hasil query checkout lama diabaikan kalau checkout baru sudah dimulai',
    () {
      fakeAsync((async) {
        final qris = _FakeQris(const Duration(seconds: 8), paidAfterCalls: 1);
        final p = QrisProvider(_FakeCheckout(), qris);

        p.startCheckout(packageCode: 'WEEK'); // ref1
        async.flushMicrotasks();
        async.elapse(
          const Duration(seconds: 6),
        ); // query ref1 sedang jalan (selesai di 13s)
        p.startCheckout(packageCode: 'WEEK'); // ref2 menggantikan
        async.flushMicrotasks();
        async.elapse(
          const Duration(seconds: 5),
        ); // 11s: query ref1 belum selesai

        async.elapse(
          const Duration(seconds: 3),
        ); // 14s: query ref1 selesai dengan "paid"
        expect(p.current?.partnerRefNo, 'ref2');
        expect(
          p.paid,
          isFalse,
          reason: 'paid milik checkout lama tidak boleh menandai checkout baru',
        );
        p.dispose();
      });
    },
  );

  group('status untuk user', () {
    QrisQueryResponse r({
      String status = 'pending',
      String? latest,
      bool paid = false,
      String? message,
    }) => QrisQueryResponse(
      ok: true,
      partnerRefNo: 'ref',
      latestStatus: latest,
      isPaid: paid,
      status: status,
      message: message,
    );

    test('pesan teknis gateway tidak pernah tampil', () {
      final e = r(message: 'Gagal menghubungi gateway: ReadTimeout(...)');
      expect(e.isUnknown, isTrue);
      expect(e.statusText, 'Status belum bisa dicek, kami coba lagi otomatis');
      expect(r(message: 'Koneksi ke gateway timeout').isUnknown, isTrue);
    });

    test('dipetakan dari field status', () {
      expect(
        r(latest: '03', message: 'Menunggu pembayaran').statusText,
        'Menunggu pembayaran',
      );
      expect(
        r(latest: '00', paid: true, status: 'paid').statusText,
        'Pembayaran berhasil',
      );
      expect(
        r(
          status: 'expired',
          message: 'Invoice kedaluwarsa, silakan checkout ulang',
        ).statusText,
        'QR kedaluwarsa',
      );
    });
  });

  group('Saya sudah bayar', () {
    test('menunggu: hasil pending, tombol sempat loading', () {
      fakeAsync((async) {
        final qris = _FakeQris(const Duration(milliseconds: 300));
        final p = QrisProvider(_FakeCheckout(), qris);
        p.startCheckout(packageCode: 'WEEK');
        async.flushMicrotasks();

        QrisCheckResult? res;
        p.refreshOnce().then((v) => res = v);
        async.flushMicrotasks();
        expect(p.checking, isTrue);
        async.elapse(const Duration(milliseconds: 400));
        expect(res, QrisCheckResult.pending);
        expect(p.checking, isFalse);
        p.dispose();
      });
    });

    test(
      'ikut pengecekan otomatis yang sedang jalan, tidak menambah query',
      () {
        fakeAsync((async) {
          final qris = _FakeQris(const Duration(seconds: 3), paidAfterCalls: 1);
          final p = QrisProvider(_FakeCheckout(), qris);
          p.startCheckout(packageCode: 'WEEK');
          async.flushMicrotasks();
          async.elapse(const Duration(seconds: 6)); // polling mulai di 5s

          QrisCheckResult? res;
          p.refreshOnce().then((v) => res = v);
          async.elapse(const Duration(seconds: 3));
          expect(res, QrisCheckResult.paid);
          expect(qris.calls, 1);
          p.dispose();
        });
      },
    );

    test('koneksi gagal: hasil failed, status tidak berubah', () {
      fakeAsync((async) {
        final qris = _FakeQris(const Duration(milliseconds: 100))..fail = true;
        final p = QrisProvider(_FakeCheckout(), qris);
        p.startCheckout(packageCode: 'WEEK');
        async.flushMicrotasks();

        QrisCheckResult? res;
        p.refreshOnce().then((v) => res = v);
        async.elapse(const Duration(milliseconds: 200));
        expect(res, QrisCheckResult.failed);
        expect(p.status, QrisStatus.pending);
        p.dispose();
      });
    });
  });

  test(
    'hitung mundur habis dan belum dibayar: kedaluwarsa, polling berhenti',
    () {
      fakeAsync((async) {
        final qris = _FakeQris(const Duration(milliseconds: 100));
        final p = QrisProvider(_FakeCheckout(), qris);
        p.startCheckout(packageCode: 'WEEK');
        async.flushMicrotasks();

        p.expireIfUnpaid();
        async.elapse(const Duration(milliseconds: 200));
        expect(p.expired, isTrue);
        final calls = qris.calls;
        async.elapse(const Duration(seconds: 30));
        expect(
          qris.calls,
          calls,
          reason: 'tidak ada polling setelah kedaluwarsa',
        );
        p.dispose();
      });
    },
  );

  test('hitung mundur habis tapi ternyata baru dibayar: berhasil', () {
    fakeAsync((async) {
      final qris = _FakeQris(
        const Duration(milliseconds: 100),
        paidAfterCalls: 1,
      );
      final p = QrisProvider(_FakeCheckout(), qris);
      p.startCheckout(packageCode: 'WEEK');
      async.flushMicrotasks();

      p.expireIfUnpaid();
      async.elapse(const Duration(milliseconds: 200));
      expect(p.paid, isTrue);
      expect(p.expired, isFalse);
      p.dispose();
    });
  });

  test(
    'Buat QR baru: checkout ulang barang yang sama, status kembali menunggu',
    () {
      fakeAsync((async) {
        final checkout = _FakeCheckout();
        final qris = _FakeQris(const Duration(milliseconds: 100));
        final p = QrisProvider(checkout, qris);
        p.startCheckout(journalId: 'j1');
        async.flushMicrotasks();
        p.expireIfUnpaid();
        async.elapse(const Duration(milliseconds: 200));
        expect(p.expired, isTrue);

        p.renew();
        async.flushMicrotasks();
        expect(checkout.lastJournalId, 'j1');
        expect(p.current?.invoiceNumber, 'INV-2');
        expect(p.status, QrisStatus.pending);
        p.dispose();
      });
    },
  );

  group('sudah member seumur hidup (checkout membership dijawab 409)', () {
    late _FakeCheckout checkout;
    late QrisProvider p;

    setUp(() {
      checkout = _FakeCheckout();
      p = QrisProvider(checkout, _FakeQris(Duration.zero));
    });

    tearDown(() => p.dispose());

    test('alreadyMember dengan pesan backend', () async {
      checkout.error = _httpError(409, _lifetimeDetail);
      await p.startCheckout(packageCode: 'LIFETIME');
      expect(p.alreadyMember, isTrue);
      expect(p.error, _lifetimeDetail);
      expect(p.current, isNull);
      expect(p.loading, isFalse);
    });

    test('galat lain: bukan alreadyMember', () async {
      final List<Object> errors = <Object>[
        _httpError(500, 'x'),
        _httpError(422, 'x'),
        Exception('Gateway QRIS sedang sibuk.'),
      ];
      for (final Object error in errors) {
        checkout.error = error;
        await p.startCheckout(packageCode: 'LIFETIME');
        expect(p.alreadyMember, isFalse, reason: '$error');
        expect(p.error, isNotNull);
      }
    });

    test('409 saat membeli journal: bukan alreadyMember', () async {
      checkout.error = _httpError(409, 'x');
      await p.startCheckout(journalId: 'j1');
      expect(p.alreadyMember, isFalse);
    });

    test('checkout berikutnya dan logout: kembali bersih', () async {
      checkout.error = _httpError(409, _lifetimeDetail);
      await p.startCheckout(packageCode: 'LIFETIME');
      checkout.error = null;
      await p.startCheckout(packageCode: 'WEEK');
      expect(p.alreadyMember, isFalse);

      checkout.error = _httpError(409, _lifetimeDetail);
      await p.startCheckout(packageCode: 'LIFETIME');
      expect(p.alreadyMember, isTrue);
      p.reset();
      expect(p.alreadyMember, isFalse);
    });
  });
}
