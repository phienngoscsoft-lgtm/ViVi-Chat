import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/theme/app_colors.dart';
import '../../../data/models/location_ref.dart';
import '../../../l10n/app_localizations.dart';

/// Feature Vị trí — card bubble cho tin location. Preview bản đồ tĩnh (stylised,
/// không gọi tile ngoài để tránh phụ thuộc mạng/CSP) + nhãn/toạ độ. Chạm cả
/// card → mở Google Maps ở app/tab ngoài qua `url_launcher`.
class MessageBubbleLocation extends StatelessWidget {
  const MessageBubbleLocation({super.key, required this.location});

  final LocationRef location;

  @override
  Widget build(BuildContext context) {
    final title = (location.label != null && location.label!.isNotEmpty)
        ? location.label!
        : AppLocalizations.of(context)!.sharedLocation;
    final subtitle = (location.address != null && location.address!.isNotEmpty)
        ? location.address!
        : _formatCoords(location.latitude, location.longitude);

    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 220, maxWidth: 260),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(10),
        child: Material(
          color: Colors.white,
          child: InkWell(
            mouseCursor: WidgetStateMouseCursor.clickable,
            onTap: () => _openMaps(location.latitude, location.longitude),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _MapPreview(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.location_on,
                            size: 18,
                            color: AppColors.brandBlue,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        subtitle,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Row(
                        children: [
                          Icon(
                            Icons.map_outlined,
                            size: 14,
                            color: AppColors.brandBlue,
                          ),
                          SizedBox(width: 4),
                          Text(
                            AppLocalizations.of(context)!.viewOnMap,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: AppColors.brandBlue,
                            ),
                          ),
                        ],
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

  static String _formatCoords(double lat, double lng) =>
      '${lat.toStringAsFixed(5)}, ${lng.toStringAsFixed(5)}';

  Future<void> _openMaps(double lat, double lng) async {
    final uri = Uri.parse(
      'https://www.google.com/maps/search/?api=1&query=$lat,$lng',
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }
}

/// Preview bản đồ giả lập (gradient + lưới đường + ghim) — không tải tile ngoài.
class _MapPreview extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 110,
      child: Stack(
        fit: StackFit.expand,
        children: [
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFFE6EEF5), Color(0xFFDCE9E1)],
              ),
            ),
          ),
          CustomPaint(painter: _GridPainter()),
          const Center(
            child: Icon(Icons.location_pin, size: 40, color: Color(0xFFE53935)),
          ),
        ],
      ),
    );
  }
}

/// Vẽ lưới đường mảnh gợi cảm giác bản đồ.
class _GridPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white.withValues(alpha: 0.6)
      ..strokeWidth = 2;
    const step = 28.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
