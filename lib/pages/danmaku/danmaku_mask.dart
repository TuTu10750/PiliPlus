import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:PiliPlus/http/init.dart';
import 'package:PiliPlus/plugin/pl_player/utils/danmaku_options.dart';
import 'package:dio/dio.dart' show Options, ResponseType;
import 'package:flutter/foundation.dart';

/// PaJiPaJi 第十三批：智能防挡弹幕（蒙版弹幕）。
///
/// 数据来源与原版一致：播放器信息接口 `/x/player/wbi/v2` 的
/// `dm_mask.mask_url` 指向 `.webmask` 二进制（无权鉴、不用登录），
/// 格式为 MASK 头 + 段表（每段约 10 秒）+ gzip 段，段内逐帧
/// [uint32 长度][int64 时间 ms][SVG data URI]，SVG 是 potrace
/// 轮廓（viewBox 320x180、g transform 翻转），形状 = 弹幕可
/// 显示区域，人物区域不在形状内，裁剪弹幕层即从人物身后穿过。
/// 对照实现：BV（aaa1115910/bv）DanmakuMask、DanmuTV
/// （CurryFishBalls9527/DanmuTV）WebMask。
///
/// 治发热约束：蒙版帧 30fps，但只跟随弹幕位置监听 100ms
/// 节奏更新裁剪（10fps，肉眼足够）；段按需解压只留当前段；
/// 解析失败/无蒙版一律回退普通弹幕，不报错不挡播放。
class DanmakuMaskFrame {
  final ui.Path path;
  final ui.Size viewBox;
  final int timeMs;
  const DanmakuMaskFrame(this.path, this.viewBox, this.timeMs);
}

abstract final class DanmakuMaskService {
  /// 当前帧裁剪形状，null = 无蒙版/未加载，弹幕层不裁剪。
  static final ValueNotifier<DanmakuMaskFrame?> current = ValueNotifier(null);

  static int? _cid;
  static String? _pendingUrl;
  static _WebMask? _mask;
  static int _loadedCid = -1;
  static int _frameTime = -1;

  /// 播放器信息拿到后调用。开关关时只记地址，打开开关再补下载。
  static void onPlayInfo({required int cid, required String? maskUrl}) {
    _cid = cid;
    _pendingUrl = maskUrl;
    if (_loadedCid != cid) {
      _mask = null;
      _frameTime = -1;
      current.value = null;
    }
    if (maskUrl == null || maskUrl.isEmpty) {
      current.value = null;
      return;
    }
    if (DanmakuOptions.danmakuMask.value) {
      _download(cid, maskUrl);
    }
  }

  /// 面板开关打开时补下载当前视频蒙版；关时立即撤裁剪。
  static void onEnabledChanged(bool enabled) {
    if (!enabled) {
      current.value = null;
      _frameTime = -1;
      return;
    }
    final cid = _cid;
    final url = _pendingUrl;
    if (cid != null && url != null && url.isNotEmpty && _mask == null) {
      _download(cid, url);
    }
  }

  static Future<void> _download(int cid, String url) async {
    try {
      var u = url.startsWith('//') ? 'https:$url' : url;
      // web 播放器给 webmask（SVG）；若下发 mobmask 换成 webmask 同源文件
      u = u.replaceFirst('mobmask', 'webmask');
      final res = await Request.dio.get<List<int>>(
        u,
        options: Options(responseType: ResponseType.bytes),
      );
      final data = res.data;
      if (data == null || _cid != cid) return;
      _mask = _WebMask(Uint8List.fromList(data));
      _loadedCid = cid;
      _frameTime = -1;
    } catch (_) {
      // 无蒙版/下载失败回退普通弹幕
      if (_cid == cid) current.value = null;
    }
  }

  /// 跟随播放位置更新裁剪帧（弹幕位置监听 100ms 节奏调用）。
  static void update(int positionMs) {
    final mask = _mask;
    if (mask == null || !DanmakuOptions.danmakuMask.value) return;
    try {
      final frame = mask.frameAt(positionMs);
      if (frame == null) {
        if (current.value != null) current.value = null;
        _frameTime = -1;
        return;
      }
      if (frame.timeMs == _frameTime) return;
      _frameTime = frame.timeMs;
      current.value = frame;
    } catch (_) {
      current.value = null;
    }
  }
}

