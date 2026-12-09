import 'dart:convert';

import 'package:cuan_app/controllers/chart_indicators_controller.dart';
import 'package:cuan_app/data/model/active_chart_indicator.dart';
import 'package:cuan_app/data/model/indicator_level.dart';
import 'package:cuan_app/data/model/indicator_line_style.dart';
import 'package:cuan_app/data/model/indicator_macd.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

ActiveChartIndicator roundTrip(ActiveChartIndicator i) => ActiveChartIndicator.fromStorageJson(
  jsonDecode(jsonEncode(i.toStorageJson())) as Map<String, dynamic>,
)!;

final ActiveChartIndicator customRsi = ActiveChartIndicator(
  id: 'rsi_1',
  type: 'rsi',
  title: 'RSI 21 hl2',
  isVisible: false,
  period: 21,
  color: const Color(0xFF123456),
  lineWidth: 3,
  isLineVisible: false,
  lineStyle: 2,
  source: 'HL2',
  offset: 2,
  smoothingType: ActiveChartIndicator.bollingerSmoothingType,
  smoothingLength: 9,
  smoothingStyle: const IndicatorLineStyle(color: Color(0x80FF0000), lineWidth: 2, lineStyle: 1, isVisible: false),
  upperLevel: const IndicatorLevel(value: 80, style: IndicatorLineStyle(color: Color(0xFF00FF00))),
  middleLevel: const IndicatorLevel(value: 55, style: IndicatorLineStyle(color: Color(0xFF0000FF), lineStyle: 2)),
  lowerLevel: const IndicatorLevel(value: 20.5, style: IndicatorLineStyle(color: Color(0xFFABCDEF))),
  bandsFill: const IndicatorFill(color: Color(0x33112233), isVisible: false),
  overboughtFill: const IndicatorGradientFill(topColor: Color(0xFF010203), bottomColor: Color(0x00040506)),
  oversoldFill: const IndicatorGradientFill(topColor: Color(0x00070809), bottomColor: Color(0xFF0A0B0C), isVisible: false),
  bollingerStyle: const IndicatorLineStyle(color: Color(0xFF999999), lineWidth: 4),
  bbStdDev: 2.5,
  precision: '3',
  labelsOnPriceScale: false,
  valuesInStatusLine: false,
  inputsInStatusLine: false,
  plotType: 'Step line',
  priceLine: true,
);

void main() {
  setUp(() => SharedPreferences.setMockInitialValues(<String, Object>{}));

  test('RSI dengan semua pengaturan diubah: simpan lalu muat = sama', () {
    expect(roundTrip(customRsi), customRsi);
  });

  test('MACD dan Volume dengan pengaturan diubah', () {
    final ActiveChartIndicator macd = ActiveChartIndicator(
      id: 'macd_1',
      type: 'macd',
      title: 'MACD 8 21 close 5',
      macd: const MacdSettings(
        fastLength: 8,
        slowLength: 21,
        signalLength: 5,
        oscillatorMaType: 'SMA',
        signalMaType: 'SMA',
        histogram: MacdHistogramStyle(isVisible: false, growAbove: Color(0xFF111111), fallBelow: Color(0xFF222222)),
        signalStyle: IndicatorLineStyle(color: Color(0xFF333333), lineWidth: 2),
        zeroLine: IndicatorLevel(value: 0, style: IndicatorLineStyle(color: Color(0xFF444444), isVisible: false)),
      ),
    );
    final ActiveChartIndicator vol = ActiveChartIndicator(
      id: 'vol_1',
      type: 'vol',
      title: 'Vol 10',
      period: 10,
      volumeGrowingColor: const Color(0x8000FF00),
      volumeFallingColor: const Color(0x80FF0000),
      colorByPreviousClose: true,
    );
    expect(roundTrip(macd), macd);
    expect(roundTrip(vol), vol);
    expect(roundTrip(ActiveChartIndicator(id: 'sma_1', type: 'sma', title: 'SMA 20 close')),
        ActiveChartIndicator(id: 'sma_1', type: 'sma', title: 'SMA 20 close'));
  });

  test('data rusak -> null, bukan crash', () {
    expect(ActiveChartIndicator.fromStorageJson(<String, dynamic>{'id': 1}), isNull);
    expect(ActiveChartIndicator.fromStorageJson(<String, dynamic>{}), isNull);
  });

  test('indikator aktif dimuat lagi di chart berikutnya (berlaku untuk semua saham)', () async {
    final ChartIndicatorsController a = ChartIndicatorsController();
    await pumpEventQueue();
    a.add('sma');
    a.add('rsi');
    final ActiveChartIndicator rsi = a.indicators.last;
    final ActiveChartIndicator changed = customRsi.copyWith(id: rsi.id);
    a.update(changed);
    a.toggleVisibility(a.indicators.first.id);
    await pumpEventQueue();
    final List<ActiveChartIndicator> expected = a.indicators;
    a.dispose();

    final ChartIndicatorsController b = ChartIndicatorsController();
    await pumpEventQueue();
    expect(b.indicators, expected);
    b.remove(b.indicators.first.id);
    await pumpEventQueue();
    b.dispose();

    final ChartIndicatorsController c = ChartIndicatorsController();
    await pumpEventQueue();
    expect(c.indicators, <ActiveChartIndicator>[changed]);
    c.dispose();
  });

  test('indikator ditambah sebelum data tersimpan selesai dimuat tidak hilang', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'chart.indicators': jsonEncode(<dynamic>[customRsi.toStorageJson()]),
    });
    final ChartIndicatorsController a = ChartIndicatorsController();
    a.add('sma');
    await pumpEventQueue();
    expect(a.indicators.single.type, 'sma');
    a.dispose();
  });

  test('isi tersimpan rusak diabaikan', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'chart.indicators': '[{"id":1}, 5'});
    final ChartIndicatorsController a = ChartIndicatorsController();
    await pumpEventQueue();
    expect(a.indicators, isEmpty);
    a.dispose();
  });
}
