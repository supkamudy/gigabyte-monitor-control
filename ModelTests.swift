// Compile with MockDDC.swift in place of the driver.
import Foundation
import AppKit
struct DesktopMode {
    var hz = 240.0
}
enum DesktopModes {
    static func current(for monitor: Monitor?) -> DesktopMode? { DesktopMode() }
}
@main @MainActor struct Tests {
    static func idle(_ m: Panel) async {
        for _ in 0..<1200 {
            if !m.reading && !m.busy { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        fatalError("time limit")
    }
    static func main() async {
        let language = InterfaceLanguage.shared
        let original = language.value
        precondition(PanelLanguage.resolve(nil, preferred: ["zh-Hans-CN", "en"]) == .chinese)
        precondition(PanelLanguage.resolve("en", preferred: ["zh-Hans-CN"]) == .english)
        precondition(PanelLanguage.resolve("bad", preferred: ["fr"]) == .english)
        language.select(.english, persist: false)
        precondition(Page.remote.title == "Remote" && Profile.items.first?.1 == "Brightness")
        language.select(.chinese, persist: false)
        precondition(Page.remote.title == "按键遥控" && Profile.items.first?.1 == "亮度")
        language.select(original, persist: false)
        print("Language resolution and live control labels passed.")
        let suite = "test.displaypanel." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        defer { prefs.removePersistentDomain(forName: suite) }
        let p = Panel(prefs: prefs)
        p.refresh()
        await idle(p)
        precondition(p.selected == fixtureMO && p.extended && p.online)
        precondition(Page.quick.codes == [0x10, 0x62, 0x8d, 0xe02d])
        precondition(Set(Page.profiles.codes) == Set(Profile.items.map { $0.0 }))
        p.go(.more, reload: false)
        p.go(.image, reload: false)
        p.back(); await idle(p)
        precondition(p.page == .more)
        p.back(); await idle(p)
        precondition(p.page == .quick && writes.isEmpty)
        p.go(.remote, reload: false)
        p.go(.quick, reload: false)
        p.back()
        precondition(p.page == .quick)
        print("Compact navigation, profile coverage and safe home checks passed.")
        for page in Page.allCases {
            p.go(page)
            await idle(p)
            precondition(p.online && !p.reading)
        }
        precondition(writes.isEmpty && p.source() == "USB-C" && p.upstream == "USB-C")
        // Simulate external adjustments. Background checks must only read.
        let now = Date().addingTimeInterval(20)
        fixtureValues[0x62] = 35
        p.go(.quick, reload: false)
        p.checkDisplayValues(now: now)
        try? await Task.sleep(for: .milliseconds(80))
        precondition(p.value(0x62) == 35 && writes.isEmpty)
        fixtureValues[0x62] = 44
        p.checkDisplayValues(now: now.addingTimeInterval(1))
        try? await Task.sleep(for: .milliseconds(80))
        precondition(p.value(0x62) == 35 && writes.isEmpty)
        p.go(.more, reload: false)
        p.checkDisplayValues(now: now.addingTimeInterval(20))
        try? await Task.sleep(for: .milliseconds(80))
        precondition(p.value(0x62) == 35 && writes.isEmpty)
        p.go(.image, reload: false)
        p.checkDisplayValues(now: now.addingTimeInterval(20))
        try? await Task.sleep(for: .milliseconds(80))
        precondition(p.value(0x62) == 44 && writes.isEmpty)
        p.go(.quick, reload: false)
        print("Read-only hardware refresh, page filtering and throttling passed.")
        p.change(0xe02d, 2, "input")
        precondition(p.confirm != nil && writes.isEmpty)
        p.confirm = nil
        p.kvm(); precondition(p.confirm != nil && writes.isEmpty)
        p.confirm = nil
        p.press(0xe061); precondition(p.confirm != nil && writes.isEmpty)
        p.confirm = nil
        p.change(0x10, 86, "test"); await idle(p)
        precondition(p.value(0x10) == 86 && writes.count == 1 && !p.warning)
        p.change(0xe030, 20, "delay"); await idle(p)
        precondition(writes.count == 2 && writes.last!.1 == 3 && p.value(0xe030) == 20)
        p.press(0xe05f); p.press(0xe05f); await idle(p)
        precondition(writes.count == 3 && writes.last!.0 == 0xe05f)
        ignore = true; p.change(0x10, 82, "non-responding"); await idle(p)
        precondition(p.value(0x10) == 86 && p.warning)
        ignore = false
        p.change(0xe02d, 2, "input")
        let request = p.confirm!
        p.confirm = nil; request.perform(); await idle(p)
        precondition(writes.count == 5 && p.source() == "DisplayPort")
        p.data[0xe032] = Reading(value: 8, maximum: 255)
        p.press(0xe060)
        precondition(p.confirm != nil && writes.count == 5)
        p.confirm = nil
        p.kvm()
        let switchRequest = p.confirm!
        p.confirm = nil
        fixtureValues[0xe069] = 0  // Simulate a physical KVM press while the prompt was visible.
        switchRequest.perform()
        await idle(p)
        precondition(writes.count == 5 && p.warning)
        p.kvm()
        let outdated = p.confirm!
        p.refresh()
        await idle(p)
        precondition(p.confirm == nil)
        outdated.perform()
        await idle(p)
        precondition(writes.count == 5)
        for status in [-1, -2, -3] {
            connectionStatus = status
            p.refresh(); await idle(p)
            precondition(!p.online && p.warning && p.data.isEmpty)
            p.change(0x10, 70, "blocked")
            p.press(0xe05f); await idle(p)
            precondition(writes.count == 5)
        }
        connectionStatus = 0
        writes.removeAll()
        readCodes.removeAll()
        let generic = Panel(prefs: prefs)
        let other = Monitor(id: 3, product: 0x1111, name: "Sample", extended: false)
        availableDisplays = [fixtureMO, fixtureBasic, other]
        generic.refresh()
        await idle(generic)
        precondition(generic.selected == nil && chosen == nil && readCodes.isEmpty)
        precondition(generic.displayName(other) != generic.displayName(fixtureBasic))
        unsupported = [0x12, 0x87]
        maxima = [0x62: 50]
        fixtureValues[0x62] = 32
        generic.select(fixtureBasic)
        await idle(generic)
        precondition(chosen == fixtureBasic && generic.online && !generic.extended)
        precondition(readCodes == Monitor.standardCodes)
        precondition(generic.source(0x60) == "HDMI 1")
        precondition(generic.profileItems.map { $0.0 } == [0x10, 0x62])
        for page in [Page.remote, .game, .more, .system, .dual, .input, .image] {
            generic.go(page)
            precondition(generic.page == .quick)
        }
        generic.press(0xe05f)
        generic.kvm()
        generic.swap()
        generic.change(0x60, 18, "input")
        generic.change(0x62, 51, "volume")
        generic.change(0x8d, 0, "mute")
        generic.change(0xe02d, 2, "input")
        generic.change(0x12, 20, "contrast")
        precondition(writes.isEmpty && generic.confirm == nil && !generic.busy)
        generic.saveProfile("Office")
        let saved = generic.profiles[0]
        precondition(saved.fields.count == 2)
        generic.change(0x62, 25, "volume")
        await idle(generic)
        precondition(writes.count == 1 && destinations.last == fixtureBasic.id && generic.value(0x62) == 25)
        generic.apply(saved)
        let stale = generic.confirm!
        generic.confirm = nil
        generic.select(other)
        await idle(generic)
        stale.perform()
        await idle(generic)
        precondition(generic.selected == other && writes.count == 1)
        generic.apply(saved)
        let apply = generic.confirm!
        generic.confirm = nil
        apply.perform()
        await idle(generic)
        precondition(writes.count == 2 && destinations.last == other.id && generic.value(0x62) == 32)
        precondition(readCodes.allSatisfy(Monitor.standardCodes.contains))
        availableDisplays = [fixtureMO]
        generic.refresh()
        await idle(generic)
        precondition(generic.selected == nil && generic.data.isEmpty && chosen == nil)
        generic.select(fixtureMO)
        await idle(generic)
        precondition(generic.extended && generic.profiles.isEmpty)
        generic.apply(saved)
        precondition(generic.confirm == nil && writes.count == 2)
        let single = Panel(prefs: prefs)
        availableDisplays = [fixtureBasic]
        maxima = [0x10: 0, 0x62: 10]
        fixtureValues[0x8d] = 0
        unsupported = [0x87, 0x60]
        single.refresh()
        await idle(single)
        precondition(single.selected == fixtureBasic && single.data.keys.sorted() == [0x12])
        unsupported = Set(Monitor.standardCodes)
        single.refresh()
        await idle(single)
        precondition(!single.online && single.warning && single.data.isEmpty)
        precondition(writes.count == 2)
        let replacement = Monitor(
            id: fixtureBasic.id, product: fixtureBasic.product,
            name: fixtureBasic.name, extended: false, identity: 99)
        availableDisplays = [replacement]
        single.refresh()
        await idle(single)
        precondition(single.selected == nil && chosen == nil && single.monitors.count == 1)
        unsupported = []
        single.select(replacement)
        await idle(single)
        precondition(single.selected == replacement && single.data[0x12] != nil)
        let later = Date().addingTimeInterval(20)
        unsupported = [0x12]
        single.checkDisplayValues(now: later)
        try? await Task.sleep(for: .milliseconds(80))
        precondition(single.data[0x12] == nil && single.online)
        unsupported = []
        single.checkDisplayValues(now: later.addingTimeInterval(20))
        try? await Task.sleep(for: .milliseconds(80))
        precondition(single.value(0x12) == 50 && writes.count == 2)
        print(
            "Generic discovery, multiple displays, partial profiles, stale confirmations, feature and range guards passed."
        )
        print("All simulated controller checks passed.")
    }
}
