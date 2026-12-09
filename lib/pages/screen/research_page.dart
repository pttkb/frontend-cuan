import 'dart:async';

import 'package:cuan_app/utils/wib_time.dart';
import 'package:cuan_app/utils/currency.dart';
import 'package:cuan_app/pages/screen/journal_list_page.dart';
import 'package:cuan_app/pages/screen/research_content_page.dart';
import 'package:cuan_app/providers/journal_feed.dart';
import 'package:cuan_app/providers/journals_provider.dart';
import 'package:cuan_app/data/services/journals_service.dart';
import 'package:cuan_app/components/journal_list_tile.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/hero_cover.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

// ====== MODEL dari API (pastikan path ini sesuai punyamu) ======
import 'package:cuan_app/data/model/journal_models.dart';

class ResearchPage extends StatefulWidget {
  const ResearchPage({super.key});

  @override
  State<ResearchPage> createState() => _ResearchPageState();
}

enum _TabCat { all, research, knowledges }

class _ResearchPageState extends State<ResearchPage> {
  final _searchCtrl = TextEditingController();
  _TabCat _tab = _TabCat.all;

  /// Hasil cari dari server (selama kolom cari berisi).
  late final JournalFeed _search;
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _search = JournalFeed(context.read<JournalsService>());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      context.read<JournalsProvider>().fetchList(); // default: all, latest
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    _searchCtrl.dispose();
    super.dispose();
  }

  String get _filterParam => switch (_tab) {
    _TabCat.all => 'all',
    _TabCat.research => 'research',
    _TabCat.knowledges => 'knowledge',
  };

  String get _keyword => _searchCtrl.text.trim();

  void _runSearch() {
    _debounce?.cancel();
    if (_keyword.isEmpty) {
      _search.clear();
    } else {
      _search.load(JournalQuery(filter: _filterParam, search: _keyword));
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    if (_keyword.isEmpty) {
      _search
          .clear(); // langsung kembali ke tiga baris; hasil yang masih dimuat dibuang
    } else {
      _debounce = Timer(const Duration(milliseconds: 400), _runSearch);
    }
    setState(() {});
  }

  void _setTab(_TabCat tab) {
    if (_tab == tab) return;
    setState(() => _tab = tab);
    if (_keyword.isNotEmpty) _runSearch();
  }

  Future<void> _seeAll(String title, {bool? paid}) => Navigator.of(context)
      .push(
        MaterialPageRoute<void>(
          builder: (_) => JournalListPage(
            title: title,
            query: JournalQuery(filter: _filterParam, paid: paid),
          ),
        ),
      )
      // kembali dari daftar (mungkin habis beli journal): perbarui status kunci
      .then((_) {
        if (mounted) context.read<JournalsProvider>().fetchList();
      });

  /// Map data API (JournalListItem) -> UI card (ResearchItem) + apply filter
  List<ResearchItem> _filteredItems(
    List<JournalListItem> src, {
    bool? premium, // true=premium only, false=free only, null=all
  }) {
    return src.map(ResearchItem.fromJournal).where((e) {
      final okTab = switch (_tab) {
        _TabCat.all => true,
        _TabCat.research => e.category == 'Research',
        _TabCat.knowledges => e.category == 'Knowledges',
      };
      final okPrem = premium == null ? true : (e.isPremium == premium);
      return okTab && okPrem;
    }).toList();
  }

  Future<void> _openContent(ResearchItem item, {String? section}) async {
    await openJournalContent(
      context,
      item,
      heroTag: section == null
          ? null
          : heroCoverTag('journal', section, item.id),
    );
    // Balik dari konten (mungkin habis beli journal / jadi member): refresh status kunci di list
    if (!mounted) return;
    context.read<JournalsProvider>().fetchList();
    _search.refresh(); // hasil cari tetap, status kunci diperbarui
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    final jp = context.watch<JournalsProvider>();
    final loading = jp.loadingList;
    final err = jp.errList;
    final list = jp.items ?? const <JournalListItem>[];

    if (loading && list.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: Text('Research & Reading Corner')),
        body: const PosterSectionsSkeleton(searchBar: true),
      );
    }
    if (err != null && list.isEmpty) {
      return Scaffold(
        appBar: AppBar(title: const Text('Research & Reading Corner')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(err, style: TextStyle(color: cs.error)),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: () => context.read<JournalsProvider>().fetchList(),
                child: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final all = _filteredItems(list);
    final free = _filteredItems(list, premium: false);
    final premium = _filteredItems(list, premium: true);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Research & Reading Corner'),
        centerTitle: true,
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          // Search
          TextField(
            controller: _searchCtrl,
            onChanged: _onSearchChanged,
            textInputAction: TextInputAction.search,
            decoration: InputDecoration(
              hintText: 'Search Here',
              prefixIcon: const Icon(Icons.search),
              filled: true,
              fillColor: cs.surfaceContainerHighest,
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(32),
                borderSide: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: .5),
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(32),
                borderSide: BorderSide(
                  color: cs.outlineVariant.withValues(alpha: .5),
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(32),
                borderSide: BorderSide(color: cs.primary),
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
            ),
          ),
          const SizedBox(height: 16),

          // Tabs
          Row(
            children: [
              _TabChip(
                label: 'All',
                selected: _tab == _TabCat.all,
                onTap: () => _setTab(_TabCat.all),
              ),
              const SizedBox(width: 18),
              _TabChip(
                label: 'Research',
                selected: _tab == _TabCat.research,
                onTap: () => _setTab(_TabCat.research),
              ),
              const SizedBox(width: 18),
              _TabChip(
                label: 'Knowledges',
                selected: _tab == _TabCat.knowledges,
                onTap: () => _setTab(_TabCat.knowledges),
              ),
            ],
          ),
          const SizedBox(height: 14),

          if (_keyword.isNotEmpty)
            _SearchResults(
              feed: _search,
              keyword: _keyword,
              onOpen: (item) => _openContent(item),
            )
          else ...[
            // All Classes
            _SectionTitle(
              'All Classes',
              seeAllKey: const ValueKey('see-all-all'),
              onSeeAll: () => _seeAll('All Classes'),
            ),
            const SizedBox(height: 8),
            _HList(
              section: 'all',
              items: all,
              onOpen: (item) => _openContent(item, section: 'all'),
            ),
            const SizedBox(height: 18),

            // Free
            _SectionTitle(
              'Free',
              seeAllKey: const ValueKey('see-all-free'),
              onSeeAll: () => _seeAll('Free', paid: false),
            ),
            const SizedBox(height: 8),
            _HList(
              section: 'free',
              items: free,
              onOpen: (item) => _openContent(item, section: 'free'),
            ),
            const SizedBox(height: 18),

            // Premium
            _SectionTitle(
              'Premium',
              seeAllKey: const ValueKey('see-all-premium'),
              onSeeAll: () => _seeAll('Premium', paid: true),
            ),
            const SizedBox(height: 8),
            _HList(
              section: 'premium',
              items: premium,
              onOpen: (item) => _openContent(item, section: 'premium'),
            ),
          ],

          const SizedBox(height: 16),
        ],
      ),
    );
  }
}

