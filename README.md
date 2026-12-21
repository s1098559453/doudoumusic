# 豆豆音乐 · DouDouMusic

> **作者：曹逗逗**

一个完整的 iOS 免费听歌 App 的 Xcode 工程：曲库来自网易云音乐公开接口，VIP / 受限曲目自动用酷我音乐兜底；界面采用 iOS 26+ 的系统液态玻璃（Liquid Glass）风格，在 iOS 27 设备上直接生效。自带未签名 IPA，支持 TrollStore（巨魔）直接安装，也支持自签工具重签安装。

![App Icon](DouDouMusic/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png)

---

## 功能

| 模块 | 内容 |
| --- | --- |
| 首页 | 热歌推荐（热歌榜 Top 12 大封面卡片）、**风格推荐**（伤感 / 愉快 / DJ / 摇滚 / 民谣 / 治愈 / 电子 / 说唱 / 轻音乐 / 怀旧 / 古风 / 放松 / 运动 / 校园 / 爵士，点开是分类热门歌单）、四大榜单入口、搜索入口、最近播放；设置入口在「我的」右上角 |
| 歌单 | 任意歌曲行有「添加到歌单」按钮，长按菜单也有「添加到歌单…」；全屏播放页底栏同样可以加入歌单或新建歌单 |
| 榜单 | 热歌榜 / 新歌榜 / 飙升榜 / 原创榜，每榜 100 首，下拉刷新，前三名高亮 |
| 搜索 | 网易云曲库搜索，450ms 防抖，热门搜索词、搜索历史（可清空） |
| 播放 | AVPlayer 流式播放；队列、上一首 / 下一首、随机、列表循环 / 单曲循环 / 关闭循环 |
| 歌词 | LRC 逐行解析（`[mm:ss.xx]` / `[mm:ss.xxx]` / 多时间标签），自动滚动、当前行放大高亮、点击歌词跳转 |
| 全屏播放页 | 参考酷狗布局：顶栏返回 / 歌名·歌手 / 设置，中间封面或歌词（封面与歌词各自带呼吸律动），进度条带已播/总时长，控制区（随机/上一首/播放暂停/下一首/循环，切换时显示中文提示），底栏收藏 / 添加到歌单 / 歌词封面切换 / 下载 / 队列；右滑返回、下滑关闭 |
| 迷你播放器 | 悬浮在底部 Tab Bar 上方，显示封面 / 歌名 / 进度 / 播放暂停 / 下一首，点击展开全屏 |
| 我的 | 收藏、自建歌单（新建 / 重命名 / 删除 / 加歌 / 移除）、最近播放、统计卡片 |
| 下载 | 每条歌曲行右侧有下载按钮（进度环 / 完成勾），长按菜单和全屏播放页也有「下载 MP3」；设置里可用系统「文件」选择器指定下载目录（默认「文件」→ 我的 iPhone → 豆豆音乐 → 豆豆音乐下载）；只下载完整音频流，试听片段自动拒绝 |
| 原版播放 | 主界面搜索、榜单、歌词仍走网易云；播放与下载直链只走内置音乐源并并发竞速：JOOX（GD音乐台）、QQ音乐（落月API 快速直链）、QQ音乐（内置）、GD音乐台网易云曲库，最后导入的 `.js` 音源兜底。翻唱 / 平替与试听片段一律排除；都拿不到原版时暂停在当前歌曲，不自动切歌 |
| 导入 JS 音源 | 设置 → 导入音源：选择 `.js` 文件。支持 `resolve(song)` 简单接口（返回原版音频 URL 或 `{url}`）与 LX 风格 `lx.on('request', ...)`；脚本可用 `httpGet(url, headers)`、`httpPost(url, body, headers)` 同步发请求。返回的直链会做完整时长校验 |
| 音源检测 / 更新 | 设置 → 内置播放音源：一键检测各源状态与延迟；配置从 `https://raw.githubusercontent.com/s1098559453/doudoumusic-sources/main/music-sources.json` 拉取（jsDelivr 兜底），每 6 小时自动检查，可在不更新 App 的情况下调整启停与 GD 接口地址 |
| CarPlay | 新增 `CarPlaySceneDelegate`（`CPTemplateApplicationScene`），CarPlay 车机中显示 正在播放 / 我的收藏 / 最近播放 / 我的歌单，可点歌并进入系统 Now Playing 模板；`Info.plist` 已加入 `CPTemplateApplicationSceneSessionRoleApplication`，并提供 `DouDouMusic.entitlements`（`com.apple.developer.carplay-audio`） |
| 手势 | 底部导航（首页 / 榜单 / 搜索 / 我的）左右滑动切换；全屏播放页点返回键、右滑或下滑都能返回 |
| 灵动岛 / 锁屏 | 只走系统「正在播放」通道（`MPNowPlayingInfoCenter` + `MPRemoteCommandCenter` + `AVAudioSession.playback`）：锁屏卡片、灵动岛、控制中心由系统统一渲染成一条，不再额外创建实时活动卡片 |
| 后台能力 | 后台播放（`UIBackgroundModes: audio`）、锁屏 / 控制中心信息与远程控制、耳机线控 / AirPods、音频中断恢复 |
| 设置 | 音质切换（标准 128K / 高品 320K）、数据清理（带确认）、音源说明 |
| 持久化 | 收藏 / 歌单 / 最近播放 / 搜索历史 → `Application Support/DouDouMusic/library.json`；音质 → `UserDefaults` |

