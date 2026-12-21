import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'emoji_image.dart';

/// Thả cảm xúc mới (hoặc đổi sang emoji khác) thì bắn pháo hoa tại [origin];
/// chạm lại đúng emoji đang thả nghĩa là gỡ — gỡ thì không có gì để ăn mừng.
///
/// [origin] là rect screen-global của nút vừa bấm, phải đo TRƯỚC khi đóng lớp
/// phủ chứa nút đó. Null (nút chưa layout / đã rời cây) → bỏ qua lặng lẽ.
void celebrateReactionIfAdded(
  BuildContext context, {
  required String pickedEmoji,
  required String? currentEmoji,
  required Rect? origin,
}) {
  if (origin == null || pickedEmoji == currentEmoji) return;
  showReactionBurst(context, globalCenter: origin.center, emoji: pickedEmoji);
}

/// Bắn hiệu ứng pháo hoa kiểu Zalo tại [globalCenter] (toạ độ screen-global).
///
/// Vẽ trên root overlay nên không đẩy lệch bố cục bong bóng, không bị khung
/// bong bóng hay danh sách cuộn cắt mất, và không chặn thao tác (IgnorePointer).
/// Entry tự gỡ khi chạy xong. Người dùng bật "giảm chuyển động" thì bỏ qua.
void showReactionBurst(
  BuildContext context, {
  required Offset globalCenter,
  required String emoji,
}) {
  if (MediaQuery.maybeDisableAnimationsOf(context) ?? false) return;
  // maybeOf: bubble trong test / cửa sổ phụ có thể không có overlay.
  final overlay = Overlay.maybeOf(context, rootOverlay: true);
  final overlayBox = overlay?.context.findRenderObject();
  if (overlay == null || overlayBox is! RenderBox || !overlayBox.hasSize) {
    return;
  }

  final center = overlayBox.globalToLocal(globalCenter);
  const half = ReactionBurst.extent / 2;
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (_) => Positioned(
      left: center.dx - half,
      top: center.dy - half,
      child: IgnorePointer(
        child: ReactionBurst(
          emoji: emoji,
          onFinished: () {
            if (!entry.mounted) return;
            entry.remove();
            entry.dispose();
          },
        ),
      ),
    ),
  );
  overlay.insert(entry);
}

/// Một lần nổ: vòng sóng loang ra, các tia pháo hoa bắn toả tròn rồi rơi nhẹ,
/// emoji vừa thả bật lên ở giữa và vài emoji nhỏ bay lên rồi tan.
class ReactionBurst extends StatefulWidget {
  const ReactionBurst({
    super.key,
    required this.emoji,
    required this.onFinished,
    this.random,
  });

  final String emoji;

  /// Gọi đúng một lần khi hiệu ứng chạy hết — để overlay gỡ entry.
  final VoidCallback onFinished;

  /// Nguồn ngẫu nhiên cho vị trí tia/emoji; test truyền seed cố định.
  final math.Random? random;

  /// Cạnh khung vuông chứa hiệu ứng, tâm khung là điểm nổ.
  static const double extent = 200;
  static const Duration duration = Duration(milliseconds: 950);

  @override
  State<ReactionBurst> createState() => _ReactionBurstState();
}

