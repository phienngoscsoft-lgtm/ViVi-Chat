/// Feature 020 — Dựng URL nhúng Microsoft Office Online viewer cho một file
/// công khai. Viewer của Microsoft tự tải file từ `src` để render → file phải
/// truy cập được từ Internet (production). Ở dev/localhost sẽ không hoạt động.
String officeOnlineEmbedUrl(String publicFileUrl) =>
    'https://view.officeapps.live.com/op/embed.aspx?src=${Uri.encodeComponent(publicFileUrl)}';

/// True nếu URL trỏ về máy local / mạng nội bộ — Office Online viewer (server
/// Microsoft) sẽ KHÔNG với tới được, nên client cần suy biến về tải file gốc.
bool isLocalUrl(String url) {
  final host = Uri.tryParse(url)?.host ?? '';
  return host == 'localhost' ||
      host == '127.0.0.1' ||
      host == '0.0.0.0' ||
      host.endsWith('.local') ||
      host.startsWith('192.168.') ||
      host.startsWith('10.') ||
      host.startsWith('172.');
}
