import 'dart:async' show Completer, StreamSubscription, Timer, unawaited;
import 'dart:convert' show ascii, utf8;
import 'dart:io' show HttpClient, Platform;
import 'dart:math' show max, min;
import 'dart:ui' as ui;

import 'package:PiliPlus/build_config.dart';
import 'package:PiliPlus/common/assets.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/http/loading_state.dart';
import 'package:PiliPlus/http/video.dart';
import 'package:PiliPlus/models/common/account_type.dart';
import 'package:PiliPlus/models/common/audio_normalization.dart';
import 'package:PiliPlus/models/common/super_resolution_type.dart';
import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/models/user/danmaku_rule.dart';
import 'package:PiliPlus/models/video/play/url.dart';
import 'package:PiliPlus/models_new/video/video_shot/data.dart';
import 'package:PiliPlus/pages/danmaku/danmaku_model.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_source.dart';
import 'package:PiliPlus/plugin/pl_player/models/data_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/double_tap_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/duration.dart';
import 'package:PiliPlus/plugin/pl_player/models/fullscreen_mode.dart';
import 'package:PiliPlus/plugin/pl_player/models/heart_beat_type.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_status.dart';
import 'package:PiliPlus/plugin/pl_player/models/video_fit_type.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:PiliPlus/plugin/pl_player/utils/fullscreen.dart';
import 'package:PiliPlus/plugin/pl_player/widgets/screenshot_layout.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/accounts.dart';
import 'package:PiliPlus/utils/android/android_helper.dart';
import 'package:PiliPlus/utils/android/bindings.g.dart';
import 'package:PiliPlus/utils/asset_utils.dart';
import 'package:PiliPlus/utils/desktop/window_controller.dart';
import 'package:PiliPlus/utils/device_utils.dart';
import 'package:PiliPlus/utils/duration_utils.dart';
import 'package:PiliPlus/utils/extension/box_ext.dart';
import 'package:PiliPlus/utils/extension/native_geometry_ext.dart';
import 'package:PiliPlus/utils/extension/num_ext.dart';
import 'package:PiliPlus/utils/feed_back.dart';
import 'package:PiliPlus/utils/global_data.dart';
import 'package:PiliPlus/utils/image_utils.dart';
import 'package:PiliPlus/utils/ios/pip_helper.dart';
import 'package:PiliPlus/utils/mobile_observer.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/play_log.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:archive/archive.dart' show getCrc32;
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:easy_debounce/easy_throttle.dart';
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/services.dart'
    show DeviceOrientation, HapticFeedback, KeyDownEvent;
import 'package:flutter/widgets.dart'
    show AppLifecycleState, WidgetsBinding, WidgetsBindingObserver;
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:flutter_volume_controller/flutter_volume_controller.dart';
import 'package:get/get.dart';
import 'package:hive_ce/hive.dart';
import 'package:material_ui/material_ui.dart';
import 'package:media_kit/media_kit.dart';
import 'package:media_kit_video/media_kit_video.dart';
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:nativeapi/nativeapi.dart' as nativeapi show Size, Rectangle;
import 'package:path/path.dart' as path;
import 'package:screen_brightness_platform_interface/screen_brightness_platform_interface.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import 'package:window_manager/window_manager.dart';

typedef PlayCallback = Future<void>? Function();
typedef PlayOwner = ({String tag, Type? type});