class _ReactionBurstState extends State<ReactionBurst>
    with SingleTickerProviderStateMixin {
  static const int _sparkCount = 16;
  static const int _floaterCount = 4;

  late final AnimationController _controller;
  late final List<_Spark> _sparks;
  late final List<_Floater> _floaters;
  late final List<Color> _palette;

  @override
  void initState() {
    super.initState();
    final random = widget.random ?? math.Random();
    _palette = _paletteFor(widget.emoji);
    _sparks = List.generate(
      _sparkCount,
      (i) => _Spark.random(
        random,
        index: i,
        count: _sparkCount,
        palette: _palette,
      ),
    );
    _floaters = List.generate(_floaterCount, (_) => _Floater.random(random));
    _controller =
        AnimationController(vsync: this, duration: ReactionBurst.duration)
          ..addStatusListener((status) {
            if (status == AnimationStatus.completed) widget.onFinished();
          })
          ..forward();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox.square(
      dimension: ReactionBurst.extent,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final progress = _controller.value;
          return Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.center,
            children: [
              Positioned.fill(
                child: CustomPaint(
                  painter: _SparkPainter(
                    progress: progress,
                    sparks: _sparks,
                    ringColor: _palette.first,
                  ),
                ),
              ),
              for (final floater in _floaters) _buildFloater(floater, progress),
              _buildCenterPop(progress),
            ],
          );
        },
      ),
    );
  }

  /// Emoji chính: bật to quá đà rồi co về, bay lên một đoạn và tan dần.
  Widget _buildCenterPop(double progress) {
    const popSize = 34.0;
    const rise = 46.0;
    const fadeFrom = 0.55;
    final scale = _popScale.transform(progress);
    final lift = Curves.easeOutCubic.transform(progress) * rise;
    final opacity = _fadeOut(progress, from: fadeFrom);
    return Transform.translate(
      offset: Offset(0, -lift),
      child: Opacity(
        opacity: opacity,
        child: Transform.scale(
          scale: scale,
          child: EmojiImage(emoji: widget.emoji, size: popSize),
        ),
      ),
    );
  }

  /// Emoji nhỏ: xuất phát trễ một chút, trôi chéo lên rồi mờ đi.
  Widget _buildFloater(_Floater floater, double progress) {
    final local = ((progress - floater.delay) / (1 - floater.delay)).clamp(
      0.0,
      1.0,
    );
    if (local == 0) return const SizedBox.shrink();
    final eased = Curves.easeOutQuad.transform(local);
    return Transform.translate(
      offset: Offset(floater.drift * eased, -floater.rise * eased),
      child: Opacity(
        opacity: 1 - local,
        child: Transform.scale(
          scale: 0.5 + 0.5 * eased,
          child: EmojiImage(emoji: widget.emoji, size: floater.size),
        ),
      ),
    );
  }

  /// 0 → 1.35 (bật) → 1.0 (co về) → giữ nguyên tới hết.
  static final Animatable<double> _popScale = TweenSequence<double>([
    TweenSequenceItem(
      tween: Tween(
        begin: 0.0,
        end: 1.35,
      ).chain(CurveTween(curve: Curves.easeOutBack)),
      weight: 25,
    ),
    TweenSequenceItem(
      tween: Tween(
        begin: 1.35,
        end: 1.0,
      ).chain(CurveTween(curve: Curves.easeInOut)),
      weight: 15,
    ),
    TweenSequenceItem(tween: ConstantTween(1.0), weight: 60),
  ]);
}

/// Độ mờ: giữ 1 cho tới [from] rồi giảm tuyến tính về 0 ở cuối.
double _fadeOut(double progress, {required double from}) {
  if (progress <= from) return 1;
  return (1 - (progress - from) / (1 - from)).clamp(0.0, 1.0);
}

/// Màu tia theo cảm xúc — pháo hoa "hợp tông" với emoji vừa thả.
List<Color> _paletteFor(String emoji) =>
    _reactionPalettes[emoji] ?? _festivePalette;

const List<Color> _festivePalette = [
  Color(0xFFFF5252),
  Color(0xFFFFC107),
  Color(0xFF40C4FF),
  Color(0xFF69F0AE),
  Color(0xFFE040FB),
];

const Map<String, List<Color>> _reactionPalettes = {
  '😂': [
    Color(0xFFFFB300),
    Color(0xFFFFD54F),
    Color(0xFFFF7043),
    Color(0xFF66BB6A),
  ],
  '😡': [
    Color(0xFFE53935),
    Color(0xFFFF7043),
    Color(0xFFFFA726),
    Color(0xFF8D6E63),
  ],
  '👍': [
    Color(0xFF1E88E5),
    Color(0xFF42A5F5),
    Color(0xFFFFC107),
    Color(0xFFFFD54F),
  ],
  '❤️': [
    Color(0xFFE53935),
    Color(0xFFFF4081),
    Color(0xFFFF8A80),
    Color(0xFFFFC107),
  ],
  '😆': [
    Color(0xFFFFB300),
    Color(0xFFFFD54F),
    Color(0xFFFF7043),
    Color(0xFF66BB6A),
  ],
  '😮': [
    Color(0xFFFFCA28),
    Color(0xFFFFA000),
    Color(0xFF29B6F6),
    Color(0xFFAB47BC),
  ],
  '😢': [
    Color(0xFF29B6F6),
    Color(0xFF4FC3F7),
    Color(0xFF7986CB),
    Color(0xFFB3E5FC),
  ],
  '😠': [
    Color(0xFFE53935),
    Color(0xFFFF7043),
    Color(0xFFFFA726),
    Color(0xFF8D6E63),
  ],
};

