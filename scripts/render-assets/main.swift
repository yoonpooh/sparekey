import AppKit

// Renders the published images from the production mark and cover code, offscreen.
// Usage: render-assets OUTPUT_DIRECTORY [--preview]
let arguments = Array(CommandLine.arguments.dropFirst())
guard let output = arguments.first, arguments.count <= 2, arguments.count == 1 || arguments[1] == "--preview" else {
    fputs("Usage: render-assets OUTPUT_DIRECTORY [--preview]\n", stderr)
    exit(2)
}
_ = NSApplication.shared
try FileManager.default.createDirectory(atPath: output, withIntermediateDirectories: true)

func render(_ name: String, _ width: Int, _ height: Int, _ draw: (CGContext, NSRect) -> Void) throws {
    guard let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
                                        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                        colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
          let context = NSGraphicsContext(bitmapImageRep: bitmap) else { throw CocoaError(.fileWriteUnknown) }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    draw(context.cgContext, NSRect(x: 0, y: 0, width: width, height: height))
    context.flushGraphics()
    NSGraphicsContext.restoreGraphicsState()
    guard let png = bitmap.representation(using: .png, properties: [:]) else { throw CocoaError(.fileWriteUnknown) }
    try png.write(to: URL(fileURLWithPath: output).appendingPathComponent(name))
}

func text(_ string: String, at point: NSPoint, font: NSFont, color: NSColor, kern: CGFloat = 0) {
    (string as NSString).draw(at: point, withAttributes: [.font: font, .foregroundColor: color, .kern: kern])
}

func cover(_ context: CGContext, _ bounds: NSRect, primary: Bool = true, authenticating: Bool = false) {
    CoverLayout.drawArtwork(in: bounds, primary: primary)
    guard primary else { return }
    let button = CoverLayout.buttonFrame(in: bounds)
    context.saveGState()
    context.translateBy(x: button.minX, y: button.minY)
    CoverLayout.drawButton(in: NSRect(origin: .zero, size: button.size), highlighted: false, authenticating: authenticating)
    context.restoreGState()
}

// README banner and GitHub social preview (1280 × 640, content inside GitHub's safe area).
try render("banner.png", 1280, 640) { context, bounds in
    let space = CGColorSpace(name: CGColorSpace.sRGB)
    let base = CGGradient(colorsSpace: space, colors: [NSColor(srgbRed: 0.075, green: 0.075, blue: 0.085, alpha: 1).cgColor,
                                                       NSColor(srgbRed: 0.03, green: 0.03, blue: 0.035, alpha: 1).cgColor] as CFArray,
                          locations: [0, 1])!
    context.drawLinearGradient(base, start: CGPoint(x: 0, y: bounds.maxY), end: CGPoint(x: 0, y: 0), options: [])
    let glow = CGGradient(colorsSpace: space, colors: [NSColor(srgbRed: 1, green: 0.72, blue: 0.18, alpha: 0.20).cgColor,
                                                       NSColor(srgbRed: 1, green: 0.72, blue: 0.18, alpha: 0).cgColor] as CFArray,
                          locations: [0, 1])!
    let markRect = NSRect(x: 112, y: 228, width: 360, height: 360 / SparekeyMark.aspectRatio)
    context.drawRadialGradient(glow, startCenter: CGPoint(x: markRect.midX, y: markRect.midY), startRadius: 0,
                               endCenter: CGPoint(x: markRect.midX, y: markRect.midY), endRadius: 330, options: [])
    SparekeyMark.draw(in: markRect, context: context)
    let left: CGFloat = 548
    text("Sparekey", at: NSPoint(x: left - 4, y: 330), font: .systemFont(ofSize: 96, weight: .bold), color: .white, kern: -2)
    let tagline = NSFont.systemFont(ofSize: 30, weight: .regular)
    let soft = NSColor.white.withAlphaComponent(0.74)
    text("Lets your AI agent unlock your Mac,", at: NSPoint(x: left, y: 272), font: tagline, color: soft)
    text("do the work, and lock it again.", at: NSPoint(x: left, y: 232), font: tagline, color: soft)
    let line = NSRect(x: left, y: 196, width: 56, height: 3)
    context.setFillColor(SparekeyMark.gold[1])
    context.fill(line)
    text("brew install yoonpooh/tap/sparekey", at: NSPoint(x: left, y: 140),
         font: .monospacedSystemFont(ofSize: 21, weight: .medium), color: NSColor(srgbRed: 1, green: 0.82, blue: 0.4, alpha: 0.92))
    text("macOS 13+  ·  Codex  ·  Claude Code", at: NSPoint(x: left, y: 102),
         font: .systemFont(ofSize: 19, weight: .medium), color: NSColor.white.withAlphaComponent(0.45))
}

try render("icon.png", 1024, 1024) { context, bounds in SparekeyMark.drawIcon(in: bounds, context: context) }
try render("cover.png", 1440, 900) { context, bounds in cover(context, bounds) }

guard arguments.count == 2 else { exit(0) }
try render("cover-secondary.png", 1440, 900) { context, bounds in cover(context, bounds, primary: false) }
try render("cover-verifying.png", 1440, 900) { context, bounds in cover(context, bounds, authenticating: true) }
try render("cover-1024x640.png", 1024, 640) { context, bounds in cover(context, bounds) }
// Icon legibility at the sizes GitHub, Finder, and tabs use, on light and dark backgrounds, at 1x.
try render("icon-sizes.png", 520, 220) { context, bounds in
    context.setFillColor(NSColor.white.cgColor)
    context.fill(NSRect(x: 0, y: 110, width: 520, height: 110))
    context.setFillColor(NSColor(white: 0.12, alpha: 1).cgColor)
    context.fill(NSRect(x: 0, y: 0, width: 520, height: 110))
    for row in [0, 110] as [CGFloat] {
        var x: CGFloat = 20
        for size in [16, 32, 48, 64, 96] as [CGFloat] {
            SparekeyMark.drawIcon(in: NSRect(x: x, y: row + (110 - size) / 2, width: size, height: size), context: context)
            x += size + 28
        }
    }
}
try render("mark-sizes.png", 520, 120) { context, bounds in
    context.setFillColor(NSColor.black.cgColor)
    context.fill(bounds)
    var x: CGFloat = 20
    for width in [48, 96, 176] as [CGFloat] {
        SparekeyMark.draw(in: NSRect(x: x, y: (120 - width / SparekeyMark.aspectRatio) / 2, width: width,
                                     height: width / SparekeyMark.aspectRatio), context: context)
        x += width + 40
    }
}
