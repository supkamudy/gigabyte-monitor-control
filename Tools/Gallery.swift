import AppKit
import ImageIO

/// A two-window README plate. The screens are unmodified live view captures.
/// Add window chrome here because NSHostingView omits the title bar.
enum Gallery {
    private static let space = CGColorSpace(name: CGColorSpace.sRGB)!
    private static func color(_ value: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(
            colorSpace: space,
            components: [
                CGFloat(value >> 16) / 255, CGFloat((value >> 8) & 255) / 255, CGFloat(value & 255) / 255,
                alpha,
            ])!
    }
    private static func background(in c: CGContext) {
        func gradient(_ values: [UInt32], from start: CGPoint, to end: CGPoint) {
            let colors = values.map { color($0) } as CFArray
            let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil)!
            c.drawLinearGradient(
                gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        }
        func wave(_ path: CGPath, _ colors: [UInt32], _ a: CGPoint, _ b: CGPoint) {
            c.saveGState()
            c.addPath(path)
            c.clip()
            gradient(colors, from: a, to: b)
            c.restoreGState()
        }
        gradient(
            [0xd6f4ff, 0xb6d7ff, 0x96aeff, 0x8571dc], from: CGPoint(x: 60, y: 626), to: CGPoint(x: 1056, y: 240)
        )
        let ridge = CGMutablePath()
        ridge.move(to: CGPoint(x: 0, y: 403))
        ridge.addCurve(
            to: CGPoint(x: 673, y: 652), control1: CGPoint(x: 390, y: 314), control2: CGPoint(x: 397, y: 419))
        ridge.addLine(to: CGPoint(x: 1056, y: 652))
        ridge.addLine(to: CGPoint(x: 1056, y: 0))
        ridge.addLine(to: .zero)
        wave(ridge, [0x86ccfb, 0xbceaff, 0xd2ceff, 0xd5b2ff], CGPoint(x: 20, y: 320), CGPoint(x: 887, y: 625))
        let curl = CGMutablePath()
        curl.move(to: CGPoint(x: 0, y: 165))
        curl.addCurve(
            to: CGPoint(x: 1087, y: 558), control1: CGPoint(x: 633, y: -28), control2: CGPoint(x: 522, y: 565))
        curl.addLine(to: CGPoint(x: 1087, y: 0))
        curl.addLine(to: .zero)
        wave(curl, [0xa2cfff, 0x8187f1, 0x9983e9, 0x6649bd], CGPoint(x: 178, y: 0), CGPoint(x: 961, y: 548))
        let front = CGMutablePath()
        front.move(to: CGPoint(x: 178, y: -20))
        front.addCurve(
            to: CGPoint(x: 1090, y: 305), control1: CGPoint(x: 501, y: 113), control2: CGPoint(x: 794, y: -56))
        front.addLine(to: CGPoint(x: 1090, y: -20))
        wave(front, [0x7ba7fa, 0xaabefd, 0xd0b6ff], CGPoint(x: 220, y: 0), CGPoint(x: 1030, y: 110))
    }
    private static func window(_ image: CGImage, x: CGFloat, dark: Bool, in c: CGContext) {
        let rect = CGRect(x: x, y: 42, width: 470, height: 550)
        let clip = CGPath(roundedRect: rect, cornerWidth: 18, cornerHeight: 18, transform: nil)
        c.saveGState()
        c.setShadow(offset: CGSize(width: 0, height: -16), blur: 44, color: color(0x121737, 0.34))
        c.setFillColor(color(dark ? 0x1c1c1f : 0xf3f3f6))
        c.addPath(clip)
        c.fillPath()
        c.restoreGState()
        c.saveGState()
        c.addPath(clip)
        c.clip()
        c.draw(image, in: rect)
        c.setStrokeColor(color(0xffffff, dark ? 0.25 : 0.85))
        c.setLineWidth(1.5)
        c.addPath(clip)
        c.strokePath()
        c.restoreGState()
        c.setLineWidth(0.5)
        c.setStrokeColor(color(0x162336, 0.17))
        c.addPath(clip)
        c.strokePath()
        for (index, rgb) in [UInt32(0xff5f57), 0xfebc2e, 0x28c840].enumerated() {
            let button = CGRect(x: x + 15 + CGFloat(index * 20), y: rect.maxY - 29, width: 12, height: 12)
            c.setFillColor(color(rgb))
            c.fillEllipse(in: button)
            c.setStrokeColor(color(0x000000, 0.12))
            c.strokeEllipse(in: button)
        }
    }
    static func render(_ left: CGImage, _ right: CGImage, to url: URL) throws {
        precondition([left, right].allSatisfy { $0.width == 940 && $0.height == 1100 })
        let c = CGContext(
            data: nil, width: 2112, height: 1252, bitsPerComponent: 8, bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        c.scaleBy(x: 2, y: 2)
        background(in: c)
        window(left, x: 40, dark: false, in: c)
        window(right, x: 546, dark: true, in: c)
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil),
            let image = c.makeImage()
        else { throw CocoaError(.fileWriteUnknown) }
        CGImageDestinationAddImage(dest, image, nil)
        if !CGImageDestinationFinalize(dest) { throw CocoaError(.fileWriteUnknown) }
    }
}
