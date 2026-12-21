import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/common/style.dart';
import 'package:PiliPlus/common/widgets/cropped_image.dart';
import 'package:PiliPlus/common/widgets/disabled_icon.dart';
import 'package:PiliPlus/common/widgets/gesture/immediate_tap_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/gesture/mouse_interactive_viewer.dart';
import 'package:PiliPlus/common/widgets/gesture/player_gesture_recognizer.dart';
import 'package:PiliPlus/common/widgets/icon/custom_icons.dart';
import 'package:PiliPlus/common/widgets/loading_widget.dart';
import 'package:PiliPlus/common/widgets/pair.dart';
import 'package:PiliPlus/common/widgets/player_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/audio_video_progress_bar.dart';
import 'package:PiliPlus/common/widgets/progress_bar/segment_progress_bar.dart';
import 'package:PiliPlus/common/widgets/view_safe_area.dart';
import 'package:PiliPlus/models/common/sponsor_block/action_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/post_segment_model.dart';
import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart' as ugc;
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_mask.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/live_room/widgets/bottom_control.dart'
    as live_bottom;
import 'package:PiliPlus/pages/video/controller.dart';
import 'package:PiliPlus/pages/video/introduction/pgc/controller.dart';
import 'package:PiliPlus/pages/video/introduction/ugc/controller.dart';
import 'package:PiliPlus/pages/video/post_panel/popup_menu_text.dart';
import 'package:PiliPlus/pages/video/post_panel/view.dart';
import 'package:PiliPlus/pages/video/widgets/header_control.dart';
import 'package:PiliPlus/plugin/pl_player/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/bottom_control_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/double_tap_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/gesture_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/app_bar_ani.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/backward_seek.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/bottom_control.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/common_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/desktop_header.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/forward_seek.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/mpv_convert_webp.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/play_pause_btn.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/simple_video_texture.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/cache_manager.dart';
import 'package:PiliPlus/utils/connectivity_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/extension/theme_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:collection/collection.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart'
    show RenderProxyBox, SemanticsConfiguration;
import 'package:flutter/services.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:get/get.dart';
import 'package:material_design_icons_flutter/material_design_icons_flutter.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';

part 'widgets.dart';

class PLVideoPlayer extends StatefulWidget {
  const PLVideoPlayer({
    required this.plPlayerController,
    this.videoDetailController,
    this.introController,
    required this.headerControl,
    required this.toolbarAnimCtr,
    this.bottomControl,
    this.danmuWidget,
    this.showEpisodes,
    this.showViewPoints,
    this.alignment = Alignment.center,
    super.key,
  });

  final PlPlayerController plPlayerController;
  final VideoDetailController? videoDetailController;
  final CommonIntroController? introController;
  final Widget headerControl;
  final AnimationController toolbarAnimCtr;
  final Widget? bottomControl;
  final Widget? danmuWidget;
  final ugc.ShowEpisodes? showEpisodes;
  final VoidCallback? showViewPoints;
  final Alignment alignment;

  @override
  State<PLVideoPlayer> createState() => _PLVideoPlayerState();
}

