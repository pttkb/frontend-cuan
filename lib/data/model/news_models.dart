import 'package:cuan_app/utils/wib_time.dart';

/// Satu berita di News: judul dan link. Sumber, jam, dan kode sahamnya juga dikirim server, tetapi tidak ditampilkan
/// (permintaan tim). Isi beritanya sengaja tidak dikirim.
class NewsItem {
  const NewsItem({
    required this.id,
    required this.isDisclosure,
    required this.title,
    this.url,
  });

  final String id;

  /// Pengumuman resmi IDX (link-nya PDF); selain itu berita media.
  final bool isDisclosure;
  final String title;

  /// `null` = sumbernya tidak punya halaman (berita Invezgo): hanya judulnya yang bisa ditampilkan.
  final String? url;

  factory NewsItem.fromJson(Map<String, dynamic> j) => NewsItem(
    id: j['id'] as String,
    isDisclosure: j['kind'] == 'disclosure',
    title: j['title'] as String,
    url: j['url'] as String?,
  );
}

class NewsListResponse {
  const NewsListResponse({
    required this.items,
    this.nextCursor,
    this.updatedAt,
    this.refreshing = false,
  });

  final List<NewsItem> items;
  final String? nextCursor;

  /// Terakhir kali berita berhasil diambil dari sumbernya.
  final DateTime? updatedAt;

  /// Server sedang mengambil berita baru; daftar ini akan segera bertambah.
  final bool refreshing;

  factory NewsListResponse.fromJson(Map<String, dynamic> j) {
    final updatedAt = j['updated_at'] as String?;
    return NewsListResponse(
      items: [
        for (final e in j['items'] as List)
          NewsItem.fromJson(e as Map<String, dynamic>),
      ],
      nextCursor: j['next_cursor'] as String?,
      updatedAt: updatedAt == null ? null : parseServerTime(updatedAt),
      refreshing: j['refreshing'] as bool,
    );
  }
}
