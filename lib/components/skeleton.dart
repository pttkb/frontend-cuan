import 'package:flutter/material.dart';

/// Kilau yang menyapu dari kiri ke kanan di atas semua [SkeletonBox] di dalamnya.
///
/// Bungkus satu tata letak utuh dengan satu [Shimmer] supaya sapuannya serempak.
/// Kalau pengaturan HP mematikan animasi, skeleton tampil diam.
class Shimmer extends StatefulWidget {
  final Widget child;
  const Shimmer({super.key, required this.child});

  @override
  State<Shimmer> createState() => _ShimmerState();
}

class _ShimmerState extends State<Shimmer> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final base = dark
        ? Color.alphaBlend(Colors.white.withValues(alpha: .06), cs.surface)
        : Color.alphaBlend(Colors.black.withValues(alpha: .06), cs.surface);
    final highlight = dark
        ? Color.alphaBlend(Colors.white.withValues(alpha: .13), cs.surface)
        : Color.alphaBlend(Colors.black.withValues(alpha: .015), cs.surface);

    return AnimatedBuilder(
      animation: _c,
      child: widget.child,
      builder: (context, child) => ShaderMask(
        blendMode: BlendMode.srcATop,
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.centerLeft,
          end: Alignment.centerRight,
          colors: [base, highlight, base],
          stops: const [0.35, 0.5, 0.65],
          transform: _Slide(_c.value),
        ).createShader(bounds),
        child: child,
      ),
    );
  }
}

/// Geser gradien dari luar kiri (-1 lebar) ke luar kanan (+1 lebar).
class _Slide extends GradientTransform {
  final double t;
  const _Slide(this.t);

  @override
  Matrix4? transform(Rect bounds, {TextDirection? textDirection}) =>
      Matrix4.translationValues(bounds.width * (t * 2 - 1), 0, 0);
}

/// Kotak abu-abu. Warnanya diganti kilau [Shimmer] di atasnya.
class SkeletonBox extends StatelessWidget {
  final double? width;
  final double height;
  final double radius;
  const SkeletonBox({
    super.key,
    this.width,
    required this.height,
    this.radius = 6,
  });

  const SkeletonBox.circle({super.key, required double size})
    : width = size,
      height = size,
      radius = size / 2;

  @override
  Widget build(BuildContext context) => Container(
    width: width,
    height: height,
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(radius),
    ),
  );
}

/// Placeholder chart: batang-batang setinggi acak (tetap, bukan data) dan
/// label sumbu harga di kanan.
class ChartSkeleton extends StatelessWidget {
  final double? height;

  /// false kalau sudah berada di dalam [Shimmer] lain.
  final bool withShimmer;
  const ChartSkeleton({super.key, this.height, this.withShimmer = true});

  // Pola tinggi batang (0..1). Tetap supaya tidak berkedip saat rebuild.
  static const _bars = <double>[
    .42,
    .50,
    .46,
    .58,
    .54,
    .63,
    .60,
    .70,
    .66,
    .74,
    .69,
    .62,
    .66,
    .57,
    .61,
    .52,
    .56,
    .64,
    .60,
    .71,
    .76,
    .72,
    .80,
    .77,
    .70,
    .74,
    .68,
    .73,
  ];

  @override
  Widget build(BuildContext context) {
    final chart = Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: LayoutBuilder(
            builder: (context, c) => Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final h in _bars)
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 2),
                      child: SkeletonBox(height: c.maxHeight * h, radius: 2),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        const Column(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SkeletonBox(width: 36, height: 10),
            SkeletonBox(width: 36, height: 10),
            SkeletonBox(width: 36, height: 10),
            SkeletonBox(width: 36, height: 10),
            SkeletonBox(width: 36, height: 10),
          ],
        ),
      ],
    );
    final body = Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: height == null ? chart : SizedBox(height: height, child: chart),
    );
    if (!withShimmer) return body;
    return Semantics(
      label: 'Memuat chart',
      child: Shimmer(child: body),
    );
  }
}