/* ======================= GRID & CARD ======================= */

const double kResearchCardHeight = 280; // sama seperti Modul
const double kResearchCardAspect = 9 / 16; // portrait
const double kResearchCardWidth = kResearchCardHeight * kResearchCardAspect;

class _HList extends StatelessWidget {
  const _HList({
    required this.section,
    required this.items,
    required this.onOpen,
  });

  final String section; // bagian dari tag hero, unik per daftar
  final List<ResearchItem> items;
  final ValueChanged<ResearchItem> onOpen;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Text(
          'No result',
          style: TextStyle(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      );
    }

    return SizedBox(
      height: kResearchCardHeight,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: EdgeInsets.zero,
        itemCount: items.length,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (context, i) => SizedBox(
          width: kResearchCardWidth,
          child: _ResearchCard(
            item: items[i],
            heroTag: heroCoverTag('journal', section, items[i].id),
            caption: items[i].category,
            onTap: () => onOpen(items[i]),
          ),
        ),
      ),
    );
  }
}

class _ResearchCard extends StatelessWidget {
  const _ResearchCard({
    required this.item,
    required this.onTap,
    required this.caption,
    required this.heroTag,
  });

  final ResearchItem item;
  final String heroTag;
  final VoidCallback onTap;
  final String caption;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant.withValues(alpha: .6)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                const AspectRatio(
                  aspectRatio: kResearchCardAspect,
                  child: SizedBox.expand(),
                ),
                // Cover + gradien ikut "terbang" ke halaman isi (Hero).
                Positioned.fill(
                  child: CoverHero(
                    tag: heroTag,
                    child: HeroCover(
                      url: item.cover,
                      scrim: 1,
                      fallbackIcon: Icons.menu_book_rounded,
                    ),
                  ),
                ),
                if (item.isPremium)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: Row(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: .35),
                            shape: BoxShape.circle,
                          ),
                          child: Padding(
                            padding: const EdgeInsets.all(6),
                            child: Icon(
                              // premium yang sudah kebuka (member / sudah beli) -> gembok terbuka
                              item.hasAccess
                                  ? Icons.lock_open_rounded
                                  : Icons.workspace_premium_rounded,
                              size: 16,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        caption,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .95),
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        item.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          height: 1.2,
                          fontSize: 13,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        journalMeta(item.publishedAt),
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: .85),
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          height: 1.1,
                        ),
                      ),
                      if (item.isLocked && item.priceIdr != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          formatRupiah(item.priceIdr!),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            height: 1.1,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/* ======================= TABS & SECTION ======================= */

class _TabChip extends StatelessWidget {
  const _TabChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: selected ? cs.primary : cs.onSurface.withValues(alpha: .8),
            ),
          ),
          const SizedBox(height: 6),
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            curve: Curves.easeOut,
            width: selected ? 24 : 0,
            height: 3,
            decoration: BoxDecoration(
              color: cs.primary,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
        ],
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text, {this.onSeeAll, this.seeAllKey});
  final String text;
  final VoidCallback? onSeeAll;
  final Key? seeAllKey;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final title = Text(
      text,
      style: t.textTheme.titleSmall?.copyWith(
        fontWeight: FontWeight.w800,
        color: cs.onSurface,
        height: 1.1,
      ),
    );
    if (onSeeAll == null) return title;
    return Row(
      children: [
        Expanded(child: title),
        TextButton(
          key: seeAllKey,
          onPressed: onSeeAll,
          child: const Text('Lihat semua'),
        ),
      ],
    );
  }
}

