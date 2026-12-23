import Cocoa

let outputIcns = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"

func renderIconPNG(size: Int) -> Data {
    let s = CGFloat(size)
    let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil,
        pixelsWide: size,
        pixelsHigh: size,
        bitsPerSample: 8,
        samplesPerPixel: 4,
        hasAlpha: true,
        isPlanar: false,
        colorSpaceName: .deviceRGB,
        bytesPerRow: 0,
        bitsPerPixel: 0
    )!

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

    let rect = NSRect(x: 0, y: 0, width: s, height: s)
    let inset = s * 0.08
    let cardRect = rect.insetBy(dx: inset, dy: inset)
    let radius = s * 0.21

    // Rounded background with blue-indigo gradient
    let path = NSBezierPath(roundedRect: cardRect, xRadius: radius, yRadius: radius)
    let grad = NSGradient(colors: [
        NSColor(calibratedRed: 0.16, green: 0.44, blue: 0.98, alpha: 1.0),
        NSColor(calibratedRed: 0.11, green: 0.25, blue: 0.78, alpha: 1.0)
    ])!
    grad.draw(in: path, angle: -90)

    // Subtle inner highlight border
    NSColor.white.withAlphaComponent(0.22).setStroke()
    path.lineWidth = max(1, s * 0.014)
    path.stroke()

    // Document card inside
    let docW = s * 0.52
    let docH = s * 0.58
    let docX = (s - docW) / 2
    let docY = (s - docH) / 2
    let docRect = NSRect(x: docX, y: docY, width: docW, height: docH)
    let docPath = NSBezierPath(roundedRect: docRect, xRadius: s * 0.06, yRadius: s * 0.06)
    NSColor.white.withAlphaComponent(0.96).setFill()
    docPath.fill()

    // "MD" text on the document
    let font = NSFont.systemFont(ofSize: s * 0.21, weight: .heavy)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor(calibratedRed: 0.12, green: 0.28, blue: 0.80, alpha: 1.0)
    ]
    let str = NSAttributedString(string: "MD", attributes: attrs)
    let textSize = str.size()
    let textPoint = NSPoint(
        x: docRect.midX - textSize.width / 2,
        y: docRect.midY - textSize.height / 2 + s * 0.05
    )
    str.draw(at: textPoint)

    // Small decorative lines under MD
    let barColor = NSColor(calibratedRed: 0.16, green: 0.44, blue: 0.98, alpha: 0.35)
    barColor.setFill()
    let barH = max(1.5, s * 0.032)
    let bar1 = NSBezierPath(
        roundedRect: NSRect(x: docRect.minX + docW * 0.18, y: docRect.minY + docH * 0.22, width: docW * 0.64, height: barH),
        xRadius: barH / 2,
        yRadius: barH / 2
    )
    let bar2 = NSBezierPath(
        roundedRect: NSRect(x: docRect.minX + docW * 0.18, y: docRect.minY + docH * 0.12, width: docW * 0.42, height: barH),
        xRadius: barH / 2,
        yRadius: barH / 2
    )
    bar1.fill()
    bar2.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

// Standard modern macOS ICNS PNG chunk types
let entries: [(String, Int)] = [
    ("icp4", 16),
    ("icp5", 32),
    ("ic11", 32),
    ("icp6", 64),
    ("ic12", 64),
    ("ic07", 128),
    ("ic13", 256),
    ("ic08", 256),
    ("ic14", 512),
    ("ic09", 512),
    ("ic10", 1024)
]

var chunks = Data()
for (fourCC, size) in entries {
    let png = renderIconPNG(size: size)
    chunks.append(fourCC.data(using: .ascii)!)
    var len = UInt32(png.count + 8).bigEndian
    withUnsafeBytes(of: &len) { chunks.append(contentsOf: $0) }
    chunks.append(png)
}

var icns = Data()
icns.append("icns".data(using: .ascii)!)
var totalLen = UInt32(chunks.count + 8).bigEndian
withUnsafeBytes(of: &totalLen) { icns.append(contentsOf: $0) }
icns.append(chunks)

try icns.write(to: URL(fileURLWithPath: outputIcns))
