import 'dart:io' show File;

import 'package:PiliPlus/utils/path_utils.dart';
import 'package:PiliPlus/utils/share_utils.dart';
import 'package:PiliPlus/utils/utils.dart';
import 'package:flutter_smart_dialog/flutter_smart_dialog.dart';
import 'package:path/path.dart' as path;

/// PaJiPaJi 第十八批：播放诊断日志。记录每次开播的候选域名、
/// 探活耗时/结果、选链、换线路次数与耗时、最终开播耗时，
/// 存沙盒文件，设置→播放→导出播放日志可分享/复制发回定层。
/// 上限 256KB，超了截尾保留后一半，不刷屏不膨胀。
abstract final class PlayLog {
  static const _maxBytes = 256 * 1024;

  static File get file =>
      File(path.join(appSupportDirPath, 'pajipaji-play.log'));

  static void log(String msg) {
    try {
      final now = DateTime.now();
      final ts =
          '${now.month}-${now.day} '
          '${now.hour.toString().padLeft(2, '0')}:'
          '${now.minute.toString().padLeft(2, '0')}:'
          '${now.second.toString().padLeft(2, '0')}';
      final f = file;
      f.writeAsStringSync('[$ts] $msg\n', mode: .append, flush: false);
      if (f.lengthSync() > _maxBytes) {
        final content = f.readAsStringSync();
        f.writeAsStringSync(content.substring(content.length ~/ 2));
      }
    } catch (_) {}
  }

  static Future<void> export() async {
    try {
      final f = file;
      if (!f.existsSync() || f.lengthSync() == 0) {
        SmartDialog.showToast('暂无播放日志，先播几个视频再导出');
        return;
      }
      final text = f.readAsStringSync();
      // 先复制一份兜底，再弹分享面板
      await Utils.copyText(text, needToast: false);
      SmartDialog.showToast('播放日志已复制，可直接粘贴发送');
      await ShareUtils.shareText(text);
    } catch (e) {
      SmartDialog.showToast('导出失败：$e');
    }
  }
}
