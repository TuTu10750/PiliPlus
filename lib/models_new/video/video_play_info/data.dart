import 'package:PiliPlus/models_new/video/video_play_info/interaction.dart';
import 'package:PiliPlus/models_new/video/video_play_info/subtitle_info.dart';
import 'package:PiliPlus/models_new/video/video_play_info/view_point.dart';

class PlayInfoData {
  int? lastPlayCid;
  SubtitleInfo? subtitle;
  List<ViewPoint>? viewPoints;
  Interaction? interaction;

  /// PaJiPaJi 第十三批: 智能防挡弹幕蒙版地址，无蒙版视频为 null
  String? dmMaskUrl;
  int? dmMaskFps;

  PlayInfoData({
    this.lastPlayCid,
    this.subtitle,
    this.viewPoints,
    this.interaction,
    this.dmMaskUrl,
    this.dmMaskFps,
  });

  factory PlayInfoData.fromJson(Map<String, dynamic> json) => PlayInfoData(
    dmMaskUrl: (json['dm_mask'] as Map?)?['mask_url'] as String?,
    dmMaskFps: (json['dm_mask'] as Map?)?['fps'] as int?,
    lastPlayCid: json['last_play_cid'] as int?,
    subtitle: json['subtitle'] == null
        ? null
        : SubtitleInfo.fromJson(json['subtitle'] as Map<String, dynamic>),
    viewPoints: (json['view_points'] as List?)
        ?.map((e) => ViewPoint.fromJson(e))
        .toList(),
    interaction: json["interaction"] == null
        ? null
        : Interaction.fromJson(json["interaction"]),
  );
}
