import 'package:flutter_test/flutter_test.dart';
import 'package:cuan_app/utils/rupiah_compact.dart';

void main() {
  test('miliar & triliun', () {
    expect(formatRupiahCompact(206535361000), 'Rp 206,5 M');
    expect(formatRupiahCompact(54470119600), 'Rp 54,5 M');
    expect(formatRupiahCompact(2500000000000), 'Rp 2,5 T');
    expect(formatRupiahCompact(3000000000), 'Rp 3 M');
  });

  test('juta, ribu, kecil', () {
    expect(formatRupiahCompact(450000000), 'Rp 450 Jt');
    expect(formatRupiahCompact(12500), 'Rp 12,5 Rb');
    expect(formatRupiahCompact(500), 'Rp 500');
  });

  test('tanda', () {
    expect(formatRupiahCompact(54470119600, withSign: true), '+Rp 54,5 M');
    expect(formatRupiahCompact(-206535361000, withSign: true), '-Rp 206,5 M');
    expect(formatRupiahCompact(-206535361000), '-Rp 206,5 M');
    expect(formatRupiahCompact(0, withSign: true), 'Rp 0');
    expect(formatRupiahCompact(null), '-');
  });

  test('pembulatan ke satuan di atasnya', () {
    expect(formatRupiahCompact(999990000000), 'Rp 1 T');
  });

  test('dua desimal (Foreign Flow)', () {
    expect(formatRupiahCompact(224085987500, withSign: true, decimals: 2), '+Rp 224,09 M');
    expect(formatRupiahCompact(230096885000, decimals: 2), 'Rp 230,10 M');
    expect(formatRupiahCompact(454182872500, decimals: 2), 'Rp 454,18 M');
    expect(formatRupiahCompact(2482906742500, decimals: 2), 'Rp 2,48 T');
    expect(formatRupiahCompact(-51965312500, decimals: 2), '-Rp 51,97 M');
    expect(formatRupiahCompact(-21367297500, withSign: true, decimals: 2), '-Rp 21,37 M');
  });

  test('dua desimal: desimal dibuang hanya kalau semuanya nol', () {
    expect(formatRupiahCompact(3000000000, decimals: 2), 'Rp 3 M');
    expect(formatRupiahCompact(3500000000, decimals: 2), 'Rp 3,50 M');
    expect(formatRupiahCompact(0, withSign: true, decimals: 2), 'Rp 0');
  });

  test('dua desimal: 999,996 M dibulatkan jadi 1000,00 -> naik ke 1 T', () {
    expect(formatRupiahCompact(999996000000, decimals: 2), 'Rp 1 T');
    expect(formatRupiahCompact(999994000000, decimals: 2), 'Rp 999,99 M');
    // Dengan satu desimal (bawaan) angka yang sama sudah naik satuan.
    expect(formatRupiahCompact(999994000000), 'Rp 1 T');
  });
}
