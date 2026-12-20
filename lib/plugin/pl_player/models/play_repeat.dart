import 'dart:math' show Random;

import 'package:PiliPlus/models/common/enum_with_label.dart';

enum PlayRepeat implements EnumWithLabel {
  pause('播完暂停'),
  listOrder('顺序播放'),
  singleCycle('单个循环'),
  listCycle('列表循环'),
  autoPlayRelated('自动连播'),
  // PaJiPaJi 新增：随机播放。只能加在末尾——Hive 按 index 持久化，
  // 插队会让存量设置整体错位。
  shuffle('随机播放'),
  ;

  @override
  final String label;
  const PlayRepeat(this.label);
}

/// PaJiPaJi 随机连播队列。
///
/// 参照 BiliSail `VideoQueueSequence` 的洗牌思路按本仓结构重写：
/// 维护一份当前列表的洗牌序，[next] 沿洗牌序取下一首，一轮播完
/// 重新洗牌且上一首不放第一位（避免连着重复）；列表增删时保留
/// 存活项的相对顺序，新项洗牌后追加（播放全部翻页追加不打乱队列）。
/// 以 cid 等稳定标识为元素，调用方负责把标识映射回剧集。
final class ShuffleQueue<T> {
  ShuffleQueue({Random? random}) : _random = random ?? Random();

  final Random _random;
  List<T> _order = [];

  void reset() => _order = [];

  /// [current] 之后还剩几首（未知返回 -1），供播放全部预取下一页判断。
  int remainingAfter(T current) {
    final pos = _order.indexOf(current);
    return pos < 0 ? -1 : _order.length - pos - 1;
  }

  void _sync(List<T> items, T current) {
    if (!_order.contains(current)) {
      // 首次进入随机模式或手动跳到队列外：以当前为起点重新洗牌。
      final rest = [for (final e in items) if (e != current) e]
        ..shuffle(_random);
      _order = [current, ...rest];
      return;
    }
    final itemSet = items.toSet();
    _order = [
      for (final e in _order)
        if (itemSet.contains(e) || e == current) e,
    ];
    final known = _order.toSet();
    final added = [for (final e in items) if (!known.contains(e)) e]
      ..shuffle(_random);
    _order.addAll(added);
  }

  /// 洗牌序中的下一首；列表不足 2 首返回 null，由调用方决定是否重播。
  T? next(List<T> items, T current) {
    if (items.length <= 1) return null;
    _sync(items, current);
    final pos = _order.indexOf(current);
    if (pos >= 0 && pos + 1 < _order.length) {
      return _order[pos + 1];
    }
    // 一轮播完：重新洗牌，上一首插入非首位，避免连着重复。
    final rest = [for (final e in items) if (e != current) e]
      ..shuffle(_random);
    _order = rest..insert(1 + _random.nextInt(rest.length), current);
    return _order.first;
  }

  /// 洗牌序中的上一首；已在队首（或刚重洗）返回 null。
  T? prev(List<T> items, T current) {
    if (items.length <= 1) return null;
    _sync(items, current);
    final pos = _order.indexOf(current);
    return pos > 0 ? _order[pos - 1] : null;
  }
}
