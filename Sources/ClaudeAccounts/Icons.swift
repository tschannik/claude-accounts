import AppKit
import SwiftUI

/// Badge colour, derived from the account name so it is stable across launches and machines.
func badgeColorHex(_ name: String) -> UInt32 {
    let palette: [UInt32] = [0x4f46e5, 0x0d9488, 0xd97706, 0xdb2777, 0x0891b2, 0x65a30d, 0xc026d3, 0xdc2626]
    return palette[Int(name.unicodeScalars.reduce(UInt32(7)) { $0 &* 31 &+ $1.value } % UInt32(palette.count))]
}

func nsColor(_ rgb: UInt32) -> NSColor {
    NSColor(srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
            blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

/// Draws one coloured letter circle into rect `r` (used in the window and on launcher icons).
func drawBadge(letter: String, rgb: UInt32, in r: NSRect, ring: Bool) {
    let d = r.width
    var inner = r
    if ring {
        NSColor.white.setFill(); NSBezierPath(ovalIn: r).fill()
        inner = r.insetBy(dx: d * 0.07, dy: d * 0.07)
    }
    nsColor(rgb).setFill(); NSBezierPath(ovalIn: inner).fill()
    let str = NSAttributedString(string: letter.prefix(1).uppercased(), attributes: [
        .font: NSFont.systemFont(ofSize: d * 0.55, weight: .bold), .foregroundColor: NSColor.white])
    let sz = str.size()
    str.draw(at: NSPoint(x: r.midX - sz.width / 2, y: r.midY - sz.height / 2))
}

/// Assemble modern PNG-backed ICNS entries in memory so CLI builds also work without WindowServer.
func writeIcns(to out: String, draw: (CGFloat) -> Void) -> Bool {
    func chunk(_ type: String, _ payload: Data) -> Data {
        var result = Data(type.utf8)
        var length = UInt32(payload.count + 8).bigEndian
        withUnsafeBytes(of: &length) { result.append(contentsOf: $0) }
        result.append(payload)
        return result
    }

    var images = Data()
    let sizes = [(16, "icp4"), (32, "ic11"), (32, "icp5"), (64, "ic12"), (128, "ic07"),
                 (256, "ic13"), (256, "ic08"), (512, "ic14"), (512, "ic09"), (1024, "ic10")]
    for (px, type) in sizes {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = ctx
        ctx.imageInterpolation = .high
        draw(CGFloat(px))
        NSGraphicsContext.restoreGraphicsState()
        guard let png = rep.representation(using: .png, properties: [:]) else { return false }
        images.append(chunk(type, png))
    }
    return (try? chunk("icns", images).write(to: URL(fileURLWithPath: out), options: .atomic)) != nil
}

/// Claude's own icon with a coloured letter badge in the corner, for per-account launchers.
func writeBadgedIcon(base: String, to out: String, letter: String, rgb: UInt32) -> Bool {
    guard let img = NSImage(contentsOfFile: base) else { return false }
    return writeIcns(to: out) { s in
        img.draw(in: NSRect(x: 0, y: 0, width: s, height: s))
        let d = s * 0.48, pad = s * 0.02
        drawBadge(letter: letter, rgb: rgb, in: NSRect(x: s - d - pad, y: pad, width: d, height: d), ring: true)
    }
}

/// The mascot as a bitmap `width` pixels wide (idle pose, looking straight ahead).
@MainActor
func mascotImage(width: CGFloat) -> NSImage? {
    let r = ImageRenderer(content: Mascot(happyUntil: .distantPast, scale: width / 64,
                                          still: .init(t: 0.6, left: 0, gaze: .zero)))
    r.scale = 1
    return r.cgImage.map { NSImage(cgImage: $0, size: NSSize(width: $0.width, height: $0.height)) }
}

/// The app's own icon: the mascot standing on an indigo tile.
@MainActor
func writeAppIcon(to out: String, artwork: NSImage? = nil) -> Bool {
    writeIcns(to: out) { s in
        let tile = NSRect(x: s * 0.08, y: s * 0.08, width: s * 0.84, height: s * 0.84)
        let path = NSBezierPath(roundedRect: tile, xRadius: s * 0.19, yRadius: s * 0.19)
        NSGradient(starting: nsColor(0x6366f1), ending: nsColor(0x3730a3))?.draw(in: path, angle: -60)
        let w = s * 0.62
        (artwork ?? mascotImage(width: w))?.draw(in: NSRect(x: (s - w) / 2, y: s * 0.5 - w * 56 / 64 * 0.5 - s * 0.02, width: w, height: w * 56 / 64))
    }
}
