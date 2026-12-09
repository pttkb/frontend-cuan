import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/info_provider.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:provider/provider.dart';

enum LegalSection { terms, privacy }

/// Buka Syarat & Ketentuan di bagian [section]
/// (link "Kebijakan Privasi" langsung ke tabnya, E7).
Future<void> openLegal(
  BuildContext context, [
  LegalSection section = LegalSection.terms,
]) => Navigator.pushNamed(context, AppRoutes.terms, arguments: section);

/// `/legal/terms` mengembalikan Syarat & Ketentuan yang sudah digabung dengan
/// Kebijakan Privasi. Dipisah lagi di judul "KEBIJAKAN PRIVASI"; kalau judul
/// itu tidak ada, [privacy] null dan dokumen tampil utuh.
({String terms, String? privacy}) splitLegal(String md) {
  final m = RegExp(
    r'^#{1,3}\s*\**\s*kebijakan privasi',
    multiLine: true,
    caseSensitive: false,
  ).firstMatch(md);
  if (m == null || m.start == 0) return (terms: md.trim(), privacy: null);
  var terms = md.substring(0, m.start).trimRight();
  // Pemisah "---" yang disisipkan backend di antara dua dokumen.
  if (terms.endsWith('---')) {
    terms = terms.substring(0, terms.length - 3).trimRight();
  }
  return (terms: terms, privacy: md.substring(m.start).trim());
}

/// Syarat & Ketentuan + Kebijakan Privasi (E7, E19).
class TermsPage extends StatefulWidget {
  const TermsPage({super.key});

  @override
  State<TermsPage> createState() => _TermsPageState();
}

class _TermsPageState extends State<TermsPage> {
  @override
  void initState() {
    super.initState();
    // Setelah frame pertama: tidak memanggil notifyListeners di tengah build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<InfoProvider>().fetchTerms();
    });
  }

  @override
  Widget build(BuildContext context) {
    final section = ModalRoute.of(context)?.settings.arguments;
    final p = context.watch<InfoProvider>();
    final md = p.termsMd;
    final parts = md == null ? null : splitLegal(md);
    final split = parts?.privacy != null;

    final Widget body;
    final String key;
    if (md == null && p.termsError != null) {
      key = 'error';
      body = ErrorState(
        title: 'Dokumen belum bisa dimuat',
        message: p.termsError!,
        onRetry: () => p.fetchTerms(force: true),
      );
    } else if (parts == null) {
      // Belum ada data = memuat (dulu frame pertama membaca `termsMd!`).
      key = 'loading';
      body = const ArticleSkeleton();
    } else if (!split) {
      key = 'single';
      body = _Doc(md: parts.terms);
    } else {
      key = 'tabs';
      body = TabBarView(
        children: [
          _Doc(md: parts.terms),
          _Doc(md: parts.privacy!),
        ],
      );
    }

    final reduce = MediaQuery.disableAnimationsOf(context);
    return DefaultTabController(
      length: 2,
      initialIndex: section == LegalSection.privacy ? 1 : 0,
      child: Scaffold(
        appBar: AppBar(
          title: Text(split ? 'Ketentuan & Privasi' : 'Syarat & Ketentuan'),
          bottom: split
              ? const TabBar(
                  tabs: [
                    Tab(text: 'Syarat & Ketentuan'),
                    Tab(text: 'Kebijakan Privasi'),
                  ],
                )
              : null,
        ),
        body: AnimatedSwitcher(
          duration: reduce ? Duration.zero : const Duration(milliseconds: 260),
          child: KeyedSubtree(key: ValueKey(key), child: body),
        ),
      ),
    );
  }
}

class _Doc extends StatelessWidget {
  const _Doc({required this.md});
  final String md;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    return CuanRefresh(
      onRefresh: () async {
        final p = context.read<InfoProvider>();
        await p.fetchTerms(force: true);
        if (p.termsError != null && context.mounted) {
          showRefreshFailed(context, p.termsError!);
        }
      },
      // Teks bisa dipilih lewat SelectionArea, bukan `selectable: true`:
      // dengan `selectable`, tautan di dokumen tidak bisa diketuk.
      child: SelectionArea(
        child: Markdown(
          data: md,
          physics: const AlwaysScrollableScrollPhysics(),
          onTapLink: (_, href, _) => openLink(context, href),
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            32 + MediaQuery.paddingOf(context).bottom,
          ),
          styleSheet: MarkdownStyleSheet.fromTheme(t).copyWith(
            h2: t.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            h2Padding: const EdgeInsets.only(top: 8),
            h3: t.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
            h3Padding: const EdgeInsets.only(top: 12),
            p: t.textTheme.bodyMedium?.copyWith(height: 1.55),
            listBullet: t.textTheme.bodyMedium?.copyWith(height: 1.55),
            a: TextStyle(
              color: cs.primary,
              decoration: TextDecoration.underline,
              decorationColor: cs.primary,
            ),
            horizontalRuleDecoration: BoxDecoration(
              border: Border(top: BorderSide(color: cs.outlineVariant)),
            ),
          ),
        ),
      ),
    );
  }
}