### 液态玻璃界面（iOS 26+ / iOS 27）

- 所有玻璃表面走系统 `glassEffect(_:in:)`（`Glass.regular` + `RoundedRectangle` 连续圆角），在 iOS 27 上由系统渲染为原生 Liquid Glass；玻璃卡片的折射内容来自页面底部三团缓慢漂移的紫 / 粉 / 青光斑。
- iOS 17 – 25 上自动退回 `ultraThinMaterial` + 渐变高光描边 + 投影，界面观感一致。
- iOS 26+ 的 Tab Bar 为系统浮动玻璃样式，迷你播放器用 `safeAreaInset` 悬浮在其上方。
- 全屏播放页：专辑封面放大 + 高斯模糊 + 提高饱和度铺满背景，玻璃质感歌词面板带上下渐隐遮罩。

---

## 音源链路（实测）

1. **搜索 / 榜单 / 歌词**：网易云公开 Web 接口（`music.163.com`，无需登录、无需 Cookie）
   - 搜索：`GET /api/cloudsearch/pc?s=关键词&type=1&limit=30&offset=0`
   - 榜单：`POST /api/v6/playlist/detail`（`id` = 3778678 热歌榜 / 3779629 新歌榜 / 19723756 飙升榜 / 2884035 原创榜，`n=100`）
   - 歌词：`GET /api/song/lyric?id=歌曲id&lv=-1&kv=-1&tv=-1`
2. **播放直链**（`MusicResolver` 依次尝试，失败自动下一层）：
   1. 网易云 `POST /api/song/enhance/player/url`，`ids=[id]&br=320000`（或 128000）→ 免费曲返回 CDN 直链；VIP 曲返回 null（实测热歌榜前 20 首中 11 首可直接出链）
   2. 同接口降到 128K 再试一次
   3. 网易云 outer 接口 `HEAD /song/media/outer/url?id=xxx.mp3`，截获 302 的 `Location`，落到 `/404` 视为不可用
   4. 酷我音乐匹配：`https://search.kuwo.cn/r.s`（`strategy=2012` 改善相关性）→ 歌名 / 歌手 / 时长打分，剔除伴奏、KTV、DJ、翻唱、铃声、加速降调等变体 → `https://antiserver.kuwo.cn/anti.s?type=convert_url3&format=mp3&response=url&rid=MUSIC_xxx` 拿直链（实测 200，`audio/mpeg`，整曲）
   5. 全部失败 → 顶部 Toast「暂无可用音源，已切到下一首」；整队列都失败会停下并提示
3. 直链带时效（约 10–20 分钟），App 每次播放实时解析并在内存里缓存 8 分钟。

> 说明：网易云未开放的 VIP 曲、且酷我也匹配不到时，会正常跳过——这类歌没有可用的公开音源。播放的都是各平台公开接口返回的内容，App 本身不下载、不保存媒体文件。

---

## 环境要求

| 项 | 要求 |
| --- | --- |
| 电脑 | macOS（Apple Silicon 或 Intel）+ **Xcode 26 或更新**（推荐：`Glass` / `glassEffect` 属于 iOS 26 SDK 新 API；代码用 `#if compiler(>=6.2)` 包着，Xcode 16 也能编译，只是界面走毛玻璃回退） |
| 手机 | iOS 27 真机（iOS 17 以上均可，旧系统走毛玻璃回退） |
| 账号 | 任意 Apple ID（免费账号签名有效期 7 天；付费开发者 1 年） |
| 工程部署目标 | iOS 17.0，`SWIFT_VERSION = 5.0`，`SWIFT_STRICT_CONCURRENCY = minimal` |

