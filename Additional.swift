import SwiftUI

struct InputPane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Sources()
            Block("键鼠共享") {
                SwitchRow("启用 KVM 键", 0xe06a)
                Rule()
                Row("当前 USB 上行") {
                    Text(p.upstream).foregroundStyle(.secondary)
                    KVMButton()
                }
                if p.value(0xe06a) == 1 {
                    Rule()
                    Row("切换目标") { target }
                }
            }
            Block("输入配对") {
                Choice("USB-B 对应画面", 0xe06b, inputNames)
                Rule()
                Choice("USB-C 对应画面", 0xe06c, inputNames)
            }
            Block("") {
                Choice("音频来源", 0xe02e, ["主画面", "副画面", "自动"])
            }
            Note("切换 KVM 可能同时切走画面和 USB 设备。可用显示器底部的 KVM 键或摇杆切回。")
        }
    }

    @ViewBuilder private var target: some View {
        if p.reading || p.busy {
            Text("同步中…").foregroundStyle(.secondary)
        } else if p.canKVM {
            let toB = p.value(0xe069) == 1
            Text((toB ? "USB-B" : "USB-C") + " · " + p.source(toB ? 0xe06b : 0xe06c))
                .foregroundStyle(.secondary)
        } else if let b = p.value(0xe06b), b == p.value(0xe06c), inputNames.indices.contains(b) {
            Text("请配对不同的输入源").foregroundStyle(Ink.warning)
        } else {
            Text("未读取完整配对").foregroundStyle(.secondary)
        }
    }
}

struct MultiPane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        let mode = p.value(0xe00e)
        let dual = mode == 1 || mode == 2
        VStack(alignment: .leading, spacing: 14) {
            Block("画面布局") {
                Choice(
                    "双画面模式", 0xe00e, ["关闭", "画中画 · PIP", "并排 · PBP"],
                    active: dual || p.value(0xe053) == 0)
                Rule()
                Row("主画面") {
                    Text(p.source()).foregroundStyle(.secondary)
                    if dual {
                        Button("交换画面…") { p.swap() }
                            .buttonStyle(ActionStyle())
                            .disabled(p.busy || p.reading || !p.online)
                    }
                }
                Rule()
                Choice("副画面", 0xe00f, inputNames, active: dual)
                Rule()
                Choice("音频来源", 0xe02e, ["主画面", "副画面", "自动"], active: dual)
            }
            if mode == 1 {
                Block("画中画窗口") {
                    Choice("大小", 0xe014, ["小", "中", "大"], active: mode == 1)
                    Rule()
                    Choice("位置", 0xe015, (1...4).map { "位置 \($0)" }, active: mode == 1)
                }
            }
            Block("显示信号") {
                Row("桌面刷新率") {
                    Text(p.current?.rateText ?? "未读取").foregroundStyle(.secondary)
                    Button("桌面显示") { p.go(.desktop) }.buttonStyle(ActionStyle())
                }
                Rule()
                Row("可变刷新率") {
                    flag(0xe00c)
                    Button("游戏辅助") { p.go(.game) }.buttonStyle(ActionStyle())
                }
                Rule()
                Row("HDR") { flag(0xe053) }
            }
            if !dual {
                Note("双画面需要两路输入信号。请关闭 HDR 和可变刷新率，必要时尝试 60 Hz。")
            }
        }
    }

    private func flag(_ code: Int) -> some View {
        let value = p.value(code)
        return Text(value == 1 ? "已开启" : value == 0 ? "已关闭" : "未读取")
            .foregroundStyle(.secondary)
    }
}

struct GamePane: View {
    @EnvironmentObject private var p: Panel

    var body: some View {
        let is120 = abs((p.current?.hz ?? 0) - 120) < 0.5
        VStack(alignment: .leading, spacing: 14) {
            Block("动态与暗部") {
                GaugeRow("AI 黑平衡", 0xe002, max: 15)
                Rule()
                GaugeRow("超级分辨率", 0xe00d, max: 4)
                Rule()
                SwitchRow("可变刷新率（VRR）", 0xe00c)
                Rule()
                SwitchRow(is120 ? "超清动态" : "超清动态（仅限 120 Hz）", 0xe00a, active: p.value(0xe00a) == 1 || is120)
                Rule()
                Row("桌面刷新率") {
                    Text(p.current?.rateText ?? "未读取").foregroundStyle(.secondary)
                    Button("设置刷新率") { p.go(.desktop) }.buttonStyle(ActionStyle())
                }
            }
            Block("准心与计时") {
                Choice("准心辅助", 0xe037, ["关闭", "准心 1", "准心 2", "准心 3", "准心 4"])
                Rule()
                SwitchRow("显示实时刷新率", 0xe022)
                Rule()
                Choice("游戏计时器", 0xe023, ["关闭", "正计时", "倒计时"])
                Rule()
                SwitchRow("游戏计数器", 0xe028)
            }
            HStack(spacing: 12) {
                Note("按中键再向右，可设置更多游戏辅助功能。")
                Spacer(minLength: 0)
                Button("按键遥控") { p.go(.remote) }.buttonStyle(ActionStyle())
            }
        }
    }
}
