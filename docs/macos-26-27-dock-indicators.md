# Dock running indicators hard to see on dark wallpapers after upgrading to macOS 26 or 27

[Download DockGlow](https://github.com/KarstenRodgers/DockGlow/releases/latest) · [Settings](../README.md#settings) · [简体中文](#简体中文)

The small dots under your Dock icons tell you which apps are running. After upgrading to macOS 26 or macOS 27, you may notice that these dots seem to disappear when you choose a dark wallpaper. On an affected desktop, the dots stay black even where the wallpaper is almost black. macOS does not automatically turn them white to maintain contrast in that area.

## Check whether the dots are missing or just hard to see

1. Open **System Settings → Desktop & Dock**. Check that **Show indicators for open applications** is enabled.
2. Leave a few apps running. Temporarily switch to a light wallpaper and look under the same icons.
3. If you can see the dots on the light background, switch back to the dark wallpaper. If they fade into the background again, the issue is contrast. If there are no dots on either wallpaper, check the system setting first. DockGlow pauses when the system indicators are disabled.

## What the original screenshot showed

On a Mac running macOS 27.2.1, six black indicators were visible on close inspection. On the 2× Retina screenshot, each was just eight pixels across, with its center 22 pixels from the bottom edge. The pixels around one dot were close to RGB (49, 50, 51). The black dot was there, but it was difficult to pick out at normal viewing distance.

Those measurements explain why a fixed white dot is only part of the answer. A single wallpaper can have dark water behind one icon and bright sky behind another. DockGlow estimates the local brightness at each position and adds a white overlay only where needed. A click passes through the overlay to the Dock.

## Try the fix

Open DockGlow and leave **Automatic** enabled. To cover a wider range of backgrounds, choose **Settings… → Brightness Threshold → Include Midtones**. For animated aerial wallpapers, DockGlow samples a preview or the first frame. If the scene changes too much, try **Always White**.

If a dot shifts after you minimize a window, try **Use Accessibility for Positioning…**. Quit DockGlow at any time to return to the original indicators. The initial alignment was tested on macOS 27.2.1. The macOS 26 case has not been tested separately.

---

## 简体中文

### 升级 macOS 26 或 macOS 27 后，深色壁纸下 Dock 状态指示灯看不见怎么办？

升级系统后，有些人会发现，换成深色壁纸，Dock 栏里正在运行的应用图标下方的小黑点就像消失了一样。即使打开了系统的运行指示灯，macOS 也可能没有根据壁纸区域的明暗自动反白。黑点落在接近黑色的背景上，很难看出哪些应用还在运行。

### 先判断是指示灯关闭了，还是黑点看不清

1. 打开「系统设置 → 桌面与程序坞」，确认已启用显示已打开应用程序指示灯的选项。
2. 保持几个 App 运行，临时换一张浅色壁纸，观察同一排图标下方的小点。
3. 如果浅色壁纸上能看到黑点，换回深色壁纸又看不清，问题就在于对比度。如果两种壁纸都看不到，先检查系统开关。关闭系统指示灯时，DockGlow 也会暂停显示。

### 开发记录

在 macOS 27.2.1 的实测截图里，放大后能找到 6 个纯黑色的运行指示灯。在这张 2× Retina 截图上，每个点直径只有 8 像素，中心距底边 22 像素。其中一个点周围的背景色约为 RGB (49, 50, 51)，正常观看时很容易忽略。

同一张壁纸里，一个图标下方可能是深色的海面，另一个下方却是明亮的天空。因此，DockGlow 会分别估算每个指示灯附近的亮度，只在暗处覆盖白点。鼠标点击仍会传给 Dock。

### 如何改善

打开 DockGlow，保持「随壁纸自动反白」。如果中等亮度的背景也看不清，选择「设置… → 反白范围 → 含中等亮度」。航拍壁纸使用预览图或视频首帧取色，画面变化较大时可以选择「始终反白」。

最小化窗口后若白点错位，可以启用「使用辅助功能定位…」。退出 DockGlow 即可恢复原来的显示效果。已在 macOS 27.2.1 上实测定位，macOS 26 尚未单独验证。
