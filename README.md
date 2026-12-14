<p align="center"><img src="Art/DockGlow.png" width="96" alt="DockGlow"></p>
<h1 align="center">DockGlow</h1>
<p align="center">让深色壁纸上的 macOS Dock 运行指示灯更清晰。<br>
A macOS menu bar utility that turns running-app indicators white over dark wallpaper.</p>

## 安装

1. 从 [Releases](https://github.com/KarstenRodgers/DockGlow/releases/latest) 下载通用版 DMG，支持 macOS 14 及以上版本的 Apple Silicon 和 Intel Mac。
2. 打开磁盘映像，将 DockGlow 拖入 Applications 文件夹，随后从「应用程序」中启动。
3. 在菜单栏找到三个小方块、下方有两个点的图标。默认已启用「随壁纸自动反白」。请保持 macOS 的 Dock 运行指示灯开启。

发行版采用本地临时签名，未经过 Apple 公证，首次打开时系统可能会阻止启动。如果希望自行检查并编译代码，请参考下方步骤。

## 工作原理

DockGlow 从壁纸文件读取颜色，对每个运行中 App 的指示灯附近独立采样。它在暗处绘制可穿透点击的白点，亮处保留系统指示灯。退出后白点即消失。工具不修改 Dock 文件，不录屏，不向网络发送数据。

| 菜单 | 作用 |
| --- | --- |
| 随壁纸自动反白 | 局部相对亮度低于阈值时显示白点，默认阈值为 0.18 |
| 反白范围 | 可选仅深色、标准或含中等亮度 |
| 始终反白 | 忽略壁纸亮度，在所有运行指示灯上显示白点 |
| 大小和位置 | 调整直径、距屏幕边缘的距离及沿 Dock 的偏移 |
| 使用辅助功能定位 | 从 Dock 读取图标位置与运行状态，需用户单独授权 |
| 登录时启动 | 默认关闭，可按需启用 |

## 定位与限制

- 默认通过 Dock 偏好和正在运行的 App 估算位置，无需辅助功能权限。固定在屏幕底部、图标为 73 pt 的 2× Retina 布局已做实机校准。窗口最小化到 Dock、近期应用排序变化、图标放大和过长的 Dock 都可能导致偏移。
- 开启自动隐藏时，默认模式暂停绘制。要跟随图标移动，可从菜单启用辅助功能定位，并在「系统设置 → 隐私与安全性 → 辅助功能」中允许 DockGlow。动画过程中可能短暂滞后。
- 普通壁纸按居中填充取样。航拍壁纸优先使用本地预览图，缺失时尝试视频首帧。实时画面、不同桌面空间、非居中填充和 Dock 透明混色可能与取样结果不同。无法读取壁纸时暂时反白，菜单中会提示。
- Dock 和壁纸的偏好存储格式可能随 macOS 版本变化。实机验证环境为 Apple Silicon，Intel 版本仅经过交叉编译。

## 从源码构建

安装 Xcode 或带 macOS SDK 的命令行工具后，在项目目录执行以下命令。构建脚本不依赖第三方包。

```sh
./build.command
open build/DockGlow.app
```

运行本地采样和布局检查时，请保持 Dock 固定显示。

```sh
build/DockGlow.app/Contents/MacOS/DockGlow --verify
```

运行 `./package.command` 可生成通用版 DMG 和对应的 SHA-256 校验文件，输出位于 `build/`。
