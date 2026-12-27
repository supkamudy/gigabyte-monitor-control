// In-process fixtures linked only by the tests. No hardware APIs are used.
import Foundation

let fixtureMO = Monitor(id: 1, product: 0x3219, name: "MO32U24", extended: true)
let fixtureBasic = Monitor(id: 2, product: 0x1111, name: "Sample", extended: false)
var availableDisplays = [fixtureMO]
var chosen: Monitor?
var connectionStatus = 0
var readCodes = [Int]()
var unsupported = Set<Int>()
var maxima = [Int: Int]()
var fixtureValues = [
    0x10: 87, 0xe02d: 3, 0xe06a: 1, 0xe069: 1, 0xe06b: 2, 0xe06c: 3,
    0xe030: 15, 0x12: 50, 0x62: 25, 0x8d: 2, 0x87: 5, 0x60: 17,
]
var writes = [(Int, Int)]()
var destinations = [UInt64]()
var ignore = false
func DDCScan() -> Int32 {
    chosen = nil
    return connectionStatus == 0 ? Int32(availableDisplays.count) : Int32(connectionStatus)
}
func DDCRegistryID(_ i: Int32) -> UInt64 { availableDisplays[Int(i)].id }
func DDCIdentity(_ i: Int32) -> UInt64 { availableDisplays[Int(i)].identity }
func DDCIsUniqueConnection(_ id: UInt64, _ product: UInt32, _ identity: UInt64) -> Int32 {
    let matching = availableDisplays.filter { $0.product == product }
    return matching.count == 1 && matching.first?.id == id && matching.first?.identity == identity ? 1 : 0
}
func DDCProductID(_ i: Int32) -> UInt32 { availableDisplays[Int(i)].product }
func DDCExtended(_ i: Int32) -> Int32 { availableDisplays[Int(i)].extended ? 1 : 0 }
private var names = [String: UnsafePointer<CChar>]()
func DDCModelName(_ i: Int32) -> UnsafePointer<CChar>? {
    let name = availableDisplays[Int(i)].name
    if names[name] == nil { names[name] = UnsafePointer(strdup(name)) }
    return names[name]
}
func DDCSelect(_ i: Int32) -> Int32 {
    chosen = availableDisplays[Int(i)]
    return 0
}
func DDCGet(_ code: Int32, _ limit: inout Int32) -> Int32 {
    let key = Int(code)
    readCodes.append(key)
    guard let chosen, availableDisplays.contains(chosen), !unsupported.contains(key) else { return -5 }
    limit = Int32(maxima[key] ?? 100)
    return Int32(fixtureValues[key] ?? 0)
}
func DDCSet(_ code: Int32, _ value: Int32) -> Int32 {
    guard let chosen, availableDisplays.contains(chosen) else { return -1 }
    writes.append((Int(code), Int(value)))
    destinations.append(chosen.id)
    if !ignore { fixtureValues[Int(code)] = code == 0xe030 ? (Int(value) + 1) * 5 : Int(value) }
    return 0
}