---

## 自己签名：Xcode 直装（最快）

1. 双击打开 `DouDouMusic.xcodeproj`。
2. 左侧选中最顶部的 **DouDouMusic** 项目 → `TARGETS` → **DouDouMusic** → **Signing & Capabilities**：
   - 勾选 **Automatically manage signing**；
   - **Team** 选你的 Apple ID / 开发者账号；
   - **Bundle Identifier** 改成你自己的，例如 `com.yourname.doudoumusic`（免费账号要求全局唯一）。
3. 数据线连接 iPhone，在弹出的「是否信任此电脑」里点信任；Xcode 顶部设备选择你的 iPhone。
4. 按 `⌘R` 编译运行。首次安装后手机上：**设置 → 通用 → VPN 与设备管理 → 开发者 App → 信任你的证书**，再回到桌面点开「豆豆音乐」。
5. 后台播放、锁屏控制无需额外配置（`Info.plist` 已声明 `UIBackgroundModes: audio`）。

> 免费 Apple ID 签名的 App 7 天后过期，重新用 Xcode ⌘R 装一次即可（收藏 / 歌单存在 App 沙盒里，覆盖安装不会丢）。

---

## 出 IPA（未签名）

未签名 IPA 是给自签工具用的标准形态：下好之后丢进 **Sideloadly / 爱思助手 / 轻松签 / AltStore / ESign**，用你自己的 Apple ID 或证书重签即可安装（自签工具会替换 `Payload/DouDouMusic.app` 里的签名）。

### TrollStore（巨魔）安装

本工程产出的 `DouDouMusic-*-unsigned.ipa` 是标准未签名 arm64 IPA，**可以直接用 TrollStore 安装**，不需要证书、不需要重签、不需要 Apple ID：

1. 把 IPA 放到手机「文件」里（AirDrop / iCloud 都行）。
2. 在「文件」里长按 IPA → 共享 → 用 **TrollStore** 打开（或在 TrollStore 里点右上角 `+` 选择 IPA）。
3. 点 **Install**。TrollStore 会自动给 App 打上平台权限并永久签名。

说明：
- Bundle ID 固定为 `com.doudou.music`；TrollStore 安装会保留它。用第三方自签工具重签时也保持这个 Bundle ID，别改成别的 App 的 ID，否则系统「正在播放 / 灵动岛」的跳转可能关联到错误的 App。
- 之前用自签工具装过旧版的话，先在桌面上删除旧版再从 TrollStore 安装，避免两个同名版本并存。
- 后台播放依赖 `Info.plist` 里的 `UIBackgroundModes: audio`，TrollStore 安装后直接生效。

### 方式 A：没有 Mac —— GitHub Actions 云端出 IPA（2 分钟）

仓库里已带 `.github/workflows/build-ipa.yml`：推到 GitHub 后在云端 macOS 上编译、打包、上传 Artifact。工作流会自动识别两种仓库布局：根目录有 `DouDouMusic.xcodeproj` 就直接编；根目录只有 `DouDouMusic-source-v1.0.zip` 就先解压再编。

**电脑上传**：把本目录里的**全部内容**（`DouDouMusic.xcodeproj`、`DouDouMusic/`、`build_ipa.sh`、`.github/` 等）上传到仓库根目录（网页端拖拽或用 git push 都行；注意 `.github` 是隐藏目录，拖拽会带上）。

**iPhone 上传（最省事，只传 1 个 zip + 粘 1 段 YAML）**：
1. 把 `DouDouMusic-source-v1.0.zip` 传到手机「文件」App（微信「文件传输助手」发给自己 → 打开 → 右上角 … → 用其他应用打开 → 存储到“文件”）。
2. Safari 打开 github.com → 新建空仓库（Public / Private 都行，不勾 README）→ **Add file → Upload files** → 选这个 zip → **Commit changes**。
3. 仓库页 **Add file → Create new file**，文件名填 `.github/workflows/build-ipa.yml`，把本仓库里这份 workflow 的整段内容粘进去 → **Commit changes**。
4. **Actions** 页等 `Build unsigned IPA` 跑完 → 运行页底部 **Artifacts** → 下载 `DouDouMusic-unsigned-ipa` → 解压得 `DouDouMusic-unsigned.ipa`。
5. 用 Sideloadly / 爱思助手 / 轻松签 / ESign 重签安装。

