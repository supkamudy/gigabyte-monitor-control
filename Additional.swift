import SwiftUI

private var audioSources: [String] {
    [L("主画面", "Main"), L("副画面", "Secondary"), L("自动", "Automatic")]
}

struct InputPane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Sources()
            Block(L("键鼠共享", "Keyboard & Mouse")) {
                SwitchRow(L("启用 KVM 键", "Enable KVM Button"), 0xe06a)
                Rule()
                Row(L("当前 USB 上行", "USB Upstream")) {
                    Text(p.upstream).foregroundStyle(.secondary)
                    KVMButton()
                }
                if p.value(0xe06a) == 1 {
                    Rule()
                    Row(L("切换目标", "Switch to")) { target }
                }
            }
            Block(L("输入配对", "Input Pairing")) {
                Choice(L("USB-B 对应画面", "USB-B Input"), 0xe06b, inputNames)
                Rule()
                Choice(L("USB-C 对应画面", "USB-C Input"), 0xe06c, inputNames)
            }
            Block("") {
                Choice(L("音频来源", "Audio Source"), 0xe02e, audioSources)
            }
            Note(
                L(
                    "切换 KVM 可能同时切走画面和 USB 设备。可用显示器底部的 KVM 键或摇杆切回。",
                    "Switching KVM may move video and USB devices to another computer. Use the monitor’s KVM button or joystick to switch back."
                ))
        }
    }

    @ViewBuilder private var target: some View {
        if p.reading || p.busy {
            Text(L("同步中…", "Updating…")).foregroundStyle(.secondary)
        } else if p.canKVM {
            let toB = p.value(0xe069) == 1
            Text((toB ? "USB-B" : "USB-C") + " · " + p.source(toB ? 0xe06b : 0xe06c))
                .foregroundStyle(.secondary)
        } else if let b = p.value(0xe06b), b == p.value(0xe06c), inputNames.indices.contains(b) {
            Text(L("请配对不同的输入源", "Choose different inputs")).foregroundStyle(Ink.warning)
        } else {
            Text(L("未读取完整配对", "Pairing unavailable")).foregroundStyle(.secondary)
        }
    }
}

struct MultiPane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        let mode = p.value(0xe00e)
        let dual = mode == 1 || mode == 2
        VStack(alignment: .leading, spacing: 14) {
            Block(L("画面布局", "Layout")) {
                Choice(
                    L("双画面模式", "Mode"), 0xe00e,
                    [
                        L("关闭", "Off"), L("画中画 · PIP", "Picture in Picture (PIP)"),
                        L("并排 · PBP", "Side by Side (PBP)"),
                    ],
                    active: dual || p.value(0xe053) == 0)
                Rule()
                Row(L("主画面", "Main Input")) {
                    Text(p.source()).foregroundStyle(.secondary)
                    if dual {
                        Button(L("交换画面…", "Swap Inputs…")) { p.swap() }
                            .buttonStyle(ActionStyle())
                            .disabled(p.busy || p.reading || !p.online)
                    }
                }
                Rule()
                Choice(L("副画面", "Secondary Input"), 0xe00f, inputNames, active: dual)
                Rule()
                Choice(L("音频来源", "Audio Source"), 0xe02e, audioSources, active: dual)
            }
            if mode == 1 {
                Block(L("画中画窗口", "PIP Window")) {
                    Choice(
                        L("大小", "Size"), 0xe014, [L("小", "Small"), L("中", "Medium"), L("大", "Large")],
                        active: mode == 1)
                    Rule()
                    Choice(
                        L("位置", "Position"), 0xe015, (1...4).map { L("位置 \($0)", "Position \($0)") },
                        active: mode == 1)
                }
            }
            Block(L("显示信号", "Signal")) {
                Row(L("桌面刷新率", "Refresh Rate")) {
                    Text(p.current?.rateText ?? L("未读取", "Unavailable")).foregroundStyle(.secondary)
                    Button(L("桌面显示", "Display Settings")) { p.go(.desktop) }.buttonStyle(ActionStyle())
                }
                Rule()
                Row(L("可变刷新率", "Variable Refresh Rate")) {
                    flag(0xe00c)
                    Button(L("游戏辅助", "Gaming")) { p.go(.game) }.buttonStyle(ActionStyle())
                }
                Rule()
                Row("HDR") { flag(0xe053) }
            }
            if !dual {
                Note(
                    L(
                        "双画面需要两路输入信号。请关闭 HDR 和可变刷新率，必要时尝试 60 Hz。",
                        "Connect two video sources and turn off HDR and variable refresh rate. If needed, try 60 Hz."
                    ))
            }
        }
    }

    private func flag(_ code: Int) -> some View {
        let value = p.value(code)
        return Text(value == 1 ? L("已开启", "On") : value == 0 ? L("已关闭", "Off") : L("未读取", "Unavailable"))
            .foregroundStyle(.secondary)
    }
}

struct GamePane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        let is120 = abs((p.current?.hz ?? 0) - 120) < 0.5
        VStack(alignment: .leading, spacing: 14) {
            Block(L("动态与暗部", "Motion & Shadows")) {
                GaugeRow(L("AI 黑平衡", "AI Black Equalizer"), 0xe002, max: 15)
                Rule()
                GaugeRow(L("超级分辨率", "Super Resolution"), 0xe00d, max: 4)
                Rule()
                SwitchRow(L("可变刷新率（VRR）", "Variable Refresh Rate (VRR)"), 0xe00c)
                Rule()
                SwitchRow(
                    is120 ? L("超清动态", "Motion Clarity") : L("超清动态（仅限 120 Hz）", "Motion Clarity (120 Hz only)"),
                    0xe00a, active: p.value(0xe00a) == 1 || is120)
                Rule()
                Row(L("桌面刷新率", "Refresh Rate")) {
                    Text(p.current?.rateText ?? L("未读取", "Unavailable")).foregroundStyle(.secondary)
                    Button(L("设置刷新率", "Display Settings")) { p.go(.desktop) }.buttonStyle(ActionStyle())
                }
            }
            Block(L("准心与计时", "Crosshair & Timer")) {
                Choice(
                    L("准心辅助", "Crosshair"), 0xe037,
                    [L("关闭", "Off")] + (1...4).map { L("准心 \($0)", "Crosshair \($0)") })
                Rule()
                SwitchRow(L("显示实时刷新率", "Show Refresh Rate"), 0xe022)
                Rule()
                Choice(
                    L("游戏计时器", "Game Timer"), 0xe023,
                    [L("关闭", "Off"), L("正计时", "Count Up"), L("倒计时", "Count Down")])
                Rule()
                SwitchRow(L("游戏计数器", "Game Counter"), 0xe028)
            }
            HStack(spacing: 12) {
                Note(
                    L(
                        "按中键再向右，可设置更多游戏辅助功能。",
                        "For more gaming options, open Remote, press Menu, then press Right."))
                Spacer(minLength: 0)
                Button(L("按键遥控", "Remote")) { p.go(.remote) }.buttonStyle(ActionStyle())
            }
        }
    }
}
