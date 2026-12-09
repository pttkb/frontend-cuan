import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/providers/vbl_provider.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/pages/screen/lessons_nav.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

class VideoListPage extends StatefulWidget {
  const VideoListPage({
    super.key,
    required this.lesson,
    required this.playlistId, // ← pakai ini untuk fetch API
  });

  final Lesson lesson;
  final String playlistId;

  @override
  State<VideoListPage> createState() => _VideoListPageState();
}

class _VideoListPageState extends State<VideoListPage> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final vbl = context.read<VblProvider>();
      vbl.fetchDetail(widget.playlistId);
      vbl.fetchPlaylistProgress(widget.playlistId); // centang part selesai
    });
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final p = context.watch<VblProvider>();

    // `detail` dipakai bersama: abaikan milik playlist lain (masih termuat
    // selama playlist ini diambil), kalau tidak part-nya bisa dibuka dengan
    // playlistId yang salah dan progres gagal tersimpan.
    final VblPlaylistDetailResponse? d =
        p.detail?.playlistId == widget.playlistId ? p.detail : null;
    final progress = p.playlistProgressData;
    final doneIds = progress?.playlistId == widget.playlistId
        ? progress!.completedVideoIds
        : const <String>{};
    final loading = p.loadingDetail;
    final error = p.errDetail;

    return Scaffold(
      appBar: AppBar(title: const Text('List video'), centerTitle: false),
      body: Builder(
        builder: (_) {
          if (d == null && (loading || error == null)) {
            return const SkeletonList(
              label: 'Memuat video',
              item: ListTileSkeleton(
                circle: false,
                leadingWidth: 112,
                leadingHeight: 63,
              ),
            );
          }
          if (error != null) {
            return Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error, style: TextStyle(color: cs.error)),
                  const SizedBox(height: 8),
                  OutlinedButton(
                    onPressed: () => context.read<VblProvider>().fetchDetail(
                      widget.playlistId,
                    ),
                    child: const Text('Coba lagi'),
                  ),
                ],
              ),
            );
          }
          final videos = d?.videos ?? const <VblPlaylistVideoItem>[];

          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: videos.length,
            separatorBuilder: (_, __) => const SizedBox(height: 12),
            itemBuilder: (context, index) {
              final v = videos[index];

              return InkWell(
                borderRadius: BorderRadius.circular(12),
                // Lessons/daftar part yang terbuka dibuang dulu: pindah part tidak menumpuk.
                onTap: () => openLessonPart(
                  context,
                  lesson: widget.lesson,
                  playlistId: widget.playlistId,
                  video: v,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    // thumbnail (pakai cover playlist; ganti jika punya thumb per video)
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 120,
                        height: 72,
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            Image.network(
                              v.thumbnail ?? widget.lesson.cover,
                              fit: BoxFit.cover,
                              // cover kosong/rusak: kotak polos, bukan galat
                              errorBuilder: (_, __, ___) =>
                                  ColoredBox(color: cs.surfaceContainerHighest),
                            ),
                            Container(color: Colors.black.withOpacity(.25)),
                            const Center(
                              child: Icon(
                                Icons.play_arrow_rounded,
                                size: 36,
                                color: Colors.white,
                              ),
                            ),
                            if (doneIds.contains(v.videoId))
                              Positioned(
                                right: 4,
                                top: 4,
                                child: DecoratedBox(
                                  decoration: const BoxDecoration(
                                    color: Colors.white,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.check_circle_rounded,
                                    size: 20,
                                    color: cs.primary,
                                    semanticLabel: 'Selesai',
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // judul/part
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: t.textTheme.titleSmall?.copyWith(
                            color: cs.onSurface,
                            height: 1.3,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            TextSpan(
                              text: 'Part ${v.sequence} ',
                              style: TextStyle(
                                color: cs.primary,
                                decoration: TextDecoration.underline,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const TextSpan(text: '| '),
                            TextSpan(text: v.title),
                          ],
                        ),
                      ),
                    ),

                    // durasi kecil di kanan (opsional)
                    const SizedBox(width: 8),
                    Text(
                      _fmtDuration(v.duration),
                      style: t.textTheme.labelMedium?.copyWith(
                        color: cs.onSurface.withOpacity(.7),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            },
          );
        },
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
