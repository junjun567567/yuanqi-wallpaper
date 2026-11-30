# GitHub Actions 云编译 · 纯网页操作手册

**全程不碰命令行。** 只需要浏览器。

目标：从 Windows 上产出一个能装进 iPhone 的 IPA。

总耗时约 25 分钟，其中 6~15 分钟是等云端编译。

---

## 操作总览

| 步骤 | 在哪做 | 耗时 |
|---|---|---|
| 1. 建仓库 | github.com | 1 分钟 |
| 2. 上传 `ios` 文件夹 | 网页拖拽 | 3 分钟 |
| 3. 网页新建 workflow 文件 | 网页编辑器 | 5 分钟 |
| 4. 等编译 | Actions 页面 | 6~15 分钟 |
| 5. 下载 IPA | Actions 页面底部 | 1 分钟 |
| 6. 装到手机 | Sideloadly 图形界面 | 5 分钟 |

---

## 第 1 步：建仓库

1. 浏览器打开 https://github.com/new
2. **Repository name** 填：`yuanqi-wallpaper`
3. 下面选 **Public**
   - 只有公开仓库的 macOS runner 免费
   - 私有仓库按 $0.08/分钟计费
4. **下面三个勾全部不要勾**（Add a README / Add .gitignore / Choose a license）
   - 勾了会和后面上传的文件打架
5. 点绿色 **Create repository**

完成后页面会显示一个空仓库，中间有一段「Get started by creating a new file or uploading an existing file」。

---

## 第 2 步：上传 ios 文件夹

### 2.1 打开上传页

在空仓库页面，点中间的 **uploading an existing file** 链接。

或者直接访问：`https://github.com/<你的用户名>/yuanqi-wallpaper/upload/main`

### 2.2 拖文件夹

打开文件资源管理器，进到：

```
C:\Users\Administrator\Desktop\AIpassport
```

把里面的 **`ios` 文件夹整个**拖进浏览器的虚线框区域。

> 关键点：拖的是**文件夹本身**，不是里面的文件。
> Chrome / Edge 会自动把 `YuanqiWallpaper/Core/JSSource.swift` 这样的
> 多级路径一起带上去。如果只是把文件一个个拖，所有文件会平铺在根目录，
> 编译必然失败。

拖进去后，页面上会列出待上传的文件清单，**应该看到 29 个文件**，路径长这样：

```
ios/.gitignore
ios/Package.swift
ios/project.yml
ios/README.md
ios/GITHUB_ACTIONS.md
ios/make_icon.py
ios/lint_swift.py
ios/check_workflow.py
ios/verify_fixtures.py
ios/Tests/YuanqiCoreTests/ParserTests.swift
ios/YuanqiWallpaper/Info.plist
ios/YuanqiWallpaper/App/YuanqiApp.swift
ios/YuanqiWallpaper/Core/JSSource.swift
ios/YuanqiWallpaper/Core/NuxtPage.swift
ios/YuanqiWallpaper/Core/Wallpaper.swift
ios/YuanqiWallpaper/Core/YuanqiParser.swift
ios/YuanqiWallpaper/Core/MediaCrypto.swift
ios/YuanqiWallpaper/Services/YuanqiAPI.swift
ios/YuanqiWallpaper/Services/WallpaperStore.swift
ios/YuanqiWallpaper/Services/Downloader.swift
ios/YuanqiWallpaper/Services/ImageLoader.swift
ios/YuanqiWallpaper/UI/ContentView.swift
ios/YuanqiWallpaper/UI/WallpaperCard.swift
ios/YuanqiWallpaper/UI/DetailView.swift
ios/YuanqiWallpaper/UI/SettingsView.swift
ios/YuanqiWallpaper/Assets.xcassets/Contents.json
ios/YuanqiWallpaper/Assets.xcassets/AccentColor.colorset/Contents.json
ios/YuanqiWallpaper/Assets.xcassets/AppIcon.appiconset/Contents.json
ios/YuanqiWallpaper/Assets.xcassets/AppIcon.appiconset/AppIcon.png
```

**看到 29 个、路径带斜杠**就对了。

### 2.3 提交

