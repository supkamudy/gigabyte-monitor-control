import Foundation

/// IDs identify the current IOKit connection. A name or product code alone
/// must never route a request, even when a screen appears to be unique.
struct Monitor: Identifiable, Equatable, Sendable {
    let id: UInt64
    let product: UInt32
    let name: String
    let extended: Bool
    let identity: UInt64

    init(id: UInt64, product: UInt32, name: String, extended: Bool, identity: UInt64 = 0) {
        self.id = id
        self.product = product
        self.name = name
        self.extended = extended
        self.identity = identity
    }

    static let standardCodes = [0x10, 0x12, 0x62, 0x8d, 0x87, 0x60]

    func supports(_ page: Page) -> Bool {
        extended || [.quick, .profiles, .desktop].contains(page)
    }

    func codes(for page: Page) -> [Int] {
        guard supports(page) else { return [] }
        if page == .desktop { return [] }
        if !extended && page == .quick { return Self.standardCodes }
        return page.codes
    }

    // The original profile key keeps existing MO32U24 presets on upgrade.
    // Other profiles are shared only within the same product and model.
    var profileKey: String {
        extended ? "presets.v1" : "presets.v2.\(product).\(name)"
    }

    func permits(_ code: Int, value: Int, reading: Reading?) -> Bool {
        if extended { return true }  // Subject to the driver's own allowlist.
        guard let reading, Self.standardCodes.contains(code), code != 0x60 else { return false }
        if code == 0x8d { return (1...2).contains(reading.value) && (1...2).contains(value) }
        return (1...100).contains(reading.maximum) && (0...reading.maximum).contains(reading.value)
            && (0...reading.maximum).contains(value)
    }
}

struct Discovery: Sendable {
    var monitors: [Monitor] = []
    var selected: Monitor?
    var error = 0
}

/// All driver calls, including enumeration and selection, run on one actor.
/// No async suspension is allowed between selecting an index and binding it.
actor Wire {
    private var active: Monitor?

    func open(preferred: Monitor?) -> Discovery {
        guard !Task.isCancelled else { return Discovery(error: -1) }
        active = nil
        let count = DDCScan()
        guard count > 0 else { return Discovery(error: count == 0 ? -1 : Int(count)) }
        let monitors = (0..<count).map { index -> Monitor in
            let product = DDCProductID(index)
            let raw = DDCModelName(index).map { String(cString: $0) } ?? ""
            return Monitor(
                id: DDCRegistryID(index), product: product,
                name: raw.isEmpty ? String(format: "GIGABYTE %04X", product) : raw,
                extended: DDCExtended(index) != 0, identity: DDCIdentity(index))
        }
        // Do not silently jump to another display when the selection disappears.
        let requested = preferred ?? (monitors.count == 1 ? monitors.first : nil)
        guard let requested, let index = monitors.firstIndex(of: requested) else {
            return Discovery(monitors: monitors)
        }
        let status = DDCSelect(Int32(index))
        if status == 0 { active = requested }
        return Discovery(monitors: monitors, selected: active, error: Int(status))
    }

    func read(_ code: Int, from target: Monitor) -> Reading? {
        guard !Task.isCancelled, active == target,
            target.extended || Monitor.standardCodes.contains(code)
        else { return nil }
        var top: Int32 = 0
        let n = DDCGet(Int32(code), &top)
        guard n >= 0 else { return nil }
        let result = Reading(value: Int(n), maximum: Int(top))
        guard code == 0x60 || target.permits(code, value: result.value, reading: result) else { return nil }
        return result
    }

    func write(_ code: Int, value: Int, to target: Monitor) -> Int {
        guard !Task.isCancelled, active == target else { return -1 }
        return Int(DDCSet(Int32(code), Int32(value)))
    }
}
