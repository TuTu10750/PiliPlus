import 'package:PiliPlus/utils/extension/box_ext.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:canvas_danmaku/canvas_danmaku.dart';
import 'package:flutter/foundation.dart' show ValueNotifier;

abstract final class DanmakuOptions {
  static final Set<int> blockTypes = Pref.danmakuBlockType;
  static bool blockColorful = blockTypes.contains(6);

  static int danmakuWeight = Pref.danmakuWeight;
  static double danmakuFontScaleFS = Pref.danmakuFontScaleFS;
  static double danmakuFontScale = Pref.danmakuFontScale;
  static int danmakuFontWeight = Pref.danmakuFontWeight;
  static double danmakuShowArea = Pref.danmakuShowArea;
  static double danmakuDuration = Pref.danmakuDuration;
  static double danmakuStaticDuration = Pref.danmakuStaticDuration;
  static double danmakuStrokeWidth = Pref.danmakuStrokeWidth;
  static bool danmakuFixedV = Pref.danmakuFixedV;
  static bool danmakuStatic2Scroll = Pref.danmakuStatic2Scroll;
  static bool danmakuMassiveMode = Pref.danmakuMassiveMode;
  static double danmakuLineHeight = Pref.danmakuLineHeight;

  /// PaJiPaJi: 弹幕整体上下偏移 px（负上移/正下移），ValueNotifier 供弹幕层实时跟随
  static final ValueNotifier<double> danmakuOffsetY = ValueNotifier(
    Pref.danmakuOffsetY,
  );

  /// PaJiPaJi: 同屏弹幕上限，0 = 不限（默认保持现状）
  static int danmakuMaxCount = Pref.danmakuMaxCount;

  /// PaJiPaJi 第十三批: 智能防挡弹幕开关，ValueNotifier 供弹幕层实时跟随
  static final ValueNotifier<bool> danmakuMask = ValueNotifier(
    Pref.danmakuMask,
  );

  static final List<int> _feedTimestamps = [];

  /// 第十五批: 小窗低功耗档激活标记(控制器置位), 小窗弹幕封顶80
  static bool pipHeatActive = false;

  /// PaJiPaJi 弹幕量闸门：同屏上限 + 每秒喂入上限（上限/6，参照 BiliSail 120/20）。
  /// 同屏数按弹幕时长窗口估算（canvas_danmaku 无同屏计数 API）。
  /// 返回 false 时调用方丢弃该条弹幕（直播聊天列表不受影响）。
  static bool allowDanmaku() {
    var max = danmakuMaxCount;
    // 第十二批前台低温档：低温观看开时弹幕同屏封顶 150
    // （不限流时热门视频弹幕绘制是前台发热次要项）；爸爸滑杆
    // 设更小值仍按滑杆，关低温观看恢复不限/原值。
    // 第十五批: 低温封顶150->120(BiliSail参考值); 小窗再收至80
    final cap = pipHeatActive ? 80 : 120;
    if (Pref.lowTempWatch && (max <= 0 || max > cap)) {
      max = cap;
    } else if (pipHeatActive && (max <= 0 || max > 80)) {
      max = 80;
    }
    if (max <= 0) return true;
    final now = DateTime.now().millisecondsSinceEpoch;
    final windowMs = (danmakuDuration * 1000).round().clamp(1000, 30000);
    _feedTimestamps.removeWhere((t) => now - t > windowMs);
    final perSecond = (max / 6).ceil().clamp(1, 100);
    final lastSecond = _feedTimestamps.where((t) => now - t < 1000).length;
    if (lastSecond >= perSecond) return false;
    if (_feedTimestamps.length >= max) return false;
    _feedTimestamps.add(now);
    return true;
  }

  static bool get sameFontScale => danmakuFontScale == danmakuFontScaleFS;

  static DanmakuOption get({
    required bool notFullscreen,
    double speed = 1.0,
  }) {
    return DanmakuOption(
      fontSize: 15 * (notFullscreen ? danmakuFontScale : danmakuFontScaleFS),
      fontWeight: danmakuFontWeight,
      area: danmakuShowArea,
      duration: danmakuDuration / speed,
      staticDuration: danmakuStaticDuration / speed,
      hideBottom: blockTypes.contains(4),
      hideScroll: blockTypes.contains(2),
      hideTop: blockTypes.contains(5),
      hideSpecial: blockTypes.contains(7),
      strokeWidth: danmakuStrokeWidth,
      scrollFixedVelocity: danmakuFixedV,
      massiveMode: danmakuMassiveMode,
      static2Scroll: danmakuStatic2Scroll,
      safeArea: true,
      lineHeight: danmakuLineHeight,
    );
  }

  static Future<void>? save(double danmakuOpacity) {
    return GStorage.setting.putAllNE({
      SettingBoxKey.danmakuBlockType: blockTypes.toList(),
      SettingBoxKey.danmakuShowArea: danmakuShowArea,
      SettingBoxKey.danmakuFontScale: danmakuFontScale,
      SettingBoxKey.danmakuFontScaleFS: danmakuFontScaleFS,
      SettingBoxKey.danmakuDuration: danmakuDuration,
      SettingBoxKey.danmakuStaticDuration: danmakuStaticDuration,
      SettingBoxKey.danmakuStrokeWidth: danmakuStrokeWidth,
      SettingBoxKey.danmakuFontWeight: danmakuFontWeight,
      SettingBoxKey.danmakuLineHeight: danmakuLineHeight,
      SettingBoxKey.danmakuMassiveMode: danmakuMassiveMode,
      SettingBoxKey.danmakuStatic2Scroll: danmakuStatic2Scroll,
      SettingBoxKey.danmakuFixedV: danmakuFixedV,
      SettingBoxKey.danmakuWeight: danmakuWeight,
      SettingBoxKey.danmakuOpacity: danmakuOpacity,
      SettingBoxKey.danmakuOffsetY: danmakuOffsetY.value,
      SettingBoxKey.danmakuMaxCount: danmakuMaxCount,
    });
  }
}
