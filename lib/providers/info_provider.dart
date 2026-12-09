import 'package:cuan_app/data/core/api_error.dart';
import 'package:cuan_app/data/response/about_response.dart';
import 'package:cuan_app/data/response/faq_response.dart';
import 'package:cuan_app/data/services/info_service.dart';
import 'package:flutter/material.dart';

class InfoProvider extends ChangeNotifier {
  final InfoService _svc;
  InfoProvider(this._svc);

  // TERMS
  bool loadingTerms = false;
  String? termsMd;
  String? termsTitle;
  String? termsVersion;
  String? termsError;

  // FAQ
  bool loadingFaq = false;
  FaqResponse? faq;
  String? faqError;

  // ABOUT
  bool loadingAbout = false;
  AboutResponse? about;
  String? aboutError;

  Future<void> fetchTerms({bool force = false}) async {
    if (termsMd != null && !force) return;
    loadingTerms = true;
    termsError = null;
    notifyListeners();
    try {
      final data = await _svc.getTerms();
      // Ekstrak sesuai nama kolom di database (models.py)
      termsMd = data['content_md'];
      termsTitle = data['title'];
      termsVersion = data['version'];
    } catch (e) {
      termsError = friendlyError(
        e,
        fallback: 'Syarat & Ketentuan belum bisa dimuat.',
      );
    } finally {
      loadingTerms = false;
      notifyListeners();
    }
  }

  Future<void> fetchFaq({bool force = false}) async {
    if (faq != null && !force) return;
    loadingFaq = true;
    faqError = null;
    notifyListeners();
    try {
      faq = FaqResponse.fromJson(await _svc.getFaq());
    } catch (e) {
      faqError = friendlyError(
        e,
        fallback: 'Pertanyaan umum belum bisa dimuat.',
      );
    } finally {
      loadingFaq = false;
      notifyListeners();
    }
  }

  Future<void> fetchAbout({bool force = false}) async {
    if (about != null && !force) return;
    loadingAbout = true;
    aboutError = null;
    notifyListeners();
    try {
      about = AboutResponse.fromJson(await _svc.getAbout());
    } catch (e) {
      aboutError = friendlyError(
        e,
        fallback: 'Info aplikasi belum bisa dimuat.',
      );
    } finally {
      loadingAbout = false;
      notifyListeners();
    }
  }
}
