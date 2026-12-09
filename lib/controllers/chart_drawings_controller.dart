import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'persisted_favorites.dart';

enum ChartDrawingTool {
  fibonacci,
  horizontalLine,
  trendline,
  rectangle,
  path,
  elliottImpulse,
  elliottCorrection,
  elliottTriangle,
  text;

  /// Path & Elliott Wave: polyline multi-titik di chart, satu keluarga "wave"
  /// (`assets/charts/wave_drawings.js`) dengan [name] sebagai jenisnya.
  bool get isWave => switch (this) {
    path || elliottImpulse || elliottCorrection || elliottTriangle => true,
    fibonacci || horizontalLine || trendline || rectangle || text => false,
  };
}

/// Isi gambar pada satu waktu (untuk "Urungkan" setelah hapus semua).
@immutable
class DrawingsSnapshot {
  const DrawingsSnapshot({
    this.showFibonacci = false,
    this.horizontalLines = const <Map<String, dynamic>>[],
    this.trendlines = const <Map<String, dynamic>>[],
    this.rectangles = const <Map<String, dynamic>>[],
    this.waves = const <Map<String, dynamic>>[],
    this.texts = const <Map<String, dynamic>>[],
  });

  final bool showFibonacci;
  final List<Map<String, dynamic>> horizontalLines;
  final List<Map<String, dynamic>> trendlines;
  final List<Map<String, dynamic>> rectangles;
  final List<Map<String, dynamic>> waves;
  final List<Map<String, dynamic>> texts;

  bool get isEmpty =>
      !showFibonacci &&
      horizontalLines.isEmpty &&
      trendlines.isEmpty &&
      rectangles.isEmpty &&
      waves.isEmpty &&
      texts.isEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'horizontalLines': horizontalLines,
    'trendlines': trendlines,
    'rectangles': rectangles,
    'waves': waves,
    'texts': texts,
    'showFibonacci': showFibonacci,
  };

  /// Null kalau isinya bukan format yang dikenal.
  static DrawingsSnapshot? fromJson(Object? json) {
    if (json is! Map) return null;
    List<Map<String, dynamic>> list(String key) {
      final Object? value = json[key];
      if (value is! List) return const <Map<String, dynamic>>[];
      return List<Map<String, dynamic>>.unmodifiable(<Map<String, dynamic>>[
        for (final Object? item in value)
          if (item is Map) Map<String, dynamic>.from(item),
      ]);
    }

    return DrawingsSnapshot(
      showFibonacci: json['showFibonacci'] == true,
      horizontalLines: list('horizontalLines'),
      trendlines: list('trendlines'),
      rectangles: list('rectangles'),
      waves: list('waves'),
      texts: list('texts'),
    );
  }
}

/// State drawing tools di halaman chart TradingView (saham & IHSG).
///
/// Dengan [symbol], gambar disimpan di HP per simbol (kunci `chart.drawings.<SIMBOL>`) dan dimuat
/// lagi saat chart simbol itu dibuka. Koordinatnya waktu & harga, jadi tetap berlaku di timeframe
/// lain.
///
/// Hanya satu tool yang bisa aktif menggambar dalam satu waktu ([activeTool]).
/// List objek drawing selalu diganti instance baru setiap ada perubahan,
/// supaya perbandingan old/new widget di `TvChartWidget` tetap akurat.
class ChartDrawingsController extends ChangeNotifier {
  ChartDrawingTool? _activeTool;
  bool _showFibonacci = false;
  bool _isToolbarVisible = false;
  List<Map<String, dynamic>> _horizontalLines = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _trendlines = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _rectangles = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _waves = const <Map<String, dynamic>>[];
  List<Map<String, dynamic>> _texts = const <Map<String, dynamic>>[];
  final PersistedFavorites<ChartDrawingTool> _favoriteTools =
      PersistedFavorites<ChartDrawingTool>(
        storageKey: 'chart.drawingFavorites',
        defaults: const <ChartDrawingTool>[],
        encode: (ChartDrawingTool tool) => tool.name,
        decode: (String name) => ChartDrawingTool.values.asNameMap()[name],
      );
  bool _isDisposed = false;

  /// Kunci penyimpanan gambar; null = tidak disimpan.
  final String? _storageKey;

