import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/hero_cover.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/pages/screen/research_page.dart'
    show ResearchItem, journalMeta;
import 'package:cuan_app/providers/journal_feed.dart';
import 'package:cuan_app/utils/currency.dart';
import 'package:flutter/material.dart';

/// Baris journal untuk daftar ke bawah (hasil cari, "Lihat semua").
class JournalListTile extends StatelessWidget {
  const JournalListTile({super.key, required this.item, required this.onTap});

  final ResearchItem item;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 64,
              height: 86,
              child: HeroCover(
                url: item.cover,
                radius: 10,
                fallbackIcon: Icons.menu_book_rounded,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.category} · ${journalMeta(item.publishedAt)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.labelSmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  if (item.isLocked && item.priceIdr != null) ...[
                    const SizedBox(height: 4),
                    Text(
                      formatRupiah(item.priceIdr!),
                      style: t.textTheme.labelMedium?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (item.isPremium)
              Padding(
                padding: const EdgeInsets.only(left: 8, top: 2),
                child: Icon(
                  // premium yang sudah kebuka (member / sudah beli) -> gembok terbuka
                  item.hasAccess
                      ? Icons.lock_open_rounded
                      : Icons.workspace_premium_rounded,
                  size: 18,
                  color: cs.primary,
                  semanticLabel: item.hasAccess
                      ? 'Premium, terbuka'
                      : 'Premium',
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Isi [JournalFeed]: memuat, gagal, kosong, atau daftar + "Muat lebih banyak".
///
/// [shrinkWrap] = ditaruh di dalam daftar lain (hasil cari di halaman Journal);
/// selain itu jadi daftar yang bisa digulir sendiri.
class JournalFeedList extends StatelessWidget {
  const JournalFeedList({
    super.key,
    required this.feed,
    required this.onOpen,
    required this.emptyTitle,
    required this.emptyMessage,
    this.shrinkWrap = false,
    this.padding = EdgeInsets.zero,
    this.pending = false,
  });

  final JournalFeed feed;
  final ValueChanged<ResearchItem> onOpen;
  final String emptyTitle, emptyMessage;
  final bool shrinkWrap;
  final EdgeInsetsGeometry padding;

  /// Permintaan akan dikirim (mis. jeda ketik): tampil memuat, bukan kosong.
  final bool pending;

  @override
  Widget build(BuildContext context) {
    final List<Widget> children;
    if ((feed.loading || pending) && feed.items.isEmpty) {
      children = [
        const SkeletonList(
          count: 5,
          item: ListTileSkeleton(leadingWidth: 64, leadingHeight: 86),
        ),
      ];
    } else if (feed.error != null && feed.items.isEmpty) {
      children = [
        ErrorState(
          title: 'Gagal memuat',
          message: feed.error!,
          onRetry: feed.reload,
        ),
      ];
    } else if (feed.items.isEmpty) {
      children = [
        EmptyState(
          icon: Icons.search_off_rounded,
          title: emptyTitle,
          message: emptyMessage,
        ),
      ];
    } else {
      children = [
        for (final j in feed.items)
          Builder(
            builder: (_) {
              final item = ResearchItem.fromJournal(j);
              return JournalListTile(
                key: ValueKey(item.id),
                item: item,
                onTap: () => onOpen(item),
              );
            },
          ),
        if (feed.error != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              feed.error!,
              textAlign: TextAlign.center,
              style: TextStyle(color: Theme.of(context).colorScheme.error),
            ),
          ),
        if (feed.hasMore)
          Padding(
            padding: const EdgeInsets.only(top: 12),
            child: AppButton.secondary(
              label: 'Muat lebih banyak',
              loading: feed.loadingMore,
              loadingLabel: 'Memuat…',
              onPressed: feed.loadMore,
            ),
          ),
      ];
    }
    if (shrinkWrap) {
      return Padding(
        padding: padding,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
    }
    return ListView(
      padding: padding,
      physics: const AlwaysScrollableScrollPhysics(),
      children: children,
    );
  }
}
