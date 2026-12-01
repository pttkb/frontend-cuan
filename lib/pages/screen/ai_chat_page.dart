import 'package:cuan_app/components/verdict_chip.dart';
import 'package:cuan_app/data/model/chat_models.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/chat_provider.dart';
import 'package:cuan_app/utils/chat_markdown.dart';
import 'package:flutter/material.dart';
import 'package:flutter_markdown/flutter_markdown.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';

const _suggestions = [
  'Cek berita WIFI minggu ini, mana yang berpengaruh ke fundamental?',
  'Bagaimana fundamental BBCA sekarang?',
  'Bandingkan dividen BBCA dan BBRI',
];

const _sourceNames = {
  'invezgo_news': 'Berita Invezgo',
  'idx_disclosure': 'Keterbukaan IDX',
  'idx_channel': 'IDX Channel',
};

/// Buka link dari jawaban atau usulan; hanya alamat web.
Future<void> _openLink(BuildContext context, String? url) async {
  final uri = Uri.tryParse(url ?? '');
  final ok =
      uri != null &&
      (uri.scheme == 'https' || uri.scheme == 'http') &&
      await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!ok && context.mounted) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Tidak dapat membuka link.')));
  }
}

/// Chat AI yang mengambil data lewat MCP Invezgo dan database. Khusus superadmin.
class AiChatPage extends StatefulWidget {
  const AiChatPage({super.key});

  @override
  State<AiChatPage> createState() => _AiChatPageState();
}

class _AiChatPageState extends State<AiChatPage> {
  final _input = TextEditingController();
  final _scroll = ScrollController();
  String _shown = ''; // penanda isi terakhir, untuk menggulir ke bawah saat bertambah

  @override
  void dispose() {
    _input.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final provider = context.read<ChatProvider>();
    final text = _input.text;
    if (await provider.send(text) && mounted && _input.text == text) {
      _input.clear();
    }
  }

  void _followNewContent(ChatThread? thread) {
    final marker = thread == null || thread.turns.isEmpty
        ? ''
        : '${thread.id}/${thread.turns.length}/${thread.turns.last.status}';
    if (marker == _shown) return;
    _shown = marker;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scroll.hasClients) {
        _scroll.jumpTo(_scroll.position.maxScrollExtent);
      }
    });
  }

  Future<void> _showHistory() async {
    final provider = context.read<ChatProvider>();
    final list = provider.history();
    final picked = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) => FutureBuilder<List<ChatSummary>>(
        future: list,
        builder: (sheet, snapshot) {
          if (snapshot.hasError) {
            return const _SheetText('Riwayat gagal dimuat.');
          }
          final items = snapshot.data;
          if (items == null) {
            return const SizedBox(
              height: 160,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (items.isEmpty) return const _SheetText('Belum ada percakapan.');
          return ListView(
            shrinkWrap: true,
            children: [
              for (final item in items)
                ListTile(
                  title: Text(
                    item.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  subtitle: item.updatedAt == null
                      ? null
                      : Text(
                          DateFormat('dd/MM/yy HH:mm').format(item.updatedAt!),
                        ),
                  onTap: () => Navigator.pop(sheet, item.id),
                ),
            ],
          );
        },
      ),
    );
    if (picked != null && mounted) await provider.open(picked);
  }

  @override
  Widget build(BuildContext context) {
    if (context.watch<AuthProvider>().me?.role != 'superadmin') {
      return Scaffold(
        appBar: AppBar(title: const Text('Chat AI')),
        body: const Center(child: Text('Halaman ini khusus superadmin.')),
      );
    }

    final provider = context.watch<ChatProvider>();
    final thread = provider.thread;
    _followNewContent(thread);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Chat AI'),
        actions: [
          IconButton(
            tooltip: 'Riwayat',
            onPressed: _showHistory,
            icon: const Icon(Icons.history),
          ),
          IconButton(
            tooltip: 'Chat baru',
            onPressed: () {
              provider.newChat();
              _input.clear();
            },
            icon: const Icon(Icons.add_comment_outlined),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Expanded(
              child: thread == null
                  ? _EmptyChat(
                      loading: provider.loading,
                      onPick: (text) => _input.text = text,
                    )
                  : ListView(
                      controller: _scroll,
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      children: [
                        for (final turn in thread.turns)
                          _TurnView(
                            turn: turn,
                            saving: provider.savingProposals,
                            onSave: (index) async {
                              final ok = await provider.saveProposal(
                                turn.id,
                                index,
                              );
                              if (ok && context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Disimpan sebagai berita pendukung.',
                                    ),
                                  ),
                                );
                              }
                            },
                          ),
                        if (thread.totalCostUsd > 0)
                          Text(
                            'Total percakapan ±US\$${thread.totalCostUsd.toStringAsFixed(2)}',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                      ],
                    ),
            ),
            if (provider.error != null)
              _ErrorBar(
                text: provider.error!,
                onReload: thread == null
                    ? null
                    : () => provider.open(thread.id),
              ),
            _Composer(
              controller: _input,
              enabled: !provider.waiting,
              onSend: _send,
            ),
          ],
        ),
      ),
    );
  }
}

class _SheetText extends StatelessWidget {
  const _SheetText(this.text);
  final String text;