  /// Gambar sudah diubah sebelum data tersimpan selesai dimuat: data lama jangan menimpanya.
  bool _hasLocalChanges = false;
  Timer? _saveTimer;
  static const Duration _saveDelay = Duration(milliseconds: 500);

  /// Favorit tampil di toolbar chart, jadi begitu selesai dimuat perlu rebuild.
  ChartDrawingsController({String? symbol})
    : _storageKey = symbol == null || symbol.trim().isEmpty
          ? null
          : 'chart.drawings.${symbol.trim().toUpperCase()}' {
    _favoriteTools.load().then((bool changed) {
      if (changed && !_isDisposed) notifyListeners();
    });
    _loadDrawings();
  }

  Future<void> _loadDrawings() async {
    final String? key = _storageKey;
    if (key == null) return;
    final SharedPreferences prefs = await SharedPreferences.getInstance();
    final String? raw = prefs.getString(key);
    if (raw == null || _isDisposed || _hasLocalChanges) return;
    DrawingsSnapshot? saved;
    try {
      saved = DrawingsSnapshot.fromJson(jsonDecode(raw));
    } on FormatException {
      saved = null;
    }
    if (saved == null || saved.isEmpty) return;
    _apply(saved);
    notifyListeners();
  }

  DrawingsSnapshot get _snapshot => DrawingsSnapshot(
    showFibonacci: _showFibonacci,
    horizontalLines: _horizontalLines,
    trendlines: _trendlines,
    rectangles: _rectangles,
    waves: _waves,
    texts: _texts,
  );

  void _apply(DrawingsSnapshot s) {
    _showFibonacci = s.showFibonacci;
    _horizontalLines = s.horizontalLines;
    _trendlines = s.trendlines;
    _rectangles = s.rectangles;
    _waves = s.waves;
    _texts = s.texts;
  }

