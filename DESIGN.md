# 开发说明

## 从识别到写入

1. `ScreenDDC.c` 枚举外置 DCPAVServiceProxy，检查 EDID 基本块头、校验和及厂商 GBT。仅产品码 `0x3219` 且名称恰为 `MO32U24` 的设备进入扩展模式。连接代数仅在内存中有效，扫描期间不保存原始 EDID 到磁盘。
2. `Monitor.swift` 中的 Wire actor 串行调用 C 接口。扫描会撤销旧的写入范围。切换目标时，必须先从新目标读到有效值，通用模式才允许修改该项目。显示器型号相同也会按连接区分。
3. `Controller.swift` 管理刷新、页面、确认框与方案。切换或重扫时取消旧请求，确认操作绑定发起时的设备和会话。物理按键命令只发送一次。通用设备只显示可读的项目，不尝试厂商扩展。
4. `DisplayModes.swift` 使用 CoreGraphics。仅在厂商和产品码匹配唯一且没有镜像时允许预览。开始预览、确认或回滚前，重新验证 CoreGraphics 目标和物理连接。预览 15 秒后尝试回滚，保留的更改持续至注销。

## 增加型号

先确认通用模式能读取哪些标准 VCP 项。需要新扩展时，请提供该机型的独立证据及人工核实的指令范围。在 C 驱动、Monitor、界面与离线测试中同时限定适用机型。避免根据名称前缀套用另一台显示器的私有指令。

将合成 EDID 用于测试，覆盖错厂商、错产品码、同名双屏、换屏、异常回复及范围边界。请勿贡献实体设备序列号、固件、商业字体或厂商图标。

## 本地验证

`bash test.sh` 使用离线 C 测试和 Swift 模拟设备。交互测试在未显示的窗口中验证滑块。运行 `bash build.sh` 时会生成独立图标、显示器插图、应用包和临时签名。测试通过后还需在目标硬件上验证真实功能。

保留原 bundle identifier 以便原用户继续使用方案。新机型的方案按产品码和型号分类，同款设备共用方案列表。应用方案仍需手动确认。

## 界面与预览

`Language.swift` 根据应用偏好和系统语言顺序选择英文或简体中文。应用偏好只影响界面，用户自定义的模式名称和方案名称保持原样。菜单、提示语和控件使用同一组选项。切换语言时 SwiftUI 重建界面，AppKit 同时重建菜单。

`bash preview.sh` 在 `build/previews/` 生成英文截图。运行 `bash preview.sh build/previews-zh zh-Hans` 可检查中文界面。`Tools/Previews.swift` 在离屏窗口中渲染实际视图，使用模拟显示器和示例读数。`Tools/Gallery.swift` 为两组视图添加窗口外框和背景。更新文档前，请核对图片，再将 `overview.png` 和 `tools.png` 复制到 `docs/`。

## UI and preview builds

The app stores its own language preference. It keeps user-defined profile and picture mode names intact. The SwiftUI view and AppKit menus update together.

Run `bash preview.sh` to render the English UI in `build/previews/`. Run `bash preview.sh build/previews-zh zh-Hans` for Simplified Chinese. The preview tool uses offscreen app views, simulated monitors and sample readings. It adds the window frames and background separately. Review the rendered images before copying `overview.png` and `tools.png` to `docs/`.
