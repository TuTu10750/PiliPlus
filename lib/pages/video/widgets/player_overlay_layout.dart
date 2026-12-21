/*
 * This file is part of PiliPlus
 *
 * PiliPlus is free software: you can redistribute it and/or modify
 * it under the terms of the GNU General Public License as published by
 * the Free Software Foundation, either version 3 of the License, or
 * (at your option) any later version.
 *
 * PiliPlus is distributed in the hope that it will be useful,
 * but WITHOUT ANY WARRANTY; without even the implied warranty of
 * MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 * GNU General Public License for more details.
 *
 * You should have received a copy of the GNU General Public License
 * along with PiliPlus.  If not, see <https://www.gnu.org/licenses/>.
 */

// ignore_for_file: library_private_types_in_public_api

import 'package:PiliPlus/common/widgets/slotted_helper.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:flutter/foundation.dart' show clampDouble;
import 'package:flutter/gestures.dart' show TapGestureRecognizer, HitTestTarget;
import 'package:flutter/rendering.dart'
    show BoxHitTestResult, OpacityLayer, HitTestEntry;
import 'package:flutter/widgets.dart';
import 'package:piliplus_share/video_box_constraints.dart';

const _kMinHeight = 56.0;

const _itemWidth = 42.0;
const _itemHeight = 34.0;
const _itemDy = (_kMinHeight - _itemHeight) / 2;

const _leadingWidth = _itemWidth * 2;
const _leadingC = BoxConstraints.tightFor(
  width: _leadingWidth,
  height: _itemHeight,
);
const _leadingOffset = Offset(0.0, _itemDy);

const _actionC = BoxConstraints.tightFor(
  width: _itemWidth,
  height: _itemHeight,
);

enum _OverlayType { leading, content, action }

class PlayerOverlayLayout
    extends SlottedMultiChildRenderObjectWidget<_OverlayType, RenderBox> {
  const PlayerOverlayLayout({
    super.key,
    required this.color,
    required this.onPlay,
    required this.onScrollRatioChanged,
    required this.leading,
    required this.content,
    required this.action,
  });

  final Color color;
  final VoidCallback onPlay;
  final ValueChanged<double> onScrollRatioChanged;

  final Widget leading;
  final Widget content;
  final Widget action;

  @override
  Iterable<_OverlayType> get slots => _OverlayType.values;

  @override
  Widget? childForSlot(slot) => switch (slot) {
    .leading => leading,
    .content => content,
    .action => action,
  };

  @override
  _RenderPlayerOverlayLayout createRenderObject(BuildContext context) {
    return _RenderPlayerOverlayLayout(
      color: color,
      onPlay: onPlay,
      onScrollRatioChanged: onScrollRatioChanged,
    );
  }

  @override
  void updateRenderObject(
    BuildContext context,
    _RenderPlayerOverlayLayout renderObject,
  ) {
    renderObject
      ..color = color
      ..onPlay = onPlay
      ..onScrollRatioChanged = onScrollRatioChanged;
  }
}

