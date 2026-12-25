import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';

/// Cột nội dung bên trong bubble tin nhắn: xếp con theo chiều dọc, căn trái,
/// ôm sát nội dung — giống `Column(mainAxisSize: min, crossAxisAlignment:
/// start)` — nhưng cho phép đánh dấu một con là "co giãn theo bề rộng của các
/// con còn lại" bằng [StretchToContentWidth].
///
/// Vì sao cần: khung trích dẫn (reply quote) kiểu Zalo phải rộng **đúng bằng**
/// phần nội dung tin nhắn. `Column` thường lấy bề rộng bằng con rộng nhất, nên
/// một dòng trích dẫn dài sẽ tự kéo cả bubble giãn theo nó thay vì bị cắt bớt.
class BubbleContentColumn extends MultiChildRenderObjectWidget {
  const BubbleContentColumn({
    super.key,
    this.minStretchWidth = 0,
    super.children,
  });

  /// Bề rộng tối thiểu dành cho con [StretchToContentWidth]. Trả lời cực ngắn
  /// ("ok") sẽ khiến trích dẫn co lại chỉ còn dấu "…" nếu không có sàn này.
  final double minStretchWidth;

  @override
  RenderBubbleContentColumn createRenderObject(BuildContext context) =>
      RenderBubbleContentColumn(minStretchWidth: minStretchWidth);

  @override
  void updateRenderObject(
    BuildContext context,
    RenderBubbleContentColumn renderObject,
  ) {
    renderObject.minStretchWidth = minStretchWidth;
  }
}

/// Đánh dấu con của [BubbleContentColumn] nhận bề rộng bằng phần nội dung còn
/// lại thay vì tự đo theo nội dung của chính nó.
class StretchToContentWidth extends ParentDataWidget<BubbleContentParentData> {
  const StretchToContentWidth({
    super.key,
    this.countsTowardContentWidth = false,
    required super.child,
  });

  /// `true`: bề rộng tự nhiên của con cũng được tính vào bề rộng nội dung, tức
  /// con chỉ giãn THÊM khi có con khác rộng hơn. Dùng cho ảnh kèm chữ: ảnh rộng
  /// thì khung theo ảnh, ảnh hẹp thì khung theo chữ.
  final bool countsTowardContentWidth;

  @override
  void applyParentData(RenderObject renderObject) {
    final parentData = renderObject.parentData! as BubbleContentParentData;
    if (parentData.stretchToContentWidth &&
        parentData.countsTowardContentWidth == countsTowardContentWidth) {
      return;
    }
    parentData
      ..stretchToContentWidth = true
      ..countsTowardContentWidth = countsTowardContentWidth;
    renderObject.parent?.markNeedsLayout();
  }

  @override
  Type get debugTypicalAncestorWidgetClass => BubbleContentColumn;
}

class BubbleContentParentData extends ContainerBoxParentData<RenderBox> {
  bool stretchToContentWidth = false;
  bool countsTowardContentWidth = false;
}

class RenderBubbleContentColumn extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, BubbleContentParentData>,
        RenderBoxContainerDefaultsMixin<RenderBox, BubbleContentParentData> {
  RenderBubbleContentColumn({required double minStretchWidth})
    : _minStretchWidth = minStretchWidth;

  double _minStretchWidth;

  double get minStretchWidth => _minStretchWidth;

  set minStretchWidth(double value) {
    if (_minStretchWidth == value) return;
    _minStretchWidth = value;
    markNeedsLayout();
  }

  @override
  void setupParentData(RenderObject child) {
    if (child.parentData is! BubbleContentParentData) {
      child.parentData = BubbleContentParentData();
    }
  }

  bool _isStretchChild(RenderBox child) =>
      (child.parentData! as BubbleContentParentData).stretchToContentWidth;

  bool _countsTowardContentWidth(RenderBox child) =>
      !_isStretchChild(child) ||
      (child.parentData! as BubbleContentParentData).countsTowardContentWidth;

  @override
  void performLayout() {
    final looseConstraints = BoxConstraints(maxWidth: constraints.maxWidth);

    // Lượt 1 — đo nội dung thật (bỏ qua con chỉ co giãn) để biết bubble rộng bao nhiêu.
    var contentWidth = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!_countsTowardContentWidth(child)) continue;
      child.layout(looseConstraints, parentUsesSize: true);
      contentWidth = math.max(contentWidth, child.size.width);
    }

    // Lượt 2 — con co giãn nhận bề rộng cố định bằng nội dung (có sàn tối thiểu).
    final stretchWidth = math
        .max(contentWidth, minStretchWidth)
        .clamp(constraints.minWidth, constraints.maxWidth);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!_isStretchChild(child)) continue;
      child.layout(
        BoxConstraints.tightFor(width: stretchWidth),
        parentUsesSize: true,
      );
    }

    var offsetY = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      (child.parentData! as BubbleContentParentData).offset = Offset(
        0,
        offsetY,
      );
      offsetY += child.size.height;
    }

    size = constraints.constrain(
      Size(math.max(contentWidth, stretchWidth), offsetY),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _intrinsicWidth((child) => child.getMinIntrinsicWidth(height));

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _intrinsicWidth((child) => child.getMaxIntrinsicWidth(height));

  double _intrinsicWidth(double Function(RenderBox child) measure) {
    var width = minStretchWidth;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!_countsTowardContentWidth(child)) continue;
      width = math.max(width, measure(child));
    }
    return width;
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _intrinsicHeight((child) => child.getMinIntrinsicHeight(width));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _intrinsicHeight((child) => child.getMaxIntrinsicHeight(width));

  double _intrinsicHeight(double Function(RenderBox child) measure) {
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      height += measure(child);
    }
    return height;
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final looseConstraints = BoxConstraints(maxWidth: constraints.maxWidth);
    var contentWidth = 0.0;
    var height = 0.0;
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!_countsTowardContentWidth(child)) continue;
      final size = child.getDryLayout(looseConstraints);
      contentWidth = math.max(contentWidth, size.width);
      if (!_isStretchChild(child)) height += size.height;
    }
    final stretchWidth = math
        .max(contentWidth, minStretchWidth)
        .clamp(constraints.minWidth, constraints.maxWidth);
    for (var child = firstChild; child != null; child = childAfter(child)) {
      if (!_isStretchChild(child)) continue;
      height += child
          .getDryLayout(BoxConstraints.tightFor(width: stretchWidth))
          .height;
    }
    return constraints.constrain(
      Size(math.max(contentWidth, stretchWidth), height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    defaultPaint(context, offset);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return defaultHitTestChildren(result, position: position);
  }
}
