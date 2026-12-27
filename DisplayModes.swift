import AppKit
import CoreGraphics
import IOKit.graphics

/// Width and height are the effective macOS desktop dimensions, in points.
struct DesktopMode: Identifiable, Hashable {
    let id: Int
    let width: Int
    let height: Int
    let hz: Double
    let retina: Bool
}

extension DesktopMode {
    fileprivate init(_ mode: CGDisplayMode) {
        self.init(
            id: Int(mode.ioDisplayModeID), width: mode.width, height: mode.height,
            hz: mode.refreshRate, retina: mode.pixelWidth > mode.width)
    }
}

@MainActor
enum DesktopModes {
    private enum Failure: LocalizedError {
        case noUniqueTarget, unavailable, changed, rejected(CGError)

        var errorDescription: String? {
            switch self {
            case .noUniqueTarget:
                return L(
                    "屏幕连接已改变，或无法唯一识别这台显示器。请关闭镜像并重新读取。",
                    "Couldn’t identify this display. Check the connection, turn off mirroring, then refresh.")
            case .unavailable: return L("显示模式已不可用，请刷新后重试。", "This mode is unavailable. Refresh and try again.")
            case .changed:
                return L("当前显示模式已改变，请重新选择。", "The current display mode changed. Select a mode again.")
            case .rejected(let error):
                return L(
                    "macOS 无法切换显示模式（错误码 \(error.rawValue)）。",
                    "macOS couldn’t switch display modes (error \(error.rawValue)).")
            }
        }
    }

    // Hold the exact display selected at the start of a preview, including rollback.
    struct Target: Equatable {
        let monitor: Monitor
        fileprivate let id: CGDirectDisplayID
    }

    // Include online screens hidden by mirroring. The EDID model name can be absent
    // or localized by macOS, so use the vendor and product fields only.
    static func target(for monitor: Monitor?) -> Target? {
        guard let monitor else { return nil }
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success, count > 0 else { return nil }
        var ids = [CGDirectDisplayID](repeating: 0, count: Int(count) + 1)
        var actual: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &actual) == .success,
            count == actual
        else { return nil }
        let matches = ids.prefix(Int(actual)).filter {
            CGDisplayVendorNumber($0) == 0x1c54 && CGDisplayModelNumber($0) == monitor.product
        }
        guard matches.count == 1, let id = matches.first,
            CGDisplayIsActive(id) != 0, CGDisplayIsInMirrorSet(id) == 0,
            NSScreen.screens.contains(where: {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) == id
            })
        else { return nil }
        return Target(monitor: monitor, id: id)
    }

    private static func modes(_ id: CGDirectDisplayID) -> [CGDisplayMode] {
        // The default list can omit the active HiDPI mode. Keep the full list for rollback.
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let all = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        let required = UInt32(kDisplayModeValidFlag | kDisplayModeSafeFlag)
        return all.filter { $0.isUsableForDesktopGUI() && ($0.ioFlags & required) == required }
    }

    static func current(for monitor: Monitor?) -> DesktopMode? {
        guard let bound = target(for: monitor), let mode = CGDisplayCopyDisplayMode(bound.id) else {
            return nil
        }
        return DesktopMode(mode)
    }

    static func current(on bound: Target) -> DesktopMode? {
        guard target(for: bound.monitor) == bound, let mode = CGDisplayCopyDisplayMode(bound.id) else {
            return nil
        }
        return DesktopMode(mode)
    }

    static func available(on bound: Target) -> [DesktopMode] {
        guard target(for: bound.monitor) == bound, let active = CGDisplayCopyDisplayMode(bound.id) else {
            return []
        }
        let id = bound.id
        let now = DesktopMode(active)
        let all = modes(id).map(DesktopMode.init)
        // Only allow previews when we can restore the exact current mode.
        guard all.contains(now) else { return [] }
        // Identical user-visible options may have multiple hardware IDs. Prefer the active ID.
        var seen = Set<DesktopMode>()
        return all.sorted { a, b in
            if a.width != b.width { return a.width > b.width }
            if a.height != b.height { return a.height > b.height }
            if a.retina != b.retina { return a.retina }
            if a.hz != b.hz { return a.hz > b.hz }
            if (a == now) != (b == now) { return a == now }
            return a.id < b.id
        }.filter {
            seen.insert(
                DesktopMode(
                    id: 0, width: $0.width, height: $0.height,
                    hz: $0.hz, retina: $0.retina)
            ).inserted
        }
    }

    // Resolve again immediately before each change. Reject stale IDs after a reconnect.
    private static func resolve(
        _ requested: DesktopMode, on bound: Target,
        replacing expected: DesktopMode
    ) throws -> CGDisplayMode {
        guard target(for: bound.monitor) == bound else { throw Failure.noUniqueTarget }
        let all = modes(bound.id)
        guard all.contains(where: { DesktopMode($0) == expected }),
            let mode = all.first(where: { DesktopMode($0) == requested })
        else {
            throw Failure.unavailable
        }
        guard current(on: bound) == expected else { throw Failure.changed }
        return mode
    }

    // The OS display list can change before the controller receives its
    // hot-plug notification. Check the physical selection again at commit.
    private static func validateConnection(_ bound: Target) throws {
        let m = bound.monitor
        guard DDCIsUniqueConnection(m.id, m.product, m.identity) == 1 else {
            throw Failure.noUniqueTarget
        }
    }

    /// App-lifetime preview. Call again with the saved original mode on cancellation or timeout.
    static func apply(_ mode: DesktopMode, on bound: Target, replacing expected: DesktopMode) throws {
        let selected = try resolve(mode, on: bound, replacing: expected)
        try validateConnection(bound)
        let error = CGDisplaySetDisplayMode(bound.id, selected, nil)
        guard error == .success else { throw Failure.rejected(error) }
    }

    /// Call only when the user accepts the preview. This keeps it until logout.
    static func keep(_ mode: DesktopMode, on bound: Target) throws {
        let selected = try resolve(mode, on: bound, replacing: mode)
        var config: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&config)
        guard begin == .success, let config else { throw Failure.rejected(begin) }
        let change = CGConfigureDisplayWithDisplayMode(config, bound.id, selected, nil)
        guard change == .success else {
            CGCancelDisplayConfiguration(config)
            throw Failure.rejected(change)
        }
        guard current(on: bound) == mode, (try? validateConnection(bound)) != nil else {
            CGCancelDisplayConfiguration(config)
            throw Failure.changed
        }
        let done = CGCompleteDisplayConfiguration(config, .forSession)
        guard done == .success else { throw Failure.rejected(done) }
    }
}
