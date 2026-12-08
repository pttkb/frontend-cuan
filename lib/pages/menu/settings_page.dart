import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/default_avatar.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/qris_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:cuan_app/styles/theme_controller.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _requestedProfile = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Tarik profil bila belum ada, hanya saat halaman pertama dibuka (bukan lagi sesudah logout
    // mengosongkan profil)
    if (_requestedProfile) return;
    _requestedProfile = true;
    final auth = context.read<AuthProvider>();
    if (auth.me == null && !auth.loading) {
      // post-frame supaya aman dari build pertama
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) auth.refreshMe();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final tt = t.textTheme;
    final c = context.watch<ThemeController>();
    final auth = context.watch<AuthProvider>();
    final me = auth.me;

    // switch dianggap ON kalau dark atau system+device dark
    final bool isDarkNow = t.brightness == Brightness.dark;
    final bool switchValue =
        c.mode == ThemeMode.dark || (c.mode == ThemeMode.system && isDarkNow);

    final String displayName = (me?.name.trim().isNotEmpty == true)
        ? me!.name.trim()
        : 'User';
    final String subtitle = [
      if (me?.username?.isNotEmpty == true) '@${me!.username!}',
      me?.email,
    ].where((e) => e != null && e.isNotEmpty).join(' • ');

    // Muncul berurutan saat halaman dibuka: blok profil, lalu tiap baris
    // menu beserta garisnya. Kunci per baris supaya menu superadmin yang
    // muncul belakangan (profil baru termuat) tidak membuat baris lain
    // beranimasi ulang.
    var order = 0;
    Widget enter(String key, Widget child, {bool line = true}) => StaggerIn(
      key: ValueKey(key),
      index: order++,
      step: const Duration(milliseconds: 20),
      duration: const Duration(milliseconds: 240),
      offset: 8,
      child: line
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [child, const _Line()],
            )
          : child,
    );

    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: cs.onBackground),
          onPressed: () => Navigator.pop(context),
        ),
        centerTitle: false,
        titleSpacing: 0,
        title: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFFFEB3B),
            borderRadius: BorderRadius.circular(8),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(.25),
                blurRadius: 8,
                offset: const Offset(0, 3),
              ),
            ],
          ),

          child: const Text(
            'Settings',
            style: TextStyle(fontWeight: FontWeight.w800, color: Colors.black),
          ),
        ),
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          20,
          0,
          20,
          MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          const SizedBox(height: 12),

          // ==== Profile ====
          enter(
            'profile',
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Center(
                child: Column(
                  children: [
                    const DefaultAvatar(radius: 36),
                    const SizedBox(height: 10),
                    _ProfileText(
                      name: displayName,
                      subtitle: subtitle,
                      phone: me?.phone ?? '',
                      loading: auth.loading,
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ==== Items ====
          if (me?.role == 'superadmin') ...[
            enter(
              'Chat AI',
              _SettingsItem(
                label: 'Chat AI',
                onTap: () {
                  Navigator.pushNamed(context, AppRoutes.aiChat);
                },
              ),
            ),
            enter(
              'Screening Berita (AI)',
              _SettingsItem(
                label: 'Screening Berita (AI)',
                onTap: () {
                  Navigator.pushNamed(context, AppRoutes.newsScreening);
                },
              ),
            ),
          ],
          enter(
            'Your Profile',
            _SettingsItem(
              label: 'Your Profile',
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.profile);
              },
            ),
          ),
          enter(
            'Terms & Condition',
            _SettingsItem(
              label: 'Terms & Condition',
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.terms);
              },
            ),
          ),
          enter(
            'Help',
            _SettingsItem(
              label: 'Help',
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.help);
              },
            ),
          ),
          enter(
            'About',
            _SettingsItem(
              label: 'About',
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.aboutUs);
              },
            ),
          ),

          // ==== Tema Mode ====
          enter(
            'tema',
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 14),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Tema Mode',
                      style: tt.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: cs.onBackground,
                      ),
                    ),
                  ),
                  // switch dengan ikon kecil di thumb
                  Theme(
                    data: t.copyWith(
                      switchTheme: t.switchTheme.copyWith(
                        thumbIcon: const WidgetStatePropertyAll(
                          Icon(Icons.nights_stay_rounded, size: 14),
                        ),
                      ),
                    ),
                    child: Switch.adaptive(
                      value: switchValue,
                      onChanged: (v) {
                        // ON = dark, OFF = light (kalau mau dukung 'system', bikin tombol/opsi terpisah)
                        context.read<ThemeController>().setMode(
                          v ? ThemeMode.dark : ThemeMode.light,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),

          enter(
            'Logout',
            _SettingsItem(
              label: 'Logout',
              onTap: () async {
                final ok = await showDialog<bool>(
                  context: context,
                  builder: (_) => AlertDialog(
                    title: const Text('Keluar akun?'),
                    content: const Text('Kamu akan keluar dari aplikasi.'),
                    actions: [
                      TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Batal'),
                      ),
                      FilledButton(
                        onPressed: () => Navigator.pop(context, true),
                        child: const Text('Logout'),
                      ),
                    ],
                  ),
                );
                if (ok != true || !context.mounted) return;

                // 1) Hapus token. Tanpa ini user masih dianggap login saat app dibuka lagi.
                await context.read<AuthProvider>().logout();

                if (!context.mounted) return;
                context.read<QrisProvider>().reset();

                // 2) Kembali ke halaman awal & hapus semua history
                Navigator.of(context).pushNamedAndRemoveUntil(
                  AppRoutes.launch, // '/' sesuai routes-mu
                  (route) => false,
                );
              },
            ),
          ),

          const SizedBox(height: 16),

          // ==== Footer ====
          enter(
            'footer',
            line: false,
            Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Column(
                children: [
                  Text(
                    'Cuan – Version 1.0',
                    style: tt.bodySmall?.copyWith(
                      color: cs.onBackground.withOpacity(.6),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    children: [
                      TextButton(
                        // Belum ada halaman terpisah: diarahkan ke Terms & Condition
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.terms),
                        child: const Text('Terms of use'),
                      ),
                      Text(
                        '|',
                        style: tt.bodySmall?.copyWith(
                          color: cs.onBackground.withOpacity(.4),
                        ),
                      ),
                      TextButton(
                        // Belum ada halaman terpisah: diarahkan ke Terms & Condition
                        onPressed: () =>
                            Navigator.pushNamed(context, AppRoutes.terms),
                        child: const Text('Privacy policy'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Nama, username/email, dan nomor HP. Saat profil selesai dimuat (atau
/// berubah) teks lama memudar ke teks baru dan tingginya ikut membesar
/// halus, bukan langsung melompat dari "User" ke nama asli.
class _ProfileText extends StatelessWidget {
  const _ProfileText({
    required this.name,
    required this.subtitle,
    required this.phone,
    required this.loading,
  });

  final String name;
  final String subtitle;
  final String phone;
  final bool loading;

  static const _duration = Duration(milliseconds: 220);

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    final duration = reduce ? Duration.zero : _duration;
    final muted = tt.bodySmall?.copyWith(
      color: cs.onBackground.withOpacity(.6),
    );

    final text = Column(
      key: ValueKey('$name|$subtitle|$phone'),
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          name,
          style: tt.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
            color: cs.onBackground,
          ),
        ),
        const SizedBox(height: 4),
        if (subtitle.isNotEmpty) Text(subtitle, style: muted),
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(phone, style: muted),
        ],
      ],
    );

    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AnimatedSize(
          duration: duration,
          curve: Curves.easeOutCubic,
          alignment: Alignment.topCenter,
          child: AnimatedSwitcher(
            duration: duration,
            switchInCurve: Curves.easeOut,
            switchOutCurve: Curves.easeIn,
            layoutBuilder: (current, previous) => Stack(
              alignment: Alignment.topCenter,
              children: [...previous, ?current],
            ),
            child: text,
          ),
        ),
        if (loading) ...[
          const SizedBox(width: 8),
          const Padding(
            padding: EdgeInsets.only(top: 3),
            child: CuanSpinner.inline(size: 14),
          ),
        ],
      ],
    );
  }
}

/// Baris menu: riak saat diketuk dan sedikit mengecil (98%) selama ditekan.
class _SettingsItem extends StatefulWidget {
  final String label;
  final VoidCallback? onTap;
  const _SettingsItem({required this.label, this.onTap});

  @override
  State<_SettingsItem> createState() => _SettingsItemState();
}

class _SettingsItemState extends State<_SettingsItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedScale(
      scale: _pressed && !reduce ? .98 : 1,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOut,
      child: InkWell(
        onTap: widget.onTap,
        onHighlightChanged: (v) => setState(() => _pressed = v),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 14),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  widget.label,
                  style: tt.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: cs.onBackground,
                  ),
                ),
              ),
              Icon(Icons.chevron_right, color: cs.onSurface.withOpacity(.5)),
            ],
          ),
        ),
      ),
    );
  }
}

class _Line extends StatelessWidget {
  const _Line();
  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Divider(height: 1, thickness: 1, color: cs.outline.withOpacity(.3));
  }
}