class _WebMask {
  final Uint8List _data;
  final List<int> _segTimes = [];
  final List<int> _segOffsets = [];
  int _cachedSeg = -1;
  List<(int, String)> _cachedFrames = const [];

  _WebMask(this._data) {
    if (_data.length < 16 ||
        String.fromCharCodes(_data.sublist(0, 4)) != 'MASK') {
      throw const FormatException('not a webmask');
    }
    final bd = ByteData.sublistView(_data);
    final count = bd.getInt32(12, Endian.big);
    if (count <= 0 || _data.length < 16 + count * 16) {
      throw const FormatException('bad webmask table');
    }
    for (var i = 0; i < count; i++) {
      _segTimes.add(bd.getInt64(16 + i * 16, Endian.big));
      _segOffsets.add(bd.getInt64(24 + i * 16, Endian.big));
    }
  }

  List<(int, String)> _framesOf(int seg) {
    if (seg == _cachedSeg) return _cachedFrames;
    final start = _segOffsets[seg];
    final end = seg + 1 < _segOffsets.length ? _segOffsets[seg + 1] : _data.length;
    final raw = GZipCodec().decode(_data.sublist(start, end));
    final bd = ByteData.sublistView(Uint8List.fromList(raw));
    final frames = <(int, String)>[];
    var p = 0;
    while (p + 12 <= raw.length) {
      final len = bd.getInt32(p, Endian.big);
      final time = bd.getInt64(p + 4, Endian.big);
      if (len < 0 || p + 12 + len > raw.length) break;
      frames.add((time, utf8.decode(raw.sublist(p + 12, p + 12 + len))));
      p += 12 + len;
    }
    _cachedSeg = seg;
    _cachedFrames = frames;
    return frames;
  }

  DanmakuMaskFrame? frameAt(int positionMs) {
    var seg = 0;
    for (var i = 0; i < _segTimes.length; i++) {
      if (_segTimes[i] <= positionMs) {
        seg = i;
      } else {
        break;
      }
    }
    final frames = _framesOf(seg);
    (int, String)? hit;
    for (final f in frames) {
      if (f.$1 <= positionMs) {
        hit = f;
      } else {
        break;
      }
    }
    hit ??= frames.isEmpty ? null : frames.first;
    if (hit == null) return null;
    final shape = _SvgMask.parse(hit.$2);
    if (shape == null) return null;
    return DanmakuMaskFrame(shape.$1, shape.$2, hit.$1);
  }
}

/// potrace SVG 蒙版解析：viewBox + g transform(translate/scale) +
/// path d（M L H V C S Q T Z，绝对/相对）。形状为弹幕可显示区域，
/// 填充用 non-zero（potrace 孔洞靠反向绕序）。
abstract final class _SvgMask {
  static (ui.Path, ui.Size)? parse(String text) {
    var svg = text;
    final comma = text.indexOf('base64,');
    if (comma >= 0) {
      svg = utf8.decode(
        base64Decode(text.substring(comma + 7).replaceAll(RegExp(r'\s'), '')),
      );
    }
    final vb = RegExp(r'viewBox="([\d.\-\s]+)"').firstMatch(svg);
    if (vb == null) return null;
    final nums = vb
        .group(1)!
        .trim()
        .split(RegExp(r'\s+'))
        .map(double.parse)
        .toList();
    if (nums.length != 4 || nums[2] <= 0 || nums[3] <= 0) return null;
    final size = ui.Size(nums[2], nums[3]);

    var tx = 0.0, ty = 0.0, sx = 1.0, sy = 1.0;
    final tr = RegExp(
      r'transform="translate\(([\d.\-]+)[,\s]+([\d.\-]+)\)\s*scale\(([\d.\-]+)[,\s]+([\d.\-]+)\)"',
    ).firstMatch(svg);
    if (tr != null) {
      tx = double.parse(tr.group(1)!);
      ty = double.parse(tr.group(2)!);
      sx = double.parse(tr.group(3)!);
      sy = double.parse(tr.group(4)!);
    }
    ui.Offset map(double x, double y) => ui.Offset(tx + sx * x, ty + sy * y);

    final path = ui.Path()..fillType = ui.PathFillType.nonZero;
    var any = false;
    for (final m in RegExp(r'<path[^>]*\sd="([^"]+)"').allMatches(svg)) {
      _addPath(path, m.group(1)!, map);
      any = true;
    }
    return any ? (path, size) : null;
  }

