// From the project root on macOS:
// swiftc -O Icon.swift -o DrawIcon && ./DrawIcon Panel.icns Display.png
// No asset files, installed fonts, or third-party libraries are required.
import AppKit
import CoreGraphics
import Foundation

private let space = CGColorSpace(name: CGColorSpace.sRGB)!
private func ink(_ rgb: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    let channels = [16, 8, 0].map { CGFloat((rgb >> $0) & 255) / 255 }
    return CGColor(colorSpace: space, components: channels + [alpha])!
}

private func tile() -> CGPath {
    let p = CGMutablePath()
    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    p.move(to: pt(512, 100))
    for i in 0..<4 {
        let t = CGAffineTransform(translationX: 512, y: 512)
            .rotated(by: CGFloat(i) * .pi / 2).translatedBy(x: -512, y: -512)
        p.addLine(to: pt(643, 100), transform: t)
        p.addCurve(to: pt(846, 137), control1: pt(766, 100), control2: pt(811, 111), transform: t)
        p.addCurve(to: pt(887, 178), control1: pt(862, 149), control2: pt(875, 162), transform: t)
        p.addCurve(to: pt(924, 381), control1: pt(913, 213), control2: pt(924, 258), transform: t)
        p.addLine(to: pt(924, 512), transform: t)
    }
    p.closeSubpath()
    return p
}