1. 底部 **Commit changes** 框里填：`上传 iOS 工程`
2. 确认选的是 **Commit directly to the `main` branch**
3. 点绿色 **Commit changes**

### 2.4 验证结构

回到仓库首页，点进 `ios` → `YuanqiWallpaper` → `Core`，
能看到 `JSSource.swift` 等 5 个文件 ⇒ 目录结构正确。

如果点进去发现是空的、或者文件全在 `ios/` 根下平铺着 ⇒ 结构错了，
删掉重新按 2.2 拖文件夹。

---

## 第 3 步：网页新建 workflow 文件

`.github` 是隐藏目录，**拖拽上传器会跳过它**，所以这个文件必须手动建。

### 3.1 新建文件

仓库首页 → 右上 **Add file** 下拉 → **Create new file**

### 3.2 文件名要打全路径

在文件名输入框里直接敲（斜杠会自动建目录）：

```
.github/workflows/ios.yml
```

> 敲到第一个 `/` 时，输入框上方会提示 "Create .github/"，继续敲完即可。

### 3.3 粘贴内容

把下面整段粘进编辑区（也可以打开本地的
`C:\Users\Administrator\Desktop\AIpassport\.github\workflows\ios.yml`
用记事本 Ctrl+A Ctrl+C 复制）：

```yaml
name: iOS Build

on:
  push:
    branches: [main, master]
  pull_request:
  workflow_dispatch:

jobs:
  build:
    name: Build iOS
    runs-on: macos-15
    timeout-minutes: 45

    steps:
      - uses: actions/checkout@v4

      - name: Toolchain
        run: |
          echo "== xcodebuild =="
          xcodebuild -version
          echo "== swift =="
          swift --version
          echo "== iphoneos sdk =="
          xcrun --sdk iphoneos --show-sdk-version
          echo "== cpu arch =="
          uname -m
          echo "== repo tree =="
          ls -la
          ls -la ios | head -40

      - name: Install XcodeGen
        run: |
          set -uo pipefail
          export HOMEBREW_NO_AUTO_UPDATE=1
          export HOMEBREW_NO_INSTALL_CLEANUP=1
          if brew install xcodegen 2>/dev/null && command -v xcodegen >/dev/null; then
            echo "xcodegen via brew: $(xcodegen --version)"
            exit 0
          fi
          echo "brew failed, fallback to release binary"
          mkdir -p "$RUNNER_TEMP/xcodegen"
          curl -fsSL -o "$RUNNER_TEMP/xcodegen.zip" \
            https://github.com/yonaskolb/XcodeGen/releases/latest/download/xcodegen.zip
          unzip -q "$RUNNER_TEMP/xcodegen.zip" -d "$RUNNER_TEMP/xcodegen"
          mkdir -p "$HOME/.local/bin"
          cp -R "$RUNNER_TEMP/xcodegen/xcodegen"/* "$HOME/.local/bin/"
          echo "$HOME/.local/bin" >> "$GITHUB_PATH"
          chmod +x "$HOME/.local/bin/xcodegen" || true

      - name: Verify XcodeGen
        run: xcodegen --version

      - name: Generate Xcode project
        working-directory: ios
        run: |
          set -euo pipefail
          xcodegen generate --spec project.yml
          echo "--- generated ---"
          ls -la
          xcodebuild -list -project YuanqiWallpaper.xcodeproj

      - name: Core logic tests
        continue-on-error: true
        working-directory: ios
        run: |
          set -o pipefail
          swift test --parallel 2>&1 | tail -60

      - name: Build for Simulator
        working-directory: ios
        run: |
          set -o pipefail
          xcodebuild \
            -project YuanqiWallpaper.xcodeproj \
            -scheme YuanqiWallpaper \
            -configuration Release \
            -destination 'generic/platform=iOS Simulator' \
            -derivedDataPath build-sim \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY="" \
            build 2>&1 | tail -120

      - name: Zip simulator app
        run: |
          set -euo pipefail
          APP="ios/build-sim/Build/Products/Release-iphonesimulator/YuanqiWallpaper.app"
          ls -la "$(dirname "$APP")"
          ditto -c -k --sequesterRsrc --keepParent "$APP" "$GITHUB_WORKSPACE/YuanqiWallpaper-simulator.zip"
          ls -lh "$GITHUB_WORKSPACE/YuanqiWallpaper-simulator.zip"

      - name: Build for Device (unsigned)
        working-directory: ios
        run: |
          set -o pipefail
          xcodebuild \
            -project YuanqiWallpaper.xcodeproj \
            -scheme YuanqiWallpaper \
            -configuration Release \
            -destination 'generic/platform=iOS' \
            -derivedDataPath build-dev \
            CODE_SIGNING_ALLOWED=NO \
            CODE_SIGNING_REQUIRED=NO \
            CODE_SIGN_IDENTITY="" \
            build 2>&1 | tail -120

      - name: Package unsigned IPA
        run: |
          set -euo pipefail
          PRODUCTS="ios/build-dev/Build/Products/Release-iphoneos"
          ls -la "$PRODUCTS"
          rm -rf "$RUNNER_TEMP/Payload"
          mkdir -p "$RUNNER_TEMP/Payload"
          cp -R "$PRODUCTS/YuanqiWallpaper.app" "$RUNNER_TEMP/Payload/"
          cd "$RUNNER_TEMP"
          zip -qry "$GITHUB_WORKSPACE/YuanqiWallpaper-unsigned.ipa" Payload
          ls -lh "$GITHUB_WORKSPACE/YuanqiWallpaper-unsigned.ipa"
          unzip -l "$GITHUB_WORKSPACE/YuanqiWallpaper-unsigned.ipa" | head -20

      - name: Upload artifacts
        if: always()
        uses: actions/upload-artifact@v4
        with:
          name: ios-build
          path: |
            YuanqiWallpaper-unsigned.ipa
            YuanqiWallpaper-simulator.zip
          if-no-files-found: warn
          retention-days: 14
```

