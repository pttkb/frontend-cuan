import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';

/// Satu berita di daftar: hanya tulisan beritanya. Diketuk, terbuka ke bawah: sumber dan jam terbitnya, tombol ke
/// halaman atau PDF aslinya, dan saham yang disebut.
class NewsTile extends StatelessWidget {
  const NewsTile({super.key, required this.item});

  final NewsItem item;

  void _openStock(BuildContext context, String ticker) => Navigator.push(
    context,
    MaterialPageRoute<void>(
      // Nama dan harganya dimuat sendiri oleh halaman saham.
      builder: (_) => StockDetailPage(
        ticker: ticker,
        company: '',
        price: 0,
        change: 0,
        changePct: 0,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    final codes = item.tickers.join(', ');
    return ExpansionTile(
      key: PageStorageKey(item.id), // tetap terbuka walau tergulir jauh
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedAlignment: Alignment.centerLeft,
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      title: Text(
        // Judul IDX hanya nama formulirnya ("Pengumuman RUPS"), sama untuk semua emiten: tanpa kode tidak terbedakan.
        item.isDisclosure && codes.isNotEmpty
            ? '$codes: ${item.title}'
            : item.title,
        style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      children: [
        Text(
          '${item.source} · ${formatWibRecent(item.publishedAt, DateTime.now())}',
          style: muted,
        ),
        if (item.url == null)
          Text('Isi lengkap berita ini belum tersedia.', style: muted),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (item.url != null)
              AppButton(
                label: item.isDisclosure
                    ? 'Buka PDF'
                    : 'Baca di ${item.source}',
                icon: item.isDisclosure
                    ? Icons.picture_as_pdf_outlined
                    : Icons.open_in_new,
                height: AppButton.minHeight,
                fontSize: 14,
                expand: false,
                onPressed: () => openLink(context, item.url),
              ),
            for (final t in item.tickers)
              OutlinedButton(
                onPressed: () => _openStock(context, t),
                child: Text(t),
              ),
          ],
        ),
      ],
    );
  }
}

/// Kerangka [NewsTile] selama memuat, setinggi judul dua baris.
class NewsTileSkeleton extends StatelessWidget {
  const NewsTileSkeleton({super.key});

  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: 12),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SkeletonBox(height: 16),
        SizedBox(height: 6),
        FractionallySizedBox(widthFactor: .7, child: SkeletonBox(height: 16)),
      ],
    ),
  );
}
