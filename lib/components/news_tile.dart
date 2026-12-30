import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:flutter/material.dart';

/// Satu berita di daftar: hanya tulisan beritanya, tanpa sumber, jam, dan kode saham (permintaan tim). Diketuk,
/// terbuka ke bawah: tombol ke halaman atau PDF aslinya.
class NewsTile extends StatelessWidget {
  const NewsTile({super.key, required this.item});

  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return ExpansionTile(
      key: PageStorageKey(item.id), // tetap terbuka walau tergulir jauh
      shape: const Border(),
      collapsedShape: const Border(),
      tilePadding: EdgeInsets.zero,
      childrenPadding: const EdgeInsets.only(bottom: 16),
      expandedAlignment: Alignment.centerLeft,
      title: Text(
        item.title,
        style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
      ),
      children: [
        if (item.url == null)
          Text(
            'Isi lengkap berita ini belum tersedia.',
            style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
          )
        else
          AppButton(
            label: item.isDisclosure ? 'Buka PDF' : 'Baca selengkapnya',
            icon: item.isDisclosure
                ? Icons.picture_as_pdf_outlined
                : Icons.open_in_new,
            height: AppButton.minHeight,
            fontSize: 14,
            expand: false,
            onPressed: () => openLink(context, item.url),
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
