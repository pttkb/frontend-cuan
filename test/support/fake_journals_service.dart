import 'dart:async';

import 'package:cuan_app/data/model/journal_models.dart';
import 'package:cuan_app/data/services/journals_service.dart';

/// Satu panggilan `list` yang direkam oleh [FakeJournalsService].
class ListCall {
  ListCall({
    required this.filter,
    required this.sort,
    required this.search,
    required this.limit,
    required this.cursor,
    required this.paid,
  });
  final String filter, sort;
  final String? search, cursor;
  final int limit;
  final bool? paid;
  final completer = Completer<JournalListResponse>();
}

JournalListItem journal(
  String id, {
  String? title,
  String type = 'research',
  bool paid = false,
  bool hasAccess = true,
}) => JournalListItem(
  journalId: id,
  title: title ?? 'Journal $id',
  type: type,
  isPaid: paid,
  publishedAt: DateTime.utc(2026, 12, 1, 9),
  hasAccess: hasAccess,
);

/// Service palsu: tiap `list` direkam dan baru selesai saat tes memanggil
/// [reply]/[fail] (atau langsung bila [autoReply] diisi).
class FakeJournalsService implements JournalsService {
  final calls = <ListCall>[];

  /// Kalau diisi, `list` langsung dijawab dengan hasil fungsi ini
  /// (hasil `null` = dibiarkan menunggu [reply]/[fail]).
  JournalListResponse? Function(ListCall call)? autoReply;

  @override
  Future<JournalListResponse> list({
    String filter = 'all',
    String sort = 'latest',
    String? search,
    int limit = 20,
    String? cursor,
    bool? paid,
  }) {
    final c = ListCall(
      filter: filter,
      sort: sort,
      search: search,
      limit: limit,
      cursor: cursor,
      paid: paid,
    );
    calls.add(c);
    final auto = autoReply?.call(c);
    if (auto != null) c.completer.complete(auto);
    return c.completer.future;
  }

  void reply(int i, List<JournalListItem> items, {String? next}) => calls[i]
      .completer
      .complete(JournalListResponse(items: items, nextCursor: next));

  void fail(int i, Object error) => calls[i].completer.completeError(error);

  @override
  Future<JournalDetailResponse> detail(String journalId) async =>
      JournalDetailResponse.fromJson({
        'journal_id': journalId,
        'title': 'Journal $journalId',
        'published_at': '2026-12-01T09:00:00Z',
        'content_md': 'Isi journal.',
        'is_paid': false,
      });

  @override
  Future<JournalPreviewResponse> preview(String journalId) =>
      throw UnimplementedError();

  @override
  Future<JournalAccessResponse> access(String journalId) =>
      throw UnimplementedError();
}
