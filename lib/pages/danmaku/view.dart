import 'dart:convert';

import 'package:PiliPlus/grpc/bilibili/community/service/dm/v1.pb.dart';
import 'package:PiliPlus/pages/danmaku/controller.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_mask.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/utils/danmaku_utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:get/get.dart' show Obx;
import 'package:material_ui/material_ui.dart';

/// 传入播放器控制器，监听播放进度，加载对应弹幕
class PlDanmaku extends StatefulWidget {
  final int cid;
  final PlPlayerController playerController;
  final bool isPipMode;
  final bool isFullScreen;
  final bool isFileSource;

  const PlDanmaku({
    super.key,
    required this.cid,
    required this.playerController,
    this.isPipMode = false,
    required this.isFullScreen,
    required this.isFileSource,
  });

  @override
  State<PlDanmaku> createState() => _PlDanmakuState();

  bool get notFullscreen => !isFullScreen || isPipMode;
}

class _PlDanmakuState extends State<PlDanmaku> {
  PlPlayerController get playerController => widget.playerController;

  late final PlDanmakuController _plDanmakuController;
  DanmakuController<DanmakuExtra>? _controller;
  int latestAddedPosition = -1;
  int _lastMaskPos = -100000;

  @override
  void initState() {
    super.initState();
    _plDanmakuController = PlDanmakuController(
      widget.cid,
      playerController,
      widget.isFileSource,
    );
    if (playerController.enableShowDanmaku.value) {
      if (widget.isFileSource) {
        _plDanmakuController.initFileDmIfNeeded();
      } else {
        _plDanmakuController.queryDanmaku(
          DmUtils.calcSegment(playerController.positionInMilliseconds),
        );
      }
    }
    playerController
      ..addStatusLister(playerListener)
      ..addPositionListener(videoPositionListen);
  }

  @override
  void didUpdateWidget(PlDanmaku oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.notFullscreen != widget.notFullscreen &&
        !DanmakuOptions.sameFontScale) {
      _controller?.updateOption(
        DanmakuOptions.get(
          notFullscreen: widget.notFullscreen,
          speed: playerController.playbackSpeed,
        ),
      );
    }
    if (widget.cid != oldWidget.cid) {
      _plDanmakuController.reset(widget.cid);
    }
  }

  // 播放器状态监听
  void playerListener(PlayerStatus status) {
    if (_controller case final controller?) {
      if (status.isPlaying) {
        controller.resume();
      } else {
        controller.pause();
      }
    }
  }

  @pragma('vm:notify-debugger-on-exception')
  void videoPositionListen(Duration position) {
    // 第十五批: 蒙版更新门控治发热/掉帧。弹幕关时不更新;
    // 暂停时只在位置跳变(seek)更新一次, 不随位置流空转解析。
    if (playerController.enableShowDanmaku.value) {
      final ms = position.inMilliseconds;
      if (playerController.playerStatus.isPlaying ||
          (ms - _lastMaskPos).abs() > 1000) {
        _lastMaskPos = ms;
        DanmakuMaskService.update(ms);
      }
    }
    if (_controller == null || !playerController.enableShowDanmaku.value) {
      return;
    }

    if (!playerController.showDanmaku && !widget.isPipMode) {
      return;
    }

    if (!playerController.playerStatus.isPlaying) {
      return;
    }

    int currentPosition = position.inMilliseconds;
    currentPosition -= currentPosition % 100; //取整百的毫秒数
    if (currentPosition == latestAddedPosition) {
      return;
    }
    latestAddedPosition = currentPosition;

    List<DanmakuElem>? currentDanmakuList = _plDanmakuController
        .getCurrentDanmaku(currentPosition);
    if (currentDanmakuList != null) {
      final blockColorful = DanmakuOptions.blockColorful;
      final danmakuWeight = DanmakuOptions.danmakuWeight;
      for (DanmakuElem e in currentDanmakuList) {
        if (!DanmakuOptions.allowDanmaku()) continue;
        if (e.weight < danmakuWeight) continue;
        if (e.mode == 7) {
          try {
            _controller!.addDanmaku(
              SpecialDanmakuContentItem.fromList(
                DmUtils.decimalToColor(e.color),
                e.fontsize.toDouble(),
                jsonDecode(e.content.replaceAll('\n', '\\n')),
                extra: VideoDanmaku(
                  id: e.id.toInt(),
                  mid: e.midHash,
                  like: e.likeCount.toInt(),
                ),
              ),
            );
          } catch (_) {}
        } else {
          _controller!.addDanmaku(
            DanmakuContentItem(
              e.content,
              color: blockColorful
                  ? Colors.white
                  : DmUtils.decimalToColor(e.color),
              type: DmUtils.getPosition(e.mode),
              isColorful:
                  playerController.showVipDanmaku &&
                  e.colorful == DmColorfulType.VipGradualColor,
              count: e.count > 1 ? e.count : null,
              selfSend: e.isSelf,
              extra: VideoDanmaku(
                id: e.id.toInt(),
                mid: e.midHash,
                like: e.likeCount.toInt(),
              ),
            ),
          );
        }
      }
    }
  }

  @override
  void dispose() {
    playerController
      ..removePositionListener(videoPositionListen)
      ..removeStatusLister(playerListener);
    _plDanmakuController.dispose();
    _controller = null;
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final option = DanmakuOptions.get(
      notFullscreen: widget.notFullscreen,
      speed: playerController.playbackSpeed,
    );
    // PaJiPaJi 第十三批: 防挡裁剪在偏移变换外层，蒙版始终对齐
    // 视频画面，弹幕下移后仍按人物轮廓裁剪；无蒙版不裁剪。
    // 第十四批: 小窗拉伸后人物被画面变换搬走，裁剪轮廓须套同一套
    // 画面变换（中心拉伸+上下移动+翻转）才贴合显示中的人物；
    // 弹幕自身偏移仍独立计算，不进蒙版变换。Obx 内逐个读相关
    // observable（第十一批教训：Obx 内无 observable 会抛异常整屏灰）。
    return ValueListenableBuilder<DanmakuMaskFrame?>(
      valueListenable: DanmakuMaskService.current,
      builder: (context, frame, child) => frame == null
          ? child!
          : Obx(() {
              final c = playerController;
              // 明确读全部相关 Rx，保证拉伸/移动/门控变化时重裁
              c.pipWindowActive.value;
              c.picturePreview.value;
              c.manualDelayedActive.value;
              c.videoStretchX.value;
              c.videoStretchY.value;
              c.videoOffsetY.value;
              c.flipX.value;
              c.flipY.value;
              c.verticalNoStretch.value;
              return ClipPath(
                clipper: _DanmakuMaskClipper(
                  frame,
                  stretchX: c.effVideoStretchX,
                  stretchY: c.effVideoStretchY,
                  offsetY: c.effVideoOffsetY,
                  flipX: c.flipX.value,
                  flipY: c.flipY.value,
                ),
                child: child,
              );
            }),
      child: ValueListenableBuilder<double>(
      valueListenable: DanmakuOptions.danmakuOffsetY,
      // 弹幕偏移全程生效（爸爸定版口径，不门控）
      // 第十一批：弹幕解门控后 effDanmakuOffsetY 不再读 Rx，
      // Obx 内无 observable 会抛 GetX improper use，release 下
      // 整屏灰 ErrorWidget 吞触摸（灰遮罩真根因）。直接用
      // ValueListenableBuilder 的 offsetY，不再包 Obx。
      builder: (context, offsetY, child) => Transform.translate(
        offset: Offset(0, offsetY),
        child: child,
      ),
      child: DanmakuScreen<DanmakuExtra>(
        createdController: (e) {
          playerController.danmakuController = _controller = e;
        },
        option: option,
      ),
      ),
    );
  }
}

