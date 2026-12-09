import 'dart:async';

import 'package:cuan_app/components/route_settled.dart';
import 'package:cuan_app/config/app_routes.dart';
import 'package:cuan_app/data/model/lesson.dart';
import 'package:cuan_app/data/model/vbl_models.dart';
import 'package:cuan_app/pages/payments/premium_agreement_page.dart';
import 'package:cuan_app/providers/auth_provider.dart';
import 'package:cuan_app/providers/vbl_provider.dart';
import 'package:cuan_app/components/cuan_spinner.dart';
import 'package:cuan_app/components/skeleton.dart';
import 'package:cuan_app/components/hero_cover.dart';
import 'package:cuan_app/components/next_part_button.dart';
import 'package:cuan_app/pages/screen/lessons_nav.dart';
import 'package:cuan_app/utils/playlist_parts.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:youtube_player_flutter/youtube_player_flutter.dart';

class LessonsPage extends StatefulWidget {
  final Lesson lesson;
  final int part;
  final String playlistId;
  final String videoId;
  final Duration position;
  final Duration duration;
  const LessonsPage({
    super.key,
    required this.lesson,
    required this.part,
    required this.playlistId,
    required this.videoId,
    this.position = Duration.zero,
    this.duration = Duration.zero,
    this.cover,
    this.heroTag,
  });

  /// Thumbnail part (default: cover playlist). Tampil di area pemutar sampai
  /// video siap, dan jadi tujuan Hero dari kartu part.
  final String? cover;
  final String? heroTag;

  @override
  State<LessonsPage> createState() => _LessonsPageState();
}

