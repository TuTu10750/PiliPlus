import 'package:PiliPlus/models/common/sponsor_block/segment_type.dart';
import 'package:PiliPlus/models/common/sponsor_block/skip_type.dart';
import 'package:PiliPlus/models_new/sponsor_block/segment_item.dart';
import 'package:PiliPlus/pages/sponsor_block/block_mixin.dart';
import 'package:PiliPlus/utils/storage_pref.dart';

class SegmentModel implements Comparable<SegmentModel> {
  SegmentModel({
    required this.uuid,
    required this.segmentType,
    required this.segment,
    required this.skipType,
  });
  final String uuid;
  final SegmentType segmentType;
  final (int, int) segment;
  final SkipType skipType;
  bool hasSkipped = false;
  // 第十五批: 撤销跳过后抑制 alwaysSkip 回跳, 离开片段清除
  bool undoSuppressed = false;

  factory SegmentModel.fromItemModel(
    SegmentItemModel model,
    BlockConfigMixin? config,
  ) {
    final segmentType = SegmentType.values.byName(model.category);
    final segment = (model.segment[0], model.segment[1]);
    SkipType skipType;
    if (config != null) {
      skipType = config.blockSettings[segmentType.index].second;
      if (skipType != SkipType.showOnly) {
        if (segment.isEq || segment.length < config.blockLimit) {
          skipType = SkipType.showOnly;
        }
      }
    } else {
      skipType = Pref.pgcSkipType;
    }
    // 第十五批护栏(以不误跳为先):
    // actionType 非 skip(mute/full/poi)一律仅显示, 惊吓片段本应
    // 只静音不能跳; 三连定义是简短提醒, 超20秒降手动; 片段超
    // 视频时长60%疑似标错降仅显示。
    final at = model.actionType;
    if (at != null && at.isNotEmpty && at != 'skip') {
      skipType = SkipType.showOnly;
    } else if (segmentType == SegmentType.interaction &&
        segment.length > 20000 &&
        (skipType == SkipType.skipOnce || skipType == SkipType.alwaysSkip)) {
      skipType = SkipType.skipManually;
    }
    final vd = model.videoDuration;
    if (vd != null && vd > 0 && segment.length > vd * 0.6) {
      skipType = SkipType.showOnly;
    }

    return SegmentModel(
      uuid: model.uuid,
      segmentType: segmentType,
      segment: segment,
      skipType: skipType,
    );
  }

  @override
  int compareTo(SegmentModel other) => segment.$1.compareTo(other.segment.$1);
}

extension IntRecordExt on (int, int) {
  bool get isEq => $1 == $2;
  int get length => $2 - $1;
  bool contains(num other) => $1 <= other && other < $2;
}
