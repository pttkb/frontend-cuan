import 'package:flutter/material.dart';

import '../../utils/css_color.dart';
import 'indicator_level.dart';
import 'indicator_line_style.dart';
import 'indicator_macd.dart';

/// Nilai plot satu indikator pada bar crosshair (atau bar terakhir).
class IndicatorPlotSnapshot {
  /// Urutan sesuai plot di chart (mis. SMA: [MA, Smoothing MA]); null = tidak ada nilai.
  final List<double?> values;

  /// Khusus Volume: arah bar (true naik, false turun); null untuk indikator lain.
  final bool? isGrowing;

  /// Khusus MACD: arah batang histogram (menentukan warnanya); null untuk indikator lain.
  final MacdTrend? macdTrend;

  const IndicatorPlotSnapshot({
    required this.values,
    this.isGrowing,
    this.macdTrend,
  });

  /// JSON dari chart: `{ "values": [num|null, ...], "isGrowing"?: bool, "macdTrend"?: String }`.
  factory IndicatorPlotSnapshot.fromJson(Map<String, dynamic> json) =>
      IndicatorPlotSnapshot(
        values: <double?>[
          for (final dynamic value in json['values'] as List<dynamic>)
            (value as num?)?.toDouble(),
        ],
        isGrowing: json['isGrowing'] as bool?,
        macdTrend: switch (json['macdTrend']) {
          final String name => MacdTrend.values.byName(name),
          _ => null,
        },
      );
}

/// Snapshot plot per id indikator.
typedef IndicatorPlotValues = Map<String, IndicatorPlotSnapshot>;

class ActiveChartIndicator {
  /// Jumlah desimal saat precision = 'Default'.
  static const int defaultPrecisionDigits = 2;
  static const IndicatorLineStyle defaultSmoothingStyle = IndicatorLineStyle(
    color: Color(0xFFFFEB3B),
  );

  // Default RSI mengikuti TradingView.
  static const Color _defaultLevelColor = Color(0xFF787B86);
  static const IndicatorLevel defaultUpperLevel = IndicatorLevel(
    value: 70,
    style: IndicatorLineStyle(color: _defaultLevelColor, lineStyle: 1),
  );
  static const IndicatorLevel defaultMiddleLevel = IndicatorLevel(
    value: 50,
    style: IndicatorLineStyle(color: Color(0x80787B86), lineStyle: 1),
  );
  static const IndicatorLevel defaultLowerLevel = IndicatorLevel(
    value: 30,
    style: IndicatorLineStyle(color: _defaultLevelColor, lineStyle: 1),
  );
  static const IndicatorFill defaultBandsFill = IndicatorFill(
    color: Color(0x1A7E57C2),
  );
  static const IndicatorGradientFill defaultOverboughtFill =
      IndicatorGradientFill(
        topColor: Color(0xFF4CAF50),
        bottomColor: Color(0x004CAF50),
      );
  static const IndicatorGradientFill defaultOversoldFill =
      IndicatorGradientFill(
        topColor: Color(0x00F23645),
        bottomColor: Color(0xFFF23645),
      );
  static const IndicatorLineStyle defaultBollingerStyle = IndicatorLineStyle(
    color: Color(0xFF4CAF50),
  );

  // Default Volume: warna naik/turun tema app dengan opacity 50%.
  static const Color defaultVolumeGrowingColor = Color(0x8021C07A);
  static const Color defaultVolumeFallingColor = Color(0x80E53935);

  /// Tipe smoothing yang menambah Bollinger Bands di sekitar garis MA (khusus RSI).
  static const String bollingerSmoothingType = 'SMA + Bollinger Bands';

  final String id;
  final String type; // 'sma', 'rsi', 'vol', 'macd'
  String title;
  bool isVisible;
  int? _period;
  Color? color;

  int get period => _period ?? 20;
  set period(int val) => _period = val;

