import 'package:cuan_app/data/services/info_service.dart';
import 'package:cuan_app/providers/info_provider.dart';
import 'package:flutter_test/flutter_test.dart';

class _Svc implements InfoService {
  int about = 0, faq = 0, terms = 0;

  Future<Map<String, dynamic>> _later(Map<String, dynamic> v) =>
      Future.delayed(const Duration(milliseconds: 20), () => v);

  @override
  Future<Map<String, dynamic>> getAbout() {
    about++;
    return _later({'version': '1', 'email': 'cs@contoh.id'});
  }

  @override
  Future<Map<String, dynamic>> getFaq() {
    faq++;
    return _later({'faqs': []});
  }

  @override
  Future<Map<String, dynamic>> getTerms() {
    terms++;
    return _later({'content_md': '# A'});
  }
}

void main() {
  test('dipanggil bersamaan saat masih memuat: satu permintaan saja', () async {
    final svc = _Svc();
    final p = InfoProvider(svc);
    await Future.wait([
      p.fetchAbout(),
      p.fetchAbout(),
      p.fetchAbout(force: true),
      p.fetchFaq(),
      p.fetchFaq(),
      p.fetchTerms(),
      p.fetchTerms(force: true),
    ]);
    expect((svc.about, svc.faq, svc.terms), (1, 1, 1));
    expect(p.about?.email, 'cs@contoh.id');

    // Setelah selesai, force memuat ulang lagi; tanpa force memakai data.
    await p.fetchAbout(force: true);
    await p.fetchAbout();
    expect(svc.about, 2);
  });
}