/// Baris daftar saham: logo, kode + nama, harga + perubahan.
class StockRowSkeleton extends StatelessWidget {
  const StockRowSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
    child: Row(
      children: [
        SkeletonBox.circle(size: 40),
        SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SkeletonBox(width: 64, height: 14),
              SizedBox(height: 8),
              SkeletonBox(width: 140, height: 11),
            ],
          ),
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            SkeletonBox(width: 52, height: 14),
            SizedBox(height: 8),
            SkeletonBox(width: 80, height: 11),
          ],
        ),
      ],
    ),
  );
}

/// Baris label – nilai (mis. Open 735).
class KeyValueSkeleton extends StatelessWidget {
  const KeyValueSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 14),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        SkeletonBox(width: 90, height: 13),
        SkeletonBox(width: 56, height: 13),
      ],
    ),
  );
}

/// Halaman detail saham yang sedang dimuat: header, chip timeframe, chart,
/// tab, dan ringkasan.
class StockDetailSkeleton extends StatelessWidget {
  const StockDetailSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat data saham',
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
        children: [
          const Row(
            children: [
              SkeletonBox.circle(size: 48),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 72, height: 18),
                    SizedBox(height: 8),
                    SkeletonBox(width: 150, height: 12),
                  ],
                ),
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SkeletonBox(width: 64, height: 20),
                  SizedBox(height: 8),
                  SkeletonBox(width: 96, height: 12),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              for (var i = 0; i < 8; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                const Expanded(child: SkeletonBox(height: 34, radius: 10)),
              ],
            ],
          ),
          const SizedBox(height: 12),
          const ChartSkeleton(height: 300, withShimmer: false),
          const SizedBox(height: 16),
          const Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              SkeletonBox(width: 80, height: 14),
              SkeletonBox(width: 100, height: 14),
              SkeletonBox(width: 110, height: 14),
            ],
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < 4; i++) const KeyValueSkeleton(),
        ],
      ),
    ),
  );
}

// ===================== Skeleton umum untuk halaman lain =====================

/// Daftar [count] baris [item] dengan satu kilau, tidak bisa di-scroll.
class SkeletonList extends StatelessWidget {
  final int count;
  final Widget item;
  final EdgeInsetsGeometry padding;
  final String label;
  const SkeletonList({
    super.key,
    required this.item,
    this.count = 8,
    this.padding = EdgeInsets.zero,
    this.label = 'Memuat',
  });

  @override
  Widget build(BuildContext context) => Semantics(
    label: label,
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        shrinkWrap: true,
        padding: padding,
        children: [for (var i = 0; i < count; i++) item],
      ),
    ),
  );
}

/// Baris daftar: gambar kiri (bulat atau kotak), dua baris teks, dan
/// (opsional) dua baris kecil di kanan.
class ListTileSkeleton extends StatelessWidget {
  final double leadingWidth;
  final double leadingHeight;
  final bool circle;
  final bool showLeading;
  final bool trailing;
  final bool subtitle;
  const ListTileSkeleton({
    super.key,
    this.leadingWidth = 40,
    this.leadingHeight = 40,
    this.circle = true,
    this.showLeading = true,
    this.trailing = false,
    this.subtitle = true,
  });

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        if (showLeading) ...[
          SkeletonBox(
            width: leadingWidth,
            height: leadingHeight,
            radius: circle ? leadingHeight / 2 : 10,
          ),
          const SizedBox(width: 14),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const FractionallySizedBox(
                widthFactor: .45,
                child: SkeletonBox(height: 14),
              ),
              if (subtitle) ...[
                const SizedBox(height: 8),
                const FractionallySizedBox(
                  widthFactor: .8,
                  child: SkeletonBox(height: 11),
                ),
              ],
            ],
          ),
        ),
        if (trailing)
          const Padding(
            padding: EdgeInsets.only(left: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                SkeletonBox(width: 52, height: 14),
                SizedBox(height: 8),
                SkeletonBox(width: 80, height: 11),
              ],
            ),
          ),
      ],
    ),
  );
}