class _RenderPlayerOverlayLayout extends RenderBox
    with SlottedContainerRenderObjectMixin<_OverlayType, RenderBox> {
  RenderBox get leading => childForSlot(.leading)!;
  RenderBox get content => childForSlot(.content)!;
  RenderBox get action => childForSlot(.action)!;

  _RenderPlayerOverlayLayout({
    required this._color,
    required VoidCallback onPlay,
    required ValueChanged<double> onScrollRatioChanged,
  }) : _onScrollRatioChanged = onScrollRatioChanged,
       _paint = Paint()
         ..color = _color
         ..isAntiAlias = false {
    _tapGestureRecognizer = TapGestureRecognizer()..onTap = onPlay;
  }

  set onPlay(VoidCallback value) => _tapGestureRecognizer.onTap = value;

  bool _invisible = true;
  double _scrollRatio = 0.0;
  ValueChanged<double> _onScrollRatioChanged;
  set onScrollRatioChanged(ValueChanged<double> value) =>
      _onScrollRatioChanged = value;

  void _updateScrollRatio(double scrollRatio) {
    if (_scrollRatio == scrollRatio) return;

    _scrollRatio = scrollRatio;
    _invisible = scrollRatio <= 0;
    // PaJiPaJi 第八批：可见性变化必须重绘，否则旧 OpacityLayer
    // 残留合成，整屏灰蒙蒙且控制条被压在下面（真机实锤）。
    markNeedsPaint();
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _onScrollRatioChanged(scrollRatio),
    );
  }

  Color _color;
  final Paint _paint;
  set color(Color value) {
    if (_color == value) return;
    _color = value;
    _paint.color = value;
    markNeedsPaint();
  }

  @override
  void performLayout() {
    final constraints = this.constraints;
    final maxWidth = constraints.maxWidth;
    final maxHeight = constraints.maxHeight;
    size = constraints.biggest;

    final leading = this.leading..layout(_leadingC);
    setOffset(leading, _leadingOffset);

    final content = this.content;
    final contentSize =
        (content..layout(constraints.loosen(), parentUsesSize: true)).size;
    setOffset(
      content,
      Offset(
        (maxWidth - contentSize.width) / 2,
        (_kMinHeight - contentSize.height) / 2,
      ),
    );

    final action = this.action..layout(_actionC);
    setOffset(action, Offset(maxWidth - _itemWidth, _itemDy));

    if (constraints is VideoBoxConstraints) {
      final minVideoHeight = constraints.minVideoHeight;
      if (minVideoHeight > maxHeight) {
        final scrollRatio =
            (minVideoHeight - maxHeight).toPrecision(2) /
            (minVideoHeight - _kMinHeight).toPrecision(2);
        _updateScrollRatio(clampDouble(scrollRatio, 0.0, 1.0));
      } else {
        _updateScrollRatio(0.0);
      }
    } else {
      _updateScrollRatio(0.0);
    }
  }

  @override
  bool paintsChild(RenderBox child) {
    return !_invisible;
  }

  void _onPaint(PaintingContext context, Offset offset) {
    void doPaint(RenderBox child) {
      context.paintChild(child, getOffset(child) + offset);
    }

    final size = this.size;
    context.canvas.drawRect(offset & Size(size.width, size.height + 1), _paint);

    doPaint(leading);
    doPaint(content);
    doPaint(action);
  }

  @override
  void paint(PaintingContext context, Offset offset) {
    // PaJiPaJi 第八批根因：此前 pushOpacity 的返回值没有赋给 layer，
    // 且不可见时直接 return 不清 layer。旧 OpacityLayer（整屏
    // surface 半透明矩形）残留在合成树里永不移除，滚动回顶部/
    // 进全屏/回前台后整屏灰蒙蒙（截图黑边变中灰=浅色层，
    // 不是黑色 modal barrier，第七批定层错误）。正确写法与
    // _RenderFlexibleSpaceHeaderOpacity 一致：保存 layer，
    // 不可见时 layer = null。
    if (_invisible) {
      layer = null;
      return;
    }

    if (_scrollRatio > 0) {
      layer = context.pushOpacity(
        offset,
        (_scrollRatio * 255.0).round().clamp(0, 255),
        _onPaint,
        oldLayer: layer as OpacityLayer?,
      );
    } else {
      layer = null;
      _onPaint(context, offset);
    }
  }

  late final TapGestureRecognizer _tapGestureRecognizer;

  @override
  void dispose() {
    layer = null;
    _tapGestureRecognizer
      ..onTap = null
      ..dispose();
    super.dispose();
  }

  @override
  void handleEvent(PointerEvent event, HitTestEntry<HitTestTarget> entry) {
    if (event is PointerDownEvent) {
      _tapGestureRecognizer.addPointer(event);
    }
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    if (_invisible) return false;
    for (final child in children) {
      final isHit = onHitTest(child, result, position: position);
      if (isHit) return true;
    }
    // PaJiPaJi 第八批保险丝：此前可见时整屏 return true 吞全部
    // 触摸，播放器手势/控制条唤出全被挡。覆盖层只占顶部工具栏
    // 高度，工具栏以下触摸必须穿透给播放器。
    return position.dy <= _kMinHeight;
  }
}