> 说明：workflow 默认用 `macos-26` runner（Xcode 26 / iOS 26 SDK，会编进原生液态玻璃分支）。如果 `macos-26` 一直排队或提示没有可用 runner，把 `runs-on: macos-26` 改成 `runs-on: macos-15` 也能出 IPA —— 但 Xcode 16 没有 `Glass` API，编出来的包在 iOS 27 上走毛玻璃回退。
> 想直接下 **已签名** IPA（用你自己的 Team 云端签名）？在仓库 Settings → Secrets 里加 `DEVELOPMENT_TEAM`、`BUILD_CERTIFICATE_BASE64`、`P12_PASSWORD`、`PROVISIONING_PROFILE_BASE64` 后，按 `.github/workflows` 里同样的命令去掉 `CODE_SIGNING_ALLOWED=NO` 即可——自签党一般不需要，跳过。

### 方式 B：Mac 本地一行命令出未签名 IPA

```bash
cd DouDouMusic
chmod +x build_ipa.sh          # 可省，用 bash build_ipa.sh 也行
UNSIGNED=1 bash build_ipa.sh   # 不需要证书 / Team / Apple ID
```

产物：`build/DouDouMusic-unsigned.ipa`（内部结构 `Payload/DouDouMusic.app`），拿自签工具重签安装。

### 方式 C：Mac 本地出已签名 IPA

```bash
cd DouDouMusic
DEVELOPMENT_TEAM=你的TeamID ./build_ipa.sh
# 想顺手改 Bundle ID：
DEVELOPMENT_TEAM=你的TeamID BUNDLE_ID=com.yourname.doudoumusic ./build_ipa.sh
```

产物在 `build/ipa/DouDouMusic.ipa`。`ExportOptions.plist` 里 `method = development`，要 Ad Hoc 就改成 `ad-hoc`。

---

## 目录结构

```
DouDouMusic/
├── DouDouMusic.xcodeproj/
│   ├── project.pbxproj                      # 手写生成（tools/gen_xcodeproj.py）
│   └── xcshareddata/xcschemes/DouDouMusic.xcscheme
├── DouDouMusic/
│   ├── DouDouMusicApp.swift                 # @main 入口，注入 AppState / LibraryStore / PlayerEngine
│   ├── App/AppState.swift                   # 全局 UI 状态（Tab、榜单选择、全屏播放、设置）
│   ├── Models/
│   │   ├── Song.swift                       # 歌曲模型（网易云 / 酷我共用）
│   │   └── Playlist.swift                   # 歌单 + 持久化载荷
│   ├── Services/
│   │   ├── HTTPClient.swift                 # UA、URL 归一化、错误类型、302 截获
│   │   ├── NetEaseAPI.swift                 # 搜索 / 榜单 / 歌词 / 直链
│   │   ├── KuwoAPI.swift                    # 搜索 / 匹配打分 / 直链
│   │   ├── MusicResolver.swift              # 多级回退的直链解析器（actor + 8 分钟缓存）
│   │   ├── LyricsParser.swift               # LRC 解析
│   │   ├── LibraryStore.swift               # 收藏 / 歌单 / 最近播放 / 搜索历史 / 音质
│   │   └── DownloadManager.swift            # 下载 MP3（进度、目录书签、直链体积校验）
│   ├── Player/PlayerEngine.swift            # AVPlayer 封装、队列、锁屏、后台、音频会话
│   ├── UI/
│   │   ├── Theme/Theme.swift                # 配色、十六进制颜色、时长格式化
│   │   ├── Theme/LiquidGlass.swift          # 液态玻璃修饰器、按压反馈、动态背景、FlowLayout
│   │   ├── Components/Components.swift      # 封面、歌曲行、跳动条、Toast、Logo、区块标题
│   │   ├── RootView.swift                   # 分页 TabView + 自定义玻璃 TabBar + 常驻迷你播放器 + 设置 + Toast
│   │   ├── HomeView.swift                   # 首页
│   │   ├── ChartsView.swift                 # 榜单
│   │   ├── SearchView.swift                 # 搜索
│   │   ├── LibraryView.swift                # 我的
│   │   ├── PlaylistDetailView.swift         # 歌单详情
│   │   ├── SongListView.swift               # 收藏 / 最近播放的完整列表
│   │   ├── NowPlayingView.swift             # 全屏播放页（返回/设置、封面或歌词、带时间进度、控制区、底栏）
│   │   ├── NetEasePlaylistView.swift        # 风格推荐歌单详情（加载网易云公开歌单歌曲）
│   │   ├── AddToPlaylistSheet.swift         # 添加到歌单（选择已有歌单 / 新建歌单）
│   │   ├── MiniPlayerBar.swift              # 迷你播放器
│   │   ├── QueueView.swift                  # 播放队列
│   │   └── SettingsView.swift               # 设置
│   ├── Assets.xcassets/                     # AppIcon（1024 单尺寸）、AccentColor
│   └── Info.plist                           # 显示名、后台音频、ATS、启动屏、深色模式
├── tools/
│   ├── make_icon.py                         # 用 PIL 生成 1024 图标
│   ├── gen_xcodeproj.py                     # 扫描源码树重新生成 project.pbxproj
│   └── check_project.py                     # 静态自检（引用、括号、资源）
├── .github/workflows/build-ipa.yml           # GitHub Actions：云端出未签名 IPA
├── project.yml                              # XcodeGen 备选工程描述
├── ExportOptions.plist                      # 导出已签名 IPA 的配置（development）
├── build_ipa.sh                             # Archive + 出 IPA（UNSIGNED=1 出不签名版）
└── README.md
```