/// Beberapa baris teks; baris terakhir lebih pendek.
class ParagraphSkeleton extends StatelessWidget {
  final int lines;
  final double lineHeight;
  const ParagraphSkeleton({super.key, this.lines = 4, this.lineHeight = 12});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (var i = 0; i < lines; i++) ...[
        if (i > 0) const SizedBox(height: 10),
        FractionallySizedBox(
          widthFactor: i == lines - 1 ? .6 : 1,
          child: SkeletonBox(height: lineHeight),
        ),
      ],
    ],
  );
}

/// Halaman teks (Syarat & Ketentuan, About Us, artikel journal).
class ArticleSkeleton extends StatelessWidget {
  final bool image;
  final int paragraphs;
  const ArticleSkeleton({super.key, this.image = false, this.paragraphs = 4});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat isi',
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
        children: [
          const FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: .75,
            child: SkeletonBox(height: 22),
          ),
          const SizedBox(height: 10),
          const Align(
            alignment: Alignment.centerLeft,
            child: SkeletonBox(width: 140, height: 11),
          ),
          const SizedBox(height: 20),
          if (image) ...[
            const AspectRatio(
              aspectRatio: 16 / 9,
              child: SkeletonBox(height: double.infinity, radius: 16),
            ),
            const SizedBox(height: 20),
          ],
          for (var i = 0; i < paragraphs; i++) ...[
            const ParagraphSkeleton(lines: 4),
            const SizedBox(height: 22),
          ],
        ],
      ),
    ),
  );
}

/// Kartu poster tegak (playlist video, journal).
class PosterSkeleton extends StatelessWidget {
  final double width;
  final double height;
  const PosterSkeleton({super.key, required this.width, required this.height});

  @override
  Widget build(BuildContext context) =>
      SkeletonBox(width: width, height: height, radius: 16);
}

/// Halaman berisi kartu poster: (opsional) kotak pencarian, (opsional) hero
/// 16:9, lalu beberapa seksi judul + baris poster. Dipakai Modul dan Journal.
class PosterSectionsSkeleton extends StatelessWidget {
  final bool searchBar;
  final bool hero;
  final double posterHeight;
  final int sections;
  const PosterSectionsSkeleton({
    super.key,
    this.searchBar = false,
    this.hero = false,
    this.posterHeight = 245,
    this.sections = 2,
  });

  @override
  Widget build(BuildContext context) {
    final posterWidth = posterHeight * 9 / 16;
    return Semantics(
      label: 'Memuat konten',
      child: Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 12, 0, 0),
          children: [
            if (searchBar) ...[
              const Padding(
                padding: EdgeInsets.only(right: 16),
                child: SkeletonBox(height: 52, radius: 26),
              ),
              const SizedBox(height: 16),
              const Row(
                children: [
                  SkeletonBox(width: 36, height: 14),
                  SizedBox(width: 20),
                  SkeletonBox(width: 72, height: 14),
                  SizedBox(width: 20),
                  SkeletonBox(width: 86, height: 14),
                ],
              ),
              const SizedBox(height: 20),
            ],
            if (hero) ...[
              const Padding(
                padding: EdgeInsets.only(right: 16),
                child: AspectRatio(
                  aspectRatio: 16 / 9,
                  child: SkeletonBox(height: double.infinity, radius: 16),
                ),
              ),
              const SizedBox(height: 20),
            ],
            for (var s = 0; s < sections; s++) ...[
              // Align: di dalam ListView lebar anak dipaksa penuh.
              const Align(
                alignment: Alignment.centerLeft,
                child: SkeletonBox(width: 120, height: 16),
              ),
              const SizedBox(height: 12),
              // Kartu ketiga sengaja terpotong di tepi layar, seperti aslinya.
              SizedBox(
                height: posterHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: 3,
                  separatorBuilder: (_, __) => const SizedBox(width: 12),
                  itemBuilder: (_, __) =>
                      PosterSkeleton(width: posterWidth, height: posterHeight),
                ),
              ),
              const SizedBox(height: 20),
            ],
          ],
        ),
      ),
    );
  }
}