  /// Isi gambar berubah: simpan sebentar lagi (perubahan beruntun cukup sekali tulis).
  void _changed() {
    _hasLocalChanges = true;
    if (_storageKey == null) return;
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, _save);
  }

  void _save() {
    _saveTimer?.cancel();
    _saveTimer = null;
    _write(_snapshot);
  }

  void _write(DrawingsSnapshot snapshot) {
    final String? key = _storageKey;
    if (key == null) return;
    SharedPreferences.getInstance().then((SharedPreferences prefs) {
      if (snapshot.isEmpty) {
        prefs.remove(key);
      } else {
        prefs.setString(key, jsonEncode(snapshot.toJson()));
      }
    });
  }

  ChartDrawingTool? get activeTool => _activeTool;
  bool get showFibonacci => _showFibonacci;
  bool get isToolbarVisible => _isToolbarVisible;

  /// Tool favorit, urut sesuai waktu ditambahkan (jadi urutan tombol di toolbar chart).
  Set<ChartDrawingTool> get favoriteTools => _favoriteTools.items;
  bool isFavorite(ChartDrawingTool tool) => _favoriteTools.contains(tool);
  List<Map<String, dynamic>> get horizontalLines => _horizontalLines;
  List<Map<String, dynamic>> get trendlines => _trendlines;
  List<Map<String, dynamic>> get rectangles => _rectangles;

  /// Path & Elliott Wave yang sudah digambar (semua jenis wave dalam satu list).
  List<Map<String, dynamic>> get waves => _waves;

  /// Drawing Text yang sudah ditaruh (format `TextDrawing` di text_drawings.js).
  List<Map<String, dynamic>> get texts => _texts;

  bool isDrawing(ChartDrawingTool tool) => _activeTool == tool;
  bool get isDrawingAny => _activeTool != null;
  bool get isToolbarActive => _isToolbarVisible || isDrawingAny;

  /// Tool wave yang sedang digambar; null kalau tidak ada atau tool aktif bukan wave.
  ChartDrawingTool? get drawingWave =>
      (_activeTool?.isWave ?? false) ? _activeTool : null;

  bool get hasDrawings =>
      _showFibonacci ||
      _horizontalLines.isNotEmpty ||
      _trendlines.isNotEmpty ||
      _rectangles.isNotEmpty ||
      _waves.isNotEmpty ||
      _texts.isNotEmpty;

  void startDrawing(ChartDrawingTool tool) {
    _activeTool = tool;
    if (tool == ChartDrawingTool.fibonacci && !_showFibonacci) {
      _showFibonacci = true;
      _changed();
    }
    notifyListeners();
  }

  void toggleDrawing(ChartDrawingTool tool) =>
      isDrawing(tool) ? stopDrawing() : startDrawing(tool);

  void stopDrawing() {
    if (_activeTool == null) return;
    _activeTool = null;
    notifyListeners();
  }

  /// Dipanggil saat chart selesai menaruh satu objek dari [tool].
  void finishDrawing(ChartDrawingTool tool) {
    if (isDrawing(tool)) stopDrawing();
  }

  void deleteFibonacci() {
    if (_showFibonacci) {
      _showFibonacci = false;
      _changed();
    }
    if (isDrawing(ChartDrawingTool.fibonacci)) _activeTool = null;
    notifyListeners();
  }

  void setHorizontalLines(List<Map<String, dynamic>> lines) {
    final bool same = _sameDrawings(_horizontalLines, lines);
    _horizontalLines = List<Map<String, dynamic>>.unmodifiable(lines);
    if (!same) _changed();
    _syncObjects(ChartDrawingTool.horizontalLine);
  }

  void setTrendlines(List<Map<String, dynamic>> lines) {
    final bool same = _sameDrawings(_trendlines, lines);
    _trendlines = List<Map<String, dynamic>>.unmodifiable(lines);
    if (!same) _changed();
    _syncObjects(ChartDrawingTool.trendline);
  }

  void setRectangles(List<Map<String, dynamic>> rectangles) {
    final bool same = _sameDrawings(_rectangles, rectangles);
    _rectangles = List<Map<String, dynamic>>.unmodifiable(rectangles);
    if (!same) _changed();
    _syncObjects(ChartDrawingTool.rectangle);
  }

  /// Wave baru hanya dikirim chart setelah selesai digambar, jadi mode gambar wave ikut berakhir.
  void setWaves(List<Map<String, dynamic>> waves) {
    final bool same = _sameDrawings(_waves, waves);
    _waves = List<Map<String, dynamic>>.unmodifiable(waves);
    if (!same) _changed();
    _syncObjects(drawingWave);
  }

  void setTexts(List<Map<String, dynamic>> texts) {
    final bool same = _sameDrawings(_texts, texts);
    _texts = List<Map<String, dynamic>>.unmodifiable(texts);
    if (!same) _changed();
    _syncObjects(ChartDrawingTool.text);
  }

  /// Hapus semua gambar; hasilnya bisa dikembalikan lewat [restore] ("Urungkan").
  DrawingsSnapshot clearAll() {
    final DrawingsSnapshot before = _snapshot;
    _activeTool = null;
    _apply(const DrawingsSnapshot());
    if (!before.isEmpty) _changed();
    notifyListeners();
    return before;
  }

  /// Kembalikan isi dari [clearAll]. Kalau controller sudah dibuang (halaman chart ditutup sebelum
  /// "Urungkan" ditekan), isi langsung ditulis ke penyimpanan supaya kembali saat chart dibuka lagi.
  void restore(DrawingsSnapshot snapshot) {
    if (_isDisposed) {
      _write(snapshot);
      return;
    }
    _apply(snapshot);
    _changed();
    notifyListeners();
  }

  void setToolbarVisible(bool visible) {
    if (_isToolbarVisible == visible) return;
    _isToolbarVisible = visible;
    notifyListeners();
  }

  void toggleFavorite(ChartDrawingTool tool) {
    _favoriteTools.toggle(tool);
    notifyListeners();
  }

  void closeToolbar() {
    _isToolbarVisible = false;
    _activeTool = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _isDisposed = true;
    // Perubahan yang belum sempat tersimpan (halaman ditutup < 500 ms setelah menggambar)
    if (_saveTimer != null) _save();
    super.dispose();
  }

  /// Chart mengirim daftar yang isinya sama (mis. daftar kosong saat baru siap): bukan perubahan.
  static bool _sameDrawings(
    List<Map<String, dynamic>> a,
    List<Map<String, dynamic>> b,
  ) => identical(a, b) || (a.isEmpty && b.isEmpty) || jsonEncode(a) == jsonEncode(b);

  /// Objek dari [tool] baru di-update oleh chart, jadi mode gambar tool itu diakhiri.
  void _syncObjects(ChartDrawingTool? tool) {
    if (tool != null && isDrawing(tool)) _activeTool = null;
    notifyListeners();
  }
}