/// Một tia pháo hoa: bắn theo [angle] xa tối đa [distance], kéo vệt đuôi.
class _Spark {
  const _Spark({
    required this.angle,
    required this.distance,
    required this.width,
    required this.color,
  });

  factory _Spark.random(
    math.Random random, {
    required int index,
    required int count,
    required List<Color> palette,
  }) {
    // Chia đều vòng tròn rồi lệch nhẹ: đủ đều để trông như một quả pháo, đủ
    // lộn xộn để không giống hình bông hoa cắt giấy.
    const jitter = 0.25;
    final baseAngle = 2 * math.pi * index / count;
    return _Spark(
      angle: baseAngle + (random.nextDouble() - 0.5) * jitter,
      distance: 48 + random.nextDouble() * 36,
      width: 2 + random.nextDouble() * 1.5,
      color: palette[random.nextInt(palette.length)],
    );
  }

  final double angle;
  final double distance;
  final double width;
  final Color color;
}

/// Một emoji nhỏ bay lên: trễ [delay] (theo tỉ lệ thời lượng), trôi ngang
/// [drift], lên cao [rise].
class _Floater {
  const _Floater({
    required this.delay,
    required this.drift,
    required this.rise,
    required this.size,
  });

  factory _Floater.random(math.Random random) => _Floater(
    delay: 0.08 + random.nextDouble() * 0.2,
    drift: (random.nextDouble() - 0.5) * 80,
    rise: 55 + random.nextDouble() * 35,
    size: 14 + random.nextDouble() * 6,
  );

  final double delay;
  final double drift;
  final double rise;
  final double size;
}

class _SparkPainter extends CustomPainter {
  _SparkPainter({
    required this.progress,
    required this.sparks,
    required this.ringColor,
  });

  final double progress;
  final List<_Spark> sparks;
  final Color ringColor;

  /// Phần đầu hiệu ứng dành cho vòng sóng loang.
  static const double _ringPortion = 0.4;
  static const double _ringMaxRadius = 40;

  /// Độ trễ (theo tỉ lệ thời lượng) giữa đầu và đuôi tia — quyết định vệt dài.
  static const double _trailLag = 0.12;

  /// Gia tốc rơi (px ở cuối hiệu ứng) — tia hơi cong xuống như pháo hoa thật.
  static const double _gravity = 22;
  static const double _sparkFadeFrom = 0.45;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    _paintRing(canvas, center);
    final opacity = _fadeOut(progress, from: _sparkFadeFrom);
    if (opacity == 0) return;
    for (final spark in sparks) {
      final head = _positionOf(spark, center, progress);
      final tail = _positionOf(
        spark,
        center,
        math.max(0, progress - _trailLag),
      );
      final paint = Paint()
        ..color = spark.color.withValues(alpha: opacity)
        ..strokeWidth = spark.width
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(tail, head, paint);
      canvas.drawCircle(head, spark.width * 0.9, paint);
    }
  }

  void _paintRing(Canvas canvas, Offset center) {
    final ringProgress = progress / _ringPortion;
    if (ringProgress >= 1) return;
    final eased = Curves.easeOutCubic.transform(ringProgress);
    canvas.drawCircle(
      center,
      _ringMaxRadius * eased,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 3 * (1 - ringProgress)
        ..color = ringColor.withValues(alpha: 0.6 * (1 - ringProgress)),
    );
  }

  Offset _positionOf(_Spark spark, Offset center, double t) {
    final travelled = spark.distance * Curves.easeOutCubic.transform(t);
    return center +
        Offset(math.cos(spark.angle), math.sin(spark.angle)) * travelled +
        Offset(0, _gravity * t * t);
  }

  @override
  bool shouldRepaint(_SparkPainter oldDelegate) =>
      oldDelegate.progress != progress;
}
