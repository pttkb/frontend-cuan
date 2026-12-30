import 'package:cuan_app/components/news_tile.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/news_feed.dart';
import 'package:flutter/material.dart';

/// Kartu News di Home: berita terbaru dari [feed] dan jalan ke halaman News.
class NewsCard extends StatelessWidget {
  const NewsCard({super.key, required this.feed});

  final NewsFeed feed;

  Future<void> _openAll(BuildContext context) async {
    await Navigator.pushNamed(context, AppRoutes.news);
    feed.refreshIfStale();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      color: theme.colorScheme.surface,
      elevation: 0,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'News',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                TextButton(
                  onPressed: () => _openAll(context),
                  child: const Text('Lihat semua'),
                ),
              ],
            ),
            ListenableBuilder(
              listenable: feed,
              builder: (context, _) => _content(context),
            ),
          ],
        ),
      ),
    );
  }

  Widget _content(BuildContext context) {
    final items = feed.items;
    if (items.isNotEmpty) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, item) in items.indexed) ...[
            if (i > 0) const Divider(height: 1),
            NewsTile(item: item, titleLines: 2),
          ],
        ],
      );
    }
    if (feed.loading || feed.refreshing) {
      return Semantics(
        label: 'Memuat berita',
        child: const Shimmer(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [NewsTileSkeleton(), Divider(height: 1), NewsTileSkeleton()],
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 8, 0, 16),
      child: Text(
        feed.error == null ? 'Belum ada berita.' : 'Berita belum bisa dimuat.',
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}
