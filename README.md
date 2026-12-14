<p align="center"><img src="Art/DockGlow.png" width="96" alt="DockGlow"></p>
<h1 align="center">DockGlow</h1>
<p align="center">Make Dock running indicators visible on dark wallpapers.</p>
<p align="center"><a href="https://github.com/KarstenRodgers/DockGlow/releases/latest">Download for macOS</a> · <a href="https://karstenrodgers.github.io/DockGlow/">Live demo</a> · <a href="#简体中文">简体中文</a></p>

## Dock indicators hard to see after upgrading to macOS 26 or 27?

After upgrading to **macOS 26 or macOS 27**, you may find that the small dots beneath running apps are nearly invisible on a dark wallpaper. The apps are still running and the indicators are enabled, but macOS can leave the dots black instead of automatically switching them to white against the darker background.

DockGlow checks the wallpaper behind each running app’s Dock indicator. It adds a white dot over dark areas and leaves the original indicator visible over light areas. The dots let clicks pass through to the Dock. Quit DockGlow to remove them.

[Why the dots look missing and how to check your Dock settings](docs/macos-26-27-dock-indicators.md)

## Install

1. Download the universal DMG from [Releases](https://github.com/KarstenRodgers/DockGlow/releases/latest). DockGlow requires macOS 14 or later. The DMG includes Apple silicon and Intel builds.
2. Open the DMG, drag **DockGlow** to **Applications**, then launch it from there.
3. Keep **Show indicators for open applications** enabled in macOS Dock settings. Look for three small squares with two dots underneath in the menu bar. Automatic mode is on by default.

**Signing and compatibility.** The app is ad hoc signed and has not been notarized by Apple. macOS may block the first launch. You can also [build from source](#build-from-source). Tested on Apple silicon with macOS 27.2.1. The macOS 26 scenario has not been independently tested. The Intel build was cross-compiled and has not been tested on an Intel Mac.

## Settings

Click the DockGlow menu bar icon and choose **Settings… → Language**. Choose **English**, **简体中文**, **繁體中文**, or **System Default**. Changes apply immediately and persist across launches. If the current menu is in Chinese, look for **设置…** or **設定…**.

<img src="docs/settings-en.png" width="440" alt="DockGlow settings with the language menu, brightness threshold, and indicator size and position controls">

The menu bar also provides quick access to these controls.

| English | Simplified Chinese | What it does |
| --- | --- | --- |
| Automatic | 随壁纸自动反白 | Shows a white dot when the local relative luminance falls below the threshold. The default is 0.18. |
| Brightness Threshold | 反白范围 | Choose dark areas only (仅深色), standard (标准), or include midtones (含中等亮度). |
| Always White | 始终反白 | Shows white dots for all running apps, regardless of wallpaper. |
| Size and Position | 大小和位置 | Adjust the diameter, distance from the screen edge, and offset along the Dock. |
| Use Accessibility for Positioning… | 使用辅助功能定位… | Reads icon positions and running states from the Dock with your permission. |
| Estimate Minimized Windows | 估算最小化窗口数量 | Accounts for window thumbnails without Accessibility permission. Turn this off if a hidden window is misidentified. |
| Refresh Wallpaper and Layout | 重新读取壁纸和布局 | Checks the current wallpaper and icon positions again. |
| Open at Login | 登录时启动 | Starts DockGlow when you sign in. Off by default. |
| Pause or resume | 暂停显示 / 继续显示 | Hides or restores the white dots without quitting. |
| Quit DockGlow | 退出 DockGlow | Closes the utility and removes all overlays. |

## Privacy and limitations

DockGlow reads local wallpaper files, Dock preferences and window geometry. It checks mouse clicks near window controls and the Dock locally to anticipate layout changes. No click history is saved. It does not record your screen, modify Dock files, or send data over the network.

- **Positioning.** By default, DockGlow estimates positions from Dock preferences and the list of running apps. This requires no Accessibility permission. The default alignment was calibrated with a fixed bottom Dock, 73 pt icons, and a 2× Retina display. Minimized windows, recent apps, magnification, and a crowded Dock can shift the dots.
- **Auto-hide and alignment.** With auto-hide enabled, the default mode pauses the overlay. For Handoff, moving icons or persistent misalignment, choose **Use Accessibility for Positioning…** and allow DockGlow in **System Settings → Privacy & Security → Accessibility**. The dots may lag briefly during animations.
- **Wallpaper sampling.** DockGlow assumes a centered image that fills the screen. For aerial wallpapers it uses a local preview or, if unavailable, the first video frame. Video playback, different Spaces, other scaling modes, and Dock transparency can affect the match. If the wallpaper cannot be read, the menu shows a notice and all dots temporarily turn white.
- **System updates.** Changes to the way macOS stores Dock and wallpaper preferences may affect detection.

## Build from source

Install Xcode or the Command Line Tools with the macOS SDK. No third-party packages are required. Run these commands in the project directory.

```sh
./build.command
open build/DockGlow.app
```

Keep the Dock visible and turn off auto-hide before running the local sampling and positioning checks.

```sh
build/DockGlow.app/Contents/MacOS/DockGlow --verify
build/DockGlow.app/Contents/MacOS/DockGlow --verify-languages
build/DockGlow.app/Contents/MacOS/DockGlow --verify-alignment
```

Run `./package.command` to create a universal DMG and a SHA-256 checksum file in `build/`.

---

## 简体中文

[在线演示](https://karstenrodgers.github.io/DockGlow/zh.html) · [返回英文安装说明](#install) · [下载 macOS 版](https://github.com/KarstenRodgers/DockGlow/releases/latest)

### 升级到 macOS 26 或 27 后，深色壁纸下的 Dock 状态指示灯看不见了？

升级到 **macOS 26 或 macOS 27** 后，换上深色壁纸，Dock 栏里正在运行的 App 图标下方的小黑点可能几乎看不见。即使系统已开启「显示已打开应用程序的指示灯」，macOS 也可能没有根据壁纸亮度自动反白。黑点仍然存在，只是和深色背景混在了一起，很难一眼判断哪些 App 正在运行。

DockGlow 会逐个检查运行中 App 的 Dock 指示灯附近的壁纸亮度。暗处显示白点，亮处保留系统原有指示灯。白点不会挡住鼠标点击，退出 DockGlow 即可恢复原样。

[开发记录及排查方法：Dock 底部的小黑点为什么看不清？](docs/macos-26-27-dock-indicators.md#简体中文)

### 安装

1. 从 [Releases](https://github.com/KarstenRodgers/DockGlow/releases/latest) 下载通用版 DMG。需要 macOS 14 或更高版本，安装包包含 Apple 芯片和 Intel 两种架构。
2. 打开 DMG，将 **DockGlow** 拖入「应用程序」文件夹，再从那里启动。
3. 请保持 macOS 的 Dock 运行指示灯开启。在菜单栏找到三个小方块、下方有两个点的图标。默认已开启「随壁纸自动反白」。

**签名与兼容性**　应用采用本地临时签名，未经 Apple 公证，首次打开时系统可能阻止启动。你也可以[从源码构建](#从源码构建)。已在搭载 Apple 芯片的 Mac 上用 macOS 27.2.1 实测。macOS 26 尚未独立实测。Intel 版本已交叉编译，尚未在 Intel Mac 上测试。

### 菜单设置

点击菜单栏的 DockGlow 图标，选择 **设置… → 语言**。支持 English、简体中文、繁體中文和跟随系统。切换立即生效，重启后保留选择。英文界面选择 **Settings… → Language**，繁体中文界面选择 **設定… → 語言**。

<img src="docs/settings-zh.png" width="440" alt="DockGlow 中文设置窗口，可选择语言、调整反白范围和白点大小位置">

| 菜单 | 作用 |
| --- | --- |
| 随壁纸自动反白 | 局部相对亮度低于阈值时显示白点，默认阈值为 0.18。 |
| 反白范围 | 可选「仅深色」「标准」或「含中等亮度」。 |
| 始终反白 | 无论壁纸亮度如何，所有运行中的 App 都显示白点。 |
| 大小和位置 | 调整直径、距屏幕边缘的距离及沿 Dock 的偏移。 |
| 使用辅助功能定位… | 经你授权后，从 Dock 读取图标位置和运行状态。 |
| 估算最小化窗口数量 | 无需辅助功能权限即可估算缩略图占用的空间。如果隐藏的窗口被误判，可关闭此项。 |
| 重新读取壁纸和布局 | 重新检查当前壁纸和图标位置。 |
| 登录时启动 | 登录后自动启动 DockGlow，默认关闭。 |
| 暂停显示 / 继续显示 | 暂时隐藏或恢复白点，应用继续运行。 |
| 退出 DockGlow | 关闭应用并移除全部白点。 |

### 隐私与限制

DockGlow 在本机读取壁纸文件、Dock 偏好设置和窗口几何信息，并在本地判断鼠标是否点击了窗口控制区域或 Dock，以便及时跟随布局变化。程序不保存点击记录。它不录屏，不修改 Dock 文件，也不通过网络发送数据。

- **定位**　默认根据 Dock 偏好和运行中的 App 估算位置，无需辅助功能权限。默认位置按屏幕底部固定显示、图标为 73 pt 的 2× Retina 布局校准。窗口最小化、近期应用排序变化、图标放大和过长的 Dock 都可能造成偏移。
- **自动隐藏与位置偏移**　Dock 开启自动隐藏时，默认模式会暂停绘制。如果使用接力、图标移动或持续错位，请选择「使用辅助功能定位…」，在「系统设置 → 隐私与安全性 → 辅助功能」中允许 DockGlow。动画过程中可能短暂滞后。
- **壁纸取样**　普通壁纸按居中填充取样。航拍壁纸优先使用本地预览图，缺失时尝试读取视频首帧。视频播放、不同桌面空间、其他缩放方式和 Dock 透明混色可能影响匹配。无法读取壁纸时，菜单会显示提示，所有指示灯暂时反白。
- **系统更新**　macOS 存储 Dock 和壁纸偏好设置的方式可能随版本变化，影响识别效果。

### 从源码构建

安装 Xcode 或带 macOS SDK 的命令行工具后，在项目目录执行以下命令。构建脚本不依赖第三方包。

```sh
./build.command
open build/DockGlow.app
```

运行本地取样和定位检查前，请关闭自动隐藏，保持 Dock 可见。

```sh
build/DockGlow.app/Contents/MacOS/DockGlow --verify
build/DockGlow.app/Contents/MacOS/DockGlow --verify-languages
build/DockGlow.app/Contents/MacOS/DockGlow --verify-alignment
```

运行 `./package.command` 可在 `build/` 目录生成通用版 DMG 和 SHA-256 校验文件。
