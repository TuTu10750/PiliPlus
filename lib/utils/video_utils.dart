import 'package:PiliPlus/common/constants.dart';
import 'package:PiliPlus/http/browser_ua.dart';
import 'package:PiliPlus/http/constants.dart';
import 'package:PiliPlus/models/common/video/base_quality.dart';
import 'package:PiliPlus/models/common/video/cdn_type.dart';
import 'package:PiliPlus/models/common/video/video_decode_type.dart';
import 'package:PiliPlus/models/video/play/url.dart'
    show AudioItem, VideoItem, FormatItem;
import 'package:PiliPlus/models_new/live/live_room_play_info/codec.dart';
import 'package:PiliPlus/utils/extension/iterable_ext.dart';
import 'package:PiliPlus/utils/storage_pref.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;

(String userAgent, String? referer) playerHeaders(bool grpc) {
  if (grpc) return const (Constants.userAgentApp, null);
  return const (BrowserUa.pc, HttpString.baseUrl);
}

abstract final class VideoUtils {
  static CDNService cdnService = Pref.defaultCDNService;
  static String? liveCdnUrl = Pref.liveCdnUrl;
  static bool disableAudioCDN = Pref.disableAudioCDN;

  static const _proxyTf = 'proxy-tf-all-ws.bilivideo.com';

  static final _mirrorRegex = RegExp(
    r'^https?://(?:upos-\w+-(?!302)\w+|(?:upos|proxy)-tf-[^/]+)\.(?:bilivideo|akamaized)\.(?:com|net)/upgcxcode',
  );

  static final _mCdnTfRegex = RegExp(
    r'^https?://(?:(?:(?:\d{1,3}\.){3}\d{1,3}|[^/]+\.mcdn\.bilivideo\.(?:com|cn|net))(?:\:\d{1,5})?/v\d/resource)',
  );

  static String getCdnUrl(
    Iterable<String> urls, {
    CDNService? defaultCDNService,
    bool isAudio = false,
  }) {
    defaultCDNService ??= cdnService;

    // PaJiPaJi 第十六批：backup_url 常带 :4483 等非标准端口，
    // 该端口在部分网络下连接超时（上游 #3769 实锤），有无端口
    // 候选时先剔除带端口的，避免选到死链。
    final urlList = urls.toList();
    bool hasOddPort(String u) {
      final p = Uri.tryParse(u)?.port ?? 0;
      return p != 0 && p != 443 && p != 80;
    }

    if (urlList.any((u) => !hasOddPort(u))) {
      urls = urlList.where((u) => !hasOddPort(u));
    }

    if (defaultCDNService == CDNService.baseUrl) {
      return urls.first;
    }

    if (defaultCDNService == CDNService.akamai &&
        !(isAudio && disableAudioCDN)) {
      // Akamai URLs have their own signature (e.g. hdnts). Replacing another
      // CDN's host preserves the wrong signature and results in HTTP 403.
      // Keep the API-provided URL intact, including its encoded query string.
      return urls.firstWhere(
        (url) => Uri.tryParse(url)?.host == CDNService.akamai.host,
        orElse: () => urls.first,
      );
    }

    String? mcdnTf;
    String? mcdnUpgcxcode;

    // PaJiPaJi 第十七批：备用URL（默认）不再原样取第一条。
    // 接口给的第一条常是 mirrorali，12-25 起该线路大面积连接
    // 超时（上游 #3769），5748 真机大部分视频先长时间加载、
    // 失败换线路才播。候选按域名优先级选：上次成功开播的
    // 域名最优先，其次 cos/hw 等，ali 家族垫底；只有 ali
    // 候选时改写到上次成功域名（无记录用 cos，签名不绑域名，
    // 第十六批轮换同路已真机验证能播）。
    final backupMode =
        defaultCDNService == CDNService.backupUrl ||
        (isAudio && disableAudioCDN);
    if (backupMode) {
      final mirrors = <String>[];
      for (final url in urls) {
        if (_mirrorRegex.hasMatch(url) &&
            Uri.parse(url).queryParameters['os'] != 'mcdn') {
          mirrors.add(url);
        }
      }
      if (mirrors.isNotEmpty) {
        const priority = [
          'upos-sz-mirrorcos.bilivideo.com',
          'upos-sz-mirrorhw.bilivideo.com',
          'upos-sz-mirrorcosb.bilivideo.com',
          'upos-sz-mirrorhwb.bilivideo.com',
          'upos-sz-mirroralib.bilivideo.com',
          'upos-sz-mirrorali.bilivideo.com',
        ];
        final good = Pref.lastGoodCdnHost;
        int rank(String url) {
          final host = Uri.tryParse(url)?.host ?? '';
          if (host == good) return -1;
          final i = priority.indexOf(host);
          return i < 0 ? priority.length : i;
        }

        mirrors.sort((a, b) => rank(a).compareTo(rank(b)));
        final best = mirrors.first;
        final bestHost = Uri.tryParse(best)?.host ?? '';
        final aliFamily = bestHost.contains('mirrorali') &&
            !bestHost.contains('mirroralib');
        if (aliFamily) {
          final target = (good != null && !good.contains('mirrorali'))
              ? good
              : CDNService.cos.host!;
          return Uri.parse(best)
              .replace(host: target, port: 443)
              .toString();
        }
        return best;
      }
    }

    String last = '';
    for (final url in urls) {
      last = url;
      if (_mirrorRegex.hasMatch(url)) {
        final uri = Uri.parse(url);
        if (uri.queryParameters['os'] == 'mcdn') {
          // upos-sz-mirrorcoso1.bilivideo.com os=mcdn
          mcdnUpgcxcode = url;
        } else {
          return uri.replace(host: defaultCDNService.host).toString();
        }
      }

      if (_mCdnTfRegex.hasMatch(url)) {
        mcdnTf = url;
        continue;
      }

      // upos-\w*-302.* & bcache & mcdn host but upgcxcode path
      if (url.contains('/upgcxcode/')) {
        mcdnUpgcxcode = url;
        continue;
      }

      // may be deprecated
      if (url.contains('szbdyd.com')) {
        final uri = Uri.parse(url);
        final hostname =
            uri.queryParameters['xy_usource'] ?? defaultCDNService.host;
        return uri
            .replace(scheme: 'https', host: hostname, port: 443)
            .toString();
      }

      if (kDebugMode) {
        debugPrint('unknown cdn type: $url');
      }
    }

    return mcdnUpgcxcode == null
        ? mcdnTf == null
              ? last
              : Uri(
                  scheme: 'https',
                  host: _proxyTf,
                  queryParameters: {'url': mcdnTf},
                ).toString()
        : Uri.parse(mcdnUpgcxcode)
              .replace(
                host:
                    defaultCDNService.host ??
                    Pref.lastGoodCdnHost ??
                    CDNService.cos.host,
              )
              .toString();
  }