> 缩进必须用**空格**，不能是 Tab。GitHub 编辑器默认还是空格，
> 如果你是从记事本粘过去的，确认一下没把 Tab 带进去。
> 粘完上面会显示 `YAML` 高亮，如果显示成纯文本说明缩进坏了。

### 3.4 提交

底部填 `添加 iOS 云编译流水线` → **Commit changes**

提交的同时 workflow 会被识别，Actions 里会立刻开始跑。

---

## 第 4 步：看编译

### 4.1 进 Actions

仓库页顶部有一排标签：Code / Issues / Pull requests / **Actions** / Projects ...

点 **Actions**。

左侧列表会出现 **iOS Build**。

### 4.2 三种触发方式

| 场景 | 操作 |
|---|---|
| 刚建完 workflow | 自动跑（第 3 步的提交包含这个文件） |
| 想重跑 | 点进运行记录 → 右上 **Re-run all jobs** |
| 改了代码想编 | Actions → iOS Build → **Run workflow** → 选 `main` → 绿色按钮 |

### 4.3 看步骤

点进那条运行记录，左边能看到 10 个步骤：

```
Toolchain                打印 Xcode / SDK 版本
Install XcodeGen         brew 装，失败回落官方二进制
Verify XcodeGen
Generate Xcode project   生成 .xcodeproj
Core logic tests         23 条纯逻辑单测（红也不影响出包）
Build for Simulator      模拟器构建
Zip simulator app
Build for Device         真机构建，未签名
Package unsigned IPA
Upload artifacts
```

点任一步能展开看实时日志。日志里中文会显示成乱码，这是 runner 的
locale 问题，不影响构建。

等 6~15 分钟，全部变绿就成功了。

---

## 第 5 步：下载 IPA

1. 在运行详情页，**滚到最底部**
2. 看到 **Artifacts** 区块
3. 点 **ios-build** 下载（下下来是个 zip）
4. 解压，得到两个文件：

```
YuanqiWallpaper-unsigned.ipa      ← 装手机用这个
YuanqiWallpaper-simulator.zip     ← 模拟器用，你不需要
```

Artifact 只保留 14 天，过期要重跑一次。

---

## 第 6 步：装到 iPhone

未签名 IPA 要在本地现场签名。Windows 上最省事的是 **Sideloadly**，全图形界面。

### 6.1 装两个软件

