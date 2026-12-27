# GIGABYTE Control Center for macOS

Control brightness and volume, switch between GIGABYTE monitors and save profiles on your Mac.<br>
在 Mac 上调节技嘉显示器的亮度与音量，切换多台显示器，保存常用设置。

**[Download 2.1.0 · 下载应用][zip]**　[SHA-256][checksum]　[English](#english) · [简体中文](#简体中文) · [Build from source · 源码构建](#build)

Apple silicon · macOS 14+ · Unofficial / 非官方 · [MIT](LICENSE)

![Standard controls on M32U in light mode and extended controls on MO32U24 in dark mode / 浅色通用面板与深色扩展面板](docs/overview.png)

![Display picker and MO32U24 remote / 多屏选择与 MO32U24 按键遥控](docs/tools.png)

*The app previews use simulated displays and readings. Only MO32U24 has been tested on hardware.*<br>
*效果图由应用界面渲染，使用模拟设备和读数。目前仅 MO32U24 经过实机测试。*

## English

### Get started

Unzip the Apple silicon build and open the app. The build is ad hoc signed and has no Apple notarization. If macOS blocks it, [build from source](#build) with your security settings intact. No drivers or login items are installed. To uninstall, press ⌘Q and remove the app.

Enable **DDC/CI** in the monitor’s on-screen menu. If the display is missing, try a direct connection to your Mac and press **⌘R**. Some docks and adapters block DDC/CI. Firmware and picture mode can also affect which controls appear.

The app follows your preferred system languages on first launch. Choose **… → Language** in the top-right corner to switch between English and Simplified Chinese. The app remembers your choice.

### Compatibility

| Display | Controls | Test coverage |
| --- | --- | --- |
| GIGABYTE with EDID manufacturer ID `GBT` | Brightness, contrast, sharpness, hardware volume and mute when supported. Input source is read-only. | Simulated devices, including the M32U example |
| MO32U24 with product ID `0x3219` and exact model name | Also supports the joystick remote, picture modes, inputs, KVM, PIP/PBP, gaming and on-screen menu settings. | Detection and reads on hardware. Earlier builds also tested brightness writes and the menu button. Other extended functions remain unverified. |
| Multiple displays | Select one display at a time. Connection numbers distinguish identical names. | Simulated switching, disconnects and reconnects |

Standard mode checks only the six settings above and shows those with valid readings. Sliders require a reported maximum of 1–100. Input codes vary by model, so port names are approximate. The app uses private macOS `IOAVService` interfaces that may change after an update. Intel Macs are unsupported.

### Everyday controls

- **Displays** · A single display is selected automatically. With several connected, choose one, then click its model name on Home to switch. If it disconnects, control stops. Select it again if prompted.
- **Sliders** · Release to write the value and read it back. The visible Home panel refreshes while idle. Volume and mute apply to the monitor’s hardware.
- **Profiles** · Save supported brightness, contrast, sharpness and volume settings. Displays of the same model share profiles. The app checks support again when you apply a profile and never applies one on launch.
- **Display Settings** · Preview resolution and refresh rate. Without confirmation within 15 seconds, the app tries to restore the previous mode. Mirroring or ambiguous product IDs can prevent changes.
- **Shortcuts** · ⌘1 Home · ⌘R Refresh · ⌘9 Profiles · ⌘Q Quit

**Before switching inputs or KVM**, eject USB storage attached to the monitor. The picture, keyboard or mouse may switch away from your Mac. Use the monitor’s physical buttons to switch back. Remote actions depend on the open menu. **Down** in the MO32U24 main menu can turn off the display. Check the [monitor manual][manual] first.

### Privacy and feedback

Profiles, custom picture mode names and your language preference stay on your Mac. The app sends no telemetry. Manual links open in your browser. It uses system fonts by default and can load supported personal fonts from `~/Library/Application Support/DisplayPanel/PersonalFonts/`. No fonts, firmware or manufacturer assets are bundled.

[Report compatibility][issues] with your model, firmware, connection and working controls. Omit serial numbers, raw EDIDs and personal information. This independent community project has no affiliation with or endorsement from GIGABYTE. All trademarks belong to their owners.

## 简体中文

### 开始使用

解压 Apple 芯片版应用包后打开应用。此版本采用本地临时签名，未经 Apple 公证。如果 macOS 阻止打开，可以[从源码构建](#build)，无需关闭系统安全保护。应用不安装驱动或登录项。卸载时按 ⌘Q 退出，再移除应用包。

请在显示器菜单中开启 **DDC/CI**。如果找不到显示器，试试直连 Mac，再按 **⌘R**。部分扩展坞或转接器无法传递 DDC/CI 指令。固件和图像模式也会影响可用功能。

首次打开时，界面跟随系统首选语言。点右上角 **… → 语言**，可在简体中文和英文之间切换。应用会记住你的选择。

### 兼容范围

| 显示器 | 可用功能 | 验证范围 |
| --- | --- | --- |
| EDID 厂商标识为 `GBT` 的技嘉显示器 | 按支持情况开放亮度、对比度、锐度、硬件音量和静音。输入源只读。 | 使用模拟设备测试，图中的 M32U 也是模拟示例 |
| 产品码为 `0x3219` 且型号名称完全匹配的 MO32U24 | 另有摇杆遥控、图像模式、输入切换、KVM、双画面、游戏辅助和菜单设置。 | 已实机验证识别和读取。早期版本还验证了亮度写入和菜单中键，其余扩展功能尚未逐项实测。 |
| 多台显示器 | 每次选择一台控制，同名设备按连接编号区分。 | 已模拟测试切换、断开和重连 |

通用模式只读取上述六项设置，仅显示读数有效的项目。滑块要求显示器返回的上限在 1 到 100 之间。各型号的输入端口编号可能不同，名称仅供参考。应用依赖 macOS 非公开的 `IOAVService` 接口，系统升级可能影响通信。暂不支持 Intel Mac。

### 日常操作

- **切换显示器** · 只连接一台时自动选中。连接多台时先选一台，之后点主页型号即可切换。当前显示器断开后，应用会停止对它的操作。如果再次出现选屏页，请重新选择。
- **调节滑块** · 松开后写入并读回数值。主页可见且空闲时会定期刷新。音量和静音控制显示器硬件。
- **我的方案** · 保存可用的亮度、对比度、锐度和音量。同款显示器共用方案。应用方案前会再次检查支持范围，启动时不会自动套用。
- **桌面显示** · 预览分辨率和刷新率。15 秒内未确认，应用会尝试恢复原设置。镜像或产品码重复导致无法唯一识别屏幕时，暂停更改。
- **快捷键** · ⌘1 主页 · ⌘R 刷新 · ⌘9 我的方案 · ⌘Q 退出

**切换输入源或 KVM 前**，请安全推出接在显示器上的 USB 存储设备。切换后，画面或键鼠可能离开 Mac，可用机身按键切回。遥控方向键的作用取决于当前菜单，在 MO32U24 主菜单中按**向下**可能关闭显示器。操作前请查阅[机型使用手册][manual]。

### 隐私与反馈

方案、自定义图像模式名称和语言偏好保存在本机。应用不上传设备信息，外部手册链接由默认浏览器打开。界面默认使用系统字体，也可从 `~/Library/Application Support/DisplayPanel/PersonalFonts/` 加载支持的自备字体。项目不分发字体、固件或厂商素材。

欢迎在 [Issues][issues] 反馈型号、固件、连接方式和能正常使用的功能。请省略原始 EDID、序列号和个人信息。本项目由社区独立开发，与技嘉无隶属或授权关系。相关商标归各权利人所有。

<a id="build"></a>
## Build from source · 源码构建

Install Apple’s Command Line Tools, then run these commands in Terminal.<br>
安装 Apple 命令行开发工具后，在终端执行以下命令。

```sh
git clone https://github.com/supkamudy/gigabyte-monitor-control.git
cd gigabyte-monitor-control
bash test.sh
bash build.sh
open "build/GIGABYTE Control Center.app"
```

Tests use synthetic EDIDs, simulated displays and an offscreen AppKit window. The build uses Swift, Clang and system frameworks with no third-party packages.<br>
测试使用合成 EDID、模拟显示器和离屏 AppKit 窗口。构建使用 Swift、Clang 和系统框架，无需第三方依赖。

[Development notes · 开发说明](DESIGN.md) · [VCP codes · 指令列表](https://www.ddcutil.com/vcpinfo_output/) · [Inputs · 端口说明](https://www.ddcutil.com/faq/) · [M32U protocol · 协议记录](https://github.com/ayufan-research/gigabyte-m32u-ddcctl)

[zip]: https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.1.0-macOS-arm64.zip
[checksum]: https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.1.0-macOS-arm64.zip.sha256
[manual]: https://www.gigabyte.com/Support/Monitor
[issues]: https://github.com/supkamudy/gigabyte-monitor-control/issues/new/choose
