import 'package:cuan_app/components/cuan_refresh.dart';
import 'package:cuan_app/components/journal_list_tile.dart';
import 'package:cuan_app/data/services/journals_service.dart';
import 'package:cuan_app/pages/screen/research_page.dart'
    show ResearchItem, openJournalContent;
import 'package:cuan_app/providers/journal_feed.dart';
import 'package:cuan_app/providers/journals_provider.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

/// "Lihat semua" dari halaman Journal: satu baris (All/Free/Premium, sesuai
/// tab) sebagai daftar ke bawah berhalaman.
class JournalListPage extends StatefulWidget {
  const JournalListPage({super.key, required this.title, required this.query});

  final String title;
  final JournalQuery query;

  @override
  State<JournalListPage> createState() => _JournalListPageState();
}

class _JournalListPageState extends State<JournalListPage> {
  late final JournalFeed _feed;

  @override
  void initState() {
    super.initState();
    _feed = JournalFeed(context.read<JournalsService>())..load(widget.query);
  }

  @override
  void dispose() {
    _feed.dispose();
    super.dispose();
  }

  Future<void> _open(ResearchItem item) async {
    await openJournalContent(context, item);
    // kembali (mungkin habis beli journal / jadi member): perbarui status kunci
    if (!mounted) return;
    _feed.refresh(); // daftar dan posisi gulir tetap
    context.read<JournalsProvider>().fetchList();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: Text(widget.title), centerTitle: true),
    body: CuanRefresh(
      onRefresh: _feed.reload,
      child: ListenableBuilder(
        listenable: _feed,
        builder: (context, _) => JournalFeedList(
          feed: _feed,
          onOpen: _open,
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            24 + MediaQuery.paddingOf(context).bottom,
          ),
          emptyTitle: 'Belum ada journal',
          emptyMessage: 'Journal untuk bagian ini belum tersedia.',
        ),
      ),
    ),
  );
}