  int? _lineWidth;
  bool? _isLineVisible;
  int? _lineStyle; // 0: solid, 1: dashed, 2: dotted
  String? _source; // 'Close', 'Open', 'High', 'Low', 'HL2', 'HLC3', 'OHLC4'
  int? _offset;
  String? _smoothingType; // 'None', 'SMA', 'EMA', 'RMA', 'WMA', 'VWMA'
  int? _smoothingLength;
  IndicatorLineStyle? _smoothingStyle;
  IndicatorLevel? _upperLevel;
  IndicatorLevel? _middleLevel;
  IndicatorLevel? _lowerLevel;
  IndicatorFill? _bandsFill;
  IndicatorGradientFill? _overboughtFill;
  IndicatorGradientFill? _oversoldFill;
  IndicatorLineStyle? _bollingerStyle;
  Color? _volumeGrowingColor;
  Color? _volumeFallingColor;
  bool? _colorByPreviousClose;
  MacdSettings? _macd;
  double? _bbStdDev;
  String? _precision; // 'Default', '0', '1', etc.
  bool? _labelsOnPriceScale;
  bool? _valuesInStatusLine;
  bool? _inputsInStatusLine;
  String? _plotType; // 'Line', 'Line with breaks', 'Step line', etc.
  bool? _priceLine;

  int get lineWidth => _lineWidth ?? 2;
  set lineWidth(int val) => _lineWidth = val;

  /// Visibilitas garis utama saja (checkbox di tab Style); [isVisible] = seluruh indikator.
  bool get isLineVisible => _isLineVisible ?? true;
  set isLineVisible(bool val) => _isLineVisible = val;

  int get lineStyle => _lineStyle ?? 0;
  set lineStyle(int val) => _lineStyle = val;

  String get source => _source ?? 'Close';
  set source(String val) => _source = val;

  int get offset => _offset ?? 0;
  set offset(int val) => _offset = val;

  String get smoothingType => _smoothingType ?? 'None';
  set smoothingType(String val) => _smoothingType = val;

  int get smoothingLength => _smoothingLength ?? 14;
  set smoothingLength(int val) => _smoothingLength = val;

  IndicatorLineStyle get smoothingStyle =>
      _smoothingStyle ?? defaultSmoothingStyle;
  set smoothingStyle(IndicatorLineStyle val) => _smoothingStyle = val;

  bool get hasSmoothing => smoothingType != 'None';
  bool get hasBollingerBands => smoothingType == bollingerSmoothingType;

  IndicatorLevel get upperLevel => _upperLevel ?? defaultUpperLevel;
  set upperLevel(IndicatorLevel val) => _upperLevel = val;

  IndicatorLevel get middleLevel => _middleLevel ?? defaultMiddleLevel;
  set middleLevel(IndicatorLevel val) => _middleLevel = val;

  IndicatorLevel get lowerLevel => _lowerLevel ?? defaultLowerLevel;
  set lowerLevel(IndicatorLevel val) => _lowerLevel = val;

  /// Isian background di antara level atas & bawah.
  IndicatorFill get bandsFill => _bandsFill ?? defaultBandsFill;
  set bandsFill(IndicatorFill val) => _bandsFill = val;

  /// Gradien di antara garis RSI & level atas saat RSI di atas level atas.
  IndicatorGradientFill get overboughtFill =>
      _overboughtFill ?? defaultOverboughtFill;
  set overboughtFill(IndicatorGradientFill val) => _overboughtFill = val;

  /// Gradien di antara garis RSI & level bawah saat RSI di bawah level bawah.
  IndicatorGradientFill get oversoldFill =>
      _oversoldFill ?? defaultOversoldFill;
  set oversoldFill(IndicatorGradientFill val) => _oversoldFill = val;

  IndicatorLineStyle get bollingerStyle =>
      _bollingerStyle ?? defaultBollingerStyle;
  set bollingerStyle(IndicatorLineStyle val) => _bollingerStyle = val;

