/* ======================= VIDEO DETAIL PAGE ======================= */

import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/providers/vbl_provider.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/hero_cover.dart';
import 'package:cuan_app/pages/screen/lessons_page.dart';
import 'package:cuan_app/components/member_only_badge.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class VideoDetailPage extends StatefulWidget {
  const VideoDetailPage({
    super.key,
    required this.lesson,
    required this.playlistId,
    this.heroTag,
  });

  final Lesson lesson;
  final String playlistId;
  final String? heroTag; // tag Hero cover dari kartu Modul

  @override
  State<VideoDetailPage> createState() => _VideoDetailPageState();
}

class _VideoDetailPageState extends State<VideoDetailPage> {
  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    // fetch detail playlist (judul, deskripsi, daftar video)
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vbl = context.read<VblProvider>();
      vbl.fetchDetail(widget.playlistId);
      vbl.fetchPlaylistProgress(widget.playlistId);
    });
  }

  /// Buka Lessons; setelah kembali, muat ulang progres supaya centang part terbaru.
  Future<void> _openPart(
    BuildContext context,
    WidgetBuilder page, {
    RouteSettings? settings,
  }) async {
    await pushHeroCover<void>(context, page, settings: settings);
    if (!mounted) return;
    this.context.read<VblProvider>().fetchPlaylistProgress(widget.playlistId);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    final vbl = context.watch<VblProvider>();
    // `detail` di provider dipakai bersama: abaikan milik playlist lain
    // (sisa playlist yang dibuka sebelumnya) supaya tidak sempat tampil.
    final VblPlaylistDetailResponse? d =
        vbl.detail?.playlistId == widget.playlistId ? vbl.detail : null;
    final loading = vbl.loadingDetail;
    final error = vbl.errDetail;

    final playlistProgress = vbl.playlistProgressData;
    double progress = 0.0;
    bool completed = false;
    Set<String> doneIds = const {};

    if (playlistProgress != null &&
        playlistProgress.playlistId == widget.playlistId) {
      progress = (playlistProgress.overallPct / 100.0).clamp(0.0, 1.0);
      completed =
          playlistProgress.totalVideos > 0 &&
          playlistProgress.completedVideos == playlistProgress.totalVideos;
      doneIds = playlistProgress.completedVideoIds;
    }

    final title = d?.title ?? widget.lesson.title;

    // Bagian bawah header: skeleton → isi / error. Header (cover + judul)
    // selalu tampil dari data kartu, jadi bisa jadi tujuan Hero.
    final Widget body;
    if (d == null && error != null && !loading) {
      body = Padding(
        key: const ValueKey('error'),
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
        child: Column(
          children: [
            Text(error, style: TextStyle(color: cs.error)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: () =>
                  context.read<VblProvider>().fetchDetail(widget.playlistId),
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    } else if (d == null) {
      body = const VideoDetailSkeleton(key: ValueKey('loading'), cover: false);
    } else {
      body = _content(context, d, progress, completed, doneIds);
    }

    return Scaffold(
      body: ListView(
        // atas tetap 0 (cover sengaja sampai ke belakang status bar), bawah + inset nav bar HP
        padding: EdgeInsets.only(bottom: MediaQuery.paddingOf(context).bottom),
        children: [
          // ================= Header (cover + judul) =================
          Stack(
            children: [
              AspectRatio(
                aspectRatio: 16 / 9,
                child: CoverHero(
                  tag: widget.heroTag,
                  child: HeroCover(
                    url: widget.lesson.cover,
                    radius: 0,
                    scrim: 1,
                    scrimTop: .10,
                    fallbackIcon: Icons.play_circle_outline_rounded,
                  ),
                ),
              ),
              Positioned(
                left: 12,
                top: 12 + MediaQuery.of(context).padding.top,
                child: RouteReveal(
                  start: .5,
                  offset: 0,
                  child: Material(
                    color: Colors.white.withOpacity(.9),
                    shape: const CircleBorder(),
                    child: InkWell(
                      customBorder: const CircleBorder(),
                      onTap: () => Navigator.of(context).maybePop(),
                      child: const Padding(
                        padding: EdgeInsets.all(10),
                        child: Icon(Icons.arrow_back, semanticLabel: 'Kembali'),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 16,
                right: 16,
                bottom: 12,
                child: RouteReveal(
                  start: .4,
                  end: .9,
                  offset: 12,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const MemberOnlyBadge(margin: EdgeInsets.only(bottom: 8)),
                      Text(
                        title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          height: 1.15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          RouteReveal(
            start: .55,
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 280),
              switchInCurve: Curves.easeOut,
              switchOutCurve: Curves.easeIn,
              layoutBuilder: (current, previous) => Stack(
                alignment: Alignment.topCenter,
                children: [...previous, ?current],
              ),
              child: body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _content(
    BuildContext context,
    VblPlaylistDetailResponse d,
    double progress,
    bool completed,
    Set<String> doneIds,
  ) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final desc = d.description;
    final parts = d.videos;

    return Column(
      key: const ValueKey('content'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ================= Progress Row =================
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Row(
            children: [
              Text(
                '${(progress * 100).round()}%',
                style: t.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: cs.onSurface,
                ),
              ),
              // Chip status hanya kalau sudah mulai (dulu "In Progress" di 0%).
              if (completed || progress > 0) ...[
                const SizedBox(width: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    completed ? 'Completed' : 'In Progress',
                    style: t.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: cs.onSurface,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 10),
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(999),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 8,
                    backgroundColor: cs.surfaceContainerHighest,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: cs.primary.withOpacity(.12),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '#${parts.length} Part Video',
                  style: t.textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: cs.surfaceContainerHighest,
                shape: const CircleBorder(),
                child: IconButton.filledTonal(
                  onPressed: () {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.listVideo,
                      arguments: {
                        'lesson': widget.lesson,
                        'playlistId': widget.playlistId,
                      },
                    );
                  },
                  icon: const Icon(Icons.list_alt),
                  tooltip: 'List video',
                ),
              ),
            ],
          ),
        ),

        // ================= Description (dari API) =================
        if (desc.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              'Description',
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
                color: cs.onSurface,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              desc,
              style: t.textTheme.bodyMedium?.copyWith(
                color: cs.onSurface.withOpacity(.9),
                height: 1.35,
              ),
            ),
          ),
          const SizedBox(height: 18),
        ],

        // ================= All Part (dari API) =================
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Text(
            'All Part',
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 280,
          child: ListView.separated(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            scrollDirection: Axis.horizontal,
            itemCount: parts.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (_, i) {
              final part = parts[i];
              final cover = part.thumbnail ?? widget.lesson.cover;
              final heroTag = heroCoverTag(
                'part',
                widget.playlistId,
                part.videoId,
              );
              return _PartCard(
                v: part,
                done: doneIds.contains(part.videoId),
                cover: cover,
                tag: widget.lesson.tag,
                heroTag: heroTag,
                // Thumbnail part terbang ke area pemutar di Lessons.
                onTap: () => _openPart(
                  context,
                  (_) => LessonsPage(
                    lesson: widget.lesson,
                    part: part.sequence,
                    playlistId: widget.playlistId,
                    videoId: part.videoId,
                    duration: Duration(seconds: part.duration),
                    cover: cover,
                    heroTag: heroTag,
                  ),
                  settings: const RouteSettings(name: AppRoutes.lessons),
                ),
              );
            },
          ),
        ),
        const SizedBox(height: 28),
      ],
    );
  }
}

class _PartCard extends StatelessWidget {
  const _PartCard({
    required this.v,
    required this.done,
    required this.cover,
    required this.tag,
    required this.onTap,
    required this.heroTag,
  });

  final VblPlaylistVideoItem v;
  final bool done; // sudah selesai ditonton
  final String cover;
  final String tag;
  final VoidCallback onTap;
  final String heroTag;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Ink(
          width: 158,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: cs.outlineVariant.withOpacity(.6)),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: Stack(
              children: [
                const AspectRatio(
                  aspectRatio: 9 / 16,
                  child: SizedBox.expand(),
                ),
                Positioned.fill(
                  child: CoverHero(
                    tag: heroTag,
                    child: HeroCover(
                      url: cover,
                      scrim: 1,
                      scrimTop: .10,
                      fallbackIcon: Icons.play_circle_outline_rounded,
                    ),
                  ),
                ),
                // tag/level (opsional)
                Positioned(
                  left: 10,
                  top: 10,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: cs.primary.withOpacity(.9),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      tag,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
                if (done)
                  Positioned(
                    right: 8,
                    top: 8,
                    child: DecoratedBox(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        Icons.check_circle_rounded,
                        size: 22,
                        color: cs.primary,
                        semanticLabel: 'Selesai',
                      ),
                    ),
                  ),
                // judul
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 10,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Part ${v.sequence} | ${v.title}',
                        maxLines: 3,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          height: 1.2,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _fmtDuration(v.duration),
                        style: TextStyle(
                          color: Colors.white.withOpacity(.85),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

String _fmtDuration(int seconds) {
  final h = seconds ~/ 3600;
  final m = (seconds % 3600) ~/ 60;
  final s = seconds % 60;
  if (h > 0) return '${h}h${m.toString().padLeft(2, '0')}m';
  return '${m}m${s.toString().padLeft(2, '0')}s';
}