/// Grid poster 2 kolom (hasil cari Modul).
class PosterGridSkeleton extends StatelessWidget {
  final double childAspectRatio;
  const PosterGridSkeleton({super.key, this.childAspectRatio = .62});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat hasil',
    child: Shimmer(
      child: GridView.count(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        crossAxisCount: 2,
        mainAxisSpacing: 14,
        crossAxisSpacing: 14,
        childAspectRatio: childAspectRatio,
        children: [
          for (var i = 0; i < 4; i++)
            const SkeletonBox(height: double.infinity, radius: 16),
        ],
      ),
    ),
  );
}

/// Detail playlist video: gambar besar di atas, progres, deskripsi, daftar part.
class VideoDetailSkeleton extends StatelessWidget {
  /// [cover] false: tanpa kotak cover 16:9 dan tanpa scroll sendiri, untuk
  /// dipasang di bawah header cover asli (mis. tujuan Hero).
  const VideoDetailSkeleton({super.key, this.cover = true});

  final bool cover;

  @override
  Widget build(BuildContext context) {
    final body = Padding(
      padding: const EdgeInsets.fromLTRB(16, 18, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              SkeletonBox(width: 90, height: 14),
              Spacer(),
              SkeletonBox(width: 110, height: 32, radius: 16),
            ],
          ),
          const SizedBox(height: 22),
          const SkeletonBox(width: 110, height: 16),
          const SizedBox(height: 10),
          const ParagraphSkeleton(lines: 2),
          const SizedBox(height: 22),
          const SkeletonBox(width: 80, height: 16),
          const SizedBox(height: 12),
          Row(
            children: [
              for (var i = 0; i < 2; i++) ...[
                const Expanded(
                  child: AspectRatio(
                    aspectRatio: .62,
                    child: SkeletonBox(height: double.infinity, radius: 16),
                  ),
                ),
                const SizedBox(width: 12),
              ],
            ],
          ),
        ],
      ),
    );
    if (!cover) {
      return Semantics(
        label: 'Memuat video',
        child: Shimmer(child: body),
      );
    }
    return Semantics(
      label: 'Memuat video',
      child: Shimmer(
        child: ListView(
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          children: [
            const AspectRatio(
              aspectRatio: 16 / 9,
              child: SkeletonBox(height: double.infinity, radius: 0),
            ),
            body,
          ],
        ),
      ),
    );
  }
}

/// Profil: avatar + nama, lalu baris-baris data.
class ProfileSkeleton extends StatelessWidget {
  const ProfileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat profil',
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(22, 16, 22, 0),
        children: [
          const Row(
            children: [
              SkeletonBox.circle(size: 72),
              SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SkeletonBox(width: 140, height: 18),
                    SizedBox(height: 8),
                    SkeletonBox(width: 180, height: 12),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 28),
          for (var i = 0; i < 5; i++) const KeyValueSkeleton(),
        ],
      ),
    ),
  );
}

/// Percakapan: gelembung kiri dan kanan bergantian.
class ChatSkeleton extends StatelessWidget {
  const ChatSkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat percakapan',
    child: Shimmer(
      child: ListView(
        physics: const NeverScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: [
          for (var i = 0; i < 4; i++) ...[
            Align(
              alignment: i.isEven
                  ? Alignment.centerRight
                  : Alignment.centerLeft,
              child: FractionallySizedBox(
                widthFactor: i.isEven ? .55 : .8,
                child: SkeletonBox(height: i.isEven ? 44 : 88, radius: 16),
              ),
            ),
            const SizedBox(height: 14),
          ],
        ],
      ),
    ),
  );
}