class _PLVideoPlayerState extends State<PLVideoPlayer>
    with WidgetsBindingObserver, TickerProviderStateMixin {
  late final VideoController videoController;
  late final toolbarAnimCtr = widget.toolbarAnimCtr;
  late final introController = widget.introController!;
  late final pgcController = introController as PgcIntroController;
  late final ugcController = introController as UgcIntroController;
  late final videoDetailController = widget.videoDetailController!;

  final _videoKey = GlobalKey();

  Size get size => (context.findRenderObject() as RenderBox).size;
  double get maxWidth => size.width;
  double get maxHeight => size.height;

  final RxDouble _brightnessValue = 0.0.obs;
  final RxBool _brightnessIndicator = false.obs;
  Timer? _brightnessTimer;

  late FullScreenMode mode;

  late final RxBool showRestoreScaleBtn = false.obs;

  GestureType? _gestureType;
  final RxDouble _edgeBackDx = 0.0.obs;
  // PaJiPaJi 第七批：画面设置面板改播放器内嵌层，不再走 modal
  // bottom sheet——modal barrier 残留会留一层灰遮罩吞全部触摸，
  // 只能杀 App。内嵌层关闭即从 Stack 移除，无 barrier 可残留。
  final RxBool _picturePanelOpen = false.obs;
  Offset? _initialFocalPoint;

  bool _pauseDueToPauseUponEnteringBackgroundMode = false;

  StreamSubscription? _brightnessListener;
  void _onBrightnessChanged(double value) {
    if (mounted && _gestureType != .left) {
      _brightnessValue.value = value;
    }
  }

  void _getSystemBrightness() {
    ScreenBrightnessPlatform.instance.system.then((res) {
      if (mounted) {
        _brightnessValue.value = res;
      }
    });
  }

  void _getAppBrightness() {
    ScreenBrightnessPlatform.instance.application.then((res) {
      if (mounted) {
        _brightnessValue.value = res;
      }
    });
  }

  void _onVolumeChanged(double value) {
    if (mounted && !plPlayerController.volumeInterceptEventStream) {
      plPlayerController.volume.value = value;
      if (Platform.isIOS && !FlutterVolumeController.showSystemUI) {
        plPlayerController
          ..volumeIndicator.value = true
          ..volumeTimer?.cancel()
          ..volumeTimer = Timer(
            const Duration(milliseconds: 800),
            () {
              if (mounted) {
                plPlayerController.volumeIndicator.value = false;
              }
            },
          );
      }
    }
  }

  void _getCurrVolume() {
    FlutterVolumeController.getVolume().then((res) {
      if (mounted) {
        plPlayerController.volume.value = res!;
      }
    });
  }

  StreamSubscription? _controlsListener;
  void _onControlChanged(bool val) {
    final visible = val && !plPlayerController.controlsLock.value;

    if (widget.videoDetailController case final controller?) {
      if (controller.vttSubtitlesIndex.value != 0) {
        if (visible) {
          _adjustSubPaddingIfNeeded();
        } else {
          _resetSubPaddingIfNeeded();
        }
      }
    }
  }

  void _adjustSubPaddingIfNeeded() {
    const int minPadding = 70;
    if (plPlayerController.subtitlePaddingB < minPadding) {
      plPlayerController
        ..tmpSubtitlePaddingB = plPlayerController.subtitlePaddingB
        ..subtitlePaddingB = minPadding
        ..updateSubtitleStyle();
    }
  }

  void _resetSubPaddingIfNeeded() {
    if (plPlayerController.tmpSubtitlePaddingB != null) {
      plPlayerController
        ..subtitlePaddingB = plPlayerController.tmpSubtitlePaddingB!
        ..updateSubtitleStyle()
        ..tmpSubtitlePaddingB = null;
    }
  }

  @override
  void initState() {
    super.initState();
    addObserverMobile(this);

    _controlsListener = plPlayerController.showControls.listen(
      _onControlChanged,
    );

    _transformationController = TransformationController();

    videoController = plPlayerController.videoController!;

    if (PlatformUtils.isMobile) {
      Future.microtask(() {
        try {
          FlutterVolumeController.updateShowSystemUI(true);
          _getCurrVolume();
          FlutterVolumeController.addListener(
            _onVolumeChanged,
            // The plugin defaults to ambient and overwrites AVAudioSession.
            // Keep media playback audible regardless of listener/mpv init order.
            category: AudioSessionCategory.playback,
            emitOnStart: false,
          );
        } catch (_) {}

        try {
          if (Platform.isIOS || plPlayerController.setSystemBrightness) {
            _getSystemBrightness();
            _brightnessListener = ScreenBrightnessPlatform
                .instance
                .onSystemScreenBrightnessChanged
                .listen(_onBrightnessChanged);
          } else {
            _getAppBrightness();
            _brightnessListener = ScreenBrightnessPlatform
                .instance
                .onApplicationScreenBrightnessChanged
                .listen(_onBrightnessChanged);
          }
        } catch (_) {}
      });
    }

    if (plPlayerController.enableTapDm) {
      _tapGestureRecognizer = ImmediateTapGestureRecognizer(
        onTapDown: plPlayerController.enableShowDanmakuAdaptive.value
            ? _onTapDown
            : null,
        onTapUp: _onTapUp,
        onTapCancel: _removeDmAction,
      );

      _danmakuListener = plPlayerController.enableShowDanmakuAdaptive.listen((
        value,
      ) {
        if (!value) _removeDmAction();
        _tapGestureRecognizer.onTapDown = value ? _onTapDown : null;
      });
    } else {
      _tapGestureRecognizer = ImmediateTapGestureRecognizer(onTapUp: _onTapUp);
    }

    _doubleTapGestureRecognizer = DoubleTapGestureRecognizer()
      ..onDoubleTapDown = _onDoubleTapDown;

    _scaleGestureRecognizer = PlayerScaleGestureRecognizer(
      debugOwner: this,
      dragStartBehavior: .start,
      allowedButtonsFilter: (buttons) => buttons == kPrimaryButton,
      trackpadScrollToScaleFactor: const Offset(
        0,
        -1 / kDefaultMouseScrollToScaleFactor,
      ),
      trackpadScrollCausesScale: false,
    );
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // PaJiPaJi 第七批：切后台/进 PiP 前关画面面板，防面板层跨
    // 窗口尺寸变化残留成遮罩。
    if (state == .paused || state == .inactive || state == .detached) {
      if (_picturePanelOpen.value) _closePictureSettings();
    }
    // Keep playing in the PiP window.
    if (Platform.isIOS && IOSPipHelper.isActive) return;
    // PaJiPaJi 第四批: 暂停态切后台重申保活会话（后台播放开时下方整段
    // 跳过，第三批暂停切后台无人重申，原生 deactivate 后会话即失效）
    if ((state == .paused || state == .detached) &&
        !plPlayerController.playerStatus.isPlaying &&
        Pref.bgKeepAliveAudio) {
      Future.delayed(
        const Duration(milliseconds: 300),
        () => audioSessionHandler?.reassertKeepAlive(),
      );
    }
    if (!plPlayerController.continuePlayInBackground.value) {
      if (const <AppLifecycleState>[.paused, .detached].contains(state)) {
        // PaJiPaJi: 暂停切后台释放音频会话，不占用原生音频、不压低
        // 其他 App 音量（爸爸否决后台音频保活：会占用 iPhone 音频变小声）
        if (!plPlayerController.playerStatus.isPlaying &&
            !Pref.bgKeepAliveAudio) {
          audioSessionHandler?.setActive(false);
        }
        final player = plPlayerController.videoPlayerController;
        if (player != null && player.state.playing) {
          _pauseDueToPauseUponEnteringBackgroundMode = true;
          plPlayerController.pause();
        }
      } else {
        if (_pauseDueToPauseUponEnteringBackgroundMode) {
          _pauseDueToPauseUponEnteringBackgroundMode = false;
          plPlayerController.play();
        }
      }
    }
  }

  Future<void> setBrightness(double value) async {
    _brightnessValue.value = value;
    try {
      if (Platform.isIOS || plPlayerController.setSystemBrightness) {
        await ScreenBrightnessPlatform.instance.setSystemScreenBrightness(
          value,
        );
      } else {
        await ScreenBrightnessPlatform.instance.setApplicationScreenBrightness(
          value,
        );
      }
    } catch (_) {}
    _brightnessIndicator.value = true;
    _brightnessTimer?.cancel();
    _brightnessTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) {
        _brightnessIndicator.value = false;
      }
    });
    plPlayerController.brightness.value = value;
  }

  @override
  void dispose() {
    // PaJiPaJi 第七批：销毁时清面板预览态，防 picturePreview 残留。
    plPlayerController.picturePreview.value = false;
    removeObserverMobile(this);
    _danmakuListener?.cancel();
    _tapGestureRecognizer.dispose();
    _longPressRecognizer?.dispose();
    _doubleTapGestureRecognizer.dispose();
    _scaleGestureRecognizer.dispose();
    _brightnessListener?.cancel();
    _resetSubPaddingIfNeeded();
    _controlsListener?.cancel();
    _transformationController.dispose();
    _removeDmAction();
    if (PlatformUtils.isMobile) {
      FlutterVolumeController.removeListener();
    }
    super.dispose();
  }

  // 动态构建底部控制条
  Widget buildBottomControl() {
    final videoDetail = introController.videoDetail.value;
    final isSeason = videoDetail.ugcSeason != null;
    final isPart = videoDetail.hasParts;
    final isPgc = !videoDetailController.isUgc;
    final isPlayAll = videoDetailController.isPlayAll;
    final anySeason = isSeason || isPart || isPgc || isPlayAll;
    final isFullScreen = this.isFullScreen;
    // TODO(dom): refa
    const double widgetWidth = 42; // isLandscape && isFullScreen ? 42 : 35;

    Widget progressWidget(
      BottomControlType bottomControl,
    ) => switch (bottomControl) {
      /// 播放暂停
      BottomControlType.playOrPause => PlayOrPauseButton(
        plPlayerController: plPlayerController,
      ),

      /// 上/下一集
      BottomControlType.skip => Row(
        mainAxisSize: .min,
        children: [
          ComBtn(
            width: widgetWidth,
            height: 30,
            tooltip: '上一集',
            icon: const Icon(
              Icons.skip_previous,
              size: 22,
              color: Colors.white,
            ),
            onTap: () {
              if (!introController.prevPlay()) {
                SmartDialog.showToast('已经是第一集了');
              }
            },
          ),
          ComBtn(
            width: widgetWidth,
            height: 30,
            tooltip: '下一集',
            icon: const Icon(
              Icons.skip_next,
              size: 22,
              color: Colors.white,
            ),
            onTap: () {
              if (!introController.nextPlay()) {
                SmartDialog.showToast('已经是最后一集了');
              }
            },
          ),
        ],
      ),

      /// 时间进度
      BottomControlType.time => Obx(
        () => _VideoTime(
          position: DurationUtils.formatDuration(
            plPlayerController.position.value,
          ),
          duration: DurationUtils.formatDuration(
            plPlayerController.duration.value,
          ),
        ),
      ),

      /// 高能进度条
      BottomControlType.dmChart => Obx(
        () {
          final list = videoDetailController.dmTrend.value?.dataOrNull;
          if (list != null && list.isNotEmpty) {
            final show = videoDetailController.showDmTrendChart.value;
            return ComBtn(
              width: widgetWidth,
              height: 30,
              tooltip: '高能进度条',
              icon: DisabledIcon(
                disable: !show,
                child: const Icon(
                  Icons.show_chart,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: () => videoDetailController.showDmTrendChart.value = !show,
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 超分辨率
      BottomControlType.superResolution => Obx(
        () {
          final type = plPlayerController.superResolutionType.value;
          return PopupMenuButton<SuperResolutionType>(
            tooltip: '超分辨率',
            requestFocus: false,
            initialValue: type,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              return SuperResolutionType.values
                  .map(
                    (type) => PopupMenuItem<SuperResolutionType>(
                      height: 35,
                      padding: const EdgeInsets.only(left: 30),
                      value: type,
                      onTap: () => plPlayerController.setShader(type),
                      child: Text(
                        type.label,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                type.label,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      /// 分段信息
      BottomControlType.viewPoints => Obx(
        () {
          if (videoDetailController.viewPointList.isNotEmpty) {
            return ComBtn(
              width: widgetWidth,
              height: 30,
              tooltip: '分段信息',
              icon: DisabledIcon(
                disable: !videoDetailController.showVP.value,
                child: const Icon(
                  CustomIcons.view_headline_rotate_90,
                  size: 22,
                  color: Colors.white,
                ),
              ),
              onTap: widget.showViewPoints,
              onLongPress: () {
                Feedback.forLongPress(context);
                videoDetailController.showVP.toggle();
              },
              onSecondaryTap: PlatformUtils.isMobile
                  ? null
                  : () => videoDetailController.showVP.toggle(),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 选集
      BottomControlType.episode => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: '选集',
        icon: const Icon(
          Icons.list,
          size: 22,
          color: Colors.white,
        ),
        onTap: () {
          if (videoDetailController.isFileSource) {
            widget.showEpisodes?.call(type: null);
            return;
          }
          // part -> playAll -> season(pgc)
          if (isPlayAll && !isPart) {
            widget.showEpisodes?.call(type: null);
            return;
          }
          widget.showEpisodes?.call(
            type: isSeason
                ? .season
                : isPgc
                ? .pgc
                : .part,
          );
        },
      ),

      /// 画面比例
      BottomControlType.fit => Obx(
        () {
          final fit = plPlayerController.videoFit.value;
          return PopupMenuButton<VideoFitType>(
            tooltip: '画面比例',
            requestFocus: false,
            initialValue: fit,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              return VideoFitType.values
                  .map(
                    (boxFit) => PopupMenuItem<VideoFitType>(
                      height: 35,
                      padding: const EdgeInsets.only(left: 30),
                      value: boxFit,
                      onTap: () => plPlayerController.toggleVideoFit(boxFit),
                      child: Text(
                        boxFit.desc,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  )
                  .toList();
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                fit.desc,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      BottomControlType.aiTranslate => Obx(
        () {
          final list = videoDetailController.languages.value;
          if (list != null && list.isNotEmpty) {
            return PopupMenuButton<String>(
              tooltip: '翻译',
              requestFocus: false,
              initialValue: videoDetailController.currLang.value,
              onSelected: videoDetailController.setLanguage,
              color: Colors.black.withValues(alpha: 0.8),
              itemBuilder: (context) => [
                const PopupMenuItem<String>(
                  height: 35,
                  value: '',
                  child: Text(
                    "关闭翻译",
                    style: TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
                ...list.map(
                  (e) => PopupMenuItem<String>(
                    height: 35,
                    value: e.lang,
                    child: Text(
                      e.title!,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                    ),
                  ),
                ),
              ],
              child: const SizedBox(
                width: widgetWidth,
                height: 30,
                child: Icon(
                  Icons.translate,
                  size: 18,
                  color: Colors.white,
                ),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 字幕
      BottomControlType.subtitle => Obx(
        () {
          if (videoDetailController.subtitles.isNotEmpty) {
            final val = videoDetailController.vttSubtitlesIndex.value;
            return PopupMenuButton<int>(
              tooltip: '字幕',
              requestFocus: false,
              initialValue: val,
              color: Colors.black.withValues(alpha: 0.8),
              itemBuilder: (context) {
                return [
                  PopupMenuItem<int>(
                    value: 0,
                    height: 35,
                    onTap: () => videoDetailController.setSubtitle(0),
                    child: const Text(
                      "关闭字幕",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 13,
                      ),
                    ),
                  ),
                  ...videoDetailController.subtitles.mapIndexed((i, e) {
                    return PopupMenuItem<int>(
                      value: i + 1,
                      height: 35,
                      onTap: () => videoDetailController.setSubtitle(i + 1),
                      child: Text(
                        e.lanDoc ?? e.lan,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const .new(color: Colors.white, fontSize: 13),
                      ),
                    );
                  }),
                ];
              },
              child: SizedBox(
                width: widgetWidth,
                height: 30,
                child: val == 0
                    ? const Icon(
                        Icons.closed_caption_off_outlined,
                        size: 22,
                        color: Colors.white,
                      )
                    : const Icon(
                        Icons.closed_caption_off_rounded,
                        size: 22,
                        color: Colors.white,
                      ),
              ),
            );
          }
          return const SizedBox.shrink();
        },
      ),

      /// 播放速度
      BottomControlType.speed => Obx(
        () => PopupMenuButton<double>(
          tooltip: '倍速',
          requestFocus: false,
          initialValue: plPlayerController.playbackSpeed,
          color: Colors.black.withValues(alpha: 0.8),
          itemBuilder: (context) {
            return plPlayerController.speedList
                .map(
                  (double speed) => PopupMenuItem<double>(
                    height: 35,
                    padding: const EdgeInsets.only(left: 30),
                    value: speed,
                    onTap: () => plPlayerController.setPlaybackSpeed(speed),
                    child: Text(
                      "${speed}X",
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      semanticsLabel: "$speed倍速",
                    ),
                  ),
                )
                .toList();
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Text(
              "${plPlayerController.playbackSpeed}X",
              style: const TextStyle(color: Colors.white, fontSize: 13),
              semanticsLabel: "${plPlayerController.playbackSpeed}倍速",
            ),
          ),
        ),
      ),

      BottomControlType.qa => Obx(
        () {
          final currentVideoQa = videoDetailController.currentVideoQa.value;
          if (currentVideoQa == null) return const SizedBox.shrink();
          return PopupMenuButton<int>(
            tooltip: '画质',
            requestFocus: false,
            initialValue: currentVideoQa.code,
            color: Colors.black.withValues(alpha: 0.8),
            itemBuilder: (context) {
              final videoInfo = videoDetailController.data;
              if (videoInfo.dash == null) return const [];
              final videoFormat = videoInfo.supportFormats!;
              final availableQa =
                  videoInfo.dash!.video!.availableVideoQualities;
              return List.generate(
                videoFormat.length,
                (index) {
                  final item = videoFormat[index];
                  final enabled = availableQa.contains(item.quality);
                  return PopupMenuItem<int>(
                    enabled: enabled,
                    height: 35,
                    padding: const EdgeInsets.only(left: 15, right: 10),
                    value: item.quality,
                    onTap: () async {
                      if (currentVideoQa.code == item.quality) {
                        return;
                      }
                      final int quality = item.quality!;
                      final newQa = VideoQuality.fromCode(quality);
                      videoDetailController
                        ..plPlayerController.cacheVideoQa = newQa.code
                        ..currentVideoQa.value = newQa
                        ..updatePlayer();

                      SmartDialog.showToast("画质已变为：${newQa.desc}");

                      // update
                      if (!plPlayerController.tempPlayerConf) {
                        GStorage.setting.put(
                          await ConnectivityUtils.isWiFi
                              ? SettingBoxKey.defaultVideoQa
                              : SettingBoxKey.defaultVideoQaCellular,
                          quality,
                        );
                      }
                    },
                    child: Text(
                      item.newDesc ?? item.quality.toString(),
                      style: enabled
                          ? const TextStyle(color: Colors.white, fontSize: 13)
                          : const TextStyle(
                              color: Color(0x62FFFFFF),
                              fontSize: 13,
                            ),
                    ),
                  );
                },
              );
            },
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Text(
                currentVideoQa.shortDesc,
                style: const TextStyle(color: Colors.white, fontSize: 13),
              ),
            ),
          );
        },
      ),

      /// PaJiPaJi: 画面设置（播放时实时调整拉伸/移动/弹幕）
      BottomControlType.picture => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: '画面设置',
        icon: const Icon(
          Icons.tune_outlined,
          size: 22,
          color: Colors.white,
        ),
        onTap: _showPictureSettings,
      ),

      /// 全屏
      BottomControlType.fullscreen => ComBtn(
        width: widgetWidth,
        height: 30,
        tooltip: isFullScreen ? '退出全屏' : '全屏',
        icon: isFullScreen
            ? const Icon(Icons.fullscreen_exit, size: 24, color: Colors.white)
            : const Icon(Icons.fullscreen, size: 24, color: Colors.white),
        onTap: () =>
            plPlayerController.triggerFullScreen(status: !isFullScreen),
        onSecondaryTap: () => plPlayerController.triggerFullScreen(
          status: !isFullScreen,
          inAppFullScreen: true,
        ),
      ),
    };

    final isNotFileSource = !plPlayerController.isFileSource;

    List<BottomControlType> userSpecifyItemLeft = [
      .playOrPause,
      .time,
      if (plPlayerController.isFileSource || anySeason) .skip,
    ];

    final flag = isFullScreen || plPlayerController.isDesktopPip;
    //|| maxWidth >= 500; // TODO(dom): refa
    final List<BottomControlType> userSpecifyItemRight = [
      if (isNotFileSource && plPlayerController.showDmChart) .dmChart,
      if (plPlayerController.isAnim) .superResolution,
      if (plPlayerController.showViewPoints) .viewPoints,
      if (plPlayerController.isFileSource || anySeason) .episode,
      if (flag) .fit,
      if (isNotFileSource) .aiTranslate,
      .subtitle,
      .speed,
      if (isNotFileSource && flag) .qa,
      .picture,
      if (!plPlayerController.isDesktopPip) .fullscreen,
    ];
    return PlayerBar(
      left: Row(
        mainAxisSize: .min,
        children: userSpecifyItemLeft.map(progressWidget).toList(),
      ),
      right: Row(
        mainAxisSize: .min,
        children: userSpecifyItemRight.map(progressWidget).toList(),
      ),
    );
  }

  PlPlayerController get plPlayerController => widget.plPlayerController;

  bool get isFullScreen => plPlayerController.isFullScreen.value;

  late final TransformationController _transformationController;

  late ColorScheme colorScheme;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    colorScheme = ColorScheme.of(context);
  }

  @override
  void didUpdateWidget(covariant PLVideoPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (Platform.isAndroid && AndroidHelper.isPipMode) {
      plPlayerController.controls = false;
    }
  }


  /// PaJiPaJi 第四批: 播放器内画面设置面板。
  /// 此前拉伸/移动只在设置页，播放时调不了；面板半透明贴底，
  /// 滑杆边拖边实时预览，与设置页同一存储双向同步。
  void _closePictureSettings() {
    _picturePanelOpen.value = false;
    plPlayerController.picturePreview.value = false;
    // 第十二批：手动预备中关面板起延时，延时内开小窗拉伸在
    // 小窗生效；App 内关面板后 4 秒内仍是默认比例。
    plPlayerController.onPicturePanelClosed();
  }

  void _showPictureSettings() {
    plPlayerController.controls = true;
    // 第七批：内嵌层开关，重复点击只切换，不叠层。
    if (_picturePanelOpen.value) {
      _closePictureSettings();
      return;
    }
    // 第五批：面板打开期间临时预览画面设置，关面板后若不在 PiP
    // 回默认比例，存储值进 PiP 时生效。
    plPlayerController.picturePreview.value = true;
    _picturePanelOpen.value = true;
  }

  Widget _buildPicturePanel() {
    final sheetContext = context;
        Widget sliderRow({
          required String label,
          required String valueText,
          required double value,
          required double min,
          required double max,
          required int divisions,
          required ValueChanged<double> onChanged,
        }) {
          return Row(
            children: [
              SizedBox(
                width: 92,
                child: Text(
                  label,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                ),
              ),
              Expanded(
                child: Slider(
                  min: min,
                  max: max,
                  divisions: divisions,
                  value: value.clamp(min, max),
                  label: valueText,
                  onChanged: onChanged,
                ),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  valueText,
                  textAlign: TextAlign.end,
                  style: const TextStyle(color: Colors.white70, fontSize: 12),
                ),
              ),
            ],
          );
        }

        return Material(
          color: Colors.black.withValues(alpha: 0.72),
          borderRadius: const BorderRadius.vertical(
            top: Radius.circular(16),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.62,
            ),
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 14),
              child: StatefulBuilder(
                builder: (context, setSheetState) => Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          '画面设置',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () {
                            plPlayerController
                              ..setVideoStretch(x: 1.0, y: 1.0)
                              ..setVideoOffsetY(0);
                            DanmakuOptions.danmakuOffsetY.value = 0;
                            DanmakuOptions.danmakuMaxCount = 0;
                            GStorage.setting.putAll({
                              SettingBoxKey.danmakuOffsetY: 0.0,
                              SettingBoxKey.danmakuMaxCount: 0,
                            });
                            setSheetState(() {});
                          },
                          child: const Text('重置'),
                        ),
                        IconButton(
                          icon: const Icon(Icons.close, color: Colors.white),
                          onPressed: _closePictureSettings,
                        ),
                      ],
                    ),
                    Obx(
                      () => sliderRow(
                        label: '横向拉伸',
                        valueText:
                            '×${plPlayerController.videoStretchX.value.toStringAsFixed(2)}',
                        value: plPlayerController.videoStretchX.value,
                        min: 0.3,
                        max: 3.0,
                        divisions: 54,
                        onChanged: (v) =>
                            plPlayerController.setVideoStretch(x: v),
                      ),
                    ),
                    Obx(
                      () => sliderRow(
                        label: '纵向拉伸',
                        valueText:
                            '×${plPlayerController.videoStretchY.value.toStringAsFixed(2)}',
                        value: plPlayerController.videoStretchY.value,
                        min: 0.3,
                        max: 3.0,
                        divisions: 54,
                        onChanged: (v) =>
                            plPlayerController.setVideoStretch(y: v),
                      ),
                    ),
                    Obx(
                      () => sliderRow(
                        label: '画面上下移动',
                        valueText:
                            '${plPlayerController.videoOffsetY.value.toStringAsFixed(0)}px',
                        value: plPlayerController.videoOffsetY.value,
                        min: -600,
                        max: 600,
                        divisions: 120,
                        onChanged: plPlayerController.setVideoOffsetY,
                      ),
                    ),
                    ValueListenableBuilder<double>(
                      valueListenable: DanmakuOptions.danmakuOffsetY,
                      builder: (context, offsetY, _) => sliderRow(
                        label: '弹幕位置',
                        valueText: offsetY == 0
                            ? '0px'
                            : '${offsetY > 0 ? '下移' : '上移'}${offsetY.abs().toStringAsFixed(0)}px',
                        value: offsetY,
                        min: -400,
                        max: 600,
                        divisions: 200,
                        onChanged: (v) {
                          DanmakuOptions.danmakuOffsetY.value =
                              v.roundToDouble();
                          GStorage.setting.put(
                            SettingBoxKey.danmakuOffsetY,
                            DanmakuOptions.danmakuOffsetY.value,
                          );
                        },
                      ),
                    ),
                    Obx(
                      () => Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '画中画自动拉伸（预备）',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '可常开、重启不丢。App 内正常比例，'
                                  '开画中画自动拉伸，回 App 恢复；'
                                  '认不出小窗时关面板 4 秒后拉伸，'
                                  '回 App 点一下画面恢复',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: plPlayerController
                                .manualPipStretchArmed.value,
                            onChanged: plPlayerController
                                .setManualPipStretchArmed,
                          ),
                        ],
                      ),
                    ),
                    // PaJiPaJi 第十四批: 竖屏视频不拉伸开关，默认开
                    Row(
                      children: [
                        const Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '竖屏视频不拉伸',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: 13,
                                ),
                              ),
                              Text(
                                '竖版/方版视频小窗完整显示不裁切；'
                                '横版照常拉伸填小窗',
                                style: TextStyle(
                                  color: Colors.white54,
                                  fontSize: 11,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Switch(
                          value:
                              plPlayerController.verticalNoStretch.value,
                          onChanged: (v) {
                            plPlayerController.setVerticalNoStretch(v);
                            setSheetState(() {});
                          },
                        ),
                      ],
                    ),
                    sliderRow(
                      label: '弹幕量',
                      valueText: DanmakuOptions.danmakuMaxCount <= 0
                          ? '不限'
                          : '同屏≤${DanmakuOptions.danmakuMaxCount}',
                      value: DanmakuOptions.danmakuMaxCount.toDouble(),
                      min: 0,
                      max: 300,
                      divisions: 30,
                      onChanged: (v) {
                        DanmakuOptions.danmakuMaxCount = v.round();
                        GStorage.setting.put(
                          SettingBoxKey.danmakuMaxCount,
                          DanmakuOptions.danmakuMaxCount,
                        );
                        setSheetState(() {});
                      },
                    ),
                    // PaJiPaJi 第十三批: 智能防挡弹幕开关
                    ValueListenableBuilder<bool>(
                      valueListenable: DanmakuOptions.danmakuMask,
                      builder: (context, maskOn, _) => Row(
                        children: [
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '智能防挡弹幕',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 13,
                                  ),
                                ),
                                Text(
                                  '弹幕从人物身后穿过，不挡脸；'
                                  '只有部分视频有蒙版，没有的自动普通弹幕',
                                  style: TextStyle(
                                    color: Colors.white54,
                                    fontSize: 11,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Switch(
                            value: maskOn,
                            onChanged: (v) {
                              DanmakuOptions.danmakuMask.value = v;
                              GStorage.setting.put(
                                SettingBoxKey.danmakuMask,
                                v,
                              );
                              DanmakuMaskService.onEnabledChanged(v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          ),
        );
  }

  void _onPanStart(ScaleStartDetails details) {
    _gestureType = null;
    _initialFocalPoint = details.localFocalPoint;
  }

  void _onScaleUpdate(double scale) {
    showRestoreScaleBtn.value = scale != 1.0;
  }

  late num _seekLevel;
  void _onHorizontalDragStart() {
    _seekLevel = plPlayerController.sliderScale / maxWidth;
    plPlayerController.onSeekStart(plPlayerController.position.value);
  }

  void _onHorizontalDragUpdate(double dx) {
    final curPos =
        plPlayerController.seekToPos?.inMilliseconds ??
        plPlayerController.seekPosition.value * 1000;
    final posDelta = (dx * _seekLevel).round();
    final newPos = (curPos + posDelta).clamp(
      0,
      plPlayerController.durationInMilliseconds,
    );
    final seconds = newPos ~/ 1000;
    plPlayerController
      ..seekToPos = Duration(milliseconds: newPos)
      ..seekPosition.value = seconds;
    if (!plPlayerController.isFileSource &&
        plPlayerController.showSeekPreview) {
      plPlayerController.updatePreviewIndex(seconds);
    }
  }

  void _onHorizontalDragEnd() {
    if (plPlayerController.seekToPos case final seekToPos?) {
      feedBack();
      plPlayerController
        ..position.value = seekToPos.inSeconds
        ..seekTo(seekToPos)
        ..seekToPos = null;
    } else {
      plPlayerController.position.value =
          plPlayerController.videoPlayerController?.state.position.inSeconds ??
          0;
    }
    plPlayerController.onSeekEnd();
  }

  late double _brightnessLevel, _volumeLevel;
  static const _kDismissGestureHRatio = 0.125;
  late double _topLeftDx, _topRightRx, _topDy;

  void _setBrightnessGesture() {
    _brightnessLevel = maxHeight * 3;
    _gestureType = .left;
  }

  void _setVolumeGesture() {
    _volumeLevel = maxHeight * 0.5;
    _gestureType = .right;
  }

  void _onPanUpdate(ScaleUpdateDetails details) {
    if (_gestureType == null) {
      final cumulativeDelta = details.localFocalPoint - _initialFocalPoint!;
      if (cumulativeDelta.distanceSquared < 1) return;
      final dx = cumulativeDelta.dx.abs();
      final dy = cumulativeDelta.dy.abs();

      // PaJiPaJi: 全屏左边缘右滑返回主页。第四批：边缘加宽 48px、
      // 判定容错（首帧方向略偏不锁死）、边缘起手未定方向时等待
      // 不被进度/亮度抢走；锁定态不触发。非边缘起手归原手势。
      if (isFullScreen &&
          !plPlayerController.controlsLock.value &&
          _initialFocalPoint!.dx <= 48) {
        if (cumulativeDelta.dx > 10 && cumulativeDelta.dx > dy * 0.5) {
          _gestureType = .edge_back;
          _edgeBackDx.value = cumulativeDelta.dx;
          if (Pref.bgDebugLog) {
            debugPrint(
              '[PaJiPaJi-gesture] edge_back start dx=${_initialFocalPoint!.dx}',
            );
          }
          return;
        }
        // 边缘起手但方向未明：竖直明显占优才让给亮度，否则继续等待
        if (!(dy > 24 && dy > dx * 3)) {
          return;
        }
      }

      if (dx > 3 * dy) {
        final size = this.size;
        _topDy = size.height * _kDismissGestureHRatio;
        _topLeftDx = size.width * _kDismissGestureHRatio;
        _topRightRx = size.width - _topLeftDx;
        _onHorizontalDragStart();
        _gestureType = .horizontal;
      } else if (dy > 3 * dx) {
        if (!plPlayerController.enableSlideVolumeBrightness &&
            !plPlayerController.enableSlideFS) {
          return;
        }

        final double tapPosition = details.localFocalPoint.dx;
        final double sectionWidth = maxWidth / 3;
        if (tapPosition < sectionWidth) {
          if (!plPlayerController.enableSlideVolumeBrightness) {
            return;
          }
          // 左边区域
          if (PlatformUtils.isDesktop) {
            _setVolumeGesture();
          } else {
            _setBrightnessGesture();
          }
        } else if (tapPosition < sectionWidth * 2) {
          if (!plPlayerController.enableSlideFS) {
            return;
          }
          // 全屏
          _gestureType = .center;
        } else {
          if (!plPlayerController.enableSlideVolumeBrightness) {
            return;
          }
          // 右边区域
          _setVolumeGesture();
        }
      }
      return;
    }

    Offset delta = details.focalPointDelta;

    if (_gestureType == .edge_back) {
      final totalDx = details.localFocalPoint.dx - _initialFocalPoint!.dx;
      _edgeBackDx.value = totalDx.clamp(0.0, 240.0);
    } else if (_gestureType == .horizontal) {
      // live模式下禁用
      if (plPlayerController.isLive) return;

      if (details.localFocalPoint.dy <= _topDy &&
          (details.localFocalPoint.dx >= _topRightRx ||
              details.localFocalPoint.dx <= _topLeftDx)) {
        if (!plPlayerController.hasToasted) {
          plPlayerController
            ..seekToPos = null
            ..hasToasted = true
            ..hidePreviewIfNeeded();
          SmartDialog.showAttach(
            targetContext: context,
            alignment: .center,
            usePenetrate: true,
            animationType: .fade,
            maskColor: Colors.transparent,
            displayTime: const Duration(milliseconds: 1500),
            animationTime: const Duration(milliseconds: 200),
            builder: (context) => Container(
              padding: const .symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                borderRadius: const .all(.circular(6)),
                color: colorScheme.secondaryContainer,
              ),
              child: Text(
                '松开手指，取消进退',
                style: TextStyle(color: colorScheme.onSecondaryContainer),
              ),
            ),
          );
        }
        return;
      } else if (plPlayerController.hasToasted) {
        plPlayerController.hasToasted = false;
      }

      _onHorizontalDragUpdate(delta.dx);
    } else if (_gestureType == .left) {
      // 左边区域 👈
      final double brightness =
          (_brightnessValue.value - delta.dy / _brightnessLevel).clamp(
            0.0,
            1.0,
          );
      setBrightness(brightness);
    } else if (_gestureType == .center) {
      // 全屏
      const double threshold = 2.5; // 滑动阈值
      double cumulativeDy = details.localFocalPoint.dy - _initialFocalPoint!.dy;

      void fullScreenTrigger(bool status) {
        plPlayerController.triggerFullScreen(status: status);
      }

      if (cumulativeDy > threshold) {
        _gestureType = .center_down;
        if (isFullScreen ^ plPlayerController.fullScreenGestureReverse) {
          fullScreenTrigger(
            plPlayerController.fullScreenGestureReverse,
          );
        }
      } else if (cumulativeDy < -threshold) {
        _gestureType = .center_up;
        if (!isFullScreen ^ plPlayerController.fullScreenGestureReverse) {
          fullScreenTrigger(
            !plPlayerController.fullScreenGestureReverse,
          );
        }
      }
    } else if (_gestureType == .right) {
      // 右边区域
      EasyThrottle.throttle(
        'setVolume',
        const Duration(milliseconds: 20),
        () => plPlayerController.setVolume(
          clampDouble(
            plPlayerController.volume.value - delta.dy / _volumeLevel,
            0.0,
            plPlayerController.maxVolume,
          ),
        ),
      );
    }
  }

  void _onPanEnd(ScaleEndDetails details) {
    if (_gestureType == .edge_back) {
      // PaJiPaJi 第四批: 位移≥48px 或右滑速度够快直接返回主页
      // （退出全屏+pop 到主页，爸爸明确要回主页），滑一半松手回弹不误退
      final velocity = details.velocity.pixelsPerSecond.dx;
      if (Pref.bgDebugLog) {
        debugPrint(
          '[PaJiPaJi-gesture] edge_back end dx=${_edgeBackDx.value} v=$velocity',
        );
      }
      if (_edgeBackDx.value >= 48 || velocity > 500) {
        feedBack();
        _edgeBackDx.value = 0;
        plPlayerController.onCloseAll();
      } else {
        _edgeBackDx.value = 0;
      }
    } else if (_gestureType == .horizontal) {
      _onHorizontalDragEnd();
    }
    _initialFocalPoint = null;
    _gestureType = null;
  }

  void onDoubleTapDownMobile(TapDownDetails details) {
    if (plPlayerController.isLive || plPlayerController.controlsLock.value) {
      return;
    }
    final double tapPosition = details.localPosition.dx;
    final double sectionWidth = maxWidth / 4;
    DoubleTapType type;
    if (tapPosition < sectionWidth) {
      type = DoubleTapType.left;
    } else if (tapPosition < sectionWidth * 3) {
      type = DoubleTapType.center;
    } else {
      type = DoubleTapType.right;
    }
    plPlayerController.doubleTapFuc(type);
  }

  void _onTapUp(TapUpDetails details) {
    switch (details.kind) {
      case ui.PointerDeviceKind.mouse when PlatformUtils.isDesktop:
        plPlayerController.onDoubleTapCenter();
      default:
        if (_suspendedDm == null) {
          plPlayerController.controls = !plPlayerController.showControls.value;
        } else if (_suspendedDm!.suspend) {
          _dmOffset.value = details.localPosition;
        } else {
          _suspendedDm = null;
        }
    }
  }

  void _onTapDown(TapDownDetails details) {
    final ctr = plPlayerController.danmakuController;
    if (ctr != null) {
      final pos = details.localPosition;
      final res = ctr.findSingleDanmaku(pos);
      if (res != null) {
        final (dy, item) = res;
        if (item != _suspendedDm) {
          _suspendedDm?.suspend = false;
          if (item.content.extra == null) {
            _dmOffset.value = null;
            return;
          }
          _suspendedDm = item..suspend = true;
          this.dy = dy;
        }
      } else {
        _suspendedDm?.suspend = false;
        _dmOffset.value = null;
      }
    }
  }

  void _onDoubleTapDown(TapDownDetails details) {
    switch (details.kind) {
      case ui.PointerDeviceKind.mouse when PlatformUtils.isDesktop:
        plPlayerController.triggerFullScreen(status: !isFullScreen);
      default:
        onDoubleTapDownMobile(details);
    }
  }

  LongPressGestureRecognizer? _longPressRecognizer;
  LongPressGestureRecognizer get longPressRecognizer => _longPressRecognizer ??=
      LongPressGestureRecognizer(
          duration: plPlayerController.enableTapDm
              ? const Duration(milliseconds: 300)
              : null,
        )
        ..onLongPressStart = ((_) =>
            plPlayerController.setLongPressStatus(true))
        ..onLongPressEnd = ((_) => plPlayerController.setLongPressStatus(false))
        ..onLongPressCancel = (() =>
            plPlayerController.setLongPressStatus(false));
  late final ImmediateTapGestureRecognizer _tapGestureRecognizer;
  late final DoubleTapGestureRecognizer _doubleTapGestureRecognizer;
  late final PlayerScaleGestureRecognizer _scaleGestureRecognizer;

  StreamSubscription<bool>? _danmakuListener;

  static const _kOffsetThreshold = 25.0;
  bool _isPositionAllowed(Offset offset) {
    final size = this.size;
    // PaJiPaJi 第四批: 全屏左边缘 48px 放行给返回手势。
    // 根因实锤：此前边缘 25px 内触摸被直接拒绝，左边缘返回区实际
    // 只剩 25~36px 一条窄缝，真机几乎滑不出来。
    if (isFullScreen &&
        offset.dx <= 48 &&
        offset.dy >= _kOffsetThreshold &&
        offset.dy <= size.height - _kOffsetThreshold) {
      return true;
    }
    if (offset.dx < _kOffsetThreshold ||
        offset.dy < _kOffsetThreshold ||
        offset.dx > size.width - _kOffsetThreshold ||
        offset.dy > size.height - _kOffsetThreshold) {
      return false;
    }
    return true;
  }

  /// 鼠标中键/右键全屏切换的挂起项：(进入全屏, 应用内全屏)。
  /// 在鼠标按下时启动原生全屏过渡会与本次点击重叠，窗口可能卡在半过渡状态
  /// 导致鼠标事件失效，因此延后到抬起后执行。
  (bool, bool)? _pendingFullScreenToggle;

  void _onPointerDown(PointerDownEvent event) {
    // 第十二批：客体收到触摸 = 已回 App，解除手动延时拉伸。
    plPlayerController.onUserTouch();
    if (PlatformUtils.isDesktop) {
      final buttons = event.buttons;
      final isSecondaryBtn = buttons == kSecondaryMouseButton;
      if (isSecondaryBtn || buttons == kMiddleMouseButton) {
        _pendingFullScreenToggle = (!isFullScreen, isSecondaryBtn);
        return;
      }
    }

    final controlsUnlock = !plPlayerController.controlsLock.value;
    if (PlatformUtils.isMobile) {
      _tapGestureRecognizer.addPointer(event);
      if (controlsUnlock) {
        if (!plPlayerController.isLive) {
          _doubleTapGestureRecognizer.addPointer(event);
          longPressRecognizer.addPointer(event);
        }
        _scaleGestureRecognizer
          ..isPosAllowed = _isPositionAllowed(event.localPosition)
          ..addPointer(event);
      }
    } else if (controlsUnlock) {
      if (plPlayerController.isLive) {
        _doubleTapGestureRecognizer.addPointer(event);
      } else {
        _tapGestureRecognizer.addPointer(event);
        _doubleTapGestureRecognizer.addPointer(event);
        longPressRecognizer.addPointer(event);
      }
      _scaleGestureRecognizer.addPointer(event);
    }
  }

  void _onPointerUp(PointerUpEvent event) {
    final pending = _pendingFullScreenToggle;
    if (pending == null || event.buttons != 0) {
      return;
    }
    _pendingFullScreenToggle = null;
    if (isFullScreen && plPlayerController.controlsLock.value) {
      plPlayerController
        ..controlsLock.value = false
        ..showControls.value = false;
    }
    plPlayerController.triggerFullScreen(
      status: pending.$1,
      inAppFullScreen: pending.$2,
    );
  }

  void _onPointerCancel(PointerCancelEvent event) {
    _pendingFullScreenToggle = null;
  }

  void _onPointerPanZoomUpdate(PointerPanZoomUpdateEvent event) {
    if (plPlayerController.controlsLock.value) return;
    if (_gestureType == null) {
      final pan = event.pan;
      if (pan.distanceSquared < 1) return;
      final dx = pan.dx.abs();
      final dy = pan.dy.abs();
      if (dx > 3 * dy) {
        _onHorizontalDragStart();
        _gestureType = .horizontal;
      } else if (dy > 3 * dx) {
        _setVolumeGesture();
      }
      return;
    }

    if (_gestureType == .horizontal) {
      if (plPlayerController.isLive) return;

      _onHorizontalDragUpdate(event.localPanDelta.dx);
    } else if (_gestureType == .right) {
      if (!plPlayerController.enableSlideVolumeBrightness) {
        return;
      }

      EasyThrottle.throttle(
        'setVolume',
        const Duration(milliseconds: 20),
        () => plPlayerController.setVolume(
          clampDouble(
            plPlayerController.volume.value -
                event.localPanDelta.dy / _volumeLevel,
            0.0,
            plPlayerController.maxVolume,
          ),
        ),
      );
    }
  }

  void _onPointerPanZoomEnd(PointerPanZoomEndEvent event) {
    if (_gestureType == .horizontal) {
      _onHorizontalDragEnd();
    }
    _gestureType = null;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is PointerScrollEvent) {
      final offset = -event.scrollDelta.dy / 4000;
      final volume = clampDouble(
        plPlayerController.volume.value + offset,
        0.0,
        plPlayerController.maxVolume,
      );
      plPlayerController.setVolume(volume);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isFullScreen = this.isFullScreen;
    final primary = isFullScreen && colorScheme.isLight
        ? colorScheme.inversePrimary
        : colorScheme.primary;
    late final thumbGlowColor = primary.withAlpha(80);
    late final bufferedBarColor = primary.withValues(alpha: 0.4);
    const TextStyle textStyle = TextStyle(
      color: Colors.white,
      fontSize: 12,
    );
    final isLive = plPlayerController.isLive;

    final child = Stack(
      // PaJiPaJi 第五批：弹幕下移可达 +600px，超出播放器区域的部分
      // 不能被 Stack 默认 hardEdge 裁掉（PiP 小窗里被挡住的根因之一）；
      // 控制条自带 ClipRect 不受影响。
      clipBehavior: Clip.none,
      fit: StackFit.passthrough,
      children: <Widget>[
        _videoWidget,

        // 第十一批：弹幕层 IgnorePointer 保险，任何弹幕层异常
        // 都不能吞播放器触摸（点弹幕走手势识别器 findSingleDanmaku）
        if (widget.danmuWidget != null)
          Positioned.fill(
            child: IgnorePointer(child: widget.danmuWidget),
          ),

        // PaJiPaJi 第十一批：诊断角标恢复 PiP 调试开关控制，默认关
        if (Pref.pipDebugOverlay)
          Positioned(
            top: 8,
            left: 8,
            child: IgnorePointer(
              child: Obx(
                () => Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  color: const Color(0xAA000000),
                  child: Text(
                    plPlayerController.pipDebugInfo.value.isEmpty
                        ? '态:- 窗:- 屏:-'
                        : plPlayerController.pipDebugInfo.value,
                    style: const TextStyle(color: Colors.white, fontSize: 11),
                  ),
                ),
              ),
            ),
          ),

        if (!isLive)
          Positioned.fill(
            child: IgnorePointer(
              ignoring: !plPlayerController.enableDragSubtitle,
              child: Obx(
                () => SubtitleView(
                  controller: videoController,
                  configuration: plPlayerController.subtitleConfig.value,
                  enableDragSubtitle: plPlayerController.enableDragSubtitle,
                  onUpdatePadding: plPlayerController.onUpdatePadding,
                ),
              ),
            ),
          ),

        if (plPlayerController.enableTapDm)
          Obx(
            () {
              if (!plPlayerController.enableShowDanmakuAdaptive.value) {
                return const SizedBox.shrink();
              }
              final dmOffset = _dmOffset.value;
              if (dmOffset != null && _suspendedDm != null) {
                return _buildDmAction(_suspendedDm!, dmOffset);
              }
              return const SizedBox.shrink();
            },
          ),

        /// 长按倍速 toast
        if (!isLive)
          IgnorePointer(
            ignoring: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionalTranslation(
                translation: isFullScreen
                    ? const Offset(0.0, 1.2)
                    : const Offset(0.0, 0.8),
                child: Obx(
                  () => AnimatedOpacity(
                    curve: Curves.easeInOut,
                    opacity: plPlayerController.longPressStatus.value
                        ? 1.0
                        : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      padding: const EdgeInsets.all(6),
                      decoration: const BoxDecoration(
                        color: Color(0x88000000),
                        borderRadius: BorderRadius.all(Radius.circular(16)),
                      ),
                      child: Obx(
                        () => Text(
                          '${plPlayerController.enableAutoLongPressSpeed ? (plPlayerController.longPressStatus.value ? plPlayerController.lastPlaybackSpeed : plPlayerController.playbackSpeed) * 2 : plPlayerController.longPressSpeed}倍速中',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        /// 时间进度 toast
        if (!isLive)
          IgnorePointer(
            ignoring: true,
            child: Align(
              alignment: Alignment.topCenter,
              child: FractionalTranslation(
                translation: isFullScreen
                    ? const Offset(0.0, 1.2)
                    : const Offset(0.0, 0.8),
                child: Obx(
                  () => AnimatedOpacity(
                    curve: Curves.easeInOut,
                    opacity:
                        plPlayerController.isSeeking.value &&
                            plPlayerController.hoverDx == null
                        ? 1.0
                        : 0.0,
                    duration: const Duration(milliseconds: 150),
                    child: Container(
                      decoration: const BoxDecoration(
                        color: Color(0x88000000),
                        borderRadius: BorderRadius.all(Radius.circular(64)),
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      child: Row(
                        spacing: 2,
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Obx(
                            () => Text(
                              DurationUtils.formatDuration(
                                plPlayerController.seekPosition.value,
                              ),
                              style: textStyle,
                            ),
                          ),
                          const Text('/', style: textStyle),
                          Obx(
                            () => Text(
                              DurationUtils.formatDuration(
                                plPlayerController.duration.value,
                              ),
                              style: textStyle,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

        /// 音量🔊 控制条展示
        IgnorePointer(
          ignoring: true,
          child: Align(
            alignment: Alignment.center,
            child: Obx(
              () {
                final volume = plPlayerController.volume.value;
                return AnimatedOpacity(
                  curve: Curves.easeInOut,
                  opacity: plPlayerController.volumeIndicator.value ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 150),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: const BoxDecoration(
                      color: Color(0x88000000),
                      borderRadius: BorderRadius.all(Radius.circular(64)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(
                          volume == 0.0
                              ? Icons.volume_off
                              : volume < 0.5
                              ? Icons.volume_down
                              : Icons.volume_up,
                          color: Colors.white,
                          size: 20.0,
                        ),
                        const SizedBox(width: 2.0),
                        Text(
                          '${(volume * 100.0).round()}%',
                          style: const TextStyle(
                            fontSize: 13.0,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),

        /// 亮度🌞 控制条展示
        IgnorePointer(
          ignoring: true,
          child: Align(
            alignment: Alignment.center,
            child: Obx(
              () => AnimatedOpacity(
                curve: Curves.easeInOut,
                opacity: _brightnessIndicator.value ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 150),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 5,
                  ),
                  decoration: const BoxDecoration(
                    color: Color(0x88000000),
                    borderRadius: BorderRadius.all(Radius.circular(64)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      Icon(
                        _brightnessValue.value < 1.0 / 3.0
                            ? Icons.brightness_low
                            : _brightnessValue.value < 2.0 / 3.0
                            ? Icons.brightness_medium
                            : Icons.brightness_high,
                        color: Colors.white,
                        size: 18.0,
                      ),
                      const SizedBox(width: 2.0),
                      Text(
                        '${(_brightnessValue.value * 100.0).round()}%',
                        style: const TextStyle(
                          fontSize: 13.0,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),

        // 头部、底部控制条
        Positioned.fill(
          top: -1,
          bottom: -1,
          child: ClipRect(
            child: RepaintBoundary(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  AppBarAni(
                    isTop: true,
                    toolbarAnimCtr: toolbarAnimCtr,
                    isFullScreen: isFullScreen,
                    removeSafeArea: plPlayerController.removeSafeArea,
                    child: PlatformUtils.isDesktop
                        ? DesktopHeader(
                            onPanStart: plPlayerController.isDesktopPip
                                ? WindowController
                                      .instance
                                      .window
                                      ?.startDragging
                                : null,
                            child: widget.headerControl,
                          )
                        : widget.headerControl,
                  ),
                  AppBarAni(
                    isTop: false,
                    toolbarAnimCtr: toolbarAnimCtr,
                    isFullScreen: isFullScreen,
                    removeSafeArea: plPlayerController.removeSafeArea,
                    child:
                        widget.bottomControl ??
                        BottomControl(
                          isFullScreen: isFullScreen,
                          toolbarAnimCtr: toolbarAnimCtr,
                          controller: plPlayerController,
                          videoDetailController: videoDetailController,
                          buildBottomControl: buildBottomControl,
                        ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // Positioned(
        //   right: 25,
        //   top: 125,
        //   child: FilledButton.tonal(
        //     onPressed: () {
        //       transformationController.value = Matrix4.identity()
        //         ..translate(0.5, 0.5)
        //         ..scale(0.5)
        //         ..translate(-0.5, -0.5);

        //       showRestoreScaleBtn.value = true;
        //     },
        //     child: const Text('scale'),
        //   ),
        // ),
        Obx(
          () =>
              showRestoreScaleBtn.value && plPlayerController.showControls.value
              ? Align(
                  alignment: Alignment.bottomCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 95),
                    child: FilledButton.tonal(
                      style: FilledButton.styleFrom(
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        backgroundColor: colorScheme.secondaryContainer
                            .withValues(alpha: 0.8),
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.all(15),
                        shape: const RoundedRectangleBorder(
                          borderRadius: BorderRadius.all(
                            Radius.circular(6),
                          ),
                        ),
                      ),
                      onPressed: () async {
                        showRestoreScaleBtn.value = false;
                        final animController = AnimationController(
                          vsync: this,
                          duration: const Duration(milliseconds: 255),
                        );
                        final anim = animController.drive(
                          Matrix4Tween(
                            begin: _transformationController.value,
                            end: Matrix4.identity(),
                          ).chain(CurveTween(curve: Curves.easeOut)),
                        );
                        void listener() {
                          _transformationController.value = anim.value;
                        }

                        animController.addListener(listener);
                        await animController.forward(from: 0);
                        animController
                          ..removeListener(listener)
                          ..dispose();
                      },
                      child: const Text('还原屏幕'),
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),

        /// 进度条 live模式下禁用
        if (!isLive)
          Positioned(
            bottom: -2.2,
            left: 0,
            right: 0,
            child: Obx(
              () {
                final showControls = plPlayerController.showControls.value;
                final bool offstage;
                switch (plPlayerController.progressType) {
                  case .alwaysShow:
                    offstage = showControls;
                  case .alwaysHide:
                    if (!plPlayerController.isSeeking.value) {
                      return const SizedBox.shrink();
                    }
                    offstage = showControls;
                  case .onlyShowFullScreen:
                    offstage =
                        showControls ||
                        (!isFullScreen && !plPlayerController.isSeeking.value);
                  case .onlyHideFullScreen:
                    offstage =
                        showControls ||
                        (isFullScreen && !plPlayerController.isSeeking.value);
                }
                return Offstage(
                  offstage: offstage,
                  child: Stack(
                    clipBehavior: Clip.none,
                    alignment: Alignment.bottomCenter,
                    children: [
                      Obx(
                        () => ProgressBar(
                          progress: plPlayerController.progress,
                          buffered: plPlayerController.buffered.value,
                          total: plPlayerController.duration.value,
                          progressBarColor: primary,
                          baseBarColor: const Color(0x33FFFFFF),
                          bufferedBarColor: bufferedBarColor,
                          thumbColor: primary,
                          thumbGlowColor: thumbGlowColor,
                          barHeight: 3.5,
                          thumbRadius: 2.5,
                        ),
                      ),
                      if (plPlayerController.enableBlock &&
                          videoDetailController.segmentProgressList.isNotEmpty)
                        Positioned(
                          left: 0,
                          right: 0,
                          bottom: 0.75,
                          child: SegmentProgressBar(
                            segments: videoDetailController.segmentProgressList,
                          ),
                        ),
                      if (plPlayerController.showViewPoints &&
                          videoDetailController.viewPointList.isNotEmpty &&
                          videoDetailController.showVP.value)
                        Padding(
                          padding: const .only(bottom: 4.25),
                          child: ViewPointSegmentProgressBar(
                            segments: videoDetailController.viewPointList,
                            onSeek: PlatformUtils.isMobile
                                ? (position) {
                                    if (!plPlayerController
                                        .controlsLock
                                        .value) {
                                      plPlayerController.seekTo(position);
                                    }
                                  }
                                : null,
                          ),
                        ),
                      if (plPlayerController.showDmChart &&
                          videoDetailController.showDmTrendChart.value)
                        if (videoDetailController.dmTrend.value?.dataOrNull
                            case final list?)
                          buildDmChart(primary, list, videoDetailController),
                    ],
                  ),
                );
              },
            ),
          ),

        if (!isLive && plPlayerController.showSeekPreview)
          buildSeekPreviewWidget(plPlayerController, () => size, () => mounted),

        if (isFullScreen || plPlayerController.isDesktopPip) ...[
          // 锁
          if (plPlayerController.showFsLockBtn)
            ViewSafeArea.only(
              right: false,
              left: !plPlayerController.removeSafeArea,
              child: Align(
                alignment: Alignment.centerLeft,
                child: FractionalTranslation(
                  translation: const Offset(1, -0.4),
                  child: Obx(
                    () => Offstage(
                      offstage: !plPlayerController.showControls.value,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: Color(0x45000000),
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: Obx(() {
                          final controlsLock =
                              plPlayerController.controlsLock.value;
                          return ComBtn(
                            tooltip: controlsLock ? '解锁' : '锁定',
                            icon: controlsLock
                                ? const Icon(
                                    FontAwesomeIcons.lock,
                                    size: 15,
                                    color: Colors.white,
                                  )
                                : const Icon(
                                    FontAwesomeIcons.lockOpen,
                                    size: 15,
                                    color: Colors.white,
                                  ),
                            onTap: () =>
                                plPlayerController.onLockControl(!controlsLock),
                          );
                        }),
                      ),
                    ),
                  ),
                ),
              ),
            ),

          // 截图
          if (plPlayerController.showFsScreenshotBtn)
            ViewSafeArea.only(
              left: false,
              right: !plPlayerController.removeSafeArea,
              child: Obx(
                () => Align(
                  alignment: Alignment.centerRight,
                  child: FractionalTranslation(
                    translation: const Offset(-1, -0.4),
                    child: Offstage(
                      offstage: !plPlayerController.showControls.value,
                      child: DecoratedBox(
                        decoration: const BoxDecoration(
                          color: Color(0x45000000),
                          borderRadius: BorderRadius.all(Radius.circular(8)),
                        ),
                        child: ComBtn(
                          tooltip: '截图',
                          icon: const Icon(
                            Icons.photo_camera,
                            size: 20,
                            color: Colors.white,
                          ),
                          onLongPress:
                              (Platform.isAndroid || kDebugMode) && !isLive
                              ? _screenshotWebp
                              : null,
                          onTap: plPlayerController.takeScreenshot,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],

        Obx(() {
          if (plPlayerController.dataStatus.loading ||
              (plPlayerController.isBuffering.value &&
                  plPlayerController.playerStatus.isPlaying)) {
            return Center(
              child: GestureDetector(
                onTap: plPlayerController.refreshPlayer,
                child: Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: RadialGradient(
                      colors: [Colors.black26, Colors.transparent],
                    ),
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Image.asset(
                        Assets.buffering,
                        height: 25,
                        cacheHeight: 25.cacheSize(context),
                        semanticLabel: "加载中",
                        color: Colors.white,
                      ),
                      if (plPlayerController.isBuffering.value)
                        Obx(() {
                          final buffered = plPlayerController.buffered.value;
                          if (buffered == 0) {
                            return const Text(
                              '加载中...',
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                              ),
                            );
                          }
                          return Text(
                            DurationUtils.formatDuration(buffered),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 12,
                            ),
                          );
                        }),
                    ],
                  ),
                ),
              ),
            );
          } else {
            return const SizedBox.shrink();
          }
        }),

        /// 点击 快进/快退
        if (!isLive)
          Obx(() {
            final mountSeekBackwardButton =
                plPlayerController.mountSeekBackwardButton.value;
            final mountSeekForwardButton =
                plPlayerController.mountSeekForwardButton.value;
            return mountSeekBackwardButton || mountSeekForwardButton
                ? Positioned.fill(
                    child: Row(
                      children: [
                        if (mountSeekBackwardButton)
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 500),
                              builder: (context, value, child) => Opacity(
                                opacity: value,
                                child: child,
                              ),
                              child: BackwardSeekIndicator(
                                duration:
                                    plPlayerController.fastForBackwardDuration,
                                onSubmitted: (Duration value) {
                                  plPlayerController
                                    ..mountSeekBackwardButton.value = false
                                    ..onBackward(value);
                                },
                              ),
                            ),
                          ),
                        const Spacer(flex: 2),
                        if (mountSeekForwardButton)
                          Expanded(
                            child: TweenAnimationBuilder<double>(
                              tween: Tween<double>(begin: 0.0, end: 1.0),
                              duration: const Duration(milliseconds: 500),
                              builder: (context, value, child) => Opacity(
                                opacity: value,
                                child: child,
                              ),
                              child: ForwardSeekIndicator(
                                duration:
                                    plPlayerController.fastForBackwardDuration,
                                onSubmitted: (Duration value) {
                                  plPlayerController
                                    ..mountSeekForwardButton.value = false
                                    ..onForward(value);
                                },
                              ),
                            ),
                          ),
                      ],
                    ),
                  )
                : const SizedBox.shrink();
          }),

        // PaJiPaJi 第七批：画面设置内嵌层。打开时面板外区域点按关闭，
        // 关闭即整层移除；绝不留 modal barrier 灰遮罩吞触摸。
        Obx(
          () => _picturePanelOpen.value
              ? Positioned.fill(
                  child: Stack(
                    children: [
                      Positioned.fill(
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: _closePictureSettings,
                          child: const ColoredBox(color: Colors.transparent),
                        ),
                      ),
                      Positioned(
                        left: 0,
                        right: 0,
                        bottom: 0,
                        child: _buildPicturePanel(),
                      ),
                    ],
                  ),
                )
              : const SizedBox.shrink(),
        ),
      ],
    );
    if (PlatformUtils.isDesktop) {
      return Obx(
        () => MouseRegion(
          cursor: !plPlayerController.showControls.value && isFullScreen
              ? SystemMouseCursors.none
              : MouseCursor.defer,
          onEnter: (_) => plPlayerController.controls = true,
          onHover: (_) => plPlayerController.controls = true,
          onExit: (_) => plPlayerController.controls =
              widget.videoDetailController?.showSteinEdgeInfo.value ?? false,
          child: child,
        ),
      );
    }
    return child;
  }

  Widget get _videoWidget {
    return Obx(
      () => Transform.translate(
        // PaJiPaJi: 左边缘返回跟手（0.3 倍位移，松手回弹）
        offset: Offset(_edgeBackDx.value * 0.3, 0),
        child: MouseInteractiveViewer(
        scaleEnabled: !plPlayerController.controlsLock.value,
        pointerSignalFallback: plPlayerController.enableScrollVolume
            ? _onPointerSignal
            : null,
        onPointerPanZoomUpdate: _onPointerPanZoomUpdate,
        onPointerPanZoomEnd: _onPointerPanZoomEnd,
        onPointerDown: _onPointerDown,
        onPointerUp: _onPointerUp,
        onPointerCancel: _onPointerCancel,
        onPanStart: _onPanStart,
        onPanUpdate: _onPanUpdate,
        onPanEnd: _onPanEnd,
        onScaleUpdate: _onScaleUpdate,
        scaleGestureRecognizer: _scaleGestureRecognizer,
        panEnabled: false,
        minScale: plPlayerController.enableShrinkVideoSize ? 0.75 : 1,
        maxScale: 2.0,
        boundaryMargin: plPlayerController.enableShrinkVideoSize
            ? const .all(double.infinity)
            : .zero,
        panAxis: .aligned,
        transformationController: _transformationController,
        childKey: _videoKey,
        child: RepaintBoundary(
          key: _videoKey,
          child: Obx(
            () {
              final videoFit = plPlayerController.videoFit.value;
              return Transform.translate(
                // PaJiPaJi: 画面上下移动，只移动视频层
                offset: Offset(0, plPlayerController.effVideoOffsetY),
                child: Transform(
                alignment: Alignment.center,
                transform: Matrix4.diagonal3Values(
                  plPlayerController.effVideoStretchX,
                  plPlayerController.effVideoStretchY,
                  1,
                ),
                child: Transform.flip(
                flipX: plPlayerController.flipX.value,
                flipY: plPlayerController.flipY.value,
                child: FittedBox(
                  fit: videoFit.boxFit,
                  alignment: widget.alignment,
                  child: simpleVideo(
                    // PaJiPaJi: 按 cid 重建纹理 widget，切流主动刷新
                    // 视频纹理，不等挂后台回前台才重绘（黑屏有声根因之一）
                    key: ValueKey(plPlayerController.currentCid.value),
                    controller: plPlayerController.videoController!,
                    aspectRatio: videoFit.aspectRatio,
                  ),
                ),
                ),
                ),
              );
            },
          ),
        ),
        ),
      ),
    );
  }

  Future<void> _screenshotWebp() async {
    final videoInfo = videoDetailController.data;
    final ids = videoInfo.dash!.video!.availableVideoQualities;
    final video = videoDetailController.findVideoByQa(ids.min);

    String? url = video.baseUrl;
    if (url == null) return;
    VideoQuality qa = video.quality;

    final ctr = plPlayerController;
    final theme = Theme.of(context);
    final currentPos = ctr.positionInMilliseconds / 1000.0;
    final duration = ctr.durationInMilliseconds / 1000.0;
    final segment = Pair(first: currentPos, second: currentPos);
    final model = PostSegmentModel(
      segment: segment,
      category: SegmentType.sponsor,
      actionType: ActionType.skip,
    );
    final isPlay = ctr.playerStatus.isPlaying;
    if (isPlay) ctr.pause();

    WebpPreset preset = WebpPreset.def;

    final success =
        await showDialog<bool>(
          context: context,
          builder: (context) => AlertDialog(
            title: const Text('动态截图'),
            content: Column(
              spacing: 12,
              mainAxisSize: MainAxisSize.min,
              children: [
                PostPanel.segmentWidget(
                  theme,
                  item: model,
                  currentPos: () => currentPos,
                  videoDuration: duration,
                ),
                PopupMenuText(
                  title: '选择画质',
                  value: () => qa.code,
                  onSelected: (value) {
                    final video = videoDetailController.findVideoByQa(value);
                    url = video.baseUrl;
                    qa = video.quality;
                    return false;
                  },
                  itemBuilder: (context) => videoInfo.supportFormats!
                      .map(
                        (i) => PopupMenuItem(
                          enabled: ids.contains(i.quality),
                          value: i.quality,
                          child: Text(i.newDesc ?? ''),
                        ),
                      )
                      .toList(),
                  getSelectTitle: (_) => qa.shortDesc,
                ),
                PopupMenuText(
                  title: 'webp预设',
                  value: () => preset,
                  onSelected: (value) {
                    preset = value;
                    return false;
                  },
                  itemBuilder: (context) => WebpPreset.values
                      .map((i) => PopupMenuItem(value: i, child: Text(i.name)))
                      .toList(),
                  getSelectTitle: (i) => '${i.name}(${i.desc})',
                ),
                Text(
                  '*转码使用CPU，速度可能慢于播放，请不要选择过长的时间段或过高画质',
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: Get.back,
                child: Text(
                  '取消',
                  style: TextStyle(
                    color: theme.colorScheme.outline,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  if (segment.first < segment.second) {
                    Get.back(result: true);
                  }
                },
                child: const Text('确定'),
              ),
            ],
          ),
        ) ??
        false;
    if (!success) return;

    final progress = 0.0.obs;
    final name =
        '${ctr.cid}-${segment.first.toStringAsFixed(3)}_${segment.second.toStringAsFixed(3)}.webp';
    final file = '$tmpDirPath/$name';

    final mpv = MpvConvertWebp(
      url!,
      file,
      segment.first,
      segment.second,
      progress: progress,
      preset: preset,
    );
    final future = mpv.convert().whenComplete(
      () => SmartDialog.dismiss(status: SmartStatus.loading),
    );

    SmartDialog.showLoading(
      backType: SmartBackType.normal,
      builder: (_) => LoadingWidget(progress: progress, msg: '正在保存，可能需要较长时间'),
      onDismiss: () async {
        if (progress.value < 1.0) {
          mpv.dispose();
        }
        if (await future) {
          await ImageUtils.saveFileImg(
            filePath: file,
            fileName: name,
            needToast: true,
          );
        } else {
          SmartDialog.showToast('转码出现错误或已取消');
        }
        if (isPlay) ctr.play();
      },
    );
  }

  static const _overlaySpacing = 5.0;
  static const _actionItemWidth = 40.0;
  static const _actionItemHeight = 35.0 - _triangleHeight;

  DanmakuItem<DanmakuExtra>? _suspendedDm;
  late double dy = 0;
  late final Rxn<Offset> _dmOffset = Rxn<Offset>();

  void _removeDmAction() {
    if (_suspendedDm != null) {
      _suspendedDm?.suspend = false;
      _suspendedDm = null;
      _dmOffset.value = null;
    }
  }

  Widget _dmActionItem(
    Widget child, {
    required Future<void>? Function() onTap,
  }) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        await onTap();
        _removeDmAction();
      },
      child: SizedBox(
        width: _actionItemWidth,
        height: _actionItemHeight,
        child: Center(
          child: child,
        ),
      ),
    );
  }

  static final _timeRegExp = RegExp(r'(?:\d+[:：])?\d+[:：][0-5]?\d(?!\d)');

  int? _getValidOffset(String data) {
    if (_timeRegExp.firstMatch(data) case final timeStr?) {
      final offset = DurationUtils.parseDuration(timeStr.group(0));
      if (0 < offset &&
          offset * 1000 < videoDetailController.data.timeLength!) {
        return offset;
      }
    }
    return null;
  }

  Widget _buildDmAction(
    DanmakuItem<DanmakuExtra> item,
    Offset offset,
  ) {
    final dx = offset.dx;
    // fullscreen
    final maxWidth = this.maxWidth;
    if (dx > maxWidth) {
      _removeDmAction();
      return const SizedBox.shrink();
    }

    final seekOffset = _getValidOffset(item.content.text);

    final overlayWidth = _actionItemWidth * (seekOffset == null ? 3 : 4);

    final top = dy + item.height + _triangleHeight + 2;

    final realLeft = dx + overlayWidth / 2;

    final left = realLeft.clamp(
      _overlaySpacing + overlayWidth,
      maxWidth - _overlaySpacing,
    );

    final right = maxWidth - left;
    final triangleOffset = realLeft - left;

    if (right > (maxWidth - item.xPosition)) {
      _removeDmAction();
      return const SizedBox.shrink();
    }

    final extra = item.content.extra;

    return Positioned(
      right: right,
      top: top,
      child: _DanmakuTip(
        offset: triangleOffset,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
          children: switch (extra) {
            null => throw UnimplementedError(),
            VideoDanmaku() => [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  _dmActionItem(
                    extra.isLike
                        ? const Icon(
                            size: 20,
                            CustomIcons.player_dm_tip_like_solid,
                            color: Colors.white,
                          )
                        : const Icon(
                            size: 20,
                            CustomIcons.player_dm_tip_like,
                            color: Colors.white,
                          ),
                    onTap: () => HeaderControl.likeDanmaku(
                      extra,
                      plPlayerController.cid!,
                    ),
                  ),
                  if (extra.like > 0)
                    Positioned(
                      left: _actionItemWidth - 10.5,
                      top: 0,
                      child: Text(
                        extra.like.toString(),
                        style: const TextStyle(
                          fontSize: 10.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                ],
              ),

              _dmActionItem(
                const Icon(
                  size: 19,
                  CustomIcons.player_dm_tip_copy,
                  color: Colors.white,
                ),
                onTap: () => Utils.copyText(item.content.text),
              ),
              if (item.content.selfSend)
                _dmActionItem(
                  const Icon(
                    size: 20,
                    CustomIcons.player_dm_tip_recall,
                    color: Colors.white,
                  ),
                  onTap: () => HeaderControl.deleteDanmaku(
                    extra.id,
                    plPlayerController.cid!,
                  ),
                )
              else
                _dmActionItem(
                  const Icon(
                    size: 20,
                    CustomIcons.player_dm_tip_back,
                    color: Colors.white,
                  ),
                  onTap: () => HeaderControl.reportDanmaku(
                    context,
                    extra: extra,
                    ctr: plPlayerController,
                  ),
                ),
              if (seekOffset != null)
                _dmActionItem(
                  const Icon(
                    size: 18,
                    Icons.gps_fixed_outlined,
                    color: Colors.white,
                  ),
                  onTap: () =>
                      plPlayerController.seekTo(Duration(seconds: seekOffset)),
                ),
            ],
            LiveDanmaku() => [
              _dmActionItem(
                const Icon(
                  size: 20,
                  MdiIcons.accountOutline,
                  color: Colors.white,
                ),
                onTap: () => Get.toNamed('/member?mid=${extra.mid}'),
              ),
              _dmActionItem(
                const Icon(
                  size: 19,
                  CustomIcons.player_dm_tip_copy,
                  color: Colors.white,
                ),
                onTap: () => Utils.copyText(item.content.text),
              ),
              _dmActionItem(
                const Icon(
                  size: 20,
                  CustomIcons.player_dm_tip_back,
                  color: Colors.white,
                ),
                onTap: () => HeaderControl.reportLiveDanmaku(
                  context,
                  roomId: (widget.bottomControl as live_bottom.BottomControl)
                      .liveRoomCtr
                      .roomId,
                  msg: item.content.text,
                  extra: extra,
                ),
              ),
            ],
          },
        ),
      ),
    );
  }
}
