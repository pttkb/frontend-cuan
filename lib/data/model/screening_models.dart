/// Hasil screening berita oleh AI (`/ai/screening`, khusus superadmin).
class ScreeningNews {
  final String key;
  final String sourceName;
  final String title;

  /// Waktu lokal perangkat (backend mengirim UTC).
  final DateTime? publishedAt;
  final String? url;
  final int unreadDocuments;

  /// `berpengaruh`, `bias`, `tidak_cukup_data`, atau null bila tidak dinilai.
  final String? verdict;
  final String? impact;
  final String? confidence;
  final String? reason;
  final List<String> keyFacts;

  /// true bila sudah disimpan sebagai berita pendukung.
  final bool saved;

  /// true bila penilaiannya diambil dari screening sebelumnya (tidak dinilai ulang, tanpa biaya).
  final bool reused;

  const ScreeningNews({
    required this.key,
    required this.sourceName,
    required this.title,
    this.publishedAt,
    this.url,
    this.unreadDocuments = 0,
    this.verdict,
    this.impact,
    this.confidence,
    this.reason,
    this.keyFacts = const [],
    this.saved = false,
    this.reused = false,
  });

  factory ScreeningNews.fromJson(Map<String, dynamic> json) => ScreeningNews(
    key: json['key'] as String,
    sourceName: json['source_name'] as String? ?? '',
    title: json['title'] as String? ?? '',
    publishedAt: DateTime.tryParse(
      json['published_at'] as String? ?? '',
    )?.toLocal(),
    url: json['url'] as String?,
    unreadDocuments: (json['unread_documents'] as num?)?.toInt() ?? 0,
    verdict: json['verdict'] as String?,
    impact: json['impact'] as String?,
    confidence: json['confidence'] as String?,
    reason: json['reason'] as String?,
    keyFacts: [...(json['key_facts'] as List? ?? const []).map((e) => '$e')],
    saved: json['saved'] as bool? ?? false,
    reused: json['reused'] as bool? ?? false,
  );
}

class Screening {
  final String id;
  final String ticker;

  /// `running`, `done`, atau `error`.
  final String status;
  final String? error;
  final String? summary;
  final String focus;
  final double? costUsd;
  final DateTime? createdAt;
  final List<String> warnings;
  final List<ScreeningNews> items;

  const Screening({
    required this.id,
    required this.ticker,
    required this.status,
    this.error,
    this.summary,
    this.focus = '',
    this.costUsd,
    this.createdAt,
    this.warnings = const [],
    this.items = const [],
  });

  bool get isRunning => status == 'running';
  bool get isDone => status == 'done';

  factory Screening.fromJson(Map<String, dynamic> json) => Screening(
    id: json['screening_id'] as String,
    ticker: json['ticker'] as String? ?? '',
    status: json['status'] as String? ?? 'error',
    error: json['error'] as String?,
    summary: json['summary'] as String?,
    focus: json['focus'] as String? ?? '',
    costUsd: (json['cost_usd'] as num?)?.toDouble(),
    createdAt: DateTime.tryParse(
      json['created_at'] as String? ?? '',
    )?.toLocal(),
    warnings: [...(json['warnings'] as List? ?? const []).map((e) => '$e')],
    items: [
      ...(json['items'] as List? ?? const []).map(
        (e) => ScreeningNews.fromJson(e as Map<String, dynamic>),
      ),
    ],
  );
}