  static String getLiveCdnUrl(CodecItem e, {int index = 0}) {
    final urlInfo = e.urlInfo.getOrFirst(index);
    return (liveCdnUrl ?? urlInfo.host) + e.baseUrl + urlInfo.extra;
  }

  static VideoDecodeFormatType selectCodec(
    Iterable<String> codecs,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    if (preferCodecs.isNotEmpty) {
      int bestIndex = preferCodecs.length;
      for (final e in codecs) {
        for (int i = 0; i < bestIndex; i++) {
          if (preferCodecs[i].codes.any(e.startsWith)) {
            bestIndex = i;
            if (bestIndex == 0) {
              return preferCodecs[0];
            }
            break;
          }
        }
      }
      if (bestIndex < preferCodecs.length) {
        return preferCodecs[bestIndex];
      }
    }
    return VideoDecodeFormatType.fromString(codecs.first);
  }

  static int _findAvailableVideoQuality(
    List<VideoItem> videoList,
    List<int>? acceptQuality,
    int preferQuality,
  ) {
    final highestVideoQa = videoList.first.id;
    if (preferQuality >= highestVideoQa) {
      return highestVideoQa;
    }

    if (acceptQuality != null && acceptQuality.isNotEmpty) {
      return acceptQuality.findTargetMedia((e) => e, preferQuality);
    }

    return videoList.findTargetMedia((e) => e.id, preferQuality).quality.code;
  }

  static (
    int targetQuality,
    FormatItem targetFormat,
    VideoDecodeFormatType targetDecode,
    VideoItem targetVideo,
  )
  findTargetVideo(
    List<VideoItem> videoList,
    int preferQuality,
    List<int>? acceptQuality,
    List<FormatItem> supportFormats,
    List<VideoDecodeFormatType> preferCodecs,
  ) {
    assert(videoList.isNotEmpty);

    final targetQuality = _findAvailableVideoQuality(
      videoList,
      acceptQuality,
      preferQuality,
    );

    final targetFormat = supportFormats.firstWhere(
      (e) => e.quality == targetQuality,
      orElse: () => supportFormats.first,
    );

    final targetDecode = VideoUtils.selectCodec(
      targetFormat.codecs!,
      preferCodecs,
    );

    final targetQaVideoList = videoList
        .where((e) => e.id == targetQuality)
        .toList();

    final targetVideo = targetQaVideoList.firstWhere(
      (e) => targetDecode.codes.any(e.codecs!.startsWith),
      orElse: () => targetQaVideoList.first,
    );

    return (targetVideo.id, targetFormat, targetDecode, targetVideo);
  }

  static AudioItem findTargetAudio(
    List<AudioItem> audioList,
    int preferQuality,
  ) {
    assert(audioList.isNotEmpty);

    final preferredRank = AudioQuality.fromCode(preferQuality).rank;
    return audioList.findTargetMedia(
      (audio) => AudioQuality.fromCode(audio.id).rank,
      preferredRank,
    );
  }
}