class _LessonsPageState extends State<LessonsPage> {
  double _progressPct = 0; // 0..100 UI demo
  YoutubePlayerController? _ytController;
  bool _reportedComplete =
      false; //Hindari saveProgress berkali-kali pas video abis
  Timer? _autoSaveTimer;
  double _lastSavedPct = -1;
  bool _hasRealProgress = false;
  bool _hasSeeked = false;
  double? _resumePct;
  bool _videoRequested = false; // frame pertama: jangan tampilkan video lama
  @override
  void initState() {
    // TODO: implement initState
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initVideo();
      // Daftar part (judul video + part berikutnya). Sudah ada kalau datang dari
      // detail playlist yang sama; dari kartu Lanjutkan perlu diambil dulu.
      final vbl = context.read<VblProvider>();
      if (vbl.detail?.playlistId != widget.playlistId) {
        vbl.fetchDetail(widget.playlistId);
      }
    });
  }

  void _openAllParts() => Navigator.pushNamed(
    context,
    AppRoutes.listVideo,
    arguments: {'lesson': widget.lesson, 'playlistId': widget.playlistId},
  );

  // Ambil video + progress lalu siapkan player. Dipanggil lagi setelah user jadi member.
  Future<void> _initVideo() async {
    final p = context.read<VblProvider>();
    if (!_videoRequested) setState(() => _videoRequested = true);
    await p.fetchVideo(widget.videoId); // GET /vbl/videos/{video_id}
    if (!mounted || p.videoLocked) return; // user regular: video khusus member
    // Pemutar (WebView) baru dibuat setelah transisi halaman selesai: tidak
    // memotong cover yang sedang terbang dan tidak bikin animasi patah-patah.
    await routeSettled(context);
    if (!mounted) return;

    final prog = await p.fetchProgressForVideo(widget.videoId);
    if (prog != null && !prog.isCompleted) {
      // kalau video udah pernah completed, mulai dari 0 lagi (rewatch), bukan resume
      _resumePct = prog.progressPct;
      setState(() => _progressPct = prog.progressPct);
    }
    final videoUrl = p.video?.videoUrl;
    if (videoUrl != null && videoUrl.isNotEmpty) {
      final ytId = YoutubePlayer.convertUrlToId(videoUrl);
      if (ytId != null) {
        _ytController = YoutubePlayerController(
          initialVideoId: ytId,
          flags: const YoutubePlayerFlags(autoPlay: false, mute: false),
        )..addListener(_onPlayerStateChange);
        setState(() {});
      }
    }
  }

  Future<void> _becomeMember() async {
    final paid = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const PremiumAgreementPage()),
    );
    if (!mounted || paid != true) return;
    await context.read<AuthProvider>().refreshMe();
    if (!mounted) return;
    await _initVideo();
  }

  // Sisa durasi (detik) yang masih dianggap "sudah ditonton sampai habis". Event `ended` dari
  // YouTube tidak selalu terkirim, dan posisi terakhir yang dilaporkan player biasanya berhenti
  // sedikit sebelum durasi penuh.
  static const _endToleranceSeconds = 2;

  // Tombol Complete baru aktif kalau video sudah ditonton LEBIH dari batas ini (persen).
  static const _completeMinPct = 20.0;
  bool get _canComplete => _progressPct > _completeMinPct;

  // Durasi video: pakai durasi nyata dari player kalau sudah diketahui, karena durasi dari API
  // (widget.duration) bisa beda beberapa detik dari video aslinya. Durasi API hanya cadangan.
  Duration _totalOf(YoutubePlayerController c) {
    final real = c.metadata.duration;
    return real.inSeconds > 0 ? real : widget.duration;
  }

  //Dipanggil tiap ada perubahan state player (posisi, play/pause, dll)
  void _onPlayerStateChange() {
    final controller = _ytController;
    if (controller == null || !controller.value.isReady) return;
    final total = _totalOf(controller);
    //seek ke posisi resume, HANYA SEKALI, begitu player pertama kali ready
    if (!_hasSeeked) {
      if (total.inSeconds > 0) {
        _hasSeeked =
            true; // BARU di-set true SETELAH total valid, bukan di awal
        if (_resumePct != null && _resumePct! > 0) {
          final seekTo = Duration(
            seconds: (total.inSeconds * (_resumePct! / 100)).round(),
          );
          controller.seekTo(seekTo);
        }
      }
      // kalau total masih 0, _hasSeeked TETAP false, jadi listener berikutnya bakal nyoba lagi
    }

    final position = controller.value.position;
    final state = controller.value.playerState;

    if (total.inSeconds > 0) {
      final pct = (position.inSeconds / total.inSeconds * 100)
          .clamp(0, 100)
          .toDouble();
      if ((pct - _progressPct).abs() >= 1) {
        setState(() => _progressPct = pct);
      }
      _hasRealProgress = true;
    }

    // Selesai: event ended, atau posisi sudah di ujung durasi nyata video
    final realTotal = controller.metadata.duration;
    final atEnd =
        realTotal.inSeconds > 0 &&
        position.inSeconds > 0 &&
        realTotal.inSeconds - position.inSeconds <= _endToleranceSeconds;
    if ((state == PlayerState.ended || atEnd) && !_reportedComplete) {
      _markCompleted();
      return;
    }

    if (state == PlayerState.playing) {
      _startAutoSaveTimer();
    } else {
      _autoSaveTimer?.cancel();
      if (state == PlayerState.paused) {
        if (!_reportedComplete) {
          _persistProgress(); // simpan langsung pas user pause
        }
      }
    }
  }

  // Video ditonton sampai habis: tampilan langsung 100% dan tersimpan sebagai completed.
  void _markCompleted() {
    _reportedComplete = true;
    _autoSaveTimer?.cancel();
    if (mounted) setState(() => _progressPct = 100);
    _persistProgress(isCompleted: true, forcePct: 100);
  }

  //jalanin timer yang nembak save tiap 10 detik selama video playing
  void _startAutoSaveTimer() {
    if (_autoSaveTimer != null && _autoSaveTimer!.isActive) return;
    _autoSaveTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (_reportedComplete) {
        _autoSaveTimer?.cancel();
        return;
      }
      _persistProgress();
    });
  }

  //fungsi terpusat buat kirim progress ke backend, dengan guard biar nggak spam
  Future<void> _persistProgress({
    bool isCompleted = false,
    double? forcePct,
    bool force = false,
  }) async {
    if (!_hasRealProgress && !isCompleted) return;
    final pct = forcePct ?? _progressPct;
    if (!isCompleted && (pct - _lastSavedPct).abs() < 1)
      return; // progress belum berubah, skip
    _lastSavedPct = pct;
    if (isCompleted) {
      _reportedComplete = true; //cegah timer nimpa balik ke false
      _autoSaveTimer?.cancel();
    }
    try {
      await context.read<VblProvider>().saveProgress(
        playlistId: widget.playlistId,
        videoId: widget.videoId,
        progressPct: pct,
        isCompleted: isCompleted,
      );
    } catch (_) {
      // Gagal simpan (jaringan/token): jangan anggap sudah tersimpan, coba lagi sebentar lagi
      _lastSavedPct = -1;
      if (isCompleted) {
        _reportedComplete = false;
        Future.delayed(const Duration(seconds: 3), () {
          if (mounted && !_reportedComplete) _markCompleted();
        });
      }
    }
  }

  @override
  void dispose() {
    _autoSaveTimer?.cancel();
    _ytController?.removeListener(_onPlayerStateChange);
    _ytController?.dispose();
    // Keluar halaman saat (atau setelah) fullscreen: lepas kunci orientasi dari
    // toggleFullScreenMode() & munculkan lagi status/navigation bar
    SystemChrome.setPreferredOrientations([]);
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
    super.dispose();
  }

  String _fmt(Duration d) {
    final h = d.inHours;
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return h > 0 ? '$h:$m:$s' : '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final controller = _ytController;
    // Controller baru ada setelah video_url ke-fetch -> sebelum itu tampilkan halaman + placeholder
    if (controller == null) return _buildPage(context, null);

    final cs = Theme.of(context).colorScheme;
    // YoutubePlayerBuilder WAJIB buat fullscreen: saat landscape dia ganti seluruh halaman
    // (AppBar, ListView) dengan player saja, sembunyikan status bar & urus tombol back.
    // Tanpa ini player tetap kecil di dalam ListView walau layar sudah diputar.
    return YoutubePlayerBuilder(
      player: YoutubePlayer(
        controller: controller,
        showVideoProgressIndicator: true,
        progressIndicatorColor: cs.primary,
        bottomActions: [
          CurrentPosition(),
          const SizedBox(width: 8),
          ProgressBar(isExpanded: true),
          const SizedBox(width: 8),
          RemainingDuration(),
          FullScreenButton(),
        ],
      ),
      builder: (context, player) => _buildPage(context, player),
    );
  }

  Widget _buildPage(BuildContext context, Widget? player) {
    final t = Theme.of(context);
    final cs = t.colorScheme;

    final p = context.watch<VblProvider>();
    final VblVideoDetailResponse? vd = p.video; // {videoUrl, description}
    final loading = p.loadingVideo;
    final error = p.errVideo;

    final duration = widget.duration;
    final position = Duration(
      milliseconds: (duration.inMilliseconds * (_progressPct / 100)).round(),
    );
    final double progress = duration.inMilliseconds == 0
        ? 0
        : position.inMilliseconds / duration.inMilliseconds;

    final locked = p.videoLocked;

    // Daftar part playlist ini (abaikan milik playlist lain).
    final playlist = p.detail?.playlistId == widget.playlistId
        ? p.detail
        : null;
    final currentPart = playlist?.videos
        .where((v) => v.videoId == widget.videoId)
        .firstOrNull;
    final videoTitle = currentPart?.title ?? '';

    // ======= Area pemutar 16:9, TETAP di atas (tidak ikut tergulir) =======
    // Kalau pemutar ada di dalam ListView, begitu tergulir keluar layar widget-nya
    // dibuang dan WebView YouTube ikut hancur -> video berhenti. Di luar ListView
    // pemutar tetap hidup dan video terus jalan selama user membaca deskripsi.
    // Di bawah pemutar ada thumbnail (tujuan Hero) yang terlihat selama memuat.
    final playerArea = Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: AspectRatio(
        aspectRatio: 16 / 9,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CoverHero(
              tag: widget.heroTag,
              child: HeroCover(
                url: widget.cover ?? widget.lesson.cover,
                blur: locked ? 3 : 0,
                fallbackIcon: Icons.play_circle_outline_rounded,
              ),
            ),
            if (player != null)
              ClipRRect(borderRadius: BorderRadius.circular(16), child: player)
            else if (locked)
              Center(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .45),
                    shape: BoxShape.circle,
                  ),
                  child: const Padding(
                    padding: EdgeInsets.all(14),
                    child: Icon(
                      Icons.lock_rounded,
                      color: Colors.white,
                      size: 28,
                    ),
                  ),
                ),
              )
            else if (error == null)
              const Center(child: CuanSpinner(size: 40)),
          ],
        ),
      ),
    );

    final Widget body;
    if (!_videoRequested || (loading && vd == null)) {
      body = const _LessonBodySkeleton(key: ValueKey('loading'));
    } else if (locked) {
      body = SingleChildScrollView(
        key: const ValueKey('locked'),
        child: _MemberOnlyView(onJoin: _becomeMember),
      );
    } else if (error != null && vd == null) {
      body = Center(
        key: const ValueKey('error'),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(error, style: TextStyle(color: cs.error)),
            const SizedBox(height: 8),
            OutlinedButton(
              onPressed: _initVideo,
              child: const Text('Coba lagi'),
            ),
          ],
        ),
      );
    } else {
      body = ListView(
        key: const ValueKey('content'),
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          // ======= Judul (Part n | Title) =======
          RichText(
            text: TextSpan(
              style: t.textTheme.titleMedium?.copyWith(
                color: cs.onSurface,
                height: 1.25,
                fontWeight: FontWeight.w800,
              ),
              children: [
                TextSpan(
                  text: 'Part ${widget.part} ',
                  style: TextStyle(
                    color: cs.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                TextSpan(text: videoTitle.isNotEmpty ? '· ' : '| '),
                TextSpan(
                  text: videoTitle.isNotEmpty
                      ? videoTitle
                      : widget.lesson.title,
                ),
              ],
            ),
          ),
          if (videoTitle.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              playlist?.title.isNotEmpty == true
                  ? playlist!.title
                  : widget.lesson.title,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: t.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],

          const SizedBox(height: 16),

          // ======= Description (dari API video detail) =======
          Text(
            'Description',
            style: t.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: cs.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            vd?.description?.isNotEmpty == true ? vd!.description! : '—',
            style: t.textTheme.bodyMedium?.copyWith(
              color: cs.onSurface.withOpacity(.9),
              height: 1.35,
            ),
          ),

          const SizedBox(height: 16),

          // ======= Progress tontonan (hanya tampilan, tidak bisa digeser) =======
          // Dulu berupa Slider yang bisa digeser manual: itu menyimpan progres tanpa
          // menonton dan melewati aturan minimal tonton untuk tombol Complete.
          Text('Progress: ${_progressPct.toStringAsFixed(1)}%'),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: (_progressPct / 100).clamp(0.0, 1.0),
              minHeight: 8,
              backgroundColor: cs.surfaceContainerHighest,
            ),
          ),
          const SizedBox(height: 16),

          // ======= Tombol aksi =======
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: !_canComplete
                      ? null
                      : () async {
                          setState(() => _progressPct = 100);
                          await _persistProgress(
                            isCompleted: true,
                            forcePct: 100,
                            force: true,
                          ); // GANTI
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Ditandai Complete'),
                              ),
                            );
                          }
                        },
                  icon: const Icon(Icons.check_circle),
                  label: const Text('Complete'),
                ),
              ),
              const SizedBox(width: 12),
              IconButton.filledTonal(
                onPressed: _openAllParts,
                icon: const Icon(Icons.list_alt),
                tooltip: 'All Parts',
              ),
            ],
          ),
          if (!_canComplete) ...[
            const SizedBox(height: 8),
            Text(
              'Tonton lebih dari ${_completeMinPct.toStringAsFixed(0)}% video untuk menandai selesai.',
              style: t.textTheme.bodySmall?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
          ],
          // Part berikutnya: hanya lewat tombol, video tidak pindah sendiri.
          if (playlist != null) ...[
            const SizedBox(height: 16),
            Builder(
              builder: (context) {
                final next = nextPart(playlist.videos, widget.videoId);
                return NextPartButton(
                  next: next,
                  onNext: () => openLessonPart(
                    context,
                    lesson: widget.lesson,
                    playlistId: widget.playlistId,
                    video: next!,
                  ),
                  onAllParts: _openAllParts,
                );
              },
            ),
          ],
        ],
      );
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Lessons'),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        centerTitle: false,
      ),
      body: Column(
        children: [
          playerArea,
          Expanded(
            child: RouteReveal(
              start: .55,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 280),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                layoutBuilder: (current, previous) => Stack(
                  fit: StackFit.expand,
                  children: [...previous, ?current],
                ),
                child: body,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Isi Lessons selagi memuat (area pemutar sudah tampil dengan thumbnail).
class _LessonBodySkeleton extends StatelessWidget {
  const _LessonBodySkeleton({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Memuat video',
    child: const Shimmer(
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 18, 16, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FractionallySizedBox(
              widthFactor: .8,
              child: SkeletonBox(height: 20),
            ),
            SizedBox(height: 22),
            SkeletonBox(width: 110, height: 16),
            SizedBox(height: 10),
            ParagraphSkeleton(lines: 3),
            SizedBox(height: 22),
            SkeletonBox(width: 120, height: 12),
            SizedBox(height: 10),
            SkeletonBox(height: 8, radius: 999),
            SizedBox(height: 18),
            SkeletonBox(height: 44, radius: 22),
          ],
        ),
      ),
    ),
  );
}

/// Ditampilkan ke user regular: video cuma bisa diakses member.
class _MemberOnlyView extends StatelessWidget {
  const _MemberOnlyView({required this.onJoin});

  final VoidCallback onJoin;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.lock_rounded, size: 56, color: cs.primary),
            const SizedBox(height: 16),
            Text(
              'Video khusus member',
              textAlign: TextAlign.center,
              style: t.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Jadi member untuk menonton semua video dan membaca semua journal premium.',
              textAlign: TextAlign.center,
              style: t.textTheme.bodyMedium?.copyWith(
                color: cs.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton(
                onPressed: onJoin,
                child: const Text('Jadi Member'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
