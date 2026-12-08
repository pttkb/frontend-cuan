/// Hasil cek status QRIS (`POST /qris/query`).
class QrisQueryResponse {
  final bool ok;
  final String partnerRefNo;
  final String? latestStatus;
  final bool isPaid;
  final String status; // "paid" | "pending" | "expired"
  final String? message;

  QrisQueryResponse({
    required this.ok,
    required this.partnerRefNo,
    required this.latestStatus,
    required this.isPaid,
    required this.status,
    this.message,
  });

  bool get isExpired => status == 'expired';

  /// Gateway tidak bisa dihubungi (timeout / galat): status sebenarnya belum
  /// diketahui. Backend tetap mengirim `status: pending`, tanpa `latest_status`,
  /// dengan pesan teknis (bisa berisi exception) yang tidak boleh tampil ke user.
  bool get isUnknown =>
      !isPaid &&
      !isExpired &&
      latestStatus == null &&
      message != null &&
      message != 'Menunggu pembayaran';

  /// Teks status untuk user. Selalu dari daftar tetap, tidak pernah meneruskan
  /// `message` backend apa adanya (dulu "Gagal menghubungi gateway: …").
  String get statusText {
    if (isPaid) return 'Pembayaran berhasil';
    if (isExpired) return 'QR kedaluwarsa';
    if (isUnknown) return 'Status belum bisa dicek, kami coba lagi otomatis';
    return 'Menunggu pembayaran';
  }

  factory QrisQueryResponse.fromJson(Map<String, dynamic> j) {
    return QrisQueryResponse(
      ok: j['ok'] == true,
      partnerRefNo: j['partner_ref_no']?.toString() ?? '',
      latestStatus: j['latest_status']?.toString(),
      isPaid: j['is_paid'] == true,
      status: j['status']?.toString() ?? 'pending',
      message: j['message']?.toString(),
    );
  }
}