private func draw(_ size: Int, standalone: Bool = false) -> CGImage {
    let scale = CGFloat(size) / 1024
    let width = standalone ? Int(736 * scale) : size
    let height = standalone ? Int(618 * scale) : size
    let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8,
        bytesPerRow: 0, space: space,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: scale, y: -scale)
    if standalone { c.translateBy(x: -144, y: -206) }
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x, y: y) }
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ r: CGFloat) -> CGPath {
        CGPath(
            roundedRect: CGRect(x: x, y: y, width: w, height: h),
            cornerWidth: r, cornerHeight: r, transform: nil)
    }
    func fill(_ shape: CGPath, _ color: CGColor) {
        c.setFillColor(color)
        c.addPath(shape)
        c.fillPath()
    }
    func stroke(_ shape: CGPath, _ width: CGFloat, _ color: CGColor) {
        c.setStrokeColor(color)
        c.setLineWidth(width)
        c.addPath(shape)
        c.strokePath()
    }
    func cast(_ shape: CGPath, _ offset: CGFloat, _ blur: CGFloat, _ opacity: CGFloat) {
        c.saveGState()
        c.setShadow(
            offset: CGSize(width: 0, height: -offset * scale), blur: blur * scale,
            color: ink(0x111834, opacity))
        fill(shape, ink(0x313646))
        c.restoreGState()
    }
    func gradient(
        _ shape: CGPath, _ start: CGPoint, _ end: CGPoint,
        _ colors: [CGColor], _ stops: [CGFloat]? = nil
    ) {
        c.saveGState()
        c.addPath(shape)
        c.clip()
        let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
        c.drawLinearGradient(
            g, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        c.restoreGState()
    }
    func glow(
        _ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat,
        _ rgb: UInt32, _ alpha: CGFloat
    ) {
        c.saveGState()
        c.translateBy(x: x, y: y)
        c.scaleBy(x: w, y: h)
        let colors = [ink(rgb, alpha), ink(rgb, alpha * 0.36), ink(rgb, 0)]
        let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: [0, 0.52, 1])!
        c.drawRadialGradient(g, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
        c.restoreGState()
    }
    let small = size <= 32
    if !standalone {
        let tilePath = tile()
        cast(tilePath, 12, 25, 0.23)
        gradient(
            tilePath, p(480, 98), p(555, 917), [ink(0xffffff), ink(0xf6f8fc), ink(0xe7ebf3), ink(0xd6dce6)])
        c.saveGState()
        c.addPath(tilePath)
        c.clip()
        glow(194, 178, 660, 490, 0xffffff, 0.92)
        glow(805, 818, 390, 360, 0xffffff, 0.44)
        stroke(tilePath, 9, ink(0xffffff, 0.67))
        stroke(tilePath, 2, ink(0x9fadc1, 0.25))
        c.restoreGState()
    }

    // Diffuse reflected light, contact shadow, then the metal support.
    if !standalone { glow(512, 773, 345, 93, 0x5a6384, 0.13) }
    glow(512, 790, 187, 22, 0x152240, 0.41)
    let neck = CGMutablePath()
    neck.move(to: p(438, 636))
    neck.addLine(to: p(586, 636))
    neck.addCurve(to: p(622, 772), control1: p(589, 750), control2: p(596, 761))
    neck.addLine(to: p(402, 772))
    neck.addCurve(to: p(438, 636), control1: p(428, 761), control2: p(435, 750))
    neck.closeSubpath()
    gradient(
        neck, p(512, 657), p(512, 773),
        [ink(0x4c5364), ink(0x868e9e), ink(0xb9c0ce), ink(0xf5f7fc), ink(0xc4cbd8)],
        [0, 0.34, 0.68, 0.92, 1])
    gradient(
        neck, p(420, 738), p(603, 736),
        [ink(0xffffff, 0.38), ink(0x868da0, 0.03), ink(0x606678, 0.26)])
    let foot = rect(384, 765, 256, small ? 38 : 24, 10)
    cast(foot, 6, 9, 0.23)
    gradient(
        foot, p(510, 765), p(510, small ? 803 : 789),
        [ink(0xf9faff), ink(0xbec4cf), ink(0x838a99), ink(0x636a7c)])
    stroke(foot, 1.5, ink(0x474c59, 0.37))
    if !small { fill(rect(392, 767, 240, 3, 1.5), ink(0xffffff, 0.84)) }

    // Pixel-fit the rim on the two smallest Finder sizes.
    let shell: CGPath
    let screen: CGPath
    switch size {
    case 16:
        shell = rect(192, 256, 640, 448, 54)
        screen = rect(238, 305, 548, 343, 20)
    case 32:
        shell = rect(160, 224, 704, 448, 45)
        screen = rect(192, 256, 640, 384, 19)
    default:
        shell = rect(176, 232, 672, 438, 41)
        let rim: CGFloat = size == 64 ? 20 : 16
        screen = rect(176 + rim, 232 + rim, 672 - 2 * rim, 438 - 2 * rim - 5, 41 - rim)
    }
    if !standalone { cast(shell, 22, 32, 0.28) }
    cast(shell, 4, 9, 0.21)
    gradient(
        shell, p(512, 230), p(512, 672),
        [ink(0x595f6e), ink(0x151821), ink(0x070912), ink(0x242733), ink(0x4a5060)],
        [0, 0.014, 0.74, 0.987, 1])
    stroke(shell, 2.3, ink(0x181c24, 0.93))
    if !small {
        let inner = rect(180, 236, 664, 429, 37)
        stroke(inner, 1.6, ink(0xffffff, 0.20))
    }
    // An original abstract wallpaper. The large blue and violet folds stay
    // legible at Dock sizes, with a single bright highlight following each crest.
    gradient(screen, p(190, 251), p(803, 653), [ink(0x98ddff), ink(0x426afd), ink(0x5222cc), ink(0x110f6d)])
    c.saveGState()
    c.addPath(screen)
    c.clip()
    glow(357, 195, 325, 364, 0xf6eaff, 0.79)
    glow(772, 246, 366, 251, 0xeaa2ff, 0.93)
    glow(274, 561, 305, 291, 0x0720b5, 0.96)

    let ridge = CGMutablePath()
    ridge.move(to: p(150, 351))
    ridge.addCurve(to: p(549, 442), control1: p(348, 304), control2: p(381, 513))
    ridge.addCurve(to: p(891, 117), control1: p(684, 385), control2: p(671, 169))
    ridge.addLine(to: p(886, 683)); ridge.addLine(to: p(140, 687)); ridge.closeSubpath()
    gradient(
        ridge, p(330, 290), p(672, 548),
        [ink(0x43c7ff), ink(0x1c7cff), ink(0x282ad9), ink(0xb249ff), ink(0x6d1cd4)])
    c.saveGState()
    c.addPath(ridge)
    c.clip()
    glow(207, 338, 342, 127, 0xacfbff, 0.88)
    glow(505, 429, 229, 138, 0x5d96ff, 0.78)
    glow(655, 322, 164, 232, 0xf4c1ff, 0.84)
    c.restoreGState()
    stroke(ridge, 2, ink(0xe0efff, 0.40))

    let swell = CGMutablePath()
    swell.move(to: p(130, 597))
    swell.addCurve(to: p(465, 487), control1: p(263, 591), control2: p(299, 474))
    swell.addCurve(to: p(878, 276), control1: p(730, 508), control2: p(644, 257))
    swell.addLine(to: p(871, 704)); swell.addLine(to: p(130, 704)); swell.closeSubpath()
    gradient(
        swell, p(411, 449), p(624, 664),
        [ink(0x8ef5ff), ink(0x36afff), ink(0x3854fe), ink(0x190d9d), ink(0x0d115e)])
    c.saveGState()
    c.addPath(swell)
    c.clip()
    glow(799, 284, 273, 293, 0xefa9ff, 0.96)
    glow(814, 440, 300, 205, 0xaa40fb, 0.98)
    glow(571, 473, 173, 116, 0x8cbbff, 0.90)
    glow(270, 644, 243, 113, 0x016ffd, 0.89)
    c.restoreGState()
    stroke(swell, 2.2, ink(0xffffff, 0.50))

    let curl = CGMutablePath()
    curl.move(to: p(314, 704))
    curl.addCurve(to: p(895, 342), control1: p(562, 446), control2: p(670, 703))
    curl.addLine(to: p(876, 704)); curl.closeSubpath()
    gradient(
        curl, p(615, 556), p(689, 686),
        [ink(0x898aff), ink(0x5641f6), ink(0x3920c2), ink(0x140b80)])
    c.saveGState()
    c.addPath(curl)
    c.clip()
    glow(825, 459, 182, 166, 0xf195ff, 0.88)
    glow(437, 644, 118, 120, 0x559dff, 0.87)
    c.restoreGState()
    stroke(curl, 1.8, ink(0xe6d8ff, 0.42))
    c.restoreGState()
    if !small { stroke(screen, 2.3, ink(0x060a29, 0.69)) }
    return c.makeImage()!
}

