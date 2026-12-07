/// Feature 017 — Rich link preview snapshot. Backend fetch OG metadata
/// async sau khi tin gửi; FE nhận lần đầu trong message payload (có thể null
/// nếu fetcher chưa chạy xong) và nhận update qua event
/// `message.link_preview.updated`.
class LinkPreview {
  final String url;
  final String? title;
  final String? description;
  final String? imageUrl;
  final String? siteName;

  const LinkPreview({
    required this.url,
    this.title,
    this.description,
    this.imageUrl,
    this.siteName,
  });

  bool get isEmpty =>
      title == null &&
      description == null &&
      imageUrl == null &&
      siteName == null;

  /// Domain hiển thị dưới card. Trả null nếu URL parse lỗi.
  String? get domain {
    final uri = Uri.tryParse(url);
    if (uri == null || uri.host.isEmpty) return null;
    final h = uri.host;
    return h.startsWith('www.') ? h.substring(4) : h;
  }

  factory LinkPreview.fromJson(Map<String, dynamic> json) => LinkPreview(
    url: json['url'] as String,
    title: json['title'] as String?,
    description: json['description'] as String?,
    imageUrl: json['imageUrl'] as String?,
    siteName: json['siteName'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'url': url,
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (imageUrl != null) 'imageUrl': imageUrl,
    if (siteName != null) 'siteName': siteName,
  };
}
