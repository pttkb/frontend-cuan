import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/response/about_response.dart';
import 'package:cuan_app/pages/menu/terms_page.dart';
import 'package:cuan_app/providers/info_provider.dart';
import 'package:cuan_app/utils/contact.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// Tentang Cuan (E17): muat setelah frame pertama, Coba lagi saat gagal,
/// tarik untuk memuat ulang, email CS bisa dibuka atau disalin.
class AboutUsPage extends StatefulWidget {
  const AboutUsPage({super.key});

  @override
  State<AboutUsPage> createState() => _AboutUsPageState();
}

class _AboutUsPageState extends State<AboutUsPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) context.read<InfoProvider>().fetchAbout();
    });
  }

  Future<void> _refresh() async {
    final p = context.read<InfoProvider>();
    final hadData = p.about != null;
    await p.fetchAbout(force: true);
    if (hadData && p.aboutError != null && mounted) {
      showRefreshFailed(context, p.aboutError!);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = context.watch<InfoProvider>();
    final about = p.about;

    final Widget body;
    final String key;
    if (about == null && p.aboutError != null) {
      key = 'error';
      body = ErrorState(
        title: 'Info aplikasi belum bisa dimuat',
        message: p.aboutError!,
        onRetry: () => p.fetchAbout(force: true),
      );
    } else if (about == null) {
      key = 'loading';
      body = const ArticleSkeleton(paragraphs: 3);
    } else {
      key = 'data';
      body = _AboutContent(about: about);
    }

    final reduce = MediaQuery.disableAnimationsOf(context);
    return Scaffold(
      appBar: AppBar(title: const Text('Tentang Cuan')),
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

class _AboutContent extends StatelessWidget {
  const _AboutContent({required this.about});
  final AboutResponse about;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final email = about.email.trim();
    final version = about.version.trim();

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 40),
      duration: const Duration(milliseconds: 320),
      offset: 10,
      child: child,
    );

    final border = cs.outlineVariant.withValues(alpha: .6);
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        20,
        16,
        20,
        28 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        enter(
          Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Image.asset('assets/icon/icon.png', height: 80),
            ),
          ),
        ),
        const SizedBox(height: 16),
        enter(
          Text(
            'Cuan',
            textAlign: TextAlign.center,
            style: t.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w900,
            ),
          ),
        ),
        if (version.isNotEmpty)
          enter(
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Versi $version',
                textAlign: TextAlign.center,
                style: t.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          ),
        const SizedBox(height: 20),
        if (about.description.trim().isNotEmpty)
          enter(
            SelectableText(
              about.description.trim(),
              style: t.textTheme.bodyLarge?.copyWith(height: 1.6),
            ),
          ),
        const SizedBox(height: 24),
        enter(
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: border),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                if (email.isNotEmpty) ...[
                  ListTile(
                    leading: Icon(Icons.mail_outline, color: cs.primary),
                    title: const Text('Email CS'),
                    subtitle: Text(
                      email,
                      style: TextStyle(
                        color: cs.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    trailing: IconButton(
                      tooltip: 'Salin email',
                      icon: const Icon(Icons.copy_rounded, size: 20),
                      onPressed: () => copyText(
                        ScaffoldMessenger.maybeOf(context),
                        email,
                        'Alamat email disalin.',
                      ),
                    ),
                    onTap: () => contactByEmail(context, email),
                  ),
                  Divider(height: 1, color: border),
                ],
                ListTile(
                  leading: Icon(Icons.help_outline, color: cs.primary),
                  title: const Text('Bantuan'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => Navigator.pushNamed(context, AppRoutes.help),
                ),
                Divider(height: 1, color: border),
                ListTile(
                  leading: Icon(Icons.description_outlined, color: cs.primary),
                  title: const Text('Syarat & Ketentuan'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openLegal(context),
                ),
                Divider(height: 1, color: border),
                ListTile(
                  leading: Icon(Icons.privacy_tip_outlined, color: cs.primary),
                  title: const Text('Kebijakan Privasi'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => openLegal(context, LegalSection.privacy),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
