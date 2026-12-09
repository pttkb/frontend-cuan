import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/data/model/faq_item.dart';
import 'package:cuan_app/providers/info_provider.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Bantuan / FAQ (A25, E19). Bisa dibuka sebelum login, jadi kontak CS
/// selalu ada di bawah, juga saat FAQ kosong atau gagal dimuat.
class HelpPage extends StatefulWidget {
  const HelpPage({super.key});

  @override
  State<HelpPage> createState() => _HelpPageState();
}

class _HelpPageState extends State<HelpPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final p = context.read<InfoProvider>();
      p.fetchFaq();
      p.fetchAbout(); // email CS
    });
  }

  Future<void> _refresh() async {
    final p = context.read<InfoProvider>();
    final hadFaq = p.faq != null;
    await Future.wait([
      p.fetchFaq(force: true),
      if (p.about == null) p.fetchAbout(force: true),
    ]);
    // Daftar lama masih tampil: beri tahu kalau gagal diperbarui.
    if (hadFaq && p.faqError != null && mounted) {
      showRefreshFailed(context, p.faqError!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<InfoProvider>();
    final faq = p.faq;
    final email = p.about?.email.trim() ?? '';

    final Widget body;
    final String key;
    if (faq == null && p.faqError != null) {
      key = 'error';
      body = ErrorState(
        title: 'Bantuan belum bisa dimuat',
        message: p.faqError!,
        onRetry: _refresh,
      );
    } else if (faq == null) {
      key = 'loading';
      body = const SkeletonList(
        label: 'Memuat bantuan',
        padding: EdgeInsets.only(top: 8),
        item: ListTileSkeleton(showLeading: false),
      );
    } else if (faq.faqs.isEmpty) {
      key = 'empty';
      body = EmptyState(
        icon: Icons.help_outline,
        title: 'Belum ada pertanyaan umum',
        message: email.isEmpty
            ? 'Daftar pertanyaan umum sedang disiapkan.'
            : 'Daftar pertanyaan umum sedang disiapkan. '
                  'Ada pertanyaan? Tim CS siap membantu lewat email.',
        action: email.isEmpty
            ? null
            : FilledButton.icon(
                onPressed: () => contactByEmail(context, email),
                icon: const Icon(Icons.mail_outline),
                label: const Text('Email CS'),
              ),
      );
    } else {
      key = 'list';
      body = _FaqList(items: faq.faqs, email: email);
    }

    final reduce = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Bantuan')),
      body: CuanRefresh(
        onRefresh: _refresh,
        child: AnimatedSwitcher(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
          child: KeyedSubtree(key: ValueKey(key), child: body),
        ),
      ),
    );
  }
}

class _FaqList extends StatelessWidget {
  const _FaqList({required this.items, required this.email});
  final List<FaqItem> items;
  final String email;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;

    // Kelompok per kategori, urutan dari backend dipertahankan.
    final groups = <String, List<FaqItem>>{};
    for (final item in items) {
      final cat = (item.category ?? '').trim();
      groups.putIfAbsent(cat.isEmpty ? 'Umum' : cat, () => []).add(item);
    }

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 30),
      duration: const Duration(milliseconds: 300),
      offset: 8,
      child: child,
    );

    final border = cs.outlineVariant.withValues(alpha: .6);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        for (final g in groups.entries)
          enter(
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                    child: Text(
                      g.key,
                      style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: cs.primary,
                      ),
                    ),
                  ),
                  Card(
                    elevation: 0,
                    margin: EdgeInsets.zero,
                    color: cs.surfaceContainerLow,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                      side: BorderSide(color: border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: Column(
                      children: [
                        for (var i = 0; i < g.value.length; i++) ...[
                          if (i > 0) Divider(height: 1, color: border),
                          ExpansionTile(
                            shape: const Border(),
                            collapsedShape: const Border(),
                            title: Text(
                              g.value[i].q,
                              style: tt.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            childrenPadding: const EdgeInsets.fromLTRB(
                              16,
                              0,
                              16,
                              16,
                            ),
                            expandedCrossAxisAlignment:
                                CrossAxisAlignment.start,
                            children: [
                              SelectableText(
                                g.value[i].a,
                                style: tt.bodyMedium?.copyWith(
                                  height: 1.5,
                                  color: cs.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (email.isNotEmpty) ...[
          const SizedBox(height: 16),
          enter(_ContactCard(email: email)),
        ],
      ],
    );
  }
}

class _ContactCard extends StatelessWidget {
  const _ContactCard({required this.email});
  final String email;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      color: cs.primary.withValues(alpha: .08),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.support_agent, color: cs.primary, size: 32),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Masih butuh bantuan?',
                    style: tt.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    email,
                    style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant),
                  ),
                ],
              ),
            ),
            FilledButton(
              onPressed: () => contactByEmail(context, email),
              child: const Text('Email CS'),
            ),
          ],
        ),
      ),
    );
  }
}
