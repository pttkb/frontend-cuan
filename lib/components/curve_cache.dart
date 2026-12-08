import 'package:flutter/animation.dart';

/// Simpanan [CurvedAnimation] untuk kode yang dipanggil berulang (mis.
/// `buildTransitions` route).
///
/// `CurvedAnimation` menempelkan status listener ke induknya saat dibuat dan
/// baru melepasnya di `dispose`. Kalau dibuat langsung di build, setiap build
/// menambah satu listener yang tidak pernah dilepas. Dengan simpanan ini satu
/// kombinasi (induk, kurva) hanya dibuat sekali, lalu dilepas lewat
/// [dispose] (mis. di `Route.dispose`).
class CurveCache {
  final _items = <(Animation<double>, Curve, Curve?), CurvedAnimation>{};

  CurvedAnimation get(
    Animation<double> parent,
    Curve curve, [
    Curve? reverseCurve,
  ]) => _items.putIfAbsent(
    (parent, curve, reverseCurve),
    () => CurvedAnimation(
      parent: parent,
      curve: curve,
      reverseCurve: reverseCurve,
    ),
  );

  void dispose() {
    for (final c in _items.values) {
      c.dispose();
    }
    _items.clear();
  }
}