let fm = FileManager.default
let output = URL(fileURLWithPath: CommandLine.arguments.dropFirst().first ?? "Panel.icns").standardizedFileURL
let staging = output.deletingLastPathComponent().appendingPathComponent("iconqa")
let iconset = staging.appendingPathComponent("Panel-\(UUID().uuidString).iconset")
try fm.createDirectory(at: iconset, withIntermediateDirectories: true)
defer { try? fm.removeItem(at: iconset) }
for size in [16, 32, 128, 256, 512] {
    for ratio in [1, 2] {
        let img = draw(size * ratio)
        let file = "icon_\(size)x\(size)\(ratio == 2 ? "@2x" : "").png"
        guard let data = NSBitmapImageRep(cgImage: img).representation(using: .png, properties: [:]) else {
            fatalError("PNG encoding failed")
        }
        try data.write(to: iconset.appendingPathComponent(file))
    }
}
let iconutil = Process()
iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
iconutil.arguments = ["-c", "icns", iconset.path, "-o", output.path]
try iconutil.run()
iconutil.waitUntilExit()
guard iconutil.terminationStatus == 0 else { fatalError("iconutil failed") }

if CommandLine.arguments.count > 2 {
    let displayURL = URL(fileURLWithPath: CommandLine.arguments[2]).standardizedFileURL
    let image = draw(2048, standalone: true)
    guard let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:]) else {
        fatalError("Display PNG encoding failed")
    }
    try png.write(to: displayURL, options: .atomic)
}
