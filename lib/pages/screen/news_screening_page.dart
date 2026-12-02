import 'package:cuan_app/components/verdict_chip.dart';
import 'package:cuan_app/data/model/screening_models.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/screening_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

/// Screening berita satu emiten oleh AI. Khusus superadmin (backend juga memeriksanya).
class NewsScreeningPage extends StatefulWidget {
  const NewsScreeningPage({super.key});

  @override
  State<NewsScreeningPage> createState() => _NewsScreeningPageState();
}

class _NewsScreeningPageState extends State<NewsScreeningPage> {
  final _tickerCtrl = TextEditingController();
  final _focusCtrl = TextEditingController();

  @override
  void dispose() {
    _tickerCtrl.dispose();
    _focusCtrl.dispose();
    super.dispose();
  }

  /// Kode saham yang diketik, atau null (dengan pesan) bila belum benar.
  String? _ticker() {
    final value = _tickerCtrl.text.trim().toUpperCase();
    if (RegExp(r'^[A-Z0-9]{4,6}$').hasMatch(value)) return value;
    _say('Isi kode saham, misalnya WIFI.');
    return null;
  }

  void _say(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<void> _showLatest() async {
    final ticker = _ticker();
    if (ticker == null) return;
    FocusScope.of(context).unfocus();
    final provider = context.read<ScreeningProvider>();
    final result = await provider.loadLatest(ticker);
    if (mounted && result == null && provider.error == null) {
      _say('Belum ada hasil screening untuk $ticker.');
    }
  }

  Future<void> _start() async {
    final ticker = _ticker();
    if (ticker == null) return;
    FocusScope.of(context).unfocus();
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: Text('Screening berita $ticker?'),
        content: const Text(
          'AI akan menilai berita terbaru dan memakai kredit AI setiap kali dijalankan. '
          'Hasil sebelumnya bisa dibuka gratis lewat "Lihat hasil terakhir".',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Jalankan'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await context.read<ScreeningProvider>().start(ticker, _focusCtrl.text);
  }

  Future<void> _save() async {
    final provider = context.read<ScreeningProvider>();
    final count = provider.selected.length;
    final saved = await provider.saveSelected();
    if (mounted && saved) _say('$count berita disimpan sebagai pendukung.');
  }

  @override
  Widget build(BuildContext context) {
    final isSuperadmin =
        context.watch<AuthProvider>().me?.role == 'superadmin';
    if (!isSuperadmin) {
      return Scaffold(
        appBar: AppBar(title: const Text('Screening Berita')),
        body: const Center(child: Text('Halaman ini khusus superadmin.')),
      );
    }

    final provider = context.watch<ScreeningProvider>();
    final job = provider.current;
    final running = job?.isRunning ?? false;
    final waiting = provider.busy || running;
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Screening Berita')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        children: [
          TextField(
            controller: _tickerCtrl,
            textCapitalization: TextCapitalization.characters,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
              LengthLimitingTextInputFormatter(6),
              TextInputFormatter.withFunction(
                (_, value) => value.copyWith(text: value.text.toUpperCase()),
              ),
            ],
            decoration: const InputDecoration(
              labelText: 'Kode saham',
              hintText: 'WIFI',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _focusCtrl,
            maxLength: 500,
            minLines: 1,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Fokus (opsional)',
              hintText: 'mis. utamakan yang berdampak ke laba',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 4),
          FilledButton(
            onPressed: waiting ? null : _start,
            child: const Text('Screening'),
          ),
          TextButton(
            onPressed: provider.busy ? null : _showLatest,
            child: const Text('Lihat hasil terakhir'),
          ),
          if (waiting) ...[
            const SizedBox(height: 8),
            const LinearProgressIndicator(),
            const SizedBox(height: 8),
            if (running)
              Text(
                'AI sedang membaca berita ${job!.ticker}. Bisa memakan beberapa menit.',
                textAlign: TextAlign.center,
              ),
          ],
          if (provider.error != null) _Message(provider.error!),
          if (job != null && job.status == 'error')
            _Message(job.error ?? 'Screening gagal.'),
          if (job != null && job.isDone) ..._results(context, provider, job),
          const SizedBox(height: 16),
          Text(
            'Penilaian AI hanya usulan dan bisa keliru. Periksa sumbernya sebelum dipakai.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _results(
    BuildContext context,
    ScreeningProvider provider,
    Screening job,
  ) {
    final theme = Theme.of(context);
    final when = job.createdAt == null
        ? ''
        : ' · ${DateFormat('dd/MM/yy HH:mm').format(job.createdAt!)}';
    final cost = job.costUsd == null
        ? ''
        : ' · biaya ±US\$${job.costUsd!.toStringAsFixed(2)}';
    return [
      const SizedBox(height: 16),
      Text(
        'Hasil ${job.ticker}$when$cost',
        style: theme.textTheme.titleMedium?.copyWith(
          fontWeight: FontWeight.w800,
        ),
      ),
      if (job.focus.isNotEmpty) Text('Fokus: ${job.focus}'),
      if (job.summary != null) ...[
        const SizedBox(height: 8),
        Text(job.summary!),
      ],
      for (final warning in job.warnings) _Message(warning),
      const SizedBox(height: 8),
      for (final news in job.items)
        _NewsCard(
          news: news,
          selected: provider.selected.contains(news.key),
          onToggle: news.saved || provider.saving
              ? null
              : () => provider.toggle(news.key),
        ),
      const SizedBox(height: 8),
      FilledButton.icon(
        onPressed: provider.selected.isEmpty || provider.saving ? null : _save,
        icon: const Icon(Icons.bookmark_add_outlined),
        label: Text(
          provider.selected.isEmpty
              ? 'Pilih berita pendukung'
              : 'Simpan ${provider.selected.length} berita pendukung',
        ),
      ),
    ];
  }
}

class _Message extends StatelessWidget {
  const _Message(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(
          Icons.info_outline,
          size: 18,
          color: Theme.of(context).colorScheme.error,
        ),
        const SizedBox(width: 8),
        Expanded(child: Text(text)),
      ],
    ),
  );
}

class _NewsCard extends StatelessWidget {
  const _NewsCard({
    required this.news,
    required this.selected,
    required this.onToggle,
  });

