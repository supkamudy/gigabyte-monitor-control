import Cocoa
import CoreText
@main struct Audit {
    static func main() {
        print("font files registered:", TypeSet.installed.count)
        for weight in [400, 500, 600, 700] {
            let font = TypeSet.native(14, weight)
            let str = NSAttributedString(string: "MO32U24 240 Hz 屏幕调节", attributes: [.font: font])
            let line = CTLineCreateWithAttributedString(str)
            let runs = CTLineGetGlyphRuns(line) as! [CTRun]
            let names = runs.map {
                ((CTRunGetAttributes($0) as NSDictionary)[kCTFontAttributeName] as! NSFont).fontName
            }
            print(weight, names)
        }
    }
}