---

## 维护与自检

- 新增 / 删除 Swift 文件后，在 Mac 上执行 `python3 tools/gen_xcodeproj.py` 重新生成 `project.pbxproj`；或者直接在 Xcode 里把文件拖进工程（Xcode 会自己改 pbxproj）。
- `python3 tools/check_project.py`：检查 pbxproj 对象引用是否完整、Swift 文件括号配平、资源是否齐全。
- `python3 tools/make_icon.py`：重新生成图标（需要 Pillow 和 numpy）。
- 装了 XcodeGen 的话：`xcodegen generate` 也能从 `project.yml` 生成工程（二选一即可，已附带的 `.xcodeproj` 可直接用）。

---

## 常见问题

| 现象 | 处理 |
| --- | --- |
| 编译报 `cannot find 'Glass' in scope` / `glassEffect` 不存在 | Xcode 版本低于 26。升级 Xcode（需要 iOS 26 SDK），这是液态玻璃 API 的硬性要求 |
| 构建报签名错误 | 在 Xcode → Signing & Capabilities 里选 Team、改一个全球唯一的 Bundle Identifier |
| 安装后提示「未受信任的开发者」 | 设置 → 通用 → VPN 与设备管理 → 信任你的证书 |
| 某首歌直接跳到下一首 | 网易云（VIP / 无版权）与酷我都取不到直链，属正常；顶部会弹提示 |
| 榜单 / 搜索加载失败 | 接口是公开 Web 接口，偶发限流；下拉刷新或稍等重试 |
| 歌词不同步 | 歌词按 LRC 时间戳走本地时钟；部分歌曲只有原词没有时间轴时显示「暂无歌词」 |
| 后台播放没声音 | 确认没有在控制中心把「豆豆音乐」静音；App 使用 `.playback` 音频会话，锁屏后继续播放 |
| 免费账号 7 天后打不开 | 重新 ⌘R 安装；本地数据不会丢 |

---

## 作者信息

- 作者：**曹逗逗**
- 软件内展示位置：**设置 → 关于卡片（「作者：曹逗逗」）**、设置页底部署名、`Info.plist` 的 `NSHumanReadableCopyright`（`© 2026 曹逗逗 · 豆豆音乐`）。

## 构建状态

本工程在 Windows 环境下生成（没有 Xcode / Swift 工具链），已完成静态自检（`tools/check_project.py`：对象引用、括号配平、资源完整性全部通过），但 **尚未在 Xcode 里实际编译**——Windows 上无法产出 arm64 Mach-O，IPA 必须在 macOS 上出（见上面的「出 IPA」三种方式；没有 Mac 就用 GitHub Actions 云端那条）。首次在 Mac 上打开时若 Xcode 对 iOS 26 SDK 的 `glassEffect` 签名细节有出入，只会影响 `LiquidGlass.swift` 里 `#if compiler(>=6.2)` + `if #available(iOS 26.0, *)` 那一个分支，按编译器提示微调即可；其余代码均为 iOS 17 起稳定 API。Xcode 16 上编译会自动跳过该分支（毛玻璃回退）。
