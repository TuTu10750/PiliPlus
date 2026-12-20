import 'package:PiliPlus/models/common/video/video_type.dart';
import 'package:PiliPlus/utils/page_utils.dart';
import 'package:PiliPlus/utils/storage.dart';
import 'package:PiliPlus/utils/storage_key.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

/// PaJiPaJi: 后台被杀无感恢复。
/// LiveContainer 访客 App 是寄生进程，暂停切后台时 iOS 可随时杀掉，
/// PaJiPaJi 侧无法保证进程不死；这里做的是状态存档 + 冷启动恢复，
/// 回到原视频原进度（暂停态，不自动出声），治「无感」不治「不死」。
abstract final class PlaySession {
  static int _lastSaveMs = 0;

  static void saveVideo({
    required String? bvid,
    required int cid,
    required int progressMs,
    int? seasonId,
    int? epId,
    int? pgcType,
    String? cover,
    bool force = false,
  }) {
    if (bvid == null || cid <= 0) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!force && now - _lastSaveMs < 5000) return;
    _lastSaveMs = now;
    GStorage.setting.put(SettingBoxKey.lastPlaySession, {
      'type': 'video',
      'bvid': bvid,
      'cid': cid,
      'progress': progressMs,
      'seasonId': seasonId,
      'epId': epId,
      'pgcType': pgcType,
      'cover': cover,
      'ts': now,
    });
  }

  static void saveLive({required int roomId}) {
    if (roomId <= 0) return;
    GStorage.setting.put(SettingBoxKey.lastPlaySession, {
      'type': 'live',
      'roomId': roomId,
      'ts': DateTime.now().millisecondsSinceEpoch,
    });
  }

  static void clear() {
    GStorage.setting.delete(SettingBoxKey.lastPlaySession);
  }

  /// 冷启动恢复：有 24 小时内存档且开关开时跳回原页，存档消费后清除。
  /// 恢复失败兜底留在首页，不崩。
  static void restoreIfNeeded() {
    try {
      if (!Pref.restoreLastPlay) return;
      final session = Pref.lastPlaySession;
      if (session == null) return;
      final ts = session['ts'] as int? ?? 0;
      final age = DateTime.now().millisecondsSinceEpoch - ts;
      clear();
      if (age < 0 || age > const Duration(hours: 24).inMilliseconds) return;
      switch (session['type']) {
        case 'video':
          final bvid = session['bvid'] as String?;
          final cid = session['cid'] as int?;
          if (bvid == null || cid == null) return;
          PageUtils.toVideoPage(
            videoType: (session['epId'] != null || session['seasonId'] != null)
                ? VideoType.pgc
                : VideoType.ugc,
            bvid: bvid,
            cid: cid,
            seasonId: session['seasonId'] as int?,
            epId: session['epId'] as int?,
            pgcType: session['pgcType'] as int?,
            cover: session['cover'] as String?,
            progress: session['progress'] as int?,
            extraArguments: const {'pajipajiRestore': true},
          );
        case 'live':
          final roomId = session['roomId'] as int?;
          if (roomId != null) PageUtils.toLiveRoom(roomId);
      }
    } catch (_) {
      // 恢复失败留在首页
    }
  }
}
