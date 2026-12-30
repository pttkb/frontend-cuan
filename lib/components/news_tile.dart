import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/data/model/news_models.dart';
import 'package:cuan_app/pages/screen/stock_detail_page.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';

/// Buka berita: halaman atau PDF aslinya di luar app. Berita tanpa link (Invezgo) tampil judul lengkapnya, dengan
/// tombol ke saham yang disebut.
Future<void> openNews(BuildContext context, NewsItem item) async {
  if (item.url != null) return openLink(context, item.url);
  final ticker = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _NewsSheet(item),
  );
  if (ticker == null || !context.mounted) return;
  await Navigator.push(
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
}

/// Sumber dan jam terbitnya, mis. "IDX Channel · 10:30 WIB".
String _origin(NewsItem item) =>
    '${item.source} · ${formatWibRecent(item.publishedAt, DateTime.now())}';

/// Satu baris berita: judul, sumber dan jam, kode saham. Dipakai kartu di Home dan halaman News.
class NewsTile extends StatelessWidget {
  const NewsTile({super.key, required this.item, this.titleLines = 3});

  final NewsItem item;
  final int titleLines;

  static const _maxTickers = 3;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final more = item.tickers.length - _maxTickers;
    return InkWell(
      onTap: () => openNews(context, item),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: titleLines,
                    overflow: TextOverflow.ellipsis,
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _origin(item),
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      for (final t in item.tickers.take(_maxTickers))
                        _Ticker(t),
                      if (more > 0) _Ticker('+$more'),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Icon(
              item.url == null
                  ? Icons.chevron_right
                  : item.isDisclosure
                  ? Icons.picture_as_pdf_outlined
                  : Icons.open_in_new,
              size: 18,
              color: cs.onSurfaceVariant,
            ),
          ],
        ),
      ),
    );
  }
}

class _Ticker extends StatelessWidget {
  const _Ticker(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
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
        SizedBox(height: 12),
        FractionallySizedBox(widthFactor: .45, child: SkeletonBox(height: 14)),
      ],
    ),
  );
}

class _NewsSheet extends StatelessWidget {
  const _NewsSheet(this.item);
  final NewsItem item;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final muted = tt.bodySmall?.copyWith(color: cs.onSurfaceVariant);
    return SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        20 + MediaQuery.paddingOf(context).bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            item.title,
            style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          Text(_origin(item), style: muted),
          const SizedBox(height: 4),
          Text('Sumber ini hanya menyediakan judulnya.', style: muted),
          if (item.tickers.isNotEmpty) ...[
            const SizedBox(height: 20),
            Text('Lihat sahamnya', style: tt.titleSmall),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final t in item.tickers)
                  OutlinedButton(
                    onPressed: () => Navigator.pop(context, t),
                    child: Text(t),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