  final ScreeningNews news;
  final bool selected;
  final VoidCallback? onToggle;

  Future<void> _openSource(BuildContext context) async {
    final uri = Uri.tryParse(news.url ?? '');
    final ok =
        uri != null &&
        (uri.scheme == 'https' || uri.scheme == 'http') &&
        await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Tidak dapat membuka sumber berita.')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final published = news.publishedAt == null
        ? ''
        : ' · ${DateFormat('dd/MM/yy HH:mm').format(news.publishedAt!)}';
    final detail = [
      if (news.impact != null) 'dampak: ${news.impact}',
      if (news.confidence != null) 'keyakinan: ${news.confidence}',
    ].join(' · ');

    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 12, 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Checkbox(
              key: ValueKey('pilih-${news.key}'),
              value: news.saved || selected,
              onChanged: onToggle == null ? null : (_) => onToggle!(),
              // Tema app mengisi kotak centang walau belum dipilih; di sini yang kosong harus terlihat kosong
              fillColor: WidgetStateProperty.resolveWith(
                (states) => !states.contains(WidgetState.selected)
                    ? Colors.transparent
                    : states.contains(WidgetState.disabled)
                    ? theme.colorScheme.primary.withValues(alpha: .5)
                    : theme.colorScheme.primary,
              ),
              side: BorderSide(color: theme.colorScheme.outline, width: 2),
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      VerdictChip(news.verdict),
                      if (news.saved)
                        Text('Tersimpan', style: theme.textTheme.labelSmall),
                      if (news.reused)
                        Text(
                          'Penilaian sebelumnya',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    news.title,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${news.sourceName}$published',
                    style: theme.textTheme.bodySmall,
                  ),
                  if (detail.isNotEmpty)
                    Text(detail, style: theme.textTheme.bodySmall),
                  if (news.reason != null) ...[
                    const SizedBox(height: 6),
                    Text(news.reason!),
                  ],
                  if (news.unreadDocuments > 0)
                    Text(
                      '${news.unreadDocuments} lampiran tidak terbaca.',
                      style: theme.textTheme.bodySmall,
                    ),
                  if (news.keyFacts.isNotEmpty)
                    Theme(
                      data: theme.copyWith(dividerColor: Colors.transparent),
                      child: ExpansionTile(
                        tilePadding: EdgeInsets.zero,
                        childrenPadding: EdgeInsets.zero,
                        expandedCrossAxisAlignment: CrossAxisAlignment.start,
                        title: Text(
                          'Fakta kunci (${news.keyFacts.length})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        children: [
                          for (final fact in news.keyFacts)
                            Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text('• $fact'),
                            ),
                        ],
                      ),
                    ),
                  if (news.url != null)
                    TextButton.icon(
                      onPressed: () => _openSource(context),
                      icon: const Icon(Icons.open_in_new, size: 16),
                      label: const Text('Buka sumber'),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