/// 蒙版 viewBox 坐标按 contain 缩放居中到弹幕层尺寸
/// （全屏黑边时蒙版只覆盖视频画面区域），再套与视频层完全一致的
/// 画面变换：Transform.translate(0, offsetY) ∘ 中心拉伸 ∘ 中心翻转
/// （见 pl_player view 的 _videoWidget）。App 内无拉伸时
/// stretch=1/offsetY=0，退化为第十三批原行为。
/// 自家系统 PiP 拉伸走 mpv vf、弹幕不进 PiP 帧，此处不涉及。
class _DanmakuMaskClipper extends CustomClipper<Path> {
  final DanmakuMaskFrame frame;
  final double stretchX;
  final double stretchY;
  final double offsetY;
  final bool flipX;
  final bool flipY;
  const _DanmakuMaskClipper(
    this.frame, {
    required this.stretchX,
    required this.stretchY,
    required this.offsetY,
    required this.flipX,
    required this.flipY,
  });

  @override
  Path getClip(Size size) {
    final vb = frame.viewBox;
    final scale = (size.width / vb.width) < (size.height / vb.height)
        ? size.width / vb.width
        : size.height / vb.height;
    final dx = (size.width - vb.width * scale) / 2;
    final dy = (size.height - vb.height * scale) / 2;
    final contain = Matrix4.diagonal3Values(scale, scale, 1)
      ..setTranslationRaw(dx, dy, 0);
    final cx = size.width / 2;
    final cy = size.height / 2;
    // p' = T(0,offsetY) · T(c) · S(stretch·flip) · T(-c) · contain · p
    final matrix = Matrix4.translationValues(0, offsetY, 0)
      ..multiply(Matrix4.translationValues(cx, cy, 0))
      ..multiply(
        Matrix4.diagonal3Values(
          stretchX * (flipX ? -1 : 1),
          stretchY * (flipY ? -1 : 1),
          1,
        ),
      )
      ..multiply(Matrix4.translationValues(-cx, -cy, 0))
      ..multiply(contain);
    return frame.path.transform(matrix.storage);
  }

  @override
  bool shouldReclip(_DanmakuMaskClipper oldClipper) =>
      oldClipper.frame.timeMs != frame.timeMs ||
      oldClipper.stretchX != stretchX ||
      oldClipper.stretchY != stretchY ||
      oldClipper.offsetY != offsetY ||
      oldClipper.flipX != flipX ||
      oldClipper.flipY != flipY;
}