  /// Warna batang volume saat naik / turun.
  Color get volumeGrowingColor =>
      _volumeGrowingColor ?? defaultVolumeGrowingColor;
  set volumeGrowingColor(Color val) => _volumeGrowingColor = val;

  Color get volumeFallingColor =>
      _volumeFallingColor ?? defaultVolumeFallingColor;
  set volumeFallingColor(Color val) => _volumeFallingColor = val;

  /// True: arah batang dibanding close sebelumnya; false: dibanding open bar yang sama.
  bool get colorByPreviousClose => _colorByPreviousClose ?? false;
  set colorByPreviousClose(bool val) => _colorByPreviousClose = val;

  MacdSettings get macd => _macd ?? const MacdSettings();
  set macd(MacdSettings val) => _macd = val;

  double get bbStdDev => _bbStdDev ?? 2.0;
  set bbStdDev(double val) => _bbStdDev = val;

  String get precision => _precision ?? 'Default';
  set precision(String val) => _precision = val;

  /// Jumlah desimal nilai indikator di price scale & status line.
  int get precisionDigits => int.tryParse(precision) ?? defaultPrecisionDigits;

  bool get labelsOnPriceScale => _labelsOnPriceScale ?? false;
  set labelsOnPriceScale(bool val) => _labelsOnPriceScale = val;

  bool get valuesInStatusLine => _valuesInStatusLine ?? true;
  set valuesInStatusLine(bool val) => _valuesInStatusLine = val;

  bool get inputsInStatusLine => _inputsInStatusLine ?? true;
  set inputsInStatusLine(bool val) => _inputsInStatusLine = val;

  String get plotType => _plotType ?? 'Line';
  set plotType(String val) => _plotType = val;

  bool get priceLine => _priceLine ?? false;
  set priceLine(bool val) => _priceLine = val;

  /// Nama indikator tanpa input (dipakai di status line saat inputs disembunyikan).
  String get shortTitle => switch (type) {
    'sma' => 'SMA',
    'rsi' => 'RSI',
    'vol' => 'Vol',
    'macd' => 'MACD',
    _ => title,
  };

  /// Judul dengan input utama, mis. "SMA 20 close" / "RSI 14 close".
  /// Input smoothing sengaja tidak dimasukkan supaya legend tetap ringkas.
  String get inputsTitle => switch (type) {
    'sma' || 'rsi' => '$shortTitle $period ${source.toLowerCase()}',
    'vol' => '$shortTitle $period',
    'macd' =>
      '$shortTitle ${macd.fastLength} ${macd.slowLength} '
          '${source.toLowerCase()} ${macd.signalLength}',
    _ => shortTitle,
  };