  @override
  Widget build(BuildContext context) =>
      SizedBox(height: 160, child: Center(child: Text(text)));
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.loading, required this.onPick});
  final bool loading;
  final ValueChanged<String> onPick;

  @override
  Widget build(BuildContext context) {
    if (loading) return const Center(child: CircularProgressIndicator());
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 40, 20, 20),
      children: [
        Icon(Icons.forum_outlined, size: 44, color: theme.colorScheme.primary),
        const SizedBox(height: 12),
        Text(
          'Tanyakan apa saja soal saham',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'AI mengambil data dari Invezgo dan database Cuan App. '
          'Tiap pertanyaan memakai kredit AI dan kuota Invezgo.',
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        for (final suggestion in _suggestions)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: OutlinedButton(
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
              ),
              onPressed: () => onPick(suggestion),
              child: Text(suggestion, textAlign: TextAlign.center),
            ),
          ),
      ],
    );
  }
}

class _ErrorBar extends StatelessWidget {
  const _ErrorBar({required this.text, this.onReload});
  final String text;
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: cs.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Text(text, style: TextStyle(color: cs.onErrorContainer)),
          ),
          if (onReload != null)
            TextButton(onPressed: onReload, child: const Text('Muat ulang')),
        ],
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.enabled,
    required this.onSend,
  });

  final TextEditingController controller;
  final bool enabled;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              minLines: 1,
              maxLines: 4,
              maxLength: 4000,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                hintText: 'Tulis pertanyaan…',
                border: OutlineInputBorder(),
                counterText: '',
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            tooltip: 'Kirim',
            onPressed: enabled ? onSend : null,
            icon: const Icon(Icons.send_rounded),
          ),
        ],
      ),
    );
  }
}

class _TurnView extends StatelessWidget {
  const _TurnView({
    required this.turn,
    required this.saving,
    required this.onSave,
  });

  final ChatTurn turn;
  final Set<String> saving;
  final ValueChanged<int> onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: Alignment.centerRight,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: MediaQuery.sizeOf(context).width * .82,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: cs.primary.withValues(alpha: .15),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: SelectableText(turn.question),
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (turn.tools.isNotEmpty) _ToolsLine(turn.tools),
          if (turn.isRunning)
            const Row(
              children: [
                SizedBox(
                  width: 16,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 10),
                Expanded(child: Text('Mencari data dan menyusun jawaban…')),
              ],
            ),
          if (turn.answer != null)
            MarkdownBody(
              data: separateNumberedLists(turn.answer!),
              selectable: true,
              onTapLink: (_, href, _) => _openLink(context, href),
              // Gambar dari jawaban tidak dimuat: alamatnya bisa berasal dari data pihak luar
              sizedImageBuilder: (config) =>
                  Text('[gambar tidak ditampilkan] ${config.alt ?? ''}'),
            ),
          if (turn.error != null)
            Text(turn.error!, style: TextStyle(color: cs.error)),
          if (turn.proposals.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(
                'Berita yang dinilai (${turn.proposals.length}). '
                'Simpan yang ingin dipakai sebagai pendukung.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
          for (final (index, proposal) in turn.proposals.indexed)
            _ProposalCard(
              proposal: proposal,
              busy: saving.contains('${turn.id}:$index'),
              onSave: () => onSave(index),
            ),
          if (turn.costUsd != null && turn.costUsd! > 0)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Biaya ±US\$${turn.costUsd!.toStringAsFixed(2)}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _ToolsLine extends StatelessWidget {
  const _ToolsLine(this.tools);
  final List<ChatTool> tools;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // satu nama per tool, ditandai bila ada panggilannya yang gagal
    final names = <String, bool>{};
    for (final tool in tools) {
      final label = tool.server == 'invezgo'
          ? 'Invezgo: ${tool.name}'
          : 'Database: ${tool.name.replaceAll('_database', '').replaceAll('_', ' ')}';
      names[label] = (names[label] ?? false) || tool.failed;
    }
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Wrap(
        spacing: 6,
        runSpacing: 4,
        children: [
          for (final entry in names.entries)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                border: Border.all(color: theme.colorScheme.outlineVariant),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Text(
                entry.value ? '${entry.key} (gagal)' : entry.key,
                style: theme.textTheme.labelSmall,
              ),
            ),
        ],
      ),
    );
  }
}

class _ProposalCard extends StatelessWidget {
  const _ProposalCard({
    required this.proposal,
    required this.busy,
    required this.onSave,
  });

  final ChatProposal proposal;
  final bool busy;
  final VoidCallback onSave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final date = DateTime.tryParse(proposal.date.replaceAll('Z', ''));
    final when = date == null
        ? proposal.date
        : DateFormat('dd/MM/yy HH:mm').format(date);
    return Card(
      margin: const EdgeInsets.only(top: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                VerdictChip(proposal.verdict, unknownLabel: 'USULAN'),
                Text(
                  proposal.ticker,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              proposal.title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${_sourceNames[proposal.source] ?? proposal.source} · $when',
              style: theme.textTheme.bodySmall,
            ),
            const SizedBox(height: 4),
            Text(proposal.reason),
            Wrap(
              spacing: 8,
              children: [
                if (proposal.url != null)
                  TextButton(
                    onPressed: () => _openLink(context, proposal.url),
                    child: const Text('Buka sumber'),
                  ),
                if (proposal.saved)
                  const TextButton(
                    onPressed: null,
                    child: Text('Tersimpan ✓'),
                  )
                else
                  TextButton(
                    onPressed: busy ? null : onSave,
                    child: Text(busy ? 'Menyimpan…' : 'Simpan'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
