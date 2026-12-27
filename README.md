# GIGABYTE Control Center for macOS

在 Mac 上调节技嘉显示器的亮度和音量，管理多台屏幕，保存常用设置。

**非官方开源项目** · Apple 芯片 · macOS 14+ · 简体中文 · [MIT](LICENSE) · [English](docs/English.md)

**[下载 2.0.0 应用包 · macOS arm64](https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.0.0-macOS-arm64.zip)**　[SHA-256 校验值](https://github.com/supkamudy/gigabyte-monitor-control/raw/refs/heads/downloads/GIGABYTE-Control-Center-2.0.0-macOS-arm64.zip.sha256)　[应用包对应的源代码](https://github.com/supkamudy/gigabyte-monitor-control/tree/b98d618fc69903da0bf3856224780059bdfae384)

解压后打开应用。这个安装包从公开源码本地编译，使用临时签名，未经 Apple 公证。若 macOS 阻止运行，可按下方步骤从源码构建。

<p align="center">
  <img src="docs/standard.png" width="45%" alt="通用模式，按显示器实际返回值显示六项控制">
  <img src="docs/extended.png" width="45%" alt="MO32U24 扩展模式的深色界面">
</p>

左图演示通用模式，右图演示 MO32U24 扩展模式。界面截图使用模拟数据。

## 兼容范围

| 设备 | 功能 | 验证情况 |
| --- | --- | --- |
| 外置技嘉显示器，EDID 厂商为 `GBT` | 按有效读数开放亮度、对比度、锐度、音量、静音。输入源只读 | 已用合成设备测试，其他实体型号待验证 |
| MO32U24，产品码 `0x3219` 且名称完全匹配 | 另有摇杆遥控、图像模式、输入切换、KVM、双画面、游戏辅助和菜单设置 | 实机验证识别及读数，早期版本验证过亮度写入和菜单中键。其余扩展功能未逐项实测 |
| 多台同型号或不同型号的屏幕 | 选择当前控制目标，同名设备按连接编号 | 多屏切换和热插拔已用模拟设备测试 |

使用 Apple 芯片 Mac，连接支持 DDC/CI 的显示器，并在机身菜单开启 DDC/CI。如果查不到显示器，优先尝试直接接入 Mac，再按 ⌘R。转接器、扩展坞、固件和当前图像模式都会影响可用功能。应用依赖 macOS 非公开的 IOAVService 接口，系统升级可能影响通信。暂不支持 Intel Mac。

通用模式只尝试读取六个标准项目。连续数值要求有效上限在 1 到 100 之间。输入源的端口编号可能因型号不同而变化，因此仅供参考。参考 [ddcutil 的 VCP 列表](https://www.ddcutil.com/vcpinfo_output/)和[输入端口说明](https://www.ddcutil.com/faq/)。

## 从源码运行

安装 Apple 命令行开发工具后，在终端执行以下命令。构建使用 Swift、Clang 和系统框架，无第三方包依赖。

```sh
git clone https://github.com/supkamudy/gigabyte-monitor-control.git
cd gigabyte-monitor-control
bash test.sh
bash build.sh
open "build/GIGABYTE Control Center.app"
```

无需安装系统驱动或关闭系统安全保护。应用可移至「应用程序」，卸载时按 ⌘Q 退出后移除应用包。

## 操作

- 只连接一台时自动选中。多台时先选择显示器，之后点主页型号即可切换。当前设备断开后，应用会停止对它的操作。若重新出现选屏页，请重新选择。
- 拖动滑块并松开后写入，随后读取硬件值。音量与静音针对显示器硬件。窗口可见且空闲时，主面板会定期读取当前值。
- 点「我的方案」保存可用的亮度、对比度、锐度和音量。同款显示器共用方案列表，应用时会再次检查支持范围。启动不会自动套用。
- 「桌面显示」可预览分辨率和刷新率。15 秒内未确认会尝试恢复原设置。镜像或多台相同产品码的屏幕无法唯一对应时，暂停更改桌面模式。
- ⌘1 返回主页，⌘R 重新读取，⌘9 打开方案，⌘Q 完全退出。

<p align="center">
  <img src="docs/select.png" width="38%" alt="选择要控制的屏幕">
  <img src="docs/remote.png" width="38%" alt="MO32U24 的按键遥控">
</p>

**切换输入或 KVM 前**，先安全推出连接在显示器上的存储设备。切换后画面或键鼠可能离开 Mac，可用物理按键切回。遥控方向键取决于机身菜单的位置，主菜单中向下可能关机。请对照[机型使用手册](https://www.gigabyte.com/Support/Monitor)操作。

## 隐私和贡献

不上传设备信息，不安装登录项。应用在本机保存方案和自定义名称，外部手册链接由默认浏览器打开。界面采用系统字体，支持从 `~/Library/Application Support/DisplayPanel/PersonalFonts/` 加载自备字体。项目不分发字体、固件或厂商素材。

欢迎通过 [Issues](https://github.com/supkamudy/gigabyte-monitor-control/issues/new/choose) 反馈型号、固件、连接方式及有效功能。请省略原始 EDID、序列号和个人信息。扩展适配请参考[开发说明](DESIGN.md)和 [M32U 协议记录](https://github.com/ayufan-research/gigabyte-m32u-ddcctl)。

本项目由社区独立开发，与 GIGABYTE 无隶属或授权关系。相关商标归各权利人所有。
