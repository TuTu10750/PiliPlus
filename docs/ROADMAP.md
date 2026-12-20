# PaJiPaJi 整合路线图

PaJiPaJi 以 [PiliPlus](https://github.com/bggRGjQaUbCoE/PiliPlus) 为基座，
把 [BiliSail（哔帆）](https://github.com/CKopoer/BiliSail) 的差异化功能逐项整合进来。
两边均为 GPL-3.0，整合后整体 GPL-3.0，保留两边版权与许可声明，修改之处在提交记录中标注。

## 原则

- **功能不砍**：PiliPlus 原有功能全部保留，不因整合删减。
- **重复功能留 PiliPlus 版**：播放/弹幕/搜索/历史/收藏/评论/动态/私信/登录/DLNA 投屏等
  两边都有的功能，一律用 PiliPlus 的实现，不搬 BiliSail 的同名实现、不做双份。
- **只搬差异化**：下表只列 BiliSail 独有或明显领先、PiliPlus 没有或较弱的项。
- **改动集中**：尽量少碰 PiliPlus 核心文件，降低跟上游合并的冲突面；
  Dart 包名（`package:PiliPlus`）与内部通道名不改，只改对外品牌。
- **不声称全整合完成**：以下「待整合」项在完成并验收前，都不算已整合。

## 已完成

### 品牌改造（第一批）

- 显示名改为 PaJiPaJi：iOS `CFBundleDisplayName`/`CFBundleName`、Android `app_name` 与
  intent-filter label、macOS `PRODUCT_NAME`、Windows 窗口标题与版本信息、
  Linux 窗口标题与 desktop `Name`、Dart 侧 `Constants.appName`（窗口标题/关于/托盘等）。
- 包名改为 `com.tutu10750.pajipaji`：iOS `PRODUCT_BUNDLE_IDENTIFIER`（三处）、
  Android `applicationId`（`.dev`/`.debug` 后缀逻辑保留）、macOS bundle id。
  与原 PiliPlus 可共存、数据隔离；自签证书的 App ID 需跟着新包名走。
- 未改（内部标识，改了无收益且冲突面大）：Dart 包名、MethodChannel 名
  （`com.example.piliplus/pip` 等）、Android namespace 与 Kotlin/Java 包名、
  Linux desktop 文件名/Exec/Icon、Windows 可执行文件名。
- 兼容处理：日志高亮按 Dart 包名匹配已写死 `package:PiliPlus`；
  配置归档导入旧 PiliPlus 备份不再报「来自不同应用」警告。
- 图标：新图标源图待替换 `assets/images/logo/logo.png`（iOS/macOS）与
  `logo_2.png`（Android/启动图）后重跑 `flutter_launcher_icons` /
  `flutter_native_splash` 生成各平台图标；替换前仍是上游图标。
- 验收：三平台显示名为 PaJiPaJi；与原 PiliPlus、官方 App 三者共存、登录态互不影响；
  旧配置备份可导入。

### 随机连播（第一批）

- `PlayRepeat` 枚举末尾新增 `shuffle`（随机播放）。Hive 按 index 持久化，
  只能加末尾，存量设置不错位。
- 三处 `nextPlay` 按洗牌序取下一首：UGC（分 P / 播放全部 / 合集）、PGC（番剧/影视）、
  本地离线下载列表；`prevPlay` 同步沿洗牌序回退。
- 洗牌逻辑 `ShuffleQueue`（`lib/plugin/pl_player/models/play_repeat.dart`）：
  参照 BiliSail `VideoQueueSequence` 的思路按本仓结构重写——维护洗牌序、
  一轮播完重洗且上一首不放首位、列表增删保留存活项相对顺序、新项洗牌追加
  （播放全部翻页追加不打乱队列，接近队尾时预取下一页）。
- UI 入口：播放器「播放顺序」与设置页「播放顺序」自动多出「随机播放」态
  （走 `PlayRepeat.values`，文案风格与现有模式一致）。
- 边界：单集/无列表时随机模式按列表循环重播当前集；音频页未开放随机态
  （仍只露前四态），存量或备份恢复出该值时按列表循环兜底。
- 验收：合集/播放全部/分 P/番剧/离线列表选随机后连播不按顺序、不连着重复同一集，
  一轮内不重复；上一首沿洗牌序回退；切回顺序/循环等原模式行为不变；
  旧版本存的播放顺序设置升级后不错位。

### iOS CI（第一批）

- `.github/workflows/ios.yml` 新增 push 触发（限 `main` 分支），保留
  `workflow_dispatch` 与原 `workflow_call`（tag 发布路径不变）。
- IPA 命名改为 `PaJiPaJi_ios_<version>.ipa`；push/手动触发构建后自动发
  Release 资产，tag 为 `pajipaji-<version>-<run_number>` 防冲突，
  workflow 声明 `permissions: contents: write`。
- `lib/scripts/build.ps1`（版本提取、写 `pili_release.json`、设 `env.version`）与
  `patch.ps1`（Flutter/插件补丁）用法未改动。
- 其他平台 workflow（build/linux_x64/mac/win_x64）未动。
- 验收：push 到 main 后 Actions 出未签名 IPA 并出现在 Release 资产中，
  自签装真机可启动、登录、播放、PiP。


### 第二批（爸爸真机反馈，2026-12-21）

- 弹幕位置上移/下移滑杆（-200~+200px）与弹幕量（同屏上限，0=不限默认）：
  入口在播放页弹幕设置面板，点播+直播生效，持久化。
- 画面宽/高拉伸比例分开调整（×0.50~×2.00，默认 ×1.00，可重置）：
  入口在播放设置，叠加在原画面比例之上，只作用视频层。
- 全屏左边缘右滑退出全屏（36px 边缘、位移 60px/速度判定、跟手回弹、
  锁定态不触发）。
- 后台优化（LiveContainer 暂停切后台被杀）：切后台清图片缓存轻量化 +
  状态存档冷启动无感恢复原进度（暂停态不自动出声，开关默认开）。
  后台音频保活方案已被爸爸否决（占用原生音频导致声音变小），不做；
  暂停切后台释放音频会话。

## 待整合（BiliSail 独有功能清单）

按侵入性从小到大排；每项完成时移到「已完成」并写明验收结果。

### 1. 下载混流（bili_mux）

- 内容：PiliPlus 已有断点续传/批量入队/离线弹幕字幕，只缺把分轨 m4s 混流成
  单文件（MP4/MKV）导出。只搬 BiliSail `bili_mux` 的思路
  （Dart FFI + 原生 FFmpeg 混流），挂在下载完成回调后并加导出入口，
  不搬 BiliSail 整套下载系统（重复功能留 PiliPlus 版）。
- 侵入性：中。下载服务完成回调 + 导出 UI 一处；不改下载队列本身。
- 依赖/风险：iOS CI 新增 FFmpeg 原生构建与 framework 打包、包体增长、
  FFmpeg 的 LGPL 声明随包附带；混流不可用时必须降级兜底
  （保留分轨文件可播，参照 bili_mux 的 unavailable 设计）。
- 验收：下载一集后可导出单文件 MP4/MKV 且音画同步；混流失败时原下载仍可离线播放；
  iOS 未签名 IPA 构建链不回归。

### 2. 播放器快捷键可配置

- 内容：PiliPlus 已有固定键位（`player_focus.dart`），改为查表 + Hive 存储 +
  录制 UI，允许用户改键。只做播放器内快捷键，不搬 BiliSail 全 App 级输入层。
- 侵入性：小到中。键位分发一处 + 设置页一处。
- 依赖/风险：与现有焦点/手势逻辑冲突排查；桌面面向，iOS 优先时可后置。
- 验收：改键后立即生效且重启保留；恢复默认可用；原固定键位默认行为不变。

### 3. DLNA 遥控增强

- 内容：PiliPlus 已有 DLNA 投屏（重复功能留 PiliPlus 版）；只补 BiliSail 的
  投屏后遥控增强（进度/音量/暂停等控制面）。
- 侵入性：中。投屏会话与控制 UI。
- 依赖/风险：BiliSail 的 DLNA 在 iOS 本就不支持，搬过来 iOS 也不指望；
  以 Android/桌面验证为准。
- 验收：投屏后可暂停/拖进度/调音量且状态回显正确；原投屏路径不回归。

### 4. 悬停预览

- 内容：桌面端列表悬停预览播放（BiliSail 有，PiliPlus 弱）。
- 侵入性：中。需要第二播放引擎绕开播放器单例。
- 依赖/风险：与治发热方向相冲，须先有发热结论再做；iOS 触屏无悬停，
  桌面优先才排期。
- 验收：桌面悬停出预览、移开即停且不影响主播放；功耗无明显上升。

### 5. 桌面侧栏/网格适配

- 内容：BiliSail 桌面端侧栏导航与网格自适应更强调；PiliPlus 桌面已有但
  布局偏移动端。只借鉴布局适配，不换导航骨架。
- 侵入性：中。桌面布局层与断点逻辑。
- 依赖/风险：与现有桌面窗口/托盘逻辑共存；移动端布局零影响须验证。
- 验收：桌面宽窄窗口下侧栏/网格自适应正常；移动端界面无变化。

### 6. Android TV 遥控模式

- 内容：BiliSail 的 TV 焦点导航与遥控模式（其自身标注验证中）；PiliPlus 零 TV 代码。
- 侵入性：大。焦点导航渗透全 App 页面。
- 依赖/风险：与 iOS 首发无关；除非明确要电视端，否则不排期。
- 验收：TV 遥控可完成浏览/播放/返回全流程，焦点不丢失。

### 7. 多标签工作区（单独评估）

- 内容：BiliSail 核心差异化：多标签浏览、每标签独立播放会话、独立窗口播放。
- 侵入性：大，全整合最贵的一项。PiliPlus 是 GetX 单栈 + 播放器单例，
  做它等于自建 shell 接管页面保活（与 GetX controller 自动销毁冲突）+
  播放器多实例 + 数百处 `Get.toNamed` 语义重定义，与上游合并冲突面最大。
- 依赖/风险：iOS 手机端收益存疑；建议先真机体验 BiliSail 多标签再决定，
  或只做「播放页保活、返回继续播」的轻量版替代。
- 验收（若做）：多标签切换互不打断播放与滚动位置；内存占用可控；
  原单栈导航路径可回退。

## 不整合（重复功能，留 PiliPlus 版）

以下功能两边都有，明确用 PiliPlus 实现，不搬 BiliSail 版本：
推荐/热门/分区/排行、番剧/影视/课程播放、直播、弹幕全套、字幕、倍速、
顺序/倒序连播、下载队列与断点续传本体、DLNA 投屏本体、动态（看/发/编辑）、
评论、私信、登录与多账号、历史/收藏/稍后再看、搜索、专栏/漫画/音频/互动视频、
UP 主空间、SponsorBlock、超分辨率/AI 翻译/跳片头尾、无痕/游客模式、
WebDAV 备份、PiP（BiliSail iOS 无系统 PiP，PiliPlus 双平台更完整）、
播放器手势（PiliPlus 基线完整，BiliSail 手势与原版对不上，不搬）。

## 仓库改名

本仓库完工后由 `TuTu10750/PiliPlus` 改名为 `PaJiPaJi`；
`Constants.sourceCodeUrl` 已指向改名后的地址，改名完成前该链接暂不可达。
