/// Chat AI (`/ai/chat`, khusus superadmin).
DateTime? _time(Object? value) =>
    DateTime.tryParse(value as String? ?? '')?.toLocal();

List<T> _list<T>(Object? value, T Function(Map<String, dynamic>) parse) => [
  ...(value as List? ?? const []).map(
    (e) => parse(e as Map<String, dynamic>),
  ),
];

class ChatSummary {
  final String id;
  final String title;
  final DateTime? updatedAt;

  const ChatSummary({required this.id, required this.title, this.updatedAt});

  factory ChatSummary.fromJson(Map<String, dynamic> json) => ChatSummary(
    id: json['chat_id'] as String,
    title: json['title'] as String? ?? '',
    updatedAt: _time(json['updated_at']),
  );
}

/// Tool yang dipanggil AI saat menjawab: `invezgo` (MCP) atau `cuan` (database).
class ChatTool {
  final String server;
  final String name;
  final bool failed;

  const ChatTool({required this.server, required this.name, this.failed = false});

  factory ChatTool.fromJson(Map<String, dynamic> json) => ChatTool(
    server: json['server'] as String? ?? '',
    name: json['name'] as String? ?? '',
    failed: json['error'] as bool? ?? false,
  );
}

/// Berita yang dinilai AI, tampil sebagai kartu; baru tersimpan bila pengguna memilihnya.
class ChatProposal {
  final String ticker;
  final String title;
  final String source;

  /// Waktu terbit WIB apa adanya dari sumber.
  final String date;

  /// `berpengaruh`, `bias`, `tidak_cukup_data`; null pada kartu versi lama (hanya usulan).
  final String? verdict;
  final String reason;
  final String? url;
  final bool saved;

  const ChatProposal({
    required this.ticker,
    required this.title,
    required this.source,
    required this.date,
    this.verdict,
    required this.reason,
    this.url,
    this.saved = false,
  });

  factory ChatProposal.fromJson(Map<String, dynamic> json) => ChatProposal(
    ticker: json['ticker'] as String? ?? '',
    title: json['judul'] as String? ?? '',
    source: json['sumber'] as String? ?? '',
    date: json['tanggal'] as String? ?? '',
    verdict: json['penilaian'] as String?,
    reason: json['alasan'] as String? ?? '',
    url: json['url'] as String?,
    saved: json['saved'] as bool? ?? false,
  );
}

class ChatTurn {
  final String id;
  final String question;

  /// `running`, `done`, atau `error`.
  final String status;
  final String? answer;
  final String? error;
  final List<ChatTool> tools;
  final List<ChatProposal> proposals;
  final double? costUsd;

  const ChatTurn({
    required this.id,
    required this.question,
    required this.status,
    this.answer,
    this.error,
    this.tools = const [],
    this.proposals = const [],
    this.costUsd,
  });

  bool get isRunning => status == 'running';

  factory ChatTurn.fromJson(Map<String, dynamic> json) => ChatTurn(
    id: json['turn_id'] as String,
    question: json['question'] as String? ?? '',
    status: json['status'] as String? ?? 'error',
    answer: json['answer'] as String?,
    error: json['error'] as String?,
    tools: _list(json['tools'], ChatTool.fromJson),
    proposals: _list(json['proposals'], ChatProposal.fromJson),
    costUsd: (json['cost_usd'] as num?)?.toDouble(),
  );
}

class ChatThread {
  final String id;
  final String title;
  final double totalCostUsd;
  final List<ChatTurn> turns;

  const ChatThread({
    required this.id,
    required this.title,
    this.totalCostUsd = 0,
    this.turns = const [],
  });

  bool get isRunning => turns.isNotEmpty && turns.last.isRunning;

  factory ChatThread.fromJson(Map<String, dynamic> json) => ChatThread(
    id: json['chat_id'] as String,
    title: json['title'] as String? ?? '',
    totalCostUsd: (json['total_cost_usd'] as num?)?.toDouble() ?? 0,
    turns: _list(json['turns'], ChatTurn.fromJson),
  );
}