/// Hasil cari dari server: daftar ke bawah + "Muat lebih banyak".
class _SearchResults extends StatelessWidget {
  const _SearchResults({
    required this.feed,
    required this.keyword,
    required this.onOpen,
  });
  final JournalFeed feed;
  final String keyword;
  final ValueChanged<ResearchItem> onOpen;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: feed,
    builder: (context, _) => JournalFeedList(
      feed: feed,
      shrinkWrap: true,
      // kata kunci belum dikirim (jeda ketik 400 ms): belum ada hasil untuk dinilai
      pending: feed.query?.search != keyword,
      onOpen: onOpen,
      emptyTitle: 'Tidak ditemukan',
      emptyMessage: 'Coba kata kunci lain atau pilih tab lain.',
    ),
  );
}

/* ======================= MODEL (UI) ======================= */

class ResearchItem {
  ResearchItem({
    required this.id,
    required this.title,
    required this.cover,
    required this.category,
    required this.publishedAt,
    required this.isPremium,
    this.priceIdr,
    this.hasAccess = true,
  });

  /// Data API → kartu/baris journal.
  factory ResearchItem.fromJournal(JournalListItem j) => ResearchItem(
    id: j.journalId,
    title: j.title,
    cover:
        j.thumbnailUrl ??
        'https://images.unsplash.com/photo-1559526324-593bc073d938?q=80&w=1600&auto=format&fit=crop',
    category: j.type == 'research' ? 'Research' : 'Knowledges',
    publishedAt: j.publishedAt,
    isPremium: j.isPaid,
    priceIdr: j.priceIdr,
    hasAccess: j.hasAccess,
  );

  String id;
  String title;
  String cover;
  String category; // 'Research' | 'Knowledges'
  DateTime publishedAt;
  bool isPremium;
  int? priceIdr; // harga unlock (premium); null = free / belum diatur admin
  bool hasAccess; // free, member, atau sudah dibeli

  /// Premium yang belum kebuka buat user ini
  bool get isLocked => isPremium && !hasAccess;
}

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// Tanggal & jam terbit dalam WIB, mis. "Oct 14, 10:00 WIB".
String journalMeta(DateTime publishedAt) {
  final dt = toWib(publishedAt);
  final d = dt.day.toString().padLeft(2, '0');
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '${_months[dt.month - 1]} $d, $hh:$mm WIB';
}

/// Buka isi journal. [heroTag] diisi bila dibuka dari kartu (cover terbang).
Future<void> openJournalContent(
  BuildContext context,
  ResearchItem item, {
  String? heroTag,
}) => pushHeroCover<void>(
  context,
  (_) => ResearchContentPage(
    item: item,
    // hint awal saja; status akses final tetap dari API detail
    isSubscriber: !item.isLocked,
    heroTag: heroTag,
  ),
);
