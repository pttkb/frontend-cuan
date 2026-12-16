class CommunityLinkResponse {
  final String platform;
  final String link;

  CommunityLinkResponse({required this.platform, required this.link});

  factory CommunityLinkResponse.fromJson(Map<String, dynamic> json) {
    return CommunityLinkResponse(
      platform: json['platform'] as String? ?? 'Community',
      link: json['link'] as String? ?? '',
    );
  }
}

/// Hasil POST /community/telegram/start: link bot berisi kode sekali pakai.
class TelegramStartResponse {
  final String botLink;
  final int expiresIn; // detik

  TelegramStartResponse({required this.botLink, required this.expiresIn});

  factory TelegramStartResponse.fromJson(Map<String, dynamic> json) {
    return TelegramStartResponse(
      botLink: json['bot_link'] as String? ?? '',
      expiresIn: (json['expires_in'] as num?)?.toInt() ?? 0,
    );
  }
}