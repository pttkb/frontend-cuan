import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/default_avatar.dart';
import 'package:cuan_app/components/logout_sheet.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:cuan_app/components/state_views.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/response/me_response.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/utils/date_id.dart';
import 'package:cuan_app/utils/phone_format.dart';
import 'package:cuan_app/utils/wib_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

/// Profil: data akun sebagai teks (bisa disalin), tombol Ubah Profil, dan
/// Keluar sebagai aksi sekunder (E12, E13, E14).
class ProfilePage extends StatefulWidget {
  const ProfilePage({super.key});

  @override
  State<ProfilePage> createState() => _ProfilePageState();
}

class _ProfilePageState extends State<ProfilePage> {
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && context.read<AuthProvider>().me == null) _load();
    });
  }

  Future<void> _load() async {
    setState(() => _error = null); // kembali ke kerangka saat Coba lagi
    final err = await context.read<AuthProvider>().refreshMe();
    if (!mounted) return;
    setState(() => _error = err);
  }

  /// Tarik untuk memuat ulang. Data lama tetap tampil; kalau gagal, beri tahu.
  Future<void> _refresh() async {
    final err = await context.read<AuthProvider>().refreshMe();
    if (err != null && mounted) showRefreshFailed(context, err);
  }

  Future<void> _edit() async {
    final saved = await Navigator.pushNamed(context, AppRoutes.editProfile);
    if (saved == true && mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Profil tersimpan.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final me = context.watch<AuthProvider>().me;

    final Widget body;
    if (me == null && _error != null) {
      body = ErrorState(
        title: 'Profil belum bisa dimuat',
        message: _error!,
        onRetry: _load,
      );
    } else if (me == null) {
      body = const ProfileSkeleton();
    } else {
      body = CuanRefresh(onRefresh: _refresh, child: _content(context, me));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Profil')),
      body: AnimatedSwitcher(
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 260),
        child: KeyedSubtree(
          // Kunci mengikuti yang tampil: kerangka tidak memudar ke kerangka.
          key: ValueKey(
            me != null ? 'data' : (_error != null ? 'err' : 'load'),
          ),
          child: body,
        ),
      ),
    );
  }

  Widget _content(BuildContext context, MeResponse me) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 30),
      duration: const Duration(milliseconds: 300),
      offset: 8,
      child: child,
    );

    final rows = <(String, String?)>[
      ('Nama Lengkap', me.name),
      ('Username', me.username),
      ('Email', me.email),
      ('Nomor HP', formatPhoneID(me.phone)),
      ('Tanggal Lahir', formatTanggalIso(me.birthDate)),
      ('Tempat Lahir', me.birthPlace),
      ('Domisili', me.domicile),
    ];

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: EdgeInsets.fromLTRB(
        16,
        8,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        enter(_Header(me: me)),
        const SizedBox(height: 20),
        enter(
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: cs.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: BorderSide(color: cs.outlineVariant.withValues(alpha: .6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rows.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 1,
                      indent: 16,
                      endIndent: 16,
                      color: cs.outlineVariant.withValues(alpha: .6),
                    ),
                  _InfoRow(label: rows[i].$1, value: rows[i].$2),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        enter(
          AppButton(
            label: 'Ubah Profil',
            icon: Icons.edit_outlined,
            onPressed: _edit,
          ),
        ),
        const SizedBox(height: 8),
        enter(
          Center(
            child: TextButton.icon(
              style: TextButton.styleFrom(
                foregroundColor: cs.error,
                minimumSize: const Size(160, 48),
              ),
              onPressed: () => confirmLogout(context),
              icon: const Icon(Icons.logout, size: 20),
              label: const Text(
                'Keluar',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.me});
  final MeResponse me;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    return Row(
      children: [
        const DefaultAvatar(radius: 32),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                child: Text(
                  me.name,
                  key: ValueKey(me.name),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(height: 6),
              // E12: dulu "Verified Account" untuk semua user; kini status
              // membership sungguhan dari /users/me.
              _MemberChip(isMember: me.isMember, until: me.memberUntil),
            ],
          ),
        ),
      ],
    );
  }
}

class _MemberChip extends StatelessWidget {
  const _MemberChip({required this.isMember, this.until});
  final bool isMember;
  final String? until;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    String label;
    if (isMember) {
      label = 'Member aktif';
      final raw = until;
      if (raw != null && raw.isNotEmpty) {
        try {
          final d = toWib(parseServerTime(raw));
          label = 'Member aktif s.d. ${formatTanggal(d)}';
        } catch (_) {}
      }
    } else {
      label = 'Belum member';
    }
    final color = isMember ? cs.primary : cs.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: isMember
            ? cs.primary.withValues(alpha: .12)
            : cs.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isMember ? Icons.workspace_premium : Icons.person_outline,
            size: 16,
            color: color,
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              label,
              style: tt.labelMedium?.copyWith(
                color: color,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Satu baris data: label kecil di atas, nilai sebagai teks yang bisa
/// disalin (tekan lama). Kosong -> "Belum diisi".
class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, this.value});
  final String label;
  final String? value;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final v = value?.trim() ?? '';
    final empty = v.isEmpty;
    return InkWell(
      onLongPress: empty
          ? null
          : () {
              Clipboard.setData(ClipboardData(text: v));
              ScaffoldMessenger.of(
                context,
              ).showSnackBar(SnackBar(content: Text('$label disalin.')));
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: t.textTheme.labelMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 4),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 240),
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.centerLeft,
                children: [...previous, ?current],
              ),
              child: Text(
                empty ? 'Belum diisi' : v,
                key: ValueKey(v),
                style: t.textTheme.bodyLarge?.copyWith(
                  color: empty
                      ? cs.onSurfaceVariant.withValues(alpha: .8)
                      : cs.onSurface,
                  fontStyle: empty ? FontStyle.italic : null,
                  fontWeight: empty ? null : FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