  static void _addPath(
    ui.Path path,
    String d,
    ui.Offset Function(double, double) map,
  ) {
    final tokens = RegExp(
      r'[MmLlHhVvCcSsQqTtZz]|-?\d*\.?\d+(?:e[-+]?\d+)?',
    ).allMatches(d).map((e) => e.group(0)!).toList();
    var i = 0;
    String cmd = '';
    var cx = 0.0, cy = 0.0; // 当前点（未变换坐标）
    var startX = 0.0, startY = 0.0;
    double? pcx, pcy; // 上一曲线控制点（S/T 反射）
    bool isCmd(String t) => RegExp(r'^[A-Za-z]$').hasMatch(t);
    double next() => double.parse(tokens[i++]);

    while (i < tokens.length) {
      if (isCmd(tokens[i])) {
        cmd = tokens[i++];
      } else if (cmd == 'M') {
        cmd = 'L';
      } else if (cmd == 'm') {
        cmd = 'l';
      }
      final rel = cmd == cmd.toLowerCase();
      switch (cmd.toUpperCase()) {
        case 'Z':
          path.close();
          cx = startX;
          cy = startY;
          pcx = pcy = null;
        case 'M':
          var x = next(), y = next();
          if (rel) {
            x += cx;
            y += cy;
          }
          final p = map(x, y);
          path.moveTo(p.dx, p.dy);
          cx = startX = x;
          cy = startY = y;
          pcx = pcy = null;
        case 'L':
          var x = next(), y = next();
          if (rel) {
            x += cx;
            y += cy;
          }
          final p = map(x, y);
          path.lineTo(p.dx, p.dy);
          cx = x;
          cy = y;
          pcx = pcy = null;
        case 'H':
          var x = next();
          if (rel) x += cx;
          final p = map(x, cy);
          path.lineTo(p.dx, p.dy);
          cx = x;
          pcx = pcy = null;
        case 'V':
          var y = next();
          if (rel) y += cy;
          final p = map(cx, y);
          path.lineTo(p.dx, p.dy);
          cy = y;
          pcx = pcy = null;
        case 'C':
          var x1 = next(), y1 = next(), x2 = next(), y2 = next();
          var x = next(), y = next();
          if (rel) {
            x1 += cx;
            y1 += cy;
            x2 += cx;
            y2 += cy;
            x += cx;
            y += cy;
          }
          final a = map(x1, y1), b = map(x2, y2), p = map(x, y);
          path.cubicTo(a.dx, a.dy, b.dx, b.dy, p.dx, p.dy);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 'S':
          var x2 = next(), y2 = next(), x = next(), y = next();
          if (rel) {
            x2 += cx;
            y2 += cy;
            x += cx;
            y += cy;
          }
          final x1 = pcx == null ? cx : 2 * cx - pcx;
          final y1 = pcy == null ? cy : 2 * cy - pcy;
          final a = map(x1, y1), b = map(x2, y2), p = map(x, y);
          path.cubicTo(a.dx, a.dy, b.dx, b.dy, p.dx, p.dy);
          pcx = x2;
          pcy = y2;
          cx = x;
          cy = y;
        case 'Q':
          var x1 = next(), y1 = next(), x = next(), y = next();
          if (rel) {
            x1 += cx;
            y1 += cy;
            x += cx;
            y += cy;
          }
          final a = map(x1, y1), p = map(x, y);
          path.quadraticBezierTo(a.dx, a.dy, p.dx, p.dy);
          pcx = x1;
          pcy = y1;
          cx = x;
          cy = y;
        case 'T':
          var x = next(), y = next();
          if (rel) {
            x += cx;
            y += cy;
          }
          final x1 = pcx == null ? cx : 2 * cx - pcx;
          final y1 = pcy == null ? cy : 2 * cy - pcy;
          final a = map(x1, y1), p = map(x, y);
          path.quadraticBezierTo(a.dx, a.dy, p.dx, p.dy);
          pcx = x1;
          pcy = y1;
          cx = x;
          cy = y;
        default:
          return;
      }
    }
  }
}