  ActiveChartIndicator({
    required this.id,
    required this.type,
    required this.title,
    this.isVisible = true,
    int? period,
    this.color,
    int? lineWidth,
    bool? isLineVisible,
    int? lineStyle,
    String? source,
    int? offset,
    String? smoothingType,
    int? smoothingLength,
    IndicatorLineStyle? smoothingStyle,
    IndicatorLevel? upperLevel,
    IndicatorLevel? middleLevel,
    IndicatorLevel? lowerLevel,
    IndicatorFill? bandsFill,
    IndicatorGradientFill? overboughtFill,
    IndicatorGradientFill? oversoldFill,
    IndicatorLineStyle? bollingerStyle,
    Color? volumeGrowingColor,
    Color? volumeFallingColor,
    bool? colorByPreviousClose,
    MacdSettings? macd,
    double? bbStdDev,
    String? precision,
    bool? labelsOnPriceScale,
    bool? valuesInStatusLine,
    bool? inputsInStatusLine,
    String? plotType,
    bool? priceLine,
  }) : _period = period ?? 20,
       _isLineVisible = isLineVisible ?? true,
       _lineWidth = lineWidth ?? 2,
       _lineStyle = lineStyle ?? 0,
       _source = source ?? 'Close',
       _offset = offset ?? 0,
       _smoothingType = smoothingType ?? 'None',
       _smoothingLength = smoothingLength ?? 14,
       _smoothingStyle = smoothingStyle ?? defaultSmoothingStyle,
       _upperLevel = upperLevel ?? defaultUpperLevel,
       _middleLevel = middleLevel ?? defaultMiddleLevel,
       _lowerLevel = lowerLevel ?? defaultLowerLevel,
       _bandsFill = bandsFill ?? defaultBandsFill,
       _overboughtFill = overboughtFill ?? defaultOverboughtFill,
       _oversoldFill = oversoldFill ?? defaultOversoldFill,
       _bollingerStyle = bollingerStyle ?? defaultBollingerStyle,
       _volumeGrowingColor = volumeGrowingColor ?? defaultVolumeGrowingColor,
       _volumeFallingColor = volumeFallingColor ?? defaultVolumeFallingColor,
       _colorByPreviousClose = colorByPreviousClose ?? false,
       _macd = macd ?? const MacdSettings(),
       _bbStdDev = bbStdDev ?? 2.0,
       _precision = precision ?? 'Default',
       _labelsOnPriceScale = labelsOnPriceScale ?? false,
       _valuesInStatusLine = valuesInStatusLine ?? true,
       _inputsInStatusLine = inputsInStatusLine ?? true,
       _plotType = plotType ?? 'Line',
       _priceLine = priceLine ?? false;

