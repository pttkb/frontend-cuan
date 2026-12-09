import 'package:cuan_app/components/app_button.dart';
import 'package:cuan_app/components/stagger_in.dart';
import 'package:flutter/material.dart';
import 'package:cuan_app/pages/payments/payment_launcher_page.dart';
import 'package:cuan_app/pages/menu/terms_page.dart';

/// Halaman persetujuan (T&C) sebelum bayar.
/// - `PremiumAgreementPage()`: membership -> lanjut ke QRIS membership, pop hasil bayar.
/// - `PremiumAgreementPage.journal()`: beli satu journal premium -> cuma pop `true` kalau user
///   setuju; checkout journal-nya dijalankan halaman pemanggil (research_content_page.dart).
class PremiumAgreementPage extends StatefulWidget {
  const PremiumAgreementPage({super.key}) : forJournal = false;
  const PremiumAgreementPage.journal({super.key}) : forJournal = true;

  final bool forJournal;

  @override
  State<PremiumAgreementPage> createState() => _PremiumAgreementPageState();
}

class _PremiumAgreementPageState extends State<PremiumAgreementPage> {
  bool _agreed = false;

  Future<void> _goToPayment() async {
    if (widget.forJournal) {
      Navigator.pop(context, true);
      return;
    }

    final result = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PaymentLauncherPage()),
    );

    if (!mounted) return;

    // teruskan hasil ke halaman sebelumnya
    Navigator.pop(context, result);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final forJournal = widget.forJournal;

    // Muncul berurutan saat halaman dibuka.
    var order = 0;
    Widget enter(Widget child) => StaggerIn(
      index: order++,
      step: const Duration(milliseconds: 40),
      duration: const Duration(milliseconds: 300),
      offset: 10,
      child: child,
    );

    return Scaffold(
      appBar: AppBar(
        title: Text(
          forJournal ? 'Persetujuan Pembayaran' : 'Persetujuan Membership',
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  children: [
                    enter(
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 72,
                        color: cs.primary,
                      ),
                    ),
                    const SizedBox(height: 20),
                    enter(
                      Text(
                        forJournal ? 'Journal Premium' : 'Premium Community',
                        textAlign: TextAlign.center,
                        style: t.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    enter(
                      Text(
                        'Sebelum melanjutkan pembayaran, mohon baca informasi berikut:',
                        textAlign: TextAlign.center,
                        style: t.bodyMedium?.copyWith(height: 1.5),
                      ),
                    ),
                    const SizedBox(height: 24),

                    // Beli journal bukan membership -> tidak ada akses komunitas premium
                    if (!forJournal)
                      enter(
                        const _InfoTile(
                          title: 'Akses membership',
                          description:
                              'Setelah pembayaran berhasil dan terverifikasi, akun Anda akan mendapatkan akses ke komunitas premium.',
                        ),
                      ),
                    enter(
                      const _InfoTile(
                        title: 'Metode pembayaran',
                        description:
                            'Pembayaran saat ini hanya tersedia melalui QRIS.',
                      ),
                    ),
                    enter(
                      _InfoTile(
                        title: 'Proses verifikasi',
                        description:
                            'Status ${forJournal ? 'pembayaran' : 'membership'} dapat membutuhkan beberapa saat untuk diperbarui setelah pembayaran berhasil.',
                      ),
                    ),
                    enter(
                      _InfoTile(
                        title: 'Persetujuan',
                        description:
                            'Dengan melanjutkan, Anda menyetujui ketentuan ${forJournal ? 'pembayaran' : 'membership'} yang berlaku di aplikasi ini.',
                        // E7: "ketentuan yang berlaku" kini bisa dibaca.
                        link: Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton.icon(
                            style: TextButton.styleFrom(
                              padding: EdgeInsets.zero,
                              minimumSize: const Size(0, 40),
                            ),
                            onPressed: () => openLegal(context),
                            icon: const Icon(
                              Icons.description_outlined,
                              size: 18,
                            ),
                            label: const Text('Baca Syarat & Ketentuan'),
                          ),
                        ),
                      ),
                    ),

                    const SizedBox(height: 12),

                    enter(
                      CheckboxListTile(
                        value: _agreed,
                        onChanged: (value) {
                          setState(() => _agreed = value ?? false);
                        },
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: const Text(
                          'Saya telah membaca dan menyetujui penjelasan di atas',
                        ),
                      ),
                    ),
                    // Ruang di bawah baris centang supaya tidak menempel
                    // / tertutup tombol saat digulir sampai bawah.
                    const SizedBox(height: 16),
                  ],
                ),
              ),

              const SizedBox(height: 8),
              AppButton(
                label: 'Lanjut ke Pembayaran',
                onPressed: _agreed ? _goToPayment : null,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoTile extends StatelessWidget {
  final String title;
  final String description;

  /// Tautan di bawah deskripsi (mis. ke Syarat & Ketentuan).
  final Widget? link;

  const _InfoTile({required this.title, required this.description, this.link});

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final t = Theme.of(context).textTheme;

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: cs.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: t.titleSmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(description, style: t.bodyMedium?.copyWith(height: 1.45)),
          if (link != null) ...[const SizedBox(height: 4), link!],
        ],
      ),
    );
  }
}
