// PaJiPaJi 第九批：PlayerOverlayLayout 整层移除。
//
// 原实现是竖屏视频页顶部工具栏覆盖层（自定义 RenderObject，
// 整屏绘制 colorScheme.surface 半透明矩形、透明度=scrollRatio）。
// 第七批按 modal barrier 修无效，第八批修 OpacityLayer 残留
// （保存 layer、不可见清 layer、触摸穿透）后，爸爸真机 5705
// 确认进视频仍整屏灰蒙蒙。截图黑边中灰 RGB≈92 与该浅色
// surface 整屏层吻合，是唯一命中的整屏浅色层来源。
// 激进定位：整层去掉，滚动时顶部「继续播放」工具栏效果牺牲；
// 返回/返回主页/更多入口在播放器控制条与手动播放封面层仍有。
// 本文件保留为空壳占位，避免上游合并时文件删除冲突；
// view.dart 已不再引用。

// 第九批构建重触发（5706 构建长时间未出 Release）。
// 再次重触发：run #15/#16 均因 macOS arm64 runner 容量约束
// 未抢到机器失败（Internal server error），非代码问题。
// 第三次重触发：run #17 同因 macos-26 容量失败。
