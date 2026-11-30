# 元气壁纸 iOS

元气壁纸下载器的原生 iOS 版。SwiftUI + async/await，纯 Foundation 解析 NUXT 载荷，
无第三方依赖。

> 这个目录是**完整可编译工程**，不是片段。`ios/YuanqiWallpaper/` 下 16 个 Swift
> 文件全部落地，`xcodegen generate` 之后直接 `xcodebuild`。

## Android/Windows 之外为什么单独做一份

原项目是 PyQt5 桌面程序。iOS 没有 Python 运行时可用（App Store 不允许解释器下载
代码），所以解析层重写成 Swift，逐函数对应：

| Python | Swift |
|---|---|
| `extract_group` | `JSLiteralParser.group` |
| `split_top_level` | `JSLiteralParser.splitTopLevel` |
| `parse_object` | `JSLiteralParser.object` |
| `iife_args` | `JSLiteralParser.iifeArgs` |
| `parse_list` | `YuanqiParser.parseList` |
| `parse_detail` | `YuanqiParser.parseDetail` |
| `decrypt` | `MediaCrypto.decrypt` |
| `mp4_valid` | `MediaCrypto.mp4Valid` |
| `media_urls` | `YuanqiAPI.mediaURLs` |
| `download` | `Downloader.download` |

## 目录

```
ios/
├── project.yml                  XcodeGen 工程描述
├── Package.swift                SwiftPM：Core 层单独可测
├── YuanqiWallpaper/
│   ├── App/YuanqiApp.swift      入口
│   ├── Core/                    纯逻辑，全部只 import Foundation
│   │   ├── JSSource.swift       JS 字面量解析（配平/切分/反转义/IIFE 形参）
│   │   ├── NuxtPage.swift       __NUXT__ 载荷访问器
│   │   ├── YuanqiParser.swift   列表页 / 详情页 → 模型
│   │   ├── Wallpaper.swift      数据模型 + 画质降级链 + 进度结构
│   │   └── MediaCrypto.swift    16 字节循环 XOR + MP4 box 链校验
│   ├── Services/
│   │   ├── YuanqiAPI.swift      站点访问 + 直链推导 + CDN 兜底
│   │   ├── WallpaperStore.swift 列表状态机（分页/去重/下拉刷新）
│   │   ├── Downloader.swift     URLSessionDownloadTask + 真实进度 + 相册写入
│   │   └── ImageLoader.swift    缩略图两级缓存 + RemoteImage
│   ├── UI/
│   │   ├── ContentView.swift    卡片墙 + 分类胶囊 + 画质菜单
│   │   ├── WallpaperCard.swift  卡片 + 进度环 + 本地标记
│   │   ├── DetailView.swift     大图预览 + 三档下载 + 导出
│   │   └── SettingsView.swift   画质偏好 + 本地文件管理
│   ├── Info.plist
│   └── Assets.xcassets/
├── Tests/YuanqiCoreTests/       23 条纯逻辑单测
├── make_icon.py                 生成占位 App 图标
├── lint_swift.py                无 Mac 时的静态自检
└── verify_fixtures.py           用 Python 参考实现核对同一份 fixture
```

## 构建

### 有 Mac

```bash
brew install xcodegen
cd ios
xcodegen generate
open YuanqiWallpaper.xcodeproj
```

真机跑之前把 Signing 里的 Team 换成自己的（免费 Apple ID 也行，7 天有效）。

### 没 Mac：GitHub Actions

仓库根目录的 `.github/workflows/ios.yml` 已经写好，推送即编译，产物两份：

- `YuanqiWallpaper-unsigned.ipa` — 用这个装手机，Sideloadly / AltStore 自签
- `YuanqiWallpaper-simulator.zip` — 模拟器 `.app`

公开仓库的 macOS runner 免费。**完整操作步骤见 [GITHUB_ACTIONS.md](GITHUB_ACTIONS.md)。**

### 没 Mac：本地先验逻辑

`Core/` 不碰 UIKit，所以 Windows 上装了 Swift 工具链就能跑单测：

```powershell
cd ios
swift test
```

没装 Swift 工具链时，用 Python 参考实现跑同一份 fixture：

```powershell
python verify_fixtures.py   # 对照断言，应输出 ALL FIXTURE EXPECTATIONS MATCH
python lint_swift.py        # 括号配平 / iOS 16 越界 API / Core 层纯净性
```

## 与原版的行为差异

| 项 | 桌面版 | iOS 版 |
|---|---|---|
| 预览 | 20 帧 webp 逐帧播放 | AVPlayer 静音循环预览片 |
| 下载 | 全量读内存 | `URLSessionDownloadTask` → 临时文件 → 校验 → 落盘 |
| 进度 | `progress(got, total)` 回调 | delegate `didWriteData` 真实字节 |
| 存壁纸 | 直接写 `~/Pictures` | 写 `Documents/Yuanqi` + `PHAssetCreationRequest` 进相册 |
| 多任务 | 线程池 `workers` | 单任务串行（iOS 后台限制） |
| 3D scene | 解 ZIP 到目录 | 存 `.zwb` 原件，iOS 无桌面场景运行时 |

`.zwb` 是 Windows 平台的 3D 场景包，iOS 上没有对应运行时，所以只保留原始文件。
同理，iOS 系统不允许第三方 App 设置「动态壁纸」——系统只接受 Live Photo 且需用户
手动在设置里指定。App 内的做法是把解密后的 MP4 存进相册，用户可从相册侧设置。

## 解密

站点对 `live/*.mp4` 整文件做 16 字节循环 XOR，密钥全站一致：

```
64 6a 6b 38 26 24 64 66 60 32 32 33 6a 73 6a 68
```

`MediaCrypto` 用 16 张 256 字节查找表分路处理，等价于 Python 的
`bytes.translate`。判断依据不是「有没有 encrypt_type 标记」，而是 box 链：

1. 先看是不是明文（`ftyp` 魔数 + box 链闭合）
2. 不是就 XOR 一遍再验
3. 还不对就退预览片

## 版权

壁纸版权归原作者与平台所有，仅供个人使用。
