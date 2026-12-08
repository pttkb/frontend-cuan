import 'package:cuan_app/data/services/stocks_service.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class DaftarBrokerPage extends StatefulWidget {
  const DaftarBrokerPage({super.key});
  @override
  State<DaftarBrokerPage> createState() => _DaftarBrokerPageState();
}

class _DaftarBrokerPageState extends State<DaftarBrokerPage> {
  // 0=Semua, 1=Local, 2=Foreign, 3=BUMN
  int _filter = 1;

  // warna brand sesuai prototype
  static const localColor = Color(0xFFFFC107); // kuning
  static const bumnColor = Color(0xFF00BCD4); // biru
  static const foreignColor = Color(0xFFD32F2F); // merah 600-ish

  Future<List<Map<String, dynamic>>>? _futureBrokers;

  /// Baris yang ikut muncul bertahap: belasan baris pertama, sesaat setelah
  /// data tiba. Baris yang tergulir masuk belakangan tampil biasa.
  final _stagger = StaggerWindow();

  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    // panggil pertama kali setelah widget mounted
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _reload();
    });
  }

  /// mapping filter -> category param backend
  String? get _category {
    switch (_filter) {
      case 1:
        return 'local';
      case 2:
        return 'foreign';
      case 3:
        return 'bumn';
      default:
        return null; // 0 = semua
    }
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final svc = context.read<StocksService>();
    return svc.listBrokers(
      category: _category, // boleh null untuk semua
      limit: 500,
    );
  }

  void _reload() {
    setState(() {
      _futureBrokers = _load();
    });
  }

  Color typeColor(String? rawType, ColorScheme cs) {
    final type = (rawType ?? '').toLowerCase();
    switch (type) {
      case 'local':
        return localColor;
      case 'foreign':
        return foreignColor;
      case 'bumn':
        return bumnColor;
      default:
        return cs.onSurface;
    }
  }

  // ----- Chip helper dengan style ala prototype -----
  Widget pill(BuildContext context, String text, int v, {bool enabled = true}) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    final on = _filter == v;
    final base = cs.onSurface.withOpacity(enabled ? .85 : .35);

    return ChoiceChip(
      label: Text(
        text,
        style: t.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: on ? cs.onSurface : base,
        ),
      ),
      selected: on,
      onSelected: enabled
          ? (_) {
              setState(() {
                _filter = v;
              });
              _reload(); // reload dari backend dengan kategori baru
            }
          : null,
      shape: StadiumBorder(
        side: BorderSide(
          color: on
              ? cs.outline.withOpacity(.6)
              : cs.outline.withOpacity(enabled ? .35 : .25),
        ),
      ),
      backgroundColor: Colors.transparent,
      // Sama dengan pill di Informasi Broker. Dulu surfaceVariant (di tema
      // app sama dengan latar) sehingga pill terpilih nyaris tak terbedakan.
      selectedColor: cs.primary.withOpacity(.12),
      checkmarkColor: cs.primary,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      visualDensity: const VisualDensity(horizontal: -2, vertical: -2),
    );
  }

  /// Legenda warna; jenis yang tidak termasuk filter aktif meredup.
  Widget legend(
    Color c,
    String label,
    TextTheme t,
    ColorScheme cs, {
    required bool active,
  }) => AnimatedOpacity(
    opacity: active ? 1 : .35,
    duration: const Duration(milliseconds: 220),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 12,
          height: 12,
          decoration: BoxDecoration(color: c, shape: BoxShape.circle),
        ),
        const SizedBox(width: 8),
        Text(label, style: t.bodySmall?.copyWith(color: cs.onSurface)),
      ],
    ),
  );
  Widget _header(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Filter chips
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            pill(context, 'Semuanya', 0),
            pill(context, 'Local Broker', 1),
            pill(context, 'Foreign Broker', 2),
            pill(context, 'BUMN', 3),
          ],
        ),
        const SizedBox(height: 10),

        // Legend warna
        Wrap(
          spacing: 16,
          children: [
            legend(
              localColor,
              'Local Broker',
              t,
              cs,
              active: _filter == 0 || _filter == 1,
            ),
            legend(
              foreignColor,
              'Foreign Broker',
              t,
              cs,
              active: _filter == 0 || _filter == 2,
            ),
            legend(
              bumnColor,
              'BUMN',
              t,
              cs,
              active: _filter == 0 || _filter == 3,
            ),
          ],
        ),
        const SizedBox(height: 12),

        // Header kolom
        Row(
          children: [
            Expanded(
              child: Text(
                'Kode',
                style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 3,
              child: Text(
                'Nama',
                style: t.labelLarge?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Divider(height: 1, color: cs.outline.withOpacity(.12)),
      ],
    );
  }

  Widget _row(Map<String, dynamic> r, TextTheme t, ColorScheme cs) {
    final code = r['code'] as String? ?? '';
    final name = r['name'] as String? ?? '';
    final cat = r['category'] as String? ?? '';
    final clr = typeColor(cat, cs);

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Row(
        children: [
          Expanded(
            child: Text(
              code,
              style: t.titleMedium?.copyWith(
                color: clr,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            flex: 3,
            child: Text(
              name,
              style: t.bodyMedium?.copyWith(
                color: cs.onSurface.withOpacity(.75),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _error(TextTheme t) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 40),
    child: Column(
      children: [
        const Icon(Icons.warning_amber_rounded, size: 40),
        const SizedBox(height: 8),
        Text('Gagal memuat broker', style: t.titleMedium),
        const SizedBox(height: 8),
        OutlinedButton.icon(
          onPressed: _reload,
          icon: const Icon(Icons.refresh),
          label: const Text('Coba lagi'),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(
        leading: const BackButton(),
        title: const Text('Daftar Broker'),
        centerTitle: false,
      ),
      // Filter, legenda, dan judul kolom tetap di tempat saat memuat (dulu
      // seluruh halaman diganti skeleton setiap ganti filter); hanya daftar
      // yang diganti skeleton, lalu barisnya muncul bertahap.
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _futureBrokers,
        builder: (context, snap) {
          final loading =
              _futureBrokers == null ||
              snap.connectionState == ConnectionState.waiting;
          final rows = loading
              ? const <Map<String, dynamic>>[]
              : snap.data ?? const <Map<String, dynamic>>[];
          _stagger.mark(hasData: rows.isNotEmpty);

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                sliver: SliverToBoxAdapter(child: _header(context)),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                sliver: loading
                    ? const SliverToBoxAdapter(child: _ListSkeleton())
                    : snap.hasError
                    ? SliverToBoxAdapter(child: _error(t))
                    : rows.isEmpty
                    ? const SliverToBoxAdapter(
                        child: Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(child: Text('Tidak ada broker')),
                        ),
                      )
                    : SliverList.builder(
                        itemCount: rows.length,
                        itemBuilder: (context, i) => StaggerIn(
                          index: i,
                          offset: 8,
                          // Baris pendek (±16 per layar): jeda lebih rapat
                          // supaya baris terakhir di layar tidak lama menunggu.
                          step: const Duration(milliseconds: 30),
                          animate: _stagger.shouldAnimate(i),
                          child: _row(rows[i], t, cs),
                        ),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// Skeleton daftar broker: kode pendek di kiri, nama di kanan.
class _ListSkeleton extends StatelessWidget {
  const _ListSkeleton();
  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat daftar broker',
    child: Shimmer(
      child: Column(
        children: [
          for (var i = 0; i < 10; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  const Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: SkeletonBox(width: 32, height: 16),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 3,
                    child: FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: i.isEven ? .85 : .6,
                      child: const SkeletonBox(height: 12),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}
