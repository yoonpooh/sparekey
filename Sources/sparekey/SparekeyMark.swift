import AppKit

// The Sparekey key: a ring bow holding a terminal prompt, a shaft with two teeth, and a spark.
// The cover, the square icon, and the README banner are all drawn from these paths, so the
// mark stays sharp at any size and needs no bitmap inside the single-file helper.
enum SparekeyMark {
    static let gold = [NSColor(srgbRed: 1.0, green: 0.84, blue: 0.30, alpha: 1).cgColor,
                       NSColor(srgbRed: 0.95, green: 0.62, blue: 0.08, alpha: 1).cgColor]
    private static let bowCenter = CGPoint(x: 90, y: 90)

    // Mark space is y-up with the bow centered at (90, 90).
    private static var key: CGPath {
        let disk = CGPath(ellipseIn: CGRect(x: 2, y: 2, width: 176, height: 176), transform: nil)
        let hole = CGPath(ellipseIn: CGRect(x: 31, y: 31, width: 118, height: 118), transform: nil)
        let shaft = rounded([(150, 113, 0), (320, 113, 4), (348, 90, 6), (320, 67, 4),
                             (306, 67, 3), (306, 50, 4), (284, 50, 4), (284, 67, 3),
                             (266, 67, 3), (266, 38, 4), (238, 38, 4), (238, 67, 3), (150, 67, 0)])
        return disk.union(shaft).subtracting(hole)
    }

    // Centered on the origin so it can stay upright when the key is rotated.
    private static var prompt: CGPath {
        let strokes = CGMutablePath()
        strokes.addLines(between: [CGPoint(x: -33, y: 21), CGPoint(x: -11, y: 0), CGPoint(x: -33, y: -21)])
        strokes.move(to: CGPoint(x: -1, y: -21))
        strokes.addLine(to: CGPoint(x: 29, y: -21))
        return strokes.copy(strokingWithWidth: 13, lineCap: .round, lineJoin: .round, miterLimit: 4)
    }

    private static var spark: CGPath {
        let path = CGMutablePath()
        let r: CGFloat = 13
        path.move(to: CGPoint(x: 0, y: r))
        path.addQuadCurve(to: CGPoint(x: r, y: 0), control: .zero)
        path.addQuadCurve(to: CGPoint(x: 0, y: -r), control: .zero)
        path.addQuadCurve(to: CGPoint(x: -r, y: 0), control: .zero)
        path.addQuadCurve(to: CGPoint(x: 0, y: r), control: .zero)
        path.closeSubpath()
        return path
    }

    private static func rounded(_ corners: [(CGFloat, CGFloat, CGFloat)]) -> CGPath {
        let points = corners.map { CGPoint(x: $0.0, y: $0.1) }
        let path = CGMutablePath()
        let last = points[points.count - 1]
        path.move(to: CGPoint(x: (last.x + points[0].x) / 2, y: (last.y + points[0].y) / 2))
        for (index, point) in points.enumerated() {
            let next = points[(index + 1) % points.count]
            if corners[index].2 > 0 { path.addArc(tangent1End: point, tangent2End: next, radius: corners[index].2) }
            else { path.addLine(to: point) }
        }
        path.closeSubpath()
        return path
    }

    /// The whole mark, rotated by `angle` with the prompt and spark kept upright, cropped to its ink.
    static func shape(angle: CGFloat = 0, spark showsSpark: Bool = true) -> CGPath {
        let rotation = CGAffineTransform(rotationAngle: angle)
        func placed(_ path: CGPath, at point: CGPoint) -> CGPath {
            let center = point.applying(rotation)
            var move = CGAffineTransform(translationX: center.x, y: center.y)
            return path.copy(using: &move)!
        }
        var turn = rotation
        var body = key.copy(using: &turn)!.union(placed(prompt, at: CGPoint(x: bowCenter.x + 2, y: bowCenter.y)))
        if showsSpark { body = body.union(placed(spark, at: CGPoint(x: 340, y: 128))) }
        let box = body.boundingBoxOfPath
        var origin = CGAffineTransform(translationX: -box.minX, y: -box.minY)
        return body.copy(using: &origin)!
    }