class PlPlayerController
    with WidgetsBindingObserver, BlockConfigMixin, AudioNormalizationMixin {
  Player? _videoPlayerController;
  VideoController? _videoController;

  static PlPlayerController? _instance;

  PlayerStatus playerStatus = .paused;

  final Rx<DataStatus> dataStatus = Rx(.none);

  Duration? seekToPos;
  bool hasToasted = false;
  final RxBool isSeeking = false.obs;

  final RxInt position = RxInt(0);
  final RxInt currentCid = RxInt(0);
  final RxInt seekPosition = RxInt(0);
  int get progress =>
      isSeeking.value && hoverDx == null ? seekPosition.value : position.value;

  int get positionInMilliseconds =>
      videoPlayerController?.state.position.inMilliseconds ?? 0;

  final RxInt buffered = RxInt(0);

  final RxInt duration = RxInt(0);

  int durationInMilliseconds = 0;

  void updateDuration(Duration value) {
    duration.value = value.inSeconds;
    durationInMilliseconds = value.inMilliseconds;
  }

  int _playerCount = 0;

  late double lastPlaybackSpeed = 1.0;
  final RxDouble _playbackSpeed = Pref.playSpeedDefault.obs;
  late final RxDouble _longPressSpeed = Pref.longPressSpeedDefault.obs;

  final RxDouble volume = RxDouble(
    PlatformUtils.isDesktop ? Pref.desktopVolume : 1.0,
  );
  final setSystemBrightness = Pref.setSystemBrightness;

  final RxDouble brightness = (-1.0).obs;

  final RxBool showControls = false.obs;

  final RxBool showBrightnessStatus = false.obs;

  final RxBool longPressStatus = false.obs;

  final RxBool controlsLock = false.obs;

  final RxBool isFullScreen = false.obs;
  bool isLive = false;

  bool _isVertical = false;

  final Rx<VideoFitType> videoFit = Rx(.contain);

  /// PaJiPaJi: 画面宽/高拉伸比例（叠加在画面比例之上，只作用于视频层）
  final RxDouble videoStretchX = Pref.videoStretchX.obs;
  final RxDouble videoStretchY = Pref.videoStretchY.obs;

  /// PaJiPaJi: 播放画面上下移动 px（只移动视频层，弹幕/字幕/控制条不动）
  final RxDouble videoOffsetY = Pref.videoOffsetY.obs;

  void setVideoOffsetY(double v) {
    videoOffsetY.value = v.clamp(-600.0, 600.0);
    setting.put(SettingBoxKey.videoOffsetY, videoOffsetY.value);
    _refreshPipVf();
  }

  void setVideoStretch({double? x, double? y}) {
    if (x != null) {
      videoStretchX.value = x.clamp(0.3, 3.0);
      setting.put(SettingBoxKey.videoStretchX, videoStretchX.value);
    }
    if (y != null) {
      videoStretchY.value = y.clamp(0.3, 3.0);
      setting.put(SettingBoxKey.videoStretchY, videoStretchY.value);
    }
    _refreshPipVf();
  }

  /// PaJiPaJi 第五/六批：画面调整（横纵拉伸+上下移动）仅 PiP 生效；
  /// 弹幕位置/弹幕量全程生效，不门控（爸爸 13:43 纠正，第五批做过头）。
  /// pipWindowActive 三路信号或门，任一命中即小窗态：
  ///  1. _pipOwnActive：自家系统 PiP 激活回调；
  ///  2. _pipWindowSmall：窗口尺寸明显小于屏幕（LiveContainer 全局
  ///     PiP 时 guest 窗口被宿主缩小但仍是前台，生命周期推断失效——
  ///     第五批真机实锤，改 didChangeMetrics 窗口尺寸检测）；
  ///  3. _pipBackground：播放中切后台（后台播放/系统 PiP 兜底）。
  /// picturePreview：播放器内画面设置面板打开期间临时预览。
  /// 第十二批新增两路（研究定论：LC 全局小窗宿主侧缩放、冻结
  /// 客体 scene 并强行前台，窗口/生命周期永远全屏前台，small/bg
  /// 两路原理上不可能命中 LC 小窗，保留不删、对虚拟窗口小窗与
  /// 真切后台仍可能命中）：
  ///  4. _pipLcMirror：读 LC 容器 PiP 共享标志
  ///     LCMirrorOn && LCMirrorActive（客体可读，AutoClick 同路）；
  ///  5. manualPipStretchArmed：画面面板手动「小窗拉伸预备」
  ///     开关兜底，默认关、仅本播放会话有效不持久化。爸爸纠正
  ///     语义：打开只是预备，App 内保持默认比例不许立即拉伸
  ///     （App 内拉伸不协调、只有小窗协调）；任一信号命中
  ///     （lc/bg/small/own）才应用，回前台/标志清除恢复默认。
  ///     若所有信号客体都不可见，兜底走延时：预备后关闭画面
  ///     面板起 4 秒延时应用拉伸（这段时间开 LC 小窗，拉伸在
  ///     小窗里生效）；小窗里客体收不到触摸，回 App 后点一下
  ///     画面即解除延时拉伸、恢复默认，预备开关保持打开。
  final RxBool pipWindowActive = false.obs;
  final RxBool picturePreview = false.obs;
  final RxBool manualPipStretchArmed = Pref.manualPipStretchArmed.obs;
  final RxBool manualDelayedActive = false.obs;

  /// 第十四批：竖屏视频不拉伸开关（默认开，持久化）。
  final RxBool verticalNoStretch = Pref.verticalNoStretch.obs;

  void setVerticalNoStretch(bool v) {
    verticalNoStretch.value = v;
    setting.put(SettingBoxKey.verticalNoStretch, v);
    _refreshPipVf();
  }
  Timer? _manualDelayTimer;

  void setManualPipStretchArmed(bool armed) {
    manualPipStretchArmed.value = armed;
    // 持久化：可常驻开启，重启不丢。
    setting.put(SettingBoxKey.manualPipStretchArmed, armed);
    if (!armed) {
      _manualDelayTimer?.cancel();
      manualDelayedActive.value = false;
    }
    _updatePipWindowActive();
  }

  /// 画面面板关闭时调用：预备中则起延时，延时到应用拉伸。
  void onPicturePanelClosed() {
    if (!manualPipStretchArmed.value) return;
    _manualDelayTimer?.cancel();
    _manualDelayTimer = Timer(const Duration(seconds: 4), () {
      if (manualPipStretchArmed.value) {
        manualDelayedActive.value = true;
        _updatePipWindowActive();
      }
    });
  }

  /// 客体收到触摸 = 已回 App（小窗里触摸走系统 PiP 控件、
  /// 到不了客体）：解除延时拉伸恢复默认，预备开关不动。
  void onUserTouch() {
    if (manualDelayedActive.value || _manualDelayTimer != null) {
      _manualDelayTimer?.cancel();
      _manualDelayTimer = null;
      manualDelayedActive.value = false;
      _updatePipWindowActive();
    }
  }
  bool _pipOwnActive = false;
  bool _pipWindowSmall = false;
  bool _pipBackground = false;
  bool _pipLcMirror = false;
  String _lcMirrorRaw = 'suite:- on:- active:-';
  bool _lcPollBusy = false;

  /// PaJiPaJi 第六批：PiP 状态调试信息（开关开时播放页角落显示）。
  final RxString pipDebugInfo = ''.obs;
  String _pipWindowSize = '-';
  String _pipDisplaySize = '-';

  double _pipAreaRatio = 1.0;

  void _updatePipWindowActive() {
    pipWindowActive.value =
        _pipOwnActive || _pipWindowSmall || _pipBackground || _pipLcMirror;
    // 第十五批: 调试串只在角标/日志开时拼, 800ms 轮询不白拼
    if (!Pref.pipDebugOverlay && !Pref.bgDebugLog) {
      if (pipWindowActive.value || manualDelayedActive.value) {
        _applyPipHeatSaving();
      } else {
        _restorePipHeatSaving();
      }
      return;
    }
    final info =
        // PaJiPaJi 第九批：角标带构建号，截图可确认装的是新包；
        // ovl:removed 标记 PlayerOverlayLayout 已整层移除。
        '构建:${BuildConfig.versionCode} ovl:removed '
        '态:${pipWindowActive.value ? 'PiP' : 'App'} '
        '窗:$_pipWindowSize 屏:$_pipDisplaySize '
        '拉伸:x${effVideoStretchX.toStringAsFixed(2)}'
        '/y${effVideoStretchY.toStringAsFixed(2)} '
        '移:${effVideoOffsetY.toStringAsFixed(0)} '
        '信号:${_pipOwnActive ? 'own ' : ''}'
        '${_pipWindowSmall ? 'small ' : ''}'
        '${_pipBackground ? 'bg ' : ''}'
        '${_pipLcMirror ? 'lc ' : ''}'
        '${manualDelayedActive.value ? 'manual-delayed ' : manualPipStretchArmed.value ? 'manual-armed' : ''} '
        'lcMirror:$_lcMirrorRaw '
        // PaJiPaJi 第八批：灰遮罩定位——截图时看 SmartDialog 是否
        // 残留、当前路由是什么，区分遮罩来源。
        'dlg:${SmartDialog.checkExist()} '
        'route:${Get.routing.current} '
        'ctl:${showControls.value} fs:${isFullScreen.value} '
        'area:${_pipAreaRatio.toStringAsFixed(2)} '
        'life:${WidgetsBinding.instance.lifecycleState}';
    if (info != pipDebugInfo.value) {
      pipDebugInfo.value = info;
    }
    if (Pref.bgDebugLog) {
      debugPrint('[PaJiPaJi-pip] ${pipDebugInfo.value}');
    }
    // 第十二批治发热：低功耗渲染档由小窗信号统一驱动。此前
    // _applyPipHeatSaving 只由自家系统 PiP 回调触发，LC 全局
    // 小窗下从没走过——客体全屏全分辨率渲染+弹幕全速，宿主再
    // 捕获缩放，双份开销（爸爸反馈挂小窗发热卡顿）。现在任一
    // 小窗信号（lc/bg/small/own）或手动延时命中即切低功耗档：
    // mpv vf 源降档长边封顶 960（与拉伸 vf 同一条合并计算，
    // 全局小窗拉伸走 Transform、vf 只降档不打架）+ 停超分；
    // 信号清除回 App 自动恢复。开关 Pref.pipDownscale 可调。
    if (pipWindowActive.value || manualDelayedActive.value) {
      _applyPipHeatSaving();
    } else {
      _restorePipHeatSaving();
    }
  }

  /// 窗口尺寸检测（第十一批修正）：全局 PiP 小窗宽接近全宽、
  /// 高约屏幕 45%。第六批用长短边对齐算比例，竖屏小窗的
  /// shortRatio≈0.97 永远过不了 <0.88，判定从未命中（PiP 拉伸
  /// 不生效根因）。改面积比：面积比与方向无关，横屏全屏
  /// 面积比=1 不误判；小窗面积比≈0.45。进入 <0.80，退出
  /// >0.93 迟滞防抖。键盘只改 viewInsets 不改窗口尺寸。
  @override
  void didChangeMetrics() {
    if (!PlatformUtils.isMobile) return;
    final views = WidgetsBinding.instance.platformDispatcher.views;
    if (views.isEmpty) return;
    final view = views.first;
    final dpr = view.devicePixelRatio;
    if (dpr <= 0) return;
    final win = view.physicalSize / dpr;
    final disp = view.display.size / dpr;
    if (win.isEmpty || disp.isEmpty) return;
    _pipWindowSize = '${win.width.toStringAsFixed(0)}x'
        '${win.height.toStringAsFixed(0)}';
    _pipDisplaySize = '${disp.width.toStringAsFixed(0)}x'
        '${disp.height.toStringAsFixed(0)}';
    _pipAreaRatio =
        (win.width * win.height) / (disp.width * disp.height);
    final bool small;
    if (_pipWindowSmall) {
      small = _pipAreaRatio <= 0.93;
    } else {
      small = _pipAreaRatio < 0.80;
    }
    _pipWindowSmall = small;
    _updatePipWindowActive();
  }

  /// 第十一批：低频轮询兜底。LiveContainer 全局小窗时 guest
  /// didChangeMetrics 可能不触发、生命周期可能 inactive 后又
  /// resumed，轮询窗口尺寸+生命周期对账判定态。
  Timer? _pipPollTimer;
  void _startPipPoll() {
    _pipPollTimer?.cancel();
    _pipPollTimer = Timer.periodic(const Duration(milliseconds: 800), (_) {
      didChangeMetrics();
      // 第十二批：搭现有 800ms 轮询读 LC 共享标志，进小窗最多
      // 0.8s 拉伸；低频不回退治发热。
      unawaited(_pollLcMirror());
      final life = WidgetsBinding.instance.lifecycleState;
      if (life == AppLifecycleState.inactive ||
          life == AppLifecycleState.hidden ||
          life == AppLifecycleState.paused) {
        if (playerStatus.isPlaying && !_pipBackground) {
          _pipBackground = true;
          _updatePipWindowActive();
        }
      } else if (life == AppLifecycleState.resumed &&
          _pipBackground &&
          _pipAreaRatio > 0.93) {
        _pipBackground = false;
        _updatePipWindowActive();
      }
    });
  }

  /// 第十二批：轮询读 LC 容器 PiP 共享标志，激活进或门、
  /// 清除自动恢复默认比例。原始值进角标，一张小窗截图定层。
  Future<void> _pollLcMirror() async {
    if (!Platform.isIOS || _lcPollBusy) return;
    _lcPollBusy = true;
    try {
      final s = await IOSPipHelper.lcMirrorState();
      if (s == null) {
        _lcMirrorRaw = 'suite:err on:- active:-';
        _pipLcMirror = false;
      } else {
        String b(String k) => s[k] == true ? '1' : '0';
        _lcMirrorRaw =
            'suite:${b('suite')} on:${b('on')} active:${b('active')}';
        _pipLcMirror = s['on'] == true && s['active'] == true;
      }
      _updatePipWindowActive();
    } finally {
      _lcPollBusy = false;
    }
  }

  bool get pictureSettingsActive =>
      !Pref.pipOnlyPicture ||
      pipWindowActive.value ||
      picturePreview.value ||
      // 手动预备本身不拉伸；信号命中走 pipWindowActive，
      // 信号全不可见时走关面板延时应用这一路。
      manualDelayedActive.value;

  /// 视频宽高比（宽/高）；尺寸未知返回 null，按横版旧行为处理。
  double? get videoAspect {
    final state = _videoPlayerController?.state;
    final w = (state != null && state.width != 0) ? state.width : width;
    final h = (state != null && state.height != 0) ? state.height : height;
    if (w == null || h == null || w == 0 || h == 0) return null;
    return w / h;
  }

  /// 第十四批：竖版/方版（宽高比<=1）且开关开时不套拉伸与上下
  /// 移动，完整显示不裁切；横版照常。防挡蒙版读同一组 eff 值，
  /// 自动对齐不回归。自家 PiP vf 同样读 eff 值，一并收敛。
  bool get _stretchSuppressedForVertical {
    if (!verticalNoStretch.value) return false;
    final aspect = videoAspect;
    if (aspect != null) return aspect <= 1.0;
    return _isVertical;
  }

  double get effVideoStretchX => pictureSettingsActive &&
          !_stretchSuppressedForVertical
      ? videoStretchX.value
      : 1.0;
  double get effVideoStretchY => pictureSettingsActive &&
          !_stretchSuppressedForVertical
      ? videoStretchY.value
      : 1.0;
  double get effVideoOffsetY => pictureSettingsActive &&
          !_stretchSuppressedForVertical
      ? videoOffsetY.value
      : 0.0;

  /// 弹幕偏移全程生效，不受 PiP 门控。
  double get effDanmakuOffsetY => DanmakuOptions.danmakuOffsetY.value;

  late final RxBool continuePlayInBackground =
      Pref.continuePlayInBackground.obs;

  bool _autoPlay = false;

  // 记录历史记录
  int? _aid;
  String? _bvid;
  int? cid;
  int? _epid;
  int? _seasonId;
  int? _pgcType;
  VideoType _videoType = VideoType.ugc;
  int _heartDuration = 0;
  int? width;
  int? height;

  late final tryLook = !Accounts.get(AccountType.video).isLogin && Pref.p1080;

  late DataSource dataSource;

  Timer? _timer;

  Box setting = GStorage.setting;

  // final Durations durations;

  String get bvid => _bvid!;

  /// 视频播放速度
  double get playbackSpeed => _playbackSpeed.value;

  // 长按倍速
  double get longPressSpeed => _longPressSpeed.value;

  /// [videoPlayerController] instance of Player
  Player? get videoPlayerController => _videoPlayerController;

  /// [videoController] instance of Player
  VideoController? get videoController => _videoController;

  bool isMuted = false;

  /// 听视频
  late final RxBool onlyPlayAudio = false.obs;

  /// 镜像
  late final RxBool flipX = false.obs;

  late final RxBool flipY = false.obs;

  final RxBool isBuffering = true.obs;

  /// 全屏方向
  // ignore: unnecessary_getters_setters
  bool get isVertical => _isVertical;

  set isVertical(bool value) {
    _isVertical = value;
  }

  /// 弹幕开关
  late final RxBool enableShowDanmaku = Pref.enableShowDanmaku.obs;
  late final RxBool enableShowLiveDanmaku = Pref.enableShowLiveDanmaku.obs;
  RxBool get enableShowDanmakuAdaptive =>
      isLive ? enableShowLiveDanmaku : enableShowDanmaku;

  late final bool autoPiP = Pref.autoPiP;
  bool get isPipMode =>
      (Platform.isAndroid && AndroidHelper.isPipMode) ||
      (PlatformUtils.isDesktop && isDesktopPip);
  late bool isDesktopPip = false;
  late nativeapi.Rectangle _lastWindowBounds;
  static nativeapi.Rectangle? _lastPipBounds;

  nativeapi.Rectangle _adjustPipBounds(
    nativeapi.Rectangle lastRect,
    nativeapi.Size size,
    double aspectRatio,
  ) {
    final lastSize = lastRect.size;
    final lastOrientation = lastSize.orientation;
    final orientation = size.orientation;

    if (lastOrientation != orientation) {
      final double width, height;
      switch (orientation) {
        case .portrait:
          if (lastSize.width > size.height) {
            height = min(lastSize.width, _lastWindowBounds.size.height);
            width = height * aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
        case .landscape:
          if (lastSize.height > size.width) {
            width = lastSize.height;
            height = width / aspectRatio;
          } else {
            height = size.height;
            width = size.width;
          }
      }

      return _lastPipBounds = nativeapi.Rectangle(
        x: lastRect.x,
        y: lastRect.y,
        width: width,
        height: height,
      );
    }
    return _lastPipBounds = nativeapi.Rectangle(
      x: lastRect.x,
      y: lastRect.y,
      width: lastSize.width,
      height: lastSize.width / aspectRatio,
    );
  }

  bool updatePipBounds(Window window) {
    if (isDesktopPip) {
      _lastPipBounds = window.bounds;
      return true;
    }
    return false;
  }

  late final showWindowTitleBar = Pref.showWindowTitleBar;
  late final RxBool isAlwaysOnTop = false.obs;
  void setAlwaysOnTop(bool value, {Window? window}) {
    window ??= WindowController.instance.window;
    if (window == null) return;

    isAlwaysOnTop.value = value;
    window.isAlwaysOnTop = value;
  }

  void exitDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    isDesktopPip = false;
    isFullScreen.value = false;
    if (showWindowTitleBar) window.titleBarStyle = .normal;
    window
      ..minimumSize = DeviceUtils.desktopMinSize
      ..bounds = _lastWindowBounds
      ..aspectRatio = 0;
    setAlwaysOnTop(false, window: window);
  }

  void enterDesktopPip() {
    final window = WindowController.instance.window;
    if (window == null) return;

    if (isFullScreen.value) return;

    isDesktopPip = true;
    isFullScreen.value = true;

    _lastWindowBounds = window.bounds;

    if (showWindowTitleBar) window.titleBarStyle = .hidden;

    const shortSide = 280.0;
    const minShortSide = 160.0;
    final nativeapi.Size size;
    final nativeapi.Size minimumSize;
    final state = videoPlayerController!.state;
    int width = state.width;
    int height = state.height;
    if (width == 0) width = this.width ?? 16;
    if (height == 0) height = this.height ?? 9;
    final aspectRatio = width / height;
    if (height > width) {
      size = nativeapi.Size(width: shortSide, height: shortSide / aspectRatio);
      minimumSize = nativeapi.Size(
        width: minShortSide,
        height: minShortSide / aspectRatio,
      );
    } else {
      size = nativeapi.Size(width: shortSide * aspectRatio, height: shortSide);
      minimumSize = nativeapi.Size(
        width: minShortSide * aspectRatio,
        height: minShortSide,
      );
    }

    window.minimumSize = minimumSize;
    setAlwaysOnTop(true, window: window);
    if (_lastPipBounds != null) {
      window.bounds = _adjustPipBounds(_lastPipBounds!, size, aspectRatio);
    } else {
      window.contentSize = size;
    }
    window.aspectRatio = aspectRatio;
  }

  void toggleDesktopPip() {
    if (isDesktopPip) {
      exitDesktopPip();
    } else {
      enterDesktopPip();
    }
  }

  late bool _isAutoEnterPip = false;
  bool get isAutoEnterPip => _isAutoEnterPip;

  static bool get _isCurrVideoPage {
    final routing = Get.routing;
    if (routing.route is! GetPageRoute) {
      return false;
    }
    return _isVideoPage(routing.current);
  }

  static bool _isVideoPage(String routeName) {
    return routeName == '/videoV' || routeName == '/liveRoom';
  }

  void enterPip({bool autoEnter = false}) {
    if (videoPlayerController case NativePlayer(:final state)) {
      if (Platform.isIOS) {
        if (videoController?.id.value case final textureId?) {
          IOSPipHelper.enter(
            textureId,
            width: state.width == 0 ? width : state.width,
            height: state.height == 0 ? height : state.height,
            autoEnter: autoEnter,
            state: _iosPipState(state),
          );
        }
        return;
      }
      if (Platform.isAndroid && !autoEnter) {
        // Android 无 PiP 状态回调：手动进入先降档，退出靠生命周期/进度
        // 对账恢复（见 _syncAndroidPipHeatSaving）。autoEnter 只是武装
        // 自动进入，前台播放时不能降档。
        _androidPipEnterPendingSinceMs =
            DateTime.now().millisecondsSinceEpoch;
        _applyPipHeatSaving();
        if (!_pipHeatSavingApplied) {
          _androidPipEnterPendingSinceMs = 0;
        }
      }
      PageUtils.enterPip(
        autoEnter: autoEnter,
        width: state.width == 0 ? width : state.width,
        height: state.height == 0 ? height : state.height,
        isLive: isLive,
        isPlaying: playerStatus.isPlaying,
      );
    }
  }

  void _disableAutoEnterPip() {
    if (_isAutoEnterPip) {
      if (Platform.isIOS) {
        IOSPipHelper.disableAutoEnter();
      } else {
        PiliAndroidHelper.disableAutoEnterPip();
      }
    }
  }

  // PaJiPaJi 治发热：画中画降档省电。进 PiP 时 mpv vf 源降档（长边
  // 960）+ 停超分 shader + 停弹幕 Ticker，直播弹幕解析由
  // isPipHeatSaving 门控（dm_stream）；退出全部恢复。开关
  // Pref.pipDownscale 默认开。iOS 由 IOSPipHelper 的 onStateChanged
  // 驱动（armed 不触发）；Android 无回调，手动进入先降档、自动进入
  // 靠生命周期/进度对账 isPipMode。
  bool _pipHeatSavingApplied = false;
  String? _vfBeforePip;
  String? _lastPipVf; // 第十五批: vf 相同不重复下发, 防音频连带抖动
  bool _shaderSuspendedForPip = false;
  int _androidPipEnterPendingSinceMs = 0;
  int _lastAndroidPipSyncMs = 0;

  bool get isPipHeatSaving => _pipHeatSavingApplied;

  void onPipActiveChanged(bool active) {
    _pipOwnActive = active;
    _updatePipWindowActive();
    if (active) {
      _applyPipHeatSaving();
    } else {
      _restorePipHeatSaving();
    }
  }

  void _applyPipHeatSaving() {
    if (_pipHeatSavingApplied) return;
    final player = _videoPlayerController;
    if (player == null) return;
    // 降档关且非 iOS 自家 PiP 时无需动 vf/弹幕（Android 小窗靠
    // Transform 拉伸，整窗捕获）。
    if (!Pref.pipDownscale && !(Platform.isIOS && _pipOwnActive)) return;
    _pipHeatSavingApplied = true;
    DanmakuOptions.pipHeatActive = true;
    try {
      _vfBeforePip = player.getProperty('vf');
    } catch (_) {
      _vfBeforePip = null;
    }
    _applyPipVf();
    if (!Pref.pipDownscale) return;
    if (superResolutionType.value != SuperResolutionType.disable) {
      _shaderSuspendedForPip = true;
      // 直接清 glsl-shaders，不走 setShader(disable)：那会把用户存量
      // 超分档位改成关闭。退出时 setShader() 按当前档位恢复。
      unawaited(
        player
            .command(const ['change-list', 'glsl-shaders', 'clr', ''])
            .onError((_, _) {}),
      );
    }
    // 弹幕 Ticker 只在自家系统 PiP 停（弹幕本就不进 PiP 帧）；
    // LC 全局小窗整窗捕获、爸爸要看弹幕，不停弹幕，靠源降档
    // +停超分省电，弹幕量仍由爸爸的滑杆管。
    if (_pipOwnActive) {
      danmakuController?.pause();
    }
  }

  /// PaJiPaJi 第六批：PiP vf 合并计算。iOS 自家系统 PiP 只拷 mpv
  /// 视频帧，Flutter Transform 拉伸不进小窗，拉伸/上下移动必须在
  /// mpv 层做；与第一批降档（长边封顶 960）合并成一条 vf 防覆盖。
  /// 全局 PiP 捕获整窗，Transform 已生效，不走这里（_pipOwnActive
  /// 为假时拉伸因子取 1，只做降档）。
  void _applyPipVf() {
    final player = _videoPlayerController;
    if (player == null) return;
    try {
      final state = player.state;
      final w = state.width == 0 ? (width ?? 0) : state.width;
      final h = state.height == 0 ? (height ?? 0) : state.height;
      final ownIos = Platform.isIOS && _pipOwnActive;
      final sx = ownIos ? effVideoStretchX : 1.0;
      final sy = ownIos ? effVideoStretchY : 1.0;
      final offY = ownIos ? effVideoOffsetY : 0.0;
      if (w == 0 || h == 0) {
        // 尺寸未知按横屏兜底降档（原第一批行为）
        if (Pref.pipDownscale) {
          player.setProperty('vf', 'scale=w=960:h=-2');
        }
        return;
      }
      var outW = w * sx;
      var outH = h * sy;
      if (Pref.pipDownscale) {
        final longEdge = outW > outH ? outW : outH;
        if (longEdge > 960) {
          final k = 960 / longEdge;
          outW *= k;
          outH *= k;
        }
      }
      int even(double v) {
        final i = v.round();
        return i.isEven ? i : i + 1;
      }

      final ow = even(outW);
      final oh = even(outH);
      // 上下移动：面板 px 按逻辑屏高 844 比例换算到输出帧高
      var d = (offY * oh / 844).round();
      final maxD = (oh * 0.45).round();
      d = d.clamp(-maxD, maxD);
      if (d.isOdd) d += d > 0 ? 1 : -1;
      if (ow == w && oh == h && d == 0) {
        if (_lastPipVf != (_vfBeforePip ?? '')) {
          _lastPipVf = _vfBeforePip ?? '';
          player.setProperty('vf', _lastPipVf!);
        }
        return;
      }
      var vf = 'scale=w=$ow:h=$oh';
      if (d != 0) {
        // pad 出黑边再 crop 回原高，实现画面上下移
        vf += ',pad=w=iw:h=ih+${d.abs()}:x=0:y=${d > 0 ? d : 0}'
            ',crop=w=iw:h=ih-${d.abs()}:x=0:y=${d > 0 ? 0 : -d}';
      }
      if (_lastPipVf == vf) return;
      _lastPipVf = vf;
      player.setProperty('vf', vf);
      if (Pref.bgDebugLog) debugPrint('[PaJiPaJi-pip] vf=$vf');
    } catch (e) {
      // vf 不可用（如内置 libmpv 未编 lavfi scale）时不崩，靠设置开关
      // 关闭降档；退出时仍会清除 vf 恢复。
      if (kDebugMode) debugPrint('pip vf failed: $e');
    }
  }

  /// PiP 中改拉伸/移动即时重算 vf（面板预览或设置页改值）。
  void _refreshPipVf() {
    if (_pipHeatSavingApplied && Platform.isIOS && _pipOwnActive) {
      _applyPipVf();
    }
  }

  void _restorePipHeatSaving() {
    if (!_pipHeatSavingApplied) return;
    _pipHeatSavingApplied = false;
    DanmakuOptions.pipHeatActive = false;
    _lastPipVf = null;
    _androidPipEnterPendingSinceMs = 0;
    final player = _videoPlayerController;
    if (player != null) {
      try {
        player.setProperty('vf', _vfBeforePip ?? '');
      } catch (_) {}
      if (_shaderSuspendedForPip) {
        _shaderSuspendedForPip = false;
        unawaited(setShader().onError((_, _) {}));
      }
    } else {
      _shaderSuspendedForPip = false;
    }
    _vfBeforePip = null;
    if (playerStatus.isPlaying) {
      danmakuController?.resume();
    }
  }

  void _syncAndroidPipHeatSaving({bool force = false}) {
    if (!Platform.isAndroid) return;
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    if (!force && nowMs - _lastAndroidPipSyncMs < 500) return;
    _lastAndroidPipSyncMs = nowMs;
    if (AndroidHelper.isPipMode) {
      _androidPipEnterPendingSinceMs = 0;
      _applyPipHeatSaving();
    } else if (_pipHeatSavingApplied &&
        (_androidPipEnterPendingSinceMs == 0 ||
            nowMs - _androidPipEnterPendingSinceMs > 3000)) {
      // 已退出 PiP，或手动进入 3 秒仍未进 PiP（进入失败）时恢复。
      _restorePipHeatSaving();
    }
  }

  bool _bgShedApplied = false;

  void _bgLog(String msg) {
    if (Pref.bgDebugLog) debugPrint('[PaJiPaJi-bg] $msg');
  }

  /// PaJiPaJi 第三批后台强力减负：暂停切后台时释放可重建资源，
  /// 压低 LiveContainer 寄生进程内存足迹（jetsam 回收主因）。
  /// 播放中/PiP 不做，避免伤后台播放与小窗。
  void shedMemoryForBackground() {
    if (playerStatus.isPlaying || _pipHeatSavingApplied) return;
    _bgShedApplied = true;
    try {
      danmakuController?.clear();
    } catch (_) {}
    final player = _videoPlayerController;
    if (player != null) {
      try {
        // 丢弃 demuxer 已缓冲数据（暂停态回前台重新缓冲，进度存档兜底）
        unawaited(player.command(const ['drop-buffers']).onError((_, _) {}));
        player.setProperty('demuxer-max-bytes', '1048576');
        player.setProperty('demuxer-max-back-bytes', '0');
        player.setProperty('cache-secs', '2');
      } catch (_) {}
    }
    _bgLog(
      'shed applied playing=${playerStatus.isPlaying} '
      'keepAliveAudio=${Pref.bgKeepAliveAudio}',
    );
  }

  void restoreAfterBackground() {
    if (!_bgShedApplied) return;
    _bgShedApplied = false;
    final player = _videoPlayerController;
    if (player != null) {
      try {
        final buf = isLive ? Pref.initLiveBuffer() : Pref.initBuffer();
        buf.forEach(player.setProperty);
      } catch (_) {}
    }
    _bgLog('restored buffers');
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _bgLog('lifecycle $state playing=${playerStatus.isPlaying}');
    // PaJiPaJi 第五/六批联动 LiveContainer 全局 PiP：三路信号或门
    // （自家 PiP 回调/窗口尺寸/切后台）。全局小窗时 guest 仍前台，
    // 靠 didChangeMetrics 窗口尺寸命中；切后台播放中作兜底信号，
    // 回前台清后台信号（其余信号仍以各自状态为准）。
    if (state == AppLifecycleState.resumed) {
      // 第十一批：全局小窗可能 inactive 后 resumed，窗口仍小
      // 时保留后台信号，面积恢复全屏才清。
      didChangeMetrics();
      if (_pipAreaRatio > 0.93) {
        _pipBackground = false;
      }
      _pipOwnActive =
          (Platform.isIOS && IOSPipHelper.isActive) ||
          (Platform.isAndroid && AndroidHelper.isPipMode);
      didChangeMetrics();
    } else if (playerStatus.isPlaying) {
      _pipBackground = true;
    }
    _updatePipWindowActive();
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.detached) {
      shedMemoryForBackground();
    } else if (state == AppLifecycleState.resumed) {
      restoreAfterBackground();
    }
    if (!Platform.isAndroid) return;
    if (state == AppLifecycleState.resumed) {
      if (!AndroidHelper.isPipMode) {
        _restorePipHeatSaving();
      }
    } else {
      _syncAndroidPipHeatSaving(force: true);
    }
  }

  Map<String, Object> _iosPipState(PlayerState state, [Duration? position]) {
    return {
      'isPlaying': playerStatus.isPlaying,
      'isBuffering': isBuffering.value,
      'isLive': isLive,
      'position': (position ?? state.position).inMilliseconds,
      'duration': durationInMilliseconds,
      'speed': state.rate,
    };
  }

  void _updateIOSPip([Duration? position]) {
    if (Platform.isIOS && IOSPipHelper.needsUpdate) {
      if (_videoPlayerController case final player?) {
        IOSPipHelper.update(_iosPipState(player.state, position));
      }
    }
  }

  // 弹幕相关配置
  late final enableTapDm = PlatformUtils.isMobile && Pref.enableTapDm;
  late RuleFilter filters = Pref.danmakuFilterRule;
  // 关联弹幕控制器
  DanmakuController<DanmakuExtra>? danmakuController;
  bool showDanmaku = true;
  Set<int> dmState = <int>{};
  late final mergeDanmaku = Pref.mergeDanmaku;
  late final String midHash = getCrc32(
    ascii.encode(Accounts.main.mid.toString()),
    0,
  ).toRadixString(16);
  late final RxDouble danmakuOpacity = Pref.danmakuOpacity.obs;

  late List<double> speedList = Pref.speedList;
  late bool enableAutoLongPressSpeed = Pref.enableAutoLongPressSpeed;
  late final showControlDuration = Pref.enableLongShowControl
      ? const Duration(seconds: 30)
      : const Duration(seconds: 3);
  // 字幕
  late double subtitleFontScale = Pref.subtitleFontScale;
  late double subtitleFontScaleFS = Pref.subtitleFontScaleFS;
  late int subtitlePaddingH = Pref.subtitlePaddingH;
  int? tmpSubtitlePaddingB;
  late int subtitlePaddingB = Pref.subtitlePaddingB;
  late double subtitleBgOpacity = Pref.subtitleBgOpacity;
  final bool showVipDanmaku = Pref.showVipDanmaku; // loop unswitching
  late double subtitleStrokeWidth = Pref.subtitleStrokeWidth;
  late int subtitleFontWeight = Pref.subtitleFontWeight;

  // settings
  late final showFSActionItem = Pref.showFSActionItem;
  late final enableShrinkVideoSize = Pref.enableShrinkVideoSize;
  late final darkVideoPage = Pref.darkVideoPage;
  late final enableSlideVolumeBrightness = Pref.enableSlideVolumeBrightness;
  late final enableSlideFS = Pref.enableSlideFS;
  late final enableScrollVolume = Pref.enableScrollVolume;
  late final enableDragSubtitle = Pref.enableDragSubtitle;
  late final fastForBackwardInSeconds = Pref.fastForBackwardDuration;
  late final fastForBackwardDuration = Duration(
    seconds: fastForBackwardInSeconds,
  );

  late final horizontalSeasonPanel = Pref.horizontalSeasonPanel;
  late final preInitPlayer = Pref.preInitPlayer;
  late final showRelatedVideo = Pref.showRelatedVideo;
  late final showVideoReply = Pref.showVideoReply;
  late final showBangumiReply = Pref.showBangumiReply;
  late final reverseFromFirst = Pref.reverseFromFirst;
  late final horizontalPreview = Pref.horizontalPreview;
  late final showDmChart = Pref.showDmChart;
  late final showViewPoints = Pref.showViewPoints;
  late final showFsScreenshotBtn = Pref.showFsScreenshotBtn;
  late final showFsLockBtn = Pref.showFsLockBtn;
  late final keyboardControl = Pref.keyboardControl;
  late final uiScale = Pref.uiScale;

  late final bool autoEnterFullScreen = Pref.autoEnterFullScreen;
  late final bool autoExitFullscreen = Pref.autoExitFullscreen;
  late final bool autoPlayEnable = Pref.autoPlayEnable;
  late final bool enableVerticalExpand = Pref.enableVerticalExpand;
  late final bool pipNoDanmaku = Pref.pipNoDanmaku;

  late final bool tempPlayerConf = Pref.tempPlayerConf;

  late int? cacheVideoQa = PlatformUtils.isMobile || Platform.isLinux
      ? null
      : Pref.defaultVideoQa;
  late int cacheAudioQa = Pref.defaultAudioQa;
  bool enableHeart = true;
  late final String? hwdec = Pref.enableHA ? Pref.hardwareDecoding : null;

  late final progressType = Pref.btmProgressBehavior;
  late final enableQuickDouble = Pref.enableQuickDouble;
  late final fullScreenGestureReverse = Pref.fullScreenGestureReverse;

  late final isRelative = Pref.useRelativeSlide;
  late final offset = isRelative
      ? Pref.sliderDuration / 100
      : Pref.sliderDuration * 1000;

  num get sliderScale => isRelative ? durationInMilliseconds * offset : offset;

  // 播放顺序相关
  late PlayRepeat playRepeat = Pref.playRepeat;

  TextStyle get subTitleStyle => TextStyle(
    height: 1.5,
    fontSize:
        16 * (isFullScreen.value ? subtitleFontScaleFS : subtitleFontScale),
    letterSpacing: 0.1,
    wordSpacing: 0.1,
    color: Colors.white,
    fontWeight: FontWeight.values[subtitleFontWeight],
    backgroundColor: subtitleBgOpacity == 0
        ? null
        : Colors.black.withValues(alpha: subtitleBgOpacity),
  );

  late final Rx<SubtitleViewConfiguration> subtitleConfig = getSubConfig.obs;

  SubtitleViewConfiguration get getSubConfig {
    final subTitleStyle = this.subTitleStyle;
    return SubtitleViewConfiguration(
      style: subTitleStyle,
      strokeStyle: subtitleBgOpacity == 0
          ? subTitleStyle.copyWith(
              color: null,
              background: null,
              backgroundColor: null,
              foreground: Paint()
                ..color = Colors.black
                ..style = PaintingStyle.stroke
                ..strokeWidth = subtitleStrokeWidth,
            )
          : null,
      padding: EdgeInsets.only(
        left: subtitlePaddingH.toDouble(),
        right: subtitlePaddingH.toDouble(),
        bottom: subtitlePaddingB.toDouble(),
      ),
      textScaleFactor: 1,
    );
  }

  void updateSubtitleStyle() {
    subtitleConfig.value = getSubConfig;
  }

  void onUpdatePadding(EdgeInsets padding) {
    tmpSubtitlePaddingB = null;
    subtitlePaddingB = padding.bottom.round().clamp(0, 200);
    updateSubtitleStyle();
    putSubtitleSettings();
  }

  static PlPlayerController? get instance => _instance;

  static bool instanceExists() {
    return _instance != null;
  }

  static void setPlayCallBack(
    PlayCallback? playCallBack, {
    PlayOwner? playOwner,
  }) {
    _playCallBack = playCallBack;
    _playOwner = playOwner;
  }

  static PlayOwner? _playOwner;
  static PlayOwner? get playOwner => _playOwner;
  static PlayCallback? _playCallBack;

  static Future<void>? playIfExists() {
    return _playCallBack?.call();
  }

  // try to get PlayerStatus
  static PlayerStatus? getPlayerStatusIfExists() {
    return _instance?.playerStatus;
  }

  static Future<void>? pauseIfExists({
    bool notify = true,
    bool isInterrupt = false,
  }) {
    if (_instance?.playerStatus.isPlaying ?? false) {
      return _instance?.pause(notify: notify, isInterrupt: isInterrupt);
    }
    return null;
  }

  static Future<void>? seekToIfExists(Duration position) {
    return _instance?.seekTo(position);
  }

  static double? getVolumeIfExists() {
    return _instance?.volume.value;
  }

  static Future<void>? setVolumeIfExists(
    double volumeNew, {
    bool showIndicator = true,
  }) {
    return _instance?.setVolume(volumeNew, showIndicator: showIndicator);
  }

  Box video = GStorage.video;

  bool visible = true;

  DeviceOrientation? _orientation;
  late final checkIsAutoRotate = Platform.isAndroid && mode != .gravity;
  StreamSubscription<OrientationParams>? _orientationListener;

  void _stopOrientationListener() {
    _orientationListener?.cancel();
    _orientationListener = null;
  }

  void _onOrientationChanged(OrientationParams param) {
    _orientation = param.orientation;
    if (Platform.isIOS && !visible) return;
    if (controlsLock.value) return;
    final orientation = param.orientation;
    final isFullScreen = this.isFullScreen.value;
    if (checkIsAutoRotate &&
        param.isAutoRotate != true &&
        (!isFullScreen ||
            _isVertical ||
            orientation == .portraitUp ||
            orientation == .portraitDown)) {
      return;
    }
    switch (orientation) {
      case .portraitUp:
        if (!horizontalScreen && !_isVertical && isFullScreen) {
          if (!isManualFS) {
            triggerFullScreen(status: false, orientation: orientation);
          }
        } else {
          portraitUpMode();
        }
      case .portraitDown:
        if (!horizontalScreen) return;
        portraitDownMode();
      case .landscapeLeft:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeLeftMode();
        }
      case .landscapeRight:
        if (!horizontalScreen && !isFullScreen) {
          triggerFullScreen(orientation: orientation, isManualFS: false);
        } else {
          landscapeRightMode();
        }
    }
  }

  // 添加一个私有构造函数
  PlPlayerController._() {
    addObserverMobile(this);
    // 第六批：初始窗口尺寸判定（已在小窗内打开播放页时也命中）
    didChangeMetrics();
    // 第十一批：轮询兜底全局小窗判定
    if (PlatformUtils.isMobile) {
      _startPipPoll();
    }
    if (PlatformUtils.isMobile && !DeviceUtils.isChromeOS) {
      _orientationListener = NativeDeviceOrientationPlatform.instance
          .onOrientationChanged(
            checkIsAutoRotate: checkIsAutoRotate,
            angleDegrees: Platform.isAndroid ? Pref.angleDegrees : null,
          )
          .listen(_onOrientationChanged);
    }

    if (!Accounts.heartbeat.isLogin || Pref.historyPause) {
      enableHeart = false;
    }

    if (Platform.isAndroid && autoPiP) {
      if (DeviceUtils.sdkInt < 31) {
        final func = Runnable.implement($Runnable(run: _onUserLeaveHint));
        AndroidHelper$ToDart.onUserLeaveHint = func;
        func.release();
      } else {
        _isAutoEnterPip = true;
      }
    } else if (Platform.isIOS && autoPiP && IOSPipHelper.isAvailable) {
      _isAutoEnterPip = true;
    }
  }

  void _onUserLeaveHint() {
    if (playerStatus.isPlaying && _isCurrVideoPage) {
      enterPip();
    }
  }

  // 获取实例 传参
  static PlPlayerController getInstance({bool isLive = false}) {
    // 如果实例尚未创建，则创建一个新实例
    return (_instance ??= PlPlayerController._())
      ..isLive = isLive
      .._playerCount += 1;
  }

  bool _processing = false;
  bool get processing => _processing;

  // offline
  bool get isFileSource => dataSource is FileSource;

  // 初始化资源
  Future<void> setDataSource(
    DataSource dataSource, {
    bool isLive = false,
    bool autoplay = true,
    // 初始化播放位置
    Duration? seekTo,
    // 初始化播放速度
    double speed = 1.0,
    int? width,
    int? height,
    Duration? duration,
    // 方向
    bool? isVertical,
    // 记录历史记录
    int? aid,
    String? bvid,
    int? cid,
    int? epid,
    int? seasonId,
    int? pgcType,
    VideoType? videoType,
    VoidCallback? onInit,
    Volume? volume,
    bool autoFullScreenFlag = false,
    int? rotate,
  }) async {
    try {
      _processing = true;
      this.isLive = isLive;
      _videoType = videoType ?? VideoType.ugc;
      this.width = width;
      this.height = height;
      this.dataSource = dataSource;
      _cdnRotateIndex = 0;
      _autoPlay = autoplay;
      // 初始化数据加载状态
      dataStatus.value = DataStatus.loading;
      // 初始化全屏方向
      _isVertical = isVertical ?? false;
      _aid = aid;
      _bvid = bvid;
      this.cid = cid;
      currentCid.value = cid ?? 0;
      _epid = epid;
      _seasonId = seasonId;
      _pgcType = pgcType;

      if (showSeekPreview) {
        _clearPreview();
      }
      cancelLongPressTimer();
      if (_videoPlayerController != null &&
          _videoPlayerController!.state.playing) {
        await pause(notify: false);
      }

      if (_playerCount == 0) {
        return;
      }
      // 第十八批：开播前 CDN 探活竞速，谁先通谁播，
      // 不再串行撞死链等超时（5750 coso1 长时间失败实锤）。
      if (!isLive && dataSource is NetworkSource) {
        dataSource = await _probeRaceCdn(dataSource);
        this.dataSource = dataSource;
      }
      // 配置Player 音轨、字幕等等
      await _createVideoController(dataSource, seekTo, volume, rotate);

      if (_playerCount == 0) {
        _removeListeners();
        _videoPlayerController?.dispose();
        _videoPlayerController = null;
        _videoController = null;
        return;
      }

      // PaJiPaJi 切集重置：进度/时长/缓冲先归零再按新视频设置，
      // 避免上一视频 position/duration 串到新 cid（进度条不对）
      position.value = buffered.value = 0;
      updateDuration(duration ?? _videoPlayerController!.state.duration);
      position.value = buffered.value = seekTo?.inSeconds ?? 0;
      if (kDebugMode) {
        debugPrint(
          'PaJiPaJi switch bvid=$bvid cid=$cid seek=${seekTo?.inSeconds} '
          'duration=${duration?.inSeconds}',
        );
      }
      _scheduleBlackScreenHeal(cid);

      dataStatus.value = .loaded;

      if (autoFullScreenFlag && autoEnterFullScreen) {
        triggerFullScreen(status: true);
      }

      await _initializePlayer();
      onInit?.call();
    } catch (err, stackTrace) {
      dataStatus.value = DataStatus.error;
      if (kDebugMode) {
        debugPrint(stackTrace.toString());
        debugPrint('plPlayer err:  $err');
      }
    } finally {
      _processing = false;
    }
  }

  String? shadersDirPath;
  Future<String> get copyShadersToExternalDirectory async {
    if (shadersDirPath != null) {
      return shadersDirPath!;
    }

    return shadersDirPath = await AssetUtils.getOrCopy(
      'assets/shaders',
      Assets.mpvAnime4KShaders.followedBy(Assets.mpvAnime4KShadersLite),
      path.join(appSupportDirPath, 'anime_shaders'),
    );
  }

  late final isAnim = _pgcType == 1 || _pgcType == 4;
  late final Rx<SuperResolutionType> superResolutionType =
      (isAnim ? Pref.superResolutionType : SuperResolutionType.disable).obs;
  Future<void> setShader([SuperResolutionType? type, NativePlayer? pp]) async {
    if (type == null) {
      type = superResolutionType.value;
    } else {
      superResolutionType.value = type;
      if (isAnim && !tempPlayerConf) {
        setting.put(SettingBoxKey.superResolutionType, type.index);
      }
    }
    pp ??= _videoPlayerController!;
    switch (type) {
      case SuperResolutionType.disable:
        return pp.command(const ['change-list', 'glsl-shaders', 'clr', '']);
      case SuperResolutionType.efficiency:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShadersLite,
          ),
        ]);
      case SuperResolutionType.quality:
        return pp.command([
          'change-list',
          'glsl-shaders',
          'set',
          PathUtils.buildShadersAbsolutePath(
            await copyShadersToExternalDirectory,
            Assets.mpvAnime4KShaders,
          ),
        ]);
    }
  }

  Future<Player> _initPlayer() async {
    assert(_videoPlayerController == null);
    final opt = {
      'video-sync': Pref.videoSync,
      if (Platform.isAndroid) 'ao': Pref.audioOutput,
    };
    final autosync = Pref.autosync;
    if (autosync != '0') {
      opt['autosync'] = autosync;
    }

    final player = await Player.create(
      configuration: PlayerConfiguration(
        logLevel: kDebugMode ? .warn : .error,
        options: opt,
      ),
    );

    // >100% 的音量走 af 增益+限幅，避免直接放大 mpv volume 导致削波
    await setVolumeCapped(
      player,
      PlatformUtils.isMobile ? Pref.playerVolume / 100 : volume.value,
    );

    assert(_videoController == null);

    _videoController = await VideoController.create(
      player,
      configuration: VideoControllerConfiguration(
        enableHardwareAcceleration: hwdec != null,
        androidAttachSurfaceAfterVideoParameters: false,
        hwdec: hwdec,
      ),
    );

    if (Platform.isAndroid) {
      // Avoid sizing the surface using mpv's idle window between media loads.
      player.setProperty('force-window', 'no');
    }

    player.setMediaHeader(userAgent: BrowserUa.pc, referer: HttpString.baseUrl);
    // 十八批：network-timeout 除 extras 外再直设属性，防被覆盖
    try {
      player.setProperty('network-timeout', '6');
    } catch (_) {}

    _startListeners(player);

    return player;
  }

  late final buffer = Pref.initBuffer(_playbackSpeed.value);
  late final liveBuffer = Pref.initLiveBuffer();

  // 配置播放器
  Future<void> _createVideoController(
    DataSource dataSource,
    Duration? seekTo,
    Volume? volume,
    int? rotate,
  ) async {
    isBuffering.value = false;
    _heartDuration = 0;
    danmakuController?.clear();

    var player = _videoPlayerController;

    if (player == null) {
      player = await _initPlayer();
      if (_playerCount == 0) {
        _removeListeners();
        player.dispose();
        player = null;
        _videoController = null;
        return;
      }
      _videoPlayerController = player;
      if (isAnim &&
          superResolutionType.value != .disable &&
          !_pipHeatSavingApplied) {
        await setShader();
      }
    }

    final Map<String, String> extras = {
      if (dataSource is FileSource)
        'cache': 'no'
      else if (isLive)
        ...liveBuffer
      else
        ...buffer,
      'video-rotate': ?rotate?.toString(),
    };

    String video = dataSource.videoSource;
    if (dataSource.audioSource case final audio? when (audio.isNotEmpty)) {
      if (onlyPlayAudio.value) {
        video = audio;
      } else {
        // dely_open need provide length
        video =
            ('edl://'
            '!no_chapters;'
            // '!delay_open,media_type=video;'
            '%${isFileSource ? utf8.encode(video).length : video.length}%$video;'
            '!new_stream;!no_chapters;'
            // '!delay_open,media_type=audio;'
            '%${isFileSource ? utf8.encode(audio).length : audio.length}%$audio');
      }
      audioFilterExtras(volume, map: extras);
    }

    // PaJiPaJi: 切集清 PiP 降档 vf 残留（vf scale 残留会把新视频
    // 画面缩放没/黑屏而音频正常）；PiP 降档生效中则保留
    if (!_pipHeatSavingApplied) {
      try {
        player.setProperty('vf', '');
      } catch (_) {}
    }
    assert(!isLive || seekTo == null);
    await player.open(
      Media(
        video,
        start: seekTo,
        extras: extras.isEmpty ? null : extras,
      ),
      play: false,
    );
    _scheduleCdnWatchdog();
  }


  /// PaJiPaJi 第十六批：链接打开失败时轮换 CDN 域名重试。
  int _cdnRotateIndex = 0;
  // 第十七批：ali 垫底——它正是当前大面积超时的坏线路，
  // 轮换时先试 cos/hw 家族，最后才轮到它。
  static const _cdnRotateHosts = [
    'upos-sz-mirrorcos.bilivideo.com',
    'upos-sz-mirrorhw.bilivideo.com',
    'upos-sz-mirrorcoso1.bilivideo.com',
    'upos-sz-mirrorhwo1.bilivideo.com',
    'upos-sz-mirrorcosb.bilivideo.com',
    'upos-sz-mirrorhwb.bilivideo.com',
    'upos-sz-mirroralib.bilivideo.com',
    'upos-sz-mirroralio1.bilivideo.com',
    'upos-sz-mirrorali.bilivideo.com',
  ];

  Timer? _cdnWatchdogTimer;
  // 第十八批：开播序号。每次 open/轮换递增，playing 事件记下
  // 已播序号。十七批看门狗靠 isBuffering && buffered==0 判定，
  // 续播时 buffered 被设成进度秒数、连接阶段 isBuffering 又常
  // 为 false，实际几乎不触发——5750 仍长时间加载的真因之一。
  int _cdnOpenSeq = 0;
  int _cdnPlayedSeq = -1;
  DateTime? _cdnOpenAt;

  bool get _cdnNotYetPlaying => _cdnPlayedSeq != _cdnOpenSeq;

  static bool _cdnBlacklisted(String host) {
    final exp = Pref.cdnBlacklist[host];
    return exp != null && exp > DateTime.now().millisecondsSinceEpoch;
  }

  static void _blacklistCdn(String host) {
    if (host.isEmpty || host == 'unknown') return;
    final map = Pref.cdnBlacklist;
    map[host] =
        DateTime.now().add(const Duration(minutes: 10)).millisecondsSinceEpoch;
    // 顺手清过期项，防无限膨胀
    final now = DateTime.now().millisecondsSinceEpoch;
    map.removeWhere((_, exp) => exp <= now);
    Pref.cdnBlacklist = map;
  }

  /// 第十八批：开播前探活竞速。对候选域名并行发 Range 1 字节
  /// 请求（带播放同款 UA/Referer），谁先返回 200/206 谁播；
  /// 单探 2.5 秒超时，失败域名拉黑 10 分钟。全灭则保持原链
  /// 交给看门狗/轮换兜底。只探视频链，音频同域名跟随。
  Future<NetworkSource> _probeRaceCdn(NetworkSource source) async {
    final video = source.videoSource;
    if (!video.contains('/upgcxcode/')) return source;
    final currentHost = Uri.tryParse(video)?.host ?? '';
    final candidates = <String>[];
    void addHost(String? h) {
      if (h != null && h.isNotEmpty && !candidates.contains(h)) {
        candidates.add(h);
      }
    }

    addHost(Pref.lastGoodCdnHost);
    addHost(currentHost);
    for (final h in _cdnRotateHosts) {
      addHost(h);
    }
    var pool = candidates.where((h) => !_cdnBlacklisted(h)).toList();
    if (pool.isEmpty) pool = candidates;
    pool = pool.take(6).toList();
    PlayLog.log('开播探活 候选=$pool 原链=$currentHost');
    final sw = Stopwatch()..start();
    final clients = <HttpClient>[];
    try {
      // 等第一个探活成功的域名；全失败/超时才返回 null
      final completer = Completer<String?>();
      var pending = pool.length;
      Timer(const Duration(milliseconds: 2600), () {
        if (!completer.isCompleted) completer.complete(null);
      });
      for (final host in pool) {
        () async {
          final client = HttpClient()
            ..connectionTimeout = const Duration(milliseconds: 2500);
          clients.add(client);
          String? result;
          try {
            final req = await client
                .getUrl(Uri.parse(_rewriteCdnHost(video, host)))
                .timeout(const Duration(milliseconds: 2500));
            req.headers.set('User-Agent', BrowserUa.pc);
            req.headers.set('Referer', HttpString.baseUrl);
            req.headers.set('Range', 'bytes=0-0');
            final resp = await req.close().timeout(
              const Duration(milliseconds: 2500),
            );
            await resp.drain<void>().timeout(
              const Duration(milliseconds: 1000),
            );
            if (resp.statusCode == 200 || resp.statusCode == 206) {
              result = host;
              PlayLog.log('探活通 $host ${sw.elapsedMilliseconds}ms');
            } else {
              _blacklistCdn(host);
              PlayLog.log(
                '探活失败 $host HTTP${resp.statusCode} '
                '${sw.elapsedMilliseconds}ms 已拉黑',
              );
            }
          } catch (e) {
            _blacklistCdn(host);
            PlayLog.log(
              '探活失败 $host ${sw.elapsedMilliseconds}ms $e 已拉黑',
            );
          }
          pending--;
          if (result != null && !completer.isCompleted) {
            completer.complete(result);
          } else if (pending == 0 && !completer.isCompleted) {
            completer.complete(null);
          }
        }();
      }
      final winner = await completer.future;
      PlayLog.log(
        '探活选链 winner=$winner 总耗时${sw.elapsedMilliseconds}ms',
      );
      if (winner == null) return source;
      if (kDebugMode) {
        debugPrint(
          'PaJiPaJi cdn probe winner=$winner ${sw.elapsedMilliseconds}ms '
          'pool=$pool',
        );
      }
      if (winner == currentHost) return source;
      return NetworkSource(
        videoSource: _rewriteCdnHost(video, winner),
        audioSource: source.audioSource == null
            ? null
            : _rewriteCdnHost(source.audioSource!, winner),
      );
    } finally {
      for (final c in clients) {
        c.close(force: true);
      }
    }
  }

  /// 开播看门狗（十八批重写）：打开 5 秒仍未收到 playing，
  /// 不等 mpv 报错直接换线路；每次轮换重新计时，最多轮一圈。
  void _scheduleCdnWatchdog() {
    _cdnWatchdogTimer?.cancel();
    if (isLive || dataSource is! NetworkSource) return;
    _cdnOpenSeq++;
    final seq = _cdnOpenSeq;
    _cdnOpenAt = DateTime.now();
    final source = dataSource.videoSource;
    _cdnWatchdogTimer = Timer(const Duration(seconds: 5), () {
      if (isLive || dataSource is! NetworkSource) return;
      if (dataSource.videoSource != source || seq != _cdnOpenSeq) return;
      if (_cdnRotateIndex >= _cdnRotateHosts.length) return;
      if ((_autoPlay || playerStatus.isPlaying) && _cdnNotYetPlaying) {
        _blacklistCdn(_currentCdnHost);
        final waited = _cdnOpenAt == null
            ? 5
            : DateTime.now().difference(_cdnOpenAt!).inSeconds;
        SmartDialog.showToast(
          '视频链接打开失败（$_currentCdnHost），'
          '换线路重试中（第${_cdnRotateIndex + 1}次，已等${waited}秒）',
          displayTime: const Duration(milliseconds: 1500),
        );
        PlayLog.log(
          '看门狗换线路 host=$_currentCdnHost 第${_cdnRotateIndex + 1}次 '
          '已等${waited}秒',
        );
        refreshPlayer(rotateCdn: true);
      }
    });
  }

  String _rewriteCdnHost(String url, String host) {
    final uri = Uri.tryParse(url);
    if (uri == null || !uri.path.contains('/upgcxcode/')) return url;
    return uri.replace(host: host, port: 443).toString();
  }

  String get _currentCdnHost =>
      Uri.tryParse(dataSource.videoSource)?.host ?? 'unknown';

  Future<void>? refreshPlayer({bool rotateCdn = false}) {
    if (dataSource is FileSource) {
      return null;
    }
    if (_videoPlayerController case final ctr? when (ctr.current.isNotEmpty)) {
      final position = isLive ? null : ctr.state.position;
      if (rotateCdn && !isLive && dataSource is NetworkSource) {
        // 十八批：轮换跳过拉黑域名与当前域名
        var host = _cdnRotateHosts[_cdnRotateIndex % _cdnRotateHosts.length];
        var guard = 0;
        while ((_cdnBlacklisted(host) || host == _currentCdnHost) &&
            guard < _cdnRotateHosts.length) {
          _cdnRotateIndex++;
          guard++;
          host = _cdnRotateHosts[_cdnRotateIndex % _cdnRotateHosts.length];
        }
        _cdnRotateIndex++;
        final video = _rewriteCdnHost(dataSource.videoSource, host);
        final audio = dataSource.audioSource == null
            ? null
            : _rewriteCdnHost(dataSource.audioSource!, host);
        dataSource = NetworkSource(videoSource: video, audioSource: audio);
        String media = video;
        if (audio != null && audio.isNotEmpty) {
          media = onlyPlayAudio.value
              ? audio
              : ('edl://'
                    '!no_chapters;'
                    '%${video.length}%$video;'
                    '!new_stream;!no_chapters;'
                    '%${audio.length}%$audio');
        }
        final future = ctr.open(
          Media(media, start: position, extras: {...buffer}),
          play: true,
        );
        _scheduleCdnWatchdog();
        return future;
      }
      var media = ctr.current.last;
      if (!isLive) media = media.copyWith(start: position);
      return ctr.open(media, play: true);
    }
    return null;
  }

  Timer? _blackScreenHealTimer;
  int? _blackScreenHealedCid;

  /// PaJiPaJi 黑屏自愈：切集后音频在播但无视频帧（宽高为 0）超时，
  /// 清 vf + 按当前进度重载流一次；每 cid 只自愈一次防循环。
  void _scheduleBlackScreenHeal(int? forCid) {
    _blackScreenHealTimer?.cancel();
    if (isLive || forCid == null) return;
    _blackScreenHealTimer = Timer(const Duration(seconds: 4), () {
      final player = _videoPlayerController;
      if (player == null || cid != forCid) return;
      final state = player.state;
      if (kDebugMode) {
        debugPrint(
          'PaJiPaJi first-frame check cid=$forCid '
          'w=${state.width} h=${state.height} playing=${state.playing}',
        );
      }
      if (state.playing &&
          (state.width == 0 || state.height == 0) &&
          _blackScreenHealedCid != forCid) {
        _blackScreenHealedCid = forCid;
        try {
          player.setProperty('vf', '');
        } catch (_) {}
        refreshPlayer();
      }
    });
  }

  // 开始播放
  Future<void> _initializePlayer() async {
    if (_instance == null) return;
    // 设置倍速
    if (_videoPlayerController != null) {
      final speed = isLive ? 1.0 : playbackSpeed;
      if (_videoPlayerController!.state.rate != speed) {
        await setPlaybackSpeed(speed);
      }
    }
    _initVideoFit();

    // 自动播放
    if (_autoPlay) {
      playIfExists();
    }
  }

  List<StreamSubscription>? _subscriptions;
  final Set<ValueChanged<Duration>> _positionListeners = {};
  final Set<ValueChanged<PlayerStatus>> _statusListeners = {};

  Timer? _wakeLockTimer;

  void _startWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = Timer(
      const Duration(milliseconds: 500),
      _stopWakeLock,
    );
  }

  void _stopWakeLockTimer() {
    _wakeLockTimer?.cancel();
    _wakeLockTimer = null;
  }

  void _stopWakeLock() {
    WakelockPlus.disable();
    _updatePlaybackState(debugLabel: 'onVideoPaused');
  }

  void _updatePlaybackState({Duration? position, String? debugLabel}) {
    videoPlayerServiceHandler?.onUpdateState(
      playerStatus,
      isBuffering.value,
      isLive,
      position: position ?? _videoPlayerController!.state.position,
      speed: playbackSpeed,
      debugLabel: debugLabel,
    );
    _updateIOSPip(position);
  }

  /// 播放事件监听
  void _startListeners(NativePlayer player) {
    assert(_subscriptions == null);
    final stream = player.stream;
    _subscriptions = [
      /// playing
      stream.playing.listen((bool playing) {
        if (playing) {
          // 第十七批：记住成功开播的 CDN 域名，下次首选。
          if (!isLive && dataSource is NetworkSource) {
            Pref.lastGoodCdnHost = _currentCdnHost;
            _cdnPlayedSeq = _cdnOpenSeq;
            PlayLog.log(
              '开播成功 host=$_currentCdnHost '
              '换线路$_cdnRotateIndex次 '
              '耗时${_cdnOpenAt == null ? -1 : DateTime.now().difference(_cdnOpenAt!).inMilliseconds}ms',
            );
            final map = Pref.cdnBlacklist;
            if (map.remove(_currentCdnHost) != null) {
              Pref.cdnBlacklist = map;
            }
          }
          playerStatus = .playing;
          _stopWakeLockTimer();
          _updatePlaybackState();
          WakelockPlus.enable();

          if (_isAutoEnterPip) {
            if (_isCurrVideoPage) {
              enterPip(autoEnter: true);
            } else {
              _disableAutoEnterPip();
            }
          }
        } else {
          playerStatus = .paused;
          _startWakeLockTimer();
          _disableAutoEnterPip();
          _updateIOSPip();
        }

        for (final element in _statusListeners) {
          element(playing ? .playing : .paused);
        }

        final seconds = videoPlayerController!.state.position.inSeconds;
        if (seconds != 0) {
          makeHeartBeat(seconds, type: .status);
        }
      }),

      ///completed
      stream.completed.listen((bool completed) {
        if (completed) {
          playerStatus = .completed;
          _startWakeLockTimer();

          for (final element in _statusListeners) {
            element(.completed);
          }

          makeHeartBeat(-1, type: .completed);
        }
      }),

      /// position
      stream.position.listen((Duration position) {
        _syncAndroidPipHeatSaving();
        final posInSeconds = position.inSeconds;

        if (posInSeconds != this.position.value) {
          if (posInSeconds == 0 && playerStatus.isPlaying) {
            _updatePlaybackState(position: position);
          }

          this.position.value = posInSeconds;

          makeHeartBeat(posInSeconds);
        }

        for (final element in _positionListeners) {
          element(position);
        }
      }),
      stream.duration.listen((Duration duration) {
        updateDuration(duration);
        _updateIOSPip();
      }),
      stream.buffer.listen((Duration buffer) {
        buffered.value = buffer.inSeconds;
      }),
      stream.buffering.listen((bool buffering) {
        isBuffering.value = buffering;
        if (!playerStatus.isCompleted) {
          _stopWakeLockTimer();
          _updatePlaybackState();
        }
      }),
      if (kDebugMode)
        stream.log.listen(((PlayerLog log) {
          if (log.level == 'error' || log.level == 'fatal') {
            Utils.reportError(
              '${log.level}: ${log.prefix}: ${log.text}\n${player.state.playlist}',
              null,
            );
          } else {
            debugPrint(log.toString());
          }
        })),
      stream.error.listen((String event) {
        if (dataSource is FileSource &&
            event.startsWith("Failed to open file")) {
          return;
        }
        if (isLive) {
          if (event.startsWith('tcp: ffurl_read returned ') ||
              event.startsWith("Failed to open https://") ||
              event.startsWith("Can not open external file https://")) {
            Timer(const Duration(milliseconds: 3000), refreshPlayer);
          }
          return;
        }
        if (event.startsWith("Failed to open https://") ||
            event.startsWith("Can not open external file https://") ||
            //tcp: ffurl_read returned 0xdfb9b0bb
            //tcp: ffurl_read returned 0xffffff99
            event.startsWith('tcp: ffurl_read returned ')) {
          EasyThrottle.throttle(
            'controllerStream.error.listen',
            const Duration(milliseconds: 4000),
            () => Timer(const Duration(milliseconds: 500), () {
              // if (kDebugMode) {
              //   debugPrint("isBuffering.value: ${isBuffering.value}");
              // }
              // if (kDebugMode) {
              //   debugPrint("_buffered.value: ${_buffered.value}");
              // }
              if (_cdnNotYetPlaying) {
                _blacklistCdn(_currentCdnHost);
                final waited = _cdnOpenAt == null
                    ? 0
                    : DateTime.now().difference(_cdnOpenAt!).inSeconds;
                SmartDialog.showToast(
                  '视频链接打开失败（$_currentCdnHost），'
                  '换线路重试中（第${_cdnRotateIndex + 1}次，已等${waited}秒）',
                  displayTime: const Duration(milliseconds: 1500),
                );
                PlayLog.log(
                  '报错换线路 host=$_currentCdnHost '
                  '第${_cdnRotateIndex + 1}次 已等${waited}秒 err=$event',
                );
                refreshPlayer(rotateCdn: true);
              }
            }),
          );
        } else if (event.startsWith('Could not open codec')) {
          SmartDialog.showToast('无法加载解码器, $event，可能会切换至软解');
        } else if (!onlyPlayAudio.value) {
          if (event.startsWith("error running") ||
              event.startsWith("Failed to open .") ||
              event.startsWith("Cannot open") ||
              event.startsWith("Can not open")) {
            return;
          }
          if (!kDebugMode) {
            Utils.reportError('$event\n${player.state.playlist}');
          }
          // SmartDialog.showToast('视频加载错误, $event');
        }
      }),
    ];
  }

  /// 移除事件监听
  void _removeListeners() {
    _subscriptions?.forEach((e) => e.cancel());
    _subscriptions?.clear();
    _subscriptions = null;
  }

  /// 跳转至指定位置
  Future<void> seekTo(Duration position) async {
    if (_playerCount == 0) return;

    _heartDuration = position.inSeconds;

    danmakuController?.clear();
    try {
      // 第十五批: seek 音量下潜淡入, 防落点瞬态爆音/咔哒。
      // 目标音量与限幅路对账(Pref.playerVolume), 不写乱状态。
      final player = _videoPlayerController;
      final dip = PlatformUtils.isMobile && playerStatus.isPlaying;
      if (dip) {
        unawaited(setVolumeCapped(player, Pref.playerVolume / 500));
      }
      await player?.seek(position);
      if (dip) {
        unawaited(setVolumeCapped(player, Pref.playerVolume / 100));
      }
      _updateIOSPip(position);
    } catch (e) {
      if (kDebugMode) debugPrint('seek failed: $e');
    }
  }

  /// 设置倍速
  Future<void> setPlaybackSpeed(double speed) async {
    lastPlaybackSpeed = playbackSpeed;

    if (speed == _videoPlayerController?.state.rate) return;

    await _videoPlayerController?.setRate(speed);
    if (!isLive) _playbackSpeed.value = speed;
    _updatePlaybackState();
    if (danmakuController != null) {
      try {
        danmakuController?.updateOption(
          danmakuController!.option.copyWith(
            duration: DanmakuOptions.danmakuDuration / speed,
            staticDuration: DanmakuOptions.danmakuStaticDuration / speed,
          ),
        );
      } catch (_) {}
    }
  }

  /// 播放视频
  Future<void> play({bool repeat = false, bool hideControls = true}) async {
    if (_playerCount == 0) return;
    // 播放时自动隐藏控制条
    if (hideControls) controls = false;
    // repeat为true，将从头播放
    if (repeat) {
      await seekTo(Duration.zero);
    }

    // 第十五批: 先激活会话再出声, 防路由/采样率变动 pop 声
    audioSessionHandler?.setActive(true);
    await _videoPlayerController?.play();

    playerStatus = .playing;
  }

  /// 暂停播放
  Future<void> pause({bool notify = true, bool isInterrupt = false}) async {
    await _videoPlayerController?.pause();
    playerStatus = .paused;

    // 主动暂停时让出音频焦点；后台保活开关开时保持会话 active
    // （参照 BiliSail 暂停不释放焦点，系统按音频 App 对待不易回收；
    // 暂停无渲染不 duck 其他 App，其他 App 播放可正常打断）
    if (!isInterrupt && !Pref.bgKeepAliveAudio) {
      audioSessionHandler?.setActive(false);
    } else if (!isInterrupt && Pref.bgKeepAliveAudio) {
      // 第四批: mpv 原生层暂停/uninit 可能已 deactivate，暂停完成后重申
      unawaited(audioSessionHandler?.reassertKeepAlive());
    }
  }

  bool tripling = false;

  /// 隐藏控制条
  void hideTaskControls() {
    _timer?.cancel();
    _timer = Timer(showControlDuration, () {
      if (!isSeeking.value && !tripling && hoverDx == null) {
        controls = false;
      }
      _timer = null;
    });
  }

  void onSeekStart(int seekFrom) {
    seekPosition.value = seekFrom;
    isSeeking.value = true;
  }

  void onSeekEnd() {
    hidePreviewIfNeeded();
    hasToasted = false;
    isSeeking.value = false;
    hideTaskControls();
  }

  final RxBool volumeIndicator = false.obs;
  Timer? volumeTimer;
  bool volumeInterceptEventStream = false;

  final double maxVolume = PlatformUtils.isDesktop ? Pref.maxVolume : 1.0;
  Future<void> setVolume(double volume, {bool showIndicator = true}) async {
    if (this.volume.value != volume) {
      this.volume.value = volume;
      try {
        if (PlatformUtils.isDesktop) {
          await setVolumeCapped(_videoPlayerController, volume);
        } else {
          FlutterVolumeController.updateShowSystemUI(false);
          await FlutterVolumeController.setVolume(volume);
        }
      } catch (err) {
        if (kDebugMode) debugPrint(err.toString());
      }
    }
    if (showIndicator) {
      volumeIndicator.value = true;
    }
    volumeInterceptEventStream = true;
    volumeTimer?.cancel();
    volumeTimer = Timer(const Duration(milliseconds: 200), () {
      volumeIndicator.value = false;
      volumeInterceptEventStream = false;
      if (PlatformUtils.isDesktop) {
        setting.put(SettingBoxKey.desktopVolume, volume.toPrecision(3));
      }
    });
  }

  /// Toggle Change the videofit accordingly
  void toggleVideoFit(VideoFitType value) {
    _prefFit = videoFit.value = value;
    video.put(VideoBoxKey.cacheVideoFit, value.index);
  }

  /// 读取fit
  var _prefFit = VideoFitType.values[Pref.cacheVideoFit];
  void _initVideoFit() {
    if (_prefFit == .fill && _isVertical) {
      videoFit.value = .contain;
    } else {
      videoFit.value = _prefFit;
    }
  }

  /// 设置后台播放
  void setBackgroundPlay(bool val) {
    videoPlayerServiceHandler?.enableBackgroundPlay = val;
    if (!tempPlayerConf) {
      setting.put(SettingBoxKey.enableBackgroundPlay, val);
    }
  }

  set controls(bool visible) {
    showControls.value = visible;
    _timer?.cancel();
    if (visible) {
      hideTaskControls();
    }
  }

  Timer? longPressTimer;
  void cancelLongPressTimer() {
    longPressTimer?.cancel();
    longPressTimer = null;
  }

  /// 设置长按倍速状态 live模式下禁用
  Future<void> setLongPressStatus(bool val) async {
    if (isLive) {
      return;
    }
    if (controlsLock.value) {
      return;
    }
    if (longPressStatus.value == val) {
      return;
    }
    if (val) {
      if (playerStatus.isPlaying) {
        longPressStatus.value = val;
        HapticFeedback.lightImpact();
        await setPlaybackSpeed(
          enableAutoLongPressSpeed ? playbackSpeed * 2 : longPressSpeed,
        );
      }
    } else {
      // if (kDebugMode) debugPrint('$playbackSpeed');
      longPressStatus.value = val;
      await setPlaybackSpeed(lastPlaybackSpeed);
    }
  }

  bool get isCompleted =>
      videoPlayerController!.state.completed ||
      durationInMilliseconds - positionInMilliseconds <= 50;

  // 双击播放、暂停
  Future<void> onDoubleTapCenter() async {
    if (!isLive && isCompleted) {
      await videoPlayerController!.seek(Duration.zero);
      await videoPlayerController!.play();
    } else if (videoPlayerController!.state.playing) {
      await pause();
    } else {
      await play(hideControls: false);
    }
  }

  final RxBool mountSeekBackwardButton = false.obs;
  final RxBool mountSeekForwardButton = false.obs;

  void onDoubleTapSeekBackward() {
    mountSeekBackwardButton.value = true;
  }

  void onDoubleTapSeekForward() {
    mountSeekForwardButton.value = true;
  }

  void onForward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position + duration);
  }

  void onBackward(Duration duration) {
    onForwardBackward(videoPlayerController!.state.position - duration);
  }

  void multiBackwardStart([_]) {
    isSeeking.value = true;
    seekPosition.value = max(0, seekPosition.value - fastForBackwardInSeconds);
  }

  void multiBackwardEnd() {
    if (isSeeking.value) {
      isSeeking.value = false;
      onForwardBackward(Duration(seconds: seekPosition.value));
    } else {
      onBackward(fastForBackwardDuration);
    }
  }

  void onForwardBackward(Duration duration) {
    seekTo(
      duration.clamp(Duration.zero, videoPlayerController!.state.duration),
    ).whenComplete(play);
  }

  void doubleTapFuc(DoubleTapType type) {
    if (!enableQuickDouble) {
      onDoubleTapCenter();
      return;
    }
    switch (type) {
      case DoubleTapType.left:
        // 双击左边区域 👈
        onDoubleTapSeekBackward();
        break;
      case DoubleTapType.center:
        onDoubleTapCenter();
        break;
      case DoubleTapType.right:
        // 双击右边区域 👈
        onDoubleTapSeekForward();
        break;
    }
  }

  /// 关闭控制栏
  void onLockControl(bool val) {
    feedBack();
    controlsLock.value = val;
    if (!val && showControls.value) {
      showControls.refresh();
    }
    controls = !val;
  }

  void _setFullScreen(bool val) {
    isFullScreen.value = val;
    updateSubtitleStyle();
  }

  double screenRatio = 0.0;
  bool isManualFS = true;
  late final FullScreenMode mode = Pref.fullScreenMode;
  late final horizontalScreen = GlobalData().horizontalScreen;
  late final removeSafeArea = Pref.removeSafeArea;

  Future<void>? changeOrientation({
    required bool isVertical,
    DeviceOrientation? orientation,
  }) {
    if (orientation == null && (mode == .none || mode == .gravity)) {
      return null;
    }
    if (orientation == null &&
        (mode == .vertical ||
            (mode == .auto && isVertical) ||
            (mode == .ratio && (isVertical || screenRatio < kScreenRatio)))) {
      return portraitUpMode();
    } else {
      // https://github.com/flutter/flutter/issues/73651
      // https://github.com/flutter/flutter/issues/183708
      if (Platform.isAndroid) {
        if ((orientation ?? _orientation) == .landscapeRight) {
          return landscapeRightMode();
        } else {
          return landscapeLeftMode();
        }
      } else {
        if (orientation == .landscapeLeft) {
          return landscapeLeftMode();
        } else {
          return landscapeRightMode();
        }
      }
    }
  }

  // 全屏
  bool _fsProcessing = false;
  Future<void> triggerFullScreen({
    bool status = true,
    bool inAppFullScreen = false,
    DeviceOrientation? orientation,
    bool isManualFS = true,
  }) async {
    if (isDesktopPip) return;
    if (isFullScreen.value == status) return;

    if (_fsProcessing) return;
    _fsProcessing = true;
    this.isManualFS = isManualFS;
    try {
      if (status) {
        if (PlatformUtils.isMobile) {
          hideSystemBar();
          await changeOrientation(
            isVertical: isVertical,
            orientation: orientation,
          );
        } else {
          enterDesktopFullScreen(inAppFullScreen: inAppFullScreen);
        }
      } else {
        if (PlatformUtils.isMobile) {
          if (!removeSafeArea) {
            showSystemBar();
          }
          if (orientation == null && mode == .none) {
            return;
          }
          await resetScreenRotation();
        } else {
          exitDesktopFullScreen();
        }
      }
    } finally {
      _setFullScreen(status);
      _fsProcessing = false;
    }
  }

  void addPositionListener(ValueChanged<Duration> listener) {
    if (_playerCount == 0) return;
    _positionListeners.add(listener);
  }

  void removePositionListener(ValueChanged<Duration> listener) =>
      _positionListeners.remove(listener);

  void addStatusLister(ValueChanged<PlayerStatus> listener) {
    if (_playerCount == 0) return;
    _statusListeners.add(listener);
  }

  void removeStatusLister(ValueChanged<PlayerStatus> listener) =>
      _statusListeners.remove(listener);

  // 记录播放记录
  Future<void>? makeHeartBeat(
    int progress, {
    HeartBeatType type = .playing,
    bool isManual = false,
    dynamic aid,
    dynamic bvid,
    dynamic cid,
    dynamic epid,
    dynamic seasonId,
    dynamic pgcType,
    VideoType? videoType,
  }) {
    if (isLive ||
        !enableHeart ||
        progress == 0 ||
        (playerStatus.isPaused && !isManual)) {
      return null;
    }

    Future<void> send() {
      return VideoHttp.heartBeat(
        aid: aid ?? _aid,
        bvid: bvid ?? _bvid,
        cid: cid ?? this.cid,
        progress: progress,
        epid: epid ?? _epid,
        seasonId: seasonId ?? _seasonId,
        subType: pgcType ?? _pgcType,
        videoType: videoType ?? _videoType,
      );
    }

    switch (type) {
      case .playing:
        if (progress - _heartDuration >= 5) {
          _heartDuration = progress;
          return send();
        }
      case .status:
        if (progress - _heartDuration >= 2) {
          _heartDuration = progress;
          return send();
        }
      case .completed:
        if (playerStatus.isCompleted &&
            (durationInMilliseconds - positionInMilliseconds) <= 1000) {
          progress = -1;
        }
        return send();
    }
    return null;
  }

  void setPlayRepeat(PlayRepeat type) {
    playRepeat = type;
    if (!tempPlayerConf) video.put(VideoBoxKey.playRepeat, type.index);
  }

  void putSubtitleSettings() {
    setting.putAllNE({
      SettingBoxKey.subtitleFontScale: subtitleFontScale,
      SettingBoxKey.subtitleFontScaleFS: subtitleFontScaleFS,
      SettingBoxKey.subtitlePaddingH: subtitlePaddingH,
      SettingBoxKey.subtitlePaddingB: subtitlePaddingB,
      SettingBoxKey.subtitleBgOpacity: subtitleBgOpacity,
      SettingBoxKey.subtitleStrokeWidth: subtitleStrokeWidth,
      SettingBoxKey.subtitleFontWeight: subtitleFontWeight,
    });
  }

  bool _isCloseAll = false;
  bool get isCloseAll => _isCloseAll;

  Future<void>? resetScreenRotation() {
    if (horizontalScreen) {
      return fullMode();
    } else {
      return portraitUpMode();
    }
  }

  void onCloseAll() {
    _isCloseAll = true;
    if (PlatformUtils.isDesktop) exitDesktopFullScreen();
    // PaJiPaJi 第七批：返回主页前先清 SmartDialog 与残留 popup
    // 路由（弹层 barrier），防灰遮罩跟到主页/下个视频。
    if (SmartDialog.checkExist()) {
      SmartDialog.dismiss();
    }
    dispose();
    Get.until((route) => route.isFirst);
  }

  void dispose() {
    // 每次减1，最后销毁
    resetScreenRotation();
    cancelLongPressTimer();
    if (!_isCloseAll && _playerCount > 1) {
      _playerCount -= 1;
      _heartDuration = 0;
      return;
    }

    _playerCount = 0;
    if (removeSafeArea) {
      showSystemBar();
    }
    danmakuController = null;
    _stopOrientationListener();
    removeObserverMobile(this);
    _restorePipHeatSaving();
    _disableAutoEnterPip();
    setPlayCallBack(null);
    dmState.clear();
    if (showSeekPreview) {
      _clearPreview();
    }
    if (Platform.isAndroid) {
      AndroidHelper$ToDart.onUserLeaveHint = null;
    } else if (Platform.isIOS) {
      IOSPipHelper.dispose();
    }
    _timer?.cancel();
    _pipPollTimer?.cancel(); // 第十五批: 防僵尸轮询
    _manualDelayTimer?.cancel();
    // _position.close();
    // _playerEventSubs?.cancel();
    // _sliderPosition.close();
    // _sliderTempPosition.close();
    // _isSliderMoving.close();
    // _duration.close();
    // _buffered.close();
    // _showControls.close();
    // _controlsLock.close();

    // playerStatus.close();
    // dataStatus.close();

    if (PlatformUtils.isDesktop && isAlwaysOnTop.value) {
      WindowController.instance.window?.isAlwaysOnTop = false;
    }

    _removeListeners();
    _positionListeners.clear();
    _statusListeners.clear();
    _stopWakeLockTimer();
    WakelockPlus.disable();
    if (kDebugMode) {
      debugPrint('dispose player');
    }
    _videoPlayerController?.dispose();
    _videoPlayerController = null;
    _videoController = null;
    _instance = null;
    // 第十五批断链修复: 保活开时不抹 Now Playing(第四批保留逻辑
    // 此前被这里无条件 clear 否决, 回主页系统不再按音频App对待)
    if (!Pref.bgKeepAliveAudio) {
      videoPlayerServiceHandler?.clear();
    }
  }

  static void updatePlayCount() {
    if (_instance?._playerCount == 1) {
      _instance?.dispose();
    } else {
      _instance?._playerCount -= 1;
    }
  }

  void setContinuePlayInBackground() {
    continuePlayInBackground.toggle();
    if (!tempPlayerConf) {
      setting.put(
        SettingBoxKey.continuePlayInBackground,
        continuePlayInBackground.value,
      );
    }
  }

  late final Map<String, ui.Image?> previewCache = {};
  LoadingState<VideoShotData>? videoShot;
  double? hoverDx;
  late final RxBool showPreview = false.obs;
  late final showSeekPreview = Pref.showSeekPreview;
  late final previewIndex = RxnInt();

  void updatePreviewIndex(int seconds) {
    if (videoShot == null) {
      videoShot = LoadingState.loading();
      getVideoShot();
      return;
    }
    if (videoShot case Success(:final response)) {
      showPreview.value = true;
      final index = max(
        0,
        (response.index.where((item) => item <= seconds).length - 2),
      );
      if (previewIndex.value != index) {
        previewIndex.value = index;
      } else if (hoverDx != null) {
        previewIndex.refresh();
      }
    }
  }

  void hidePreviewIfNeeded() {
    if (showSeekPreview) {
      hidePreview();
    }
  }

  void hidePreview() {
    hoverDx = null;
    showPreview.value = false;
  }

  void _clearPreview() {
    hidePreview();
    previewIndex.value = null;
    videoShot = null;
    for (final i in previewCache.values) {
      i?.dispose();
    }
    previewCache.clear();
  }

  Future<void> getVideoShot() async {
    videoShot = await VideoHttp.videoshot(bvid: bvid, cid: cid!);
  }

  int _screenshotState = 0;
  Future<void> takeScreenshot() async {
    if (_screenshotState > 0) return;
    _screenshotState = 1;
    SmartDialog.showToast('截图中');
    final image = await videoPlayerController?.screenshot();
    if (image != null) {
      SmartDialog.showToast('点击弹窗或按 Enter 保存截图');
      await showDialog(
        context: Get.context!,
        requestFocus: true,
        builder: (context) {
          Future<void> save() async {
            if (_screenshotState > 1) return;
            _screenshotState = 2;
            final bytes = await image.toByteData(format: .png);
            if (bytes != null) {
              final time = DurationUtils.formatDuration(
                positionInMilliseconds / 1000,
              ).replaceAll(':', '-');
              ImageUtils.saveByteImg(
                bytes: bytes.buffer.asUint8List(),
                fileName: 'screenshot_${cid}_$time',
              );
            } else {
              SmartDialog.showToast('保存失败');
            }
            Get.back();
          }

          return Focus(
            autofocus: true,
            onKeyEvent: (node, event) {
              if (event is KeyDownEvent) {
                final key = event.logicalKey;
                if (key == .keyS || key == .enter || key == .numpadEnter) {
                  save();
                  return .handled;
                }
              }
              return .ignored;
            },
            child: GestureDetector(
              onTap: save,
              child: ScreenshotLayout(
                color: ColorScheme.of(context).onInverseSurface,
                child: RawImage(image: image),
              ),
            ),
          );
        },
      );
      image.dispose();
    } else {
      SmartDialog.showToast('截图失败');
    }
    _screenshotState = 0;
  }

  void onPopInvokedWithResult(bool didPop, Object? result) {
    if (didPop) {
      if (playerStatus.isPlaying) {
        pause();
      }

      setPlayCallBack(null);

      if (Platform.isAndroid && _playerCount <= 1) {
        _disableAutoEnterPip();
        if (!setSystemBrightness) {
          ScreenBrightnessPlatform.instance.resetApplicationScreenBrightness();
        }
      }

      return;
    }

    if (controlsLock.value) {
      onLockControl(false);
      return;
    }
    if (isDesktopPip) {
      exitDesktopPip();
      return;
    }
    if (isFullScreen.value) {
      triggerFullScreen(status: false);
      return;
    }
    Get.back();
  }
}
