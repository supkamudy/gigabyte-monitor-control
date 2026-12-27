import SwiftUI
import AppKit

private struct WindowHandle: NSViewRepresentable {
    final class DragView: NSView {
        override func mouseDown(with event: NSEvent) { window?.performDrag(with: event) }
    }
    func makeNSView(context: Context) -> DragView { DragView() }
    func updateNSView(_ view: DragView, context: Context) {}
}

struct Header: View {
    @EnvironmentObject var panel: Panel
    var body: some View {
        ZStack {
            WindowHandle()
            Text(panel.page == .quick ? appName : panel.page.title)
                .font(face(14, 600)).lineLimit(1).allowsHitTesting(false)
            HStack(spacing: 4) {
                if panel.page != .quick {
                    Button {
                        panel.back()
                    } label: {
                        Image(systemName: "chevron.left").frame(width: 30, height: 30)
                    }.keyboardShortcut("[", modifiers: .command)
                        .help("返回    ⌘[").accessibilityLabel("返回")
                }
                Spacer()
                Button {
                    panel.refresh()
                } label: {
                    Group {
                        if panel.busy || panel.reading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                        }
                    }.frame(width: 26, height: 30)
                }.disabled(panel.busy || panel.reading).keyboardShortcut("r", modifiers: .command)
                    .accessibilityLabel("刷新").help("重新读取显示器    ⌘R")
                Menu {
                    Button {
                        panel.go(.profiles)
                    } label: {
                        Label("我的方案", systemImage: Page.profiles.symbol)
                    }
                    .disabled(panel.selected == nil)
                    Toggle(
                        "窗口置顶",
                        isOn: Binding(
                            get: { panel.pinned },
                            set: { v in
                                panel.pinned = v
                                NSApp.windows.first { $0.title == appName }?.level = v ? .floating : .normal
                            }))
                    Divider()
                    Button {
                        let link = panel.extended ? manual : "https://www.gigabyte.com/Support/Monitor"
                        if let url = URL(string: link) { NSWorkspace.shared.open(url) }
                    } label: {
                        Label(panel.extended ? "显示器使用手册" : "技嘉显示器官网", systemImage: "book")
                    }
                } label: {
                    Image(systemName: panel.pinned ? "pin.circle.fill" : "ellipsis.circle")
                }.menuStyle(.borderlessButton).menuIndicator(.hidden)
                    .fixedSize().frame(width: 27, height: 30).help("更多操作").accessibilityLabel("更多操作")
            }.buttonStyle(.borderless).font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary).padding(.leading, 80).padding(.trailing, 14)
        }.frame(height: 45)
    }
}

struct Navigate: View {
    @EnvironmentObject var p: Panel
    let page: Page
    var detail: String?
    @LocalState private var hovering = false
    init(_ page: Page, _ detail: String? = nil) { self.page = page; self.detail = detail }
    var body: some View {
        Button {
            p.go(page)
        } label: {
            HStack(spacing: 10) {
                Symbol(page.symbol)
                Text(page.title).font(face(p.page == .quick ? 14 : 13, 500))
                Spacer()
                if let detail { Text(detail).lineLimit(1).foregroundStyle(.secondary) }
                Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.tertiary).accessibilityHidden(true)
            }.frame(minHeight: p.page == .quick ? 45 : 42)
                .padding(.horizontal, 9)
                .background(Color.primary.opacity(hovering ? 0.05 : 0), in: RoundedRectangle(cornerRadius: 8))
                .contentShape(Rectangle()).padding(.horizontal, -9)
        }.buttonStyle(.plain).onHover { hovering = $0 }
    }
}

struct MorePane: View {
    @EnvironmentObject var p: Panel
    var body: some View {
        VStack(spacing: 14) {
            Block("") {
                Navigate(.image); Rule()
                Navigate(.desktop, p.current?.rateText); Rule()
                Navigate(.input, p.online ? p.source() : nil); Rule()
                Navigate(.dual); Rule()
                Navigate(.game); Rule()
                Navigate(.system)
            }
            Block("") {
                Navigate(.profiles, p.profiles.isEmpty ? nil : String(p.profiles.count))
                Rule()
                Row("窗口置顶", icon: "pin") {
                    Toggle(
                        "窗口置顶",
                        isOn: Binding(
                            get: { p.pinned },
                            set: { v in
                                p.pinned = v
                                NSApp.windows.first { $0.title == appName }?.level = v ? .floating : .normal
                            })
                    ).labelsHidden().controlSize(.small)
                }
            }
        }
    }
}

struct PanelView: View {
    @EnvironmentObject var panel: Panel
    @Environment(\.colorScheme) private var scheme
    @LocalState private var notice: String?
    var body: some View {
        VStack(spacing: 0) {
            Header()
            GeometryReader { proxy in
                ScrollView {
                    Group {
                        switch panel.page {
                        case .quick: QuickPane(room: proxy.size.height)
                        case .remote: RemotePane()
                        case .image: PicturePane()
                        case .input: InputPane()
                        case .dual: MultiPane()
                        case .game: GamePane()
                        case .desktop: DesktopPane()
                        case .system: SettingsPane()
                        case .more: MorePane()
                        case .profiles: ProfilesPane()
                        }
                    }.frame(maxWidth: 535, alignment: .topLeading)
                        .padding(.horizontal, 22).padding(.top, panel.page == .quick ? 0 : 8)
                        .padding(.bottom, 18).frame(maxWidth: .infinity)
                }.id(panel.page).id(panel.selected?.id)
            }
            if panel.warning {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                    Text(panel.message).font(face(12)).fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Button("重试") { panel.refresh() }.buttonStyle(.link).disabled(panel.reading || panel.busy)
                }.padding(.horizontal, 22).padding(.vertical, 11)
            } else if let notice {
                Text(notice).font(face(12, 500)).foregroundStyle(.secondary)
                    .padding(.horizontal, 20).padding(.bottom, 10).multilineTextAlignment(.center)
            }
        }.frame(minWidth: 428, minHeight: 470)
            .background(
                scheme == .dark ? Color(white: 0.116) : Color(.sRGB, red: 0.955, green: 0.956, blue: 0.968)
            ).styled().ignoresSafeArea()
            .task(id: panel.message) {
                let text = panel.message
                guard !panel.warning, text.hasPrefix("已发送") || text.hasPrefix("已确认应用") else {
                    notice = nil
                    return
                }
                notice = text
                do { try await Task.sleep(for: .seconds(3)); notice = nil } catch {}
            }
            .sheet(item: $panel.confirm) { item in
                VStack(alignment: .leading, spacing: 12) {
                    Text(item.title).font(face(16, 600))
                    Text(item.note).lineSpacing(3).foregroundStyle(.secondary).fixedSize(
                        horizontal: false, vertical: true)
                    HStack {
                        Spacer()
                        Button("取消") { panel.confirm = nil }.keyboardShortcut(.defaultAction)
                        Button(item.action) {
                            panel.confirm = nil; item.perform()
                        }
                    }.padding(.top, 4)
                }.dialog().onExitCommand { panel.confirm = nil }
            }
    }
}