  ActiveChartIndicator copyWith({
    String? id,
    String? type,
    String? title,
    bool? isVisible,
    int? period,
    Color? color,
    int? lineWidth,
    bool? isLineVisible,
    int? lineStyle,
    String? source,
    int? offset,
    String? smoothingType,
    int? smoothingLength,
    IndicatorLineStyle? smoothingStyle,
    IndicatorLevel? upperLevel,
    IndicatorLevel? middleLevel,
    IndicatorLevel? lowerLevel,
    IndicatorFill? bandsFill,
    IndicatorGradientFill? overboughtFill,
    IndicatorGradientFill? oversoldFill,
    IndicatorLineStyle? bollingerStyle,
    Color? volumeGrowingColor,
    Color? volumeFallingColor,
    bool? colorByPreviousClose,
    MacdSettings? macd,
    double? bbStdDev,
    String? precision,
    bool? labelsOnPriceScale,
    bool? valuesInStatusLine,
    bool? inputsInStatusLine,
    String? plotType,
    bool? priceLine,
  }) {
    return ActiveChartIndicator(
      id: id ?? this.id,
      type: type ?? this.type,
      title: title ?? this.title,
      isVisible: isVisible ?? this.isVisible,
      period: period ?? this.period,
      color: color ?? this.color,
      lineWidth: lineWidth ?? this.lineWidth,
      isLineVisible: isLineVisible ?? this.isLineVisible,
      lineStyle: lineStyle ?? this.lineStyle,
      source: source ?? this.source,
      offset: offset ?? this.offset,
      smoothingType: smoothingType ?? this.smoothingType,
      smoothingLength: smoothingLength ?? this.smoothingLength,
      smoothingStyle: smoothingStyle ?? this.smoothingStyle,
      upperLevel: upperLevel ?? this.upperLevel,
      middleLevel: middleLevel ?? this.middleLevel,
      lowerLevel: lowerLevel ?? this.lowerLevel,
      bandsFill: bandsFill ?? this.bandsFill,
      overboughtFill: overboughtFill ?? this.overboughtFill,
      oversoldFill: oversoldFill ?? this.oversoldFill,
      bollingerStyle: bollingerStyle ?? this.bollingerStyle,
      volumeGrowingColor: volumeGrowingColor ?? this.volumeGrowingColor,
      volumeFallingColor: volumeFallingColor ?? this.volumeFallingColor,
      colorByPreviousClose: colorByPreviousClose ?? this.colorByPreviousClose,
      macd: macd ?? this.macd,
      bbStdDev: bbStdDev ?? this.bbStdDev,
      precision: precision ?? this.precision,
      labelsOnPriceScale: labelsOnPriceScale ?? this.labelsOnPriceScale,
      valuesInStatusLine: valuesInStatusLine ?? this.valuesInStatusLine,
      inputsInStatusLine: inputsInStatusLine ?? this.inputsInStatusLine,
      plotType: plotType ?? this.plotType,
      priceLine: priceLine ?? this.priceLine,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ActiveChartIndicator &&
          runtimeType == other.runtimeType &&
          id == other.id &&
          type == other.type &&
          title == other.title &&
          isVisible == other.isVisible &&
          period == other.period &&
          color == other.color &&
          lineWidth == other.lineWidth &&
          isLineVisible == other.isLineVisible &&
          lineStyle == other.lineStyle &&
          source == other.source &&
          offset == other.offset &&
          smoothingType == other.smoothingType &&
          smoothingLength == other.smoothingLength &&
          smoothingStyle == other.smoothingStyle &&
          upperLevel == other.upperLevel &&
          middleLevel == other.middleLevel &&
          lowerLevel == other.lowerLevel &&
          bandsFill == other.bandsFill &&
          overboughtFill == other.overboughtFill &&
          oversoldFill == other.oversoldFill &&
          bollingerStyle == other.bollingerStyle &&
          volumeGrowingColor == other.volumeGrowingColor &&
          volumeFallingColor == other.volumeFallingColor &&
          colorByPreviousClose == other.colorByPreviousClose &&
          macd == other.macd &&
          bbStdDev == other.bbStdDev &&
          precision == other.precision &&
          labelsOnPriceScale == other.labelsOnPriceScale &&
          valuesInStatusLine == other.valuesInStatusLine &&
          inputsInStatusLine == other.inputsInStatusLine &&
          plotType == other.plotType &&
          priceLine == other.priceLine;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    type,
    title,
    isVisible,
    period,
    color,
    lineWidth,
    isLineVisible,
    lineStyle,
    source,
    offset,
    smoothingType,
    smoothingLength,
    smoothingStyle,
    upperLevel,
    middleLevel,
    lowerLevel,
    bandsFill,
    overboughtFill,
    oversoldFill,
    bollingerStyle,
    volumeGrowingColor,
    volumeFallingColor,
    colorByPreviousClose,
    macd,
    bbStdDev,
    precision,
    labelsOnPriceScale,
    valuesInStatusLine,
    inputsInStatusLine,
    plotType,
    priceLine,
  ]);

  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    'type': type,
    'title': title,
    'isVisible': isVisible,
    'period': period,
    'color': color?.toCssRgba(),
    'lineWidth': lineWidth,
    'isLineVisible': isLineVisible,
    'lineStyle': lineStyle,
    'source': source,
    'offset': offset,
    'smoothingType': smoothingType,
    'smoothingLength': smoothingLength,
    'smoothingStyle': smoothingStyle.toJson(),
    'bbStdDev': bbStdDev,
    'precisionDigits': precisionDigits,
    'labelsOnPriceScale': labelsOnPriceScale,
    'plotType': plotType,
    'priceLine': priceLine,
    if (type == 'rsi') ...<String, dynamic>{
      'levels': <String, dynamic>{
        'upper': upperLevel.toJson(),
        'middle': middleLevel.toJson(),
        'lower': lowerLevel.toJson(),
      },
      'bandsFill': bandsFill.toJson(),
      'overboughtFill': overboughtFill.toJson(),
      'oversoldFill': oversoldFill.toJson(),
      'bollingerStyle': bollingerStyle.toJson(),
    },
    if (type == 'vol') ...<String, dynamic>{
      'volume': <String, dynamic>{
        'growingColor': volumeGrowingColor.toCssRgba(),
        'fallingColor': volumeFallingColor.toCssRgba(),
        'colorByPreviousClose': colorByPreviousClose,
      },
    },
    if (type == 'macd') 'macd': macd.toJson(),
  };

  // ===================== Penyimpanan di HP =====================
  // Terpisah dari [toJson] (format kiriman ke chart JS: warna CSS, presisi jadi digit, sebagian
  // field tidak ikut). Format simpan memuat SEMUA pengaturan, warna sebagai ARGB.

  Map<String, dynamic> toStorageJson() => <String, dynamic>{
    'v': 1,
    'id': id,
    'type': type,
    'title': title,
    'isVisible': isVisible,
    'period': period,
    'color': color?.toARGB32(),
    'lineWidth': lineWidth,
    'isLineVisible': isLineVisible,
    'lineStyle': lineStyle,
    'source': source,
    'offset': offset,
    'smoothingType': smoothingType,
    'smoothingLength': smoothingLength,
    'smoothingStyle': _lineToStorage(smoothingStyle),
    'upperLevel': _levelToStorage(upperLevel),
    'middleLevel': _levelToStorage(middleLevel),
    'lowerLevel': _levelToStorage(lowerLevel),
    'bandsFill': <String, dynamic>{
      'color': bandsFill.color.toARGB32(),
      'isVisible': bandsFill.isVisible,
    },
    'overboughtFill': _gradientToStorage(overboughtFill),
    'oversoldFill': _gradientToStorage(oversoldFill),
    'bollingerStyle': _lineToStorage(bollingerStyle),
    'volumeGrowingColor': volumeGrowingColor.toARGB32(),
    'volumeFallingColor': volumeFallingColor.toARGB32(),
    'colorByPreviousClose': colorByPreviousClose,
    'macd': <String, dynamic>{
      'fastLength': macd.fastLength,
      'slowLength': macd.slowLength,
      'signalLength': macd.signalLength,
      'oscillatorMaType': macd.oscillatorMaType,
      'signalMaType': macd.signalMaType,
      'histogram': <String, dynamic>{
        'isVisible': macd.histogram.isVisible,
        for (final MacdTrend trend in MacdTrend.values)
          trend.name: macd.histogram.colorOf(trend).toARGB32(),
      },
      'signalStyle': _lineToStorage(macd.signalStyle),
      'zeroLine': _levelToStorage(macd.zeroLine),
    },
    'bbStdDev': bbStdDev,
    'precision': precision,
    'labelsOnPriceScale': labelsOnPriceScale,
    'valuesInStatusLine': valuesInStatusLine,
    'inputsInStatusLine': inputsInStatusLine,
    'plotType': plotType,
    'priceLine': priceLine,
  };

  /// Kebalikan [toStorageJson]; null kalau datanya rusak atau bukan format ini.
  static ActiveChartIndicator? fromStorageJson(Map<String, dynamic> json) {
    try {
      final Map<String, dynamic> m = json['macd'] as Map<String, dynamic>;
      final Map<String, dynamic> h = m['histogram'] as Map<String, dynamic>;
      final Map<String, dynamic> bands = json['bandsFill'] as Map<String, dynamic>;
      return ActiveChartIndicator(
        id: json['id'] as String,
        type: json['type'] as String,
        title: json['title'] as String,
        isVisible: json['isVisible'] as bool,
        period: json['period'] as int,
        color: switch (json['color']) {
          final int argb => Color(argb),
          _ => null,
        },
        lineWidth: json['lineWidth'] as int,
        isLineVisible: json['isLineVisible'] as bool,
        lineStyle: json['lineStyle'] as int,
        source: json['source'] as String,
        offset: json['offset'] as int,
        smoothingType: json['smoothingType'] as String,
        smoothingLength: json['smoothingLength'] as int,
        smoothingStyle: _lineFromStorage(json['smoothingStyle']),
        upperLevel: _levelFromStorage(json['upperLevel']),
        middleLevel: _levelFromStorage(json['middleLevel']),
        lowerLevel: _levelFromStorage(json['lowerLevel']),
        bandsFill: IndicatorFill(
          color: Color(bands['color'] as int),
          isVisible: bands['isVisible'] as bool,
        ),
        overboughtFill: _gradientFromStorage(json['overboughtFill']),
        oversoldFill: _gradientFromStorage(json['oversoldFill']),
        bollingerStyle: _lineFromStorage(json['bollingerStyle']),
        volumeGrowingColor: Color(json['volumeGrowingColor'] as int),
        volumeFallingColor: Color(json['volumeFallingColor'] as int),
        colorByPreviousClose: json['colorByPreviousClose'] as bool,
        macd: MacdSettings(
          fastLength: m['fastLength'] as int,
          slowLength: m['slowLength'] as int,
          signalLength: m['signalLength'] as int,
          oscillatorMaType: m['oscillatorMaType'] as String,
          signalMaType: m['signalMaType'] as String,
          histogram: MacdHistogramStyle(
            isVisible: h['isVisible'] as bool,
            growAbove: Color(h[MacdTrend.growAbove.name] as int),
            fallAbove: Color(h[MacdTrend.fallAbove.name] as int),
            growBelow: Color(h[MacdTrend.growBelow.name] as int),
            fallBelow: Color(h[MacdTrend.fallBelow.name] as int),
          ),
          signalStyle: _lineFromStorage(m['signalStyle']),
          zeroLine: _levelFromStorage(m['zeroLine']),
        ),
        bbStdDev: (json['bbStdDev'] as num).toDouble(),
        precision: json['precision'] as String,
        labelsOnPriceScale: json['labelsOnPriceScale'] as bool,
        valuesInStatusLine: json['valuesInStatusLine'] as bool,
        inputsInStatusLine: json['inputsInStatusLine'] as bool,
        plotType: json['plotType'] as String,
        priceLine: json['priceLine'] as bool,
      );
    } catch (_) {
      return null; // TypeError dari cast: format lama/rusak, abaikan indikator ini
    }
  }

  static Map<String, dynamic> _lineToStorage(IndicatorLineStyle s) => <String, dynamic>{
    'color': s.color.toARGB32(),
    'lineWidth': s.lineWidth,
    'lineStyle': s.lineStyle,
    'isVisible': s.isVisible,
  };

  static IndicatorLineStyle _lineFromStorage(Object? json) {
    final Map<String, dynamic> j = json as Map<String, dynamic>;
    return IndicatorLineStyle(
      color: Color(j['color'] as int),
      lineWidth: j['lineWidth'] as int,
      lineStyle: j['lineStyle'] as int,
      isVisible: j['isVisible'] as bool,
    );
  }

  static Map<String, dynamic> _levelToStorage(IndicatorLevel l) => <String, dynamic>{
    'value': l.value,
    'style': _lineToStorage(l.style),
  };

  static IndicatorLevel _levelFromStorage(Object? json) {
    final Map<String, dynamic> j = json as Map<String, dynamic>;
    return IndicatorLevel(
      value: (j['value'] as num).toDouble(),
      style: _lineFromStorage(j['style']),
    );
  }

  static Map<String, dynamic> _gradientToStorage(IndicatorGradientFill g) => <String, dynamic>{
    'topColor': g.topColor.toARGB32(),
    'bottomColor': g.bottomColor.toARGB32(),
    'isVisible': g.isVisible,
  };

  static IndicatorGradientFill _gradientFromStorage(Object? json) {
    final Map<String, dynamic> j = json as Map<String, dynamic>;
    return IndicatorGradientFill(
      topColor: Color(j['topColor'] as int),
      bottomColor: Color(j['bottomColor'] as int),
      isVisible: j['isVisible'] as bool,
    );
  }
}
