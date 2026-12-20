import 'package:PiliPlus/models_new/download/bili_download_entry_info.dart';
import 'package:PiliPlus/models_new/video/video_detail/episode.dart';
import 'package:PiliPlus/models_new/video/video_detail/stat_detail.dart';
import 'package:PiliPlus/pages/common/common_intro_controller.dart';
import 'package:PiliPlus/pages/download/download/controller.dart';
import 'package:PiliPlus/plugin/pl_player/models/play_repeat.dart';
import 'package:PiliPlus/services/service_locator.dart';
import 'package:PiliPlus/utils/platform_utils.dart';
import 'package:PiliPlus/utils/scroll_offset_helper.dart';
import 'package:extended_nested_scroll_view/extended_nested_scroll_view.dart'
    show ExtendedNestedScrollController;
import 'package:flutter/foundation.dart' show kDebugMode;
import 'package:flutter/scheduler.dart' show SchedulerBinding;
import 'package:get/get.dart';

class LocalIntroController extends CommonIntroController {
  @override
  void queryVideoIntro() {}

  @override
  int get copyright => throw UnimplementedError();

  @override
  void actionLikeVideo() {}

  @override
  void actionShareVideo(context) {}

  @override
  void actionTriple() {}

  @override
  Future<void> actionFavVideo({bool isQuick = false}) async {}

  @override
  (Object, int) get getFavRidType => throw UnimplementedError();

  @override
  StatDetail? getStat() => null;

  @override
  bool get isShowOnlineTotal => false;

  @override
  void onChangeEpisode(BaseEpisodeItem episode) => throw UnimplementedError();

  @override
  bool get hasEpisodes => list.length > 1;

  @override
  void onInit() {
    super.onInit();
    videoDetail.value.title = videoDetailCtr.args['title'];
    final controller = Get.find<DownloadController>();
    list = RxList<BiliDownloadEntryInfo>(controller.episodes);
    final currCid = videoDetailCtr.cid.value;
    final index = list.indexWhere((e) => e.cid == currCid);
    this.index.value = index;
    if (PlatformUtils.isMobile) {
      onVideoDetailChange(list[index]);
    }
    if (index != 0) {
      SchedulerBinding.instance.addPostFrameCallback(jumpToCurr);
    }
  }

  final index = (-1).obs;
  late final RxList<BiliDownloadEntryInfo> list;

  // PaJiPaJi 随机连播队列（以下标为标识）
  final _shuffleQueue = ShuffleQueue<int>();

  @override
  bool nextPlay({bool manual = true}) {
    // PaJiPaJi 随机模式：按洗牌序取下一首；单集时重播（同列表循环）
    if (videoDetailCtr.plPlayerController.playRepeat == PlayRepeat.shuffle) {
      final nextIndex = _shuffleQueue.next(
        [for (int i = 0; i < list.length; i++) i],
        index.value,
      );
      if (nextIndex == null) {
        final playCtr = videoDetailCtr.plPlayerController;
        if (playCtr.videoPlayerController case final ctr?) {
          ctr.seek(Duration.zero).whenComplete(ctr.play);
        }
        return true;
      }
      playIndex(nextIndex);
      return true;
    }
    final next = index.value + 1;
    if (next < list.length) {
      playIndex(next);
      return true;
    } else {
      final playCtr = videoDetailCtr.plPlayerController;
      if (playCtr.playRepeat == .listCycle) {
        if (list.length == 1) {
          if (playCtr.videoPlayerController case final ctr?) {
            ctr.seek(Duration.zero).whenComplete(ctr.play);
          }
        } else {
          playIndex(0);
        }
        return true;
      }
    }
    return false;
  }

  @override
  bool prevPlay() {
    // PaJiPaJi 随机模式：沿洗牌序回退
    if (videoDetailCtr.plPlayerController.playRepeat == PlayRepeat.shuffle) {
      final prevIndex = _shuffleQueue.prev(
        [for (int i = 0; i < list.length; i++) i],
        index.value,
      );
      if (prevIndex == null) return false;
      playIndex(prevIndex);
      return true;
    }
    final prev = index.value - 1;
    if (prev >= 0) {
      playIndex(prev);
      return true;
    }
    return false;
  }

  void playIndex(
    int index, {
    BiliDownloadEntryInfo? entry,
  }) {
    entry ??= list[index];
    videoDetailCtr
      ..onReset()
      ..cover.value = entry.cover
      ..aid = entry.avid
      ..bvid = entry.bvid
      ..cid.value = entry.cid
      ..initFileSource(entry)
      ..initPlayerIfNeeded(false);
    videoDetail
      ..value.title = entry.showTitle
      ..refresh();
    this.index.value = index;
    if (PlatformUtils.isMobile) {
      onVideoDetailChange(entry);
    }
  }

  void onVideoDetailChange(BiliDownloadEntryInfo entry) {
    videoPlayerServiceHandler?.onVideoDetailChange(entry, entry.cid, heroTag);
  }

  void jumpToCurr([_]) {
    final (double offset, double remain) = calcFixedItemOffset(
      index: index.rawValue,
      itemCount: list.length,
    );
    try {
      final state = videoDetailCtr.scrollKey.currentState;
      final introScrollCtr = videoDetailCtr.introScrollCtr;
      if (introScrollCtr != null && introScrollCtr.hasClients) {
        final position = introScrollCtr.positions.last;
        final adjustOffset = adjustScrollOffset(
          offset: offset,
          remain: remain,
          viewportDimension: position.viewportDimension,
        );
        position.jumpTo(adjustOffset);
      } else if (state != null && state.mounted) {
        final position =
            (state.innerController as ExtendedNestedScrollController)
                .nestedPositions
                .first;
        final adjustOffset = adjustScrollOffset(
          offset: offset,
          remain: remain,
          viewportDimension: position.viewportDimension,
        );
        position.localJumpTo(adjustOffset);
      }
    } catch (_) {
      if (kDebugMode) rethrow;
    }
  }
}