    static let aspectRatio: CGFloat = {
        let box = shape().boundingBoxOfPath
        return box.width / box.height
    }()

    /// Fits `shape` inside `rect`, centered, and fills it with the gold gradient lit from above.
    static func fill(_ shape: CGPath, in rect: CGRect, context: CGContext) {
        let box = shape.boundingBoxOfPath
        let scale = min(rect.width / box.width, rect.height / box.height)
        var fit = CGAffineTransform(translationX: rect.midX - box.width * scale / 2, y: rect.midY - box.height * scale / 2)
            .scaledBy(x: scale, y: scale)
        guard let placed = shape.copy(using: &fit),
              let gradient = CGGradient(colorsSpace: CGColorSpace(name: CGColorSpace.sRGB), colors: gold as CFArray,
                                        locations: [0, 1]) else { return }
        let bounds = placed.boundingBoxOfPath
        context.saveGState()
        context.addPath(placed)
        context.clip()
        context.drawLinearGradient(gradient, start: CGPoint(x: bounds.midX, y: bounds.maxY),
                                   end: CGPoint(x: bounds.midX, y: bounds.minY), options: [])
        context.restoreGState()
    }

    /// The horizontal mark used on the cover and in the banner.
    static func draw(in rect: CGRect, context: CGContext) {
        fill(shape(), in: rect, context: context)
    }

    /// The square icon: the key turned on its diagonal over a dark tile. The spark is left out so
    /// the key stays large enough to read at 32 pixels.
    static func drawIcon(in rect: CGRect, context: CGContext) {
        let side = min(rect.width, rect.height)
        let tile = CGRect(x: rect.midX - side / 2, y: rect.midY - side / 2, width: side, height: side)
        let outline = CGPath(roundedRect: tile, cornerWidth: side * 0.2237, cornerHeight: side * 0.2237, transform: nil)
        let space = CGColorSpace(name: CGColorSpace.sRGB)
        context.saveGState()
        context.addPath(outline)
        context.clip()
        if let base = CGGradient(colorsSpace: space, colors: [NSColor(srgbRed: 0.17, green: 0.17, blue: 0.19, alpha: 1).cgColor,
                                                               NSColor(srgbRed: 0.05, green: 0.05, blue: 0.06, alpha: 1).cgColor] as CFArray,
                                 locations: [0, 1]) {
            context.drawLinearGradient(base, start: CGPoint(x: tile.midX, y: tile.maxY), end: CGPoint(x: tile.midX, y: tile.minY), options: [])
        }
        if let glow = CGGradient(colorsSpace: space, colors: [NSColor(srgbRed: 1, green: 0.74, blue: 0.2, alpha: 0.16).cgColor,
                                                               NSColor(srgbRed: 1, green: 0.74, blue: 0.2, alpha: 0).cgColor] as CFArray,
                                 locations: [0, 1]) {
            context.drawRadialGradient(glow, startCenter: CGPoint(x: tile.midX, y: tile.midY), startRadius: 0,
                                       endCenter: CGPoint(x: tile.midX, y: tile.midY), endRadius: side * 0.5, options: [])
        }
        context.restoreGState()
        context.saveGState()
        context.addPath(CGPath(roundedRect: tile.insetBy(dx: side / 512, dy: side / 512), cornerWidth: side * 0.2217,
                               cornerHeight: side * 0.2217, transform: nil))
        context.setStrokeColor(NSColor(white: 1, alpha: 0.09).cgColor)
        context.setLineWidth(side / 256)
        context.strokePath()
        context.restoreGState()
        fill(shape(angle: -.pi / 4, spark: false), in: tile.insetBy(dx: side * 0.15, dy: side * 0.15), context: context)
    }
}