1. **Sideloadly** — https://sideloadly.io
2. **iTunes** — 苹果官网下桌面版
   - 注意：**不要**用 Microsoft Store 里那个
   - 去 https://www.apple.com/itunes/download/win64 下
   - Sideloadly 靠 iTunes 的驱动跟手机通信

### 6.2 手机开开发者模式

设置 → 隐私与安全性 → **开发者模式** → 打开 → 重启手机

iOS 18 以上重启后还要再进这个页面确认一次。

### 6.3 签名安装

1. 数据线连手机，手机上点「信任此电脑」
2. 打开 Sideloadly
3. **IPA File** 那一栏，点旁边文件夹图标，选 `YuanqiWallpaper-unsigned.ipa`
4. **Apple ID** 填你的 Apple ID（免费的就行）
5. 点 **Start**
6. 弹窗要密码 → 输入
   - 密码只用来跟苹果服务器换取签名证书，本机不保存
7. 等 1~3 分钟，日志出现 `Done.` 就好了

### 6.4 信任证书

第一次打开 App 会提示「未受信任的开发者」。去：

设置 → 通用 → VPN 与设备管理 → 开发者 App → 点你的 Apple ID → **信任**

然后就能正常打开了。

### 免费账号的两个限制

| 限制 | 说明 |
|---|---|
| 7 天过期 | App 打不开时，Sideloadly 再签一次即可，**不用重新编译** |
| 最多 3 个 App | 同一 Apple ID 同时最多 3 个自签应用 |

想免掉 7 天限制需要付费开发者账号（$99/年）。

---

## 常见问题

### 上传后文件平铺在根目录

拖的是文件不是文件夹。删掉重新拖 `ios` 文件夹本身。

### 拖拽没反应 / 没有虚线框

换 Chrome 或 Edge。或者用下面的 github.dev 方式。

### 创建文件名时打不出 `.github/`

先敲 `.`（英文句点），GitHub 会提示 "Create .github/"，
点它的提示继续敲 `/workflows/ios.yml`。

### Actions 里看不到 iOS Build

- 确认文件在 `.github/workflows/ios.yml`（截图核对路径，别漏了前面的点）
- 确认文件名是 `ios.yml`，不是 `ios.yaml.txt`
- 去 Actions 页面按 F5 刷新一下
- 如果提示 "Invalid workflow file"，是缩进被 Tab 污染了

### 编译报 scheme not found

`Generate Xcode project` 那步失败了。点开看日志，
通常是 `project.yml` 没上传成功。

### 编译报 No signing certificate found

`CODE_SIGNING_ALLOWED=NO` 那几行没粘全，重新核对第 3.3 节内容。

### Core logic tests 是红的

不影响。这个步骤设了 `continue-on-error: true`，
单测挂了照样会出 IPA。

### 构建绿了但没有 Artifacts

`Upload artifacts` 那步的 `path` 对不上产物名。核对 3.3 节最后一段。

### 下载的 IPA 是 0 字节或解压报错

Artifact 下载中断了，重新点一次。

---

## 备选：用 github.dev 网页版 VS Code

拖拽不灵的时候用这个，它支持建隐藏目录、支持拖文件夹进资源管理器。

1. 仓库首页按一下键盘的 **`.`** 键（英文句点）
2. 页面会变成网页版 VS Code，地址栏变成 `github.dev/...`
3. 左边资源管理器里，把 `ios` 文件夹拖进去
4. 再拖 `项目根/.github` 文件夹进去（这次能带隐藏目录）
5. 左边出现蓝色数字角标 ⇒ 点开 **Source Control** 面板
6. 填提交信息 → 点 **✓ Commit & Push**

这种方式可以把 `ios/` 和 `.github/` 一起传，省掉第 3 步手打 YAML。

---

## 附：这个 App 的定位

IPA 能装、能跑、能下壁纸，但**上不了 App Store**：它下载的是第三方平台内容，
审核会按「未授权内容分发」拒掉。自签自用是它唯一的正确用法。

iOS 只允许系统设置里指定 Live Photo 当动态壁纸，
所以 App 内部做完解密后是把 MP4 存进相册，你在相册里再操作。
