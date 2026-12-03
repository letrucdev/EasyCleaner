// Generates EasyCleaner's app icon (a MacBook with a small broom beside it) from one set of shapes:
//   Icon/AppIcon.icon  Icon Composer document whose layers get Liquid Glass from Xcode 26's actool
//   Icon/AppIcon.icns  pre-rendered approximation of that look, used where actool is not available
// Run from the project root:  swift -O Icon/make_icon.swift
import AppKit
import CoreImage

let N = 1024
let sRGB = CGColorSpace(name: CGColorSpace.sRGB)!
let outDir = URL(fileURLWithPath: "Icon")

struct RGBA {
    var r, g, b, a: CGFloat
    init(_ hex: UInt32, _ a: CGFloat = 1) {
        r = CGFloat(hex >> 16 & 0xFF) / 255; g = CGFloat(hex >> 8 & 0xFF) / 255; b = CGFloat(hex & 0xFF) / 255
        self.a = a
    }
    var cg: CGColor { CGColor(colorSpace: sRGB, components: [r, g, b, a])! }
    func alpha(_ a: CGFloat) -> RGBA { var c = self; c.a = a; return c }
    var hex: String { String(format: "#%02X%02X%02X", Int(r * 255 + 0.5), Int(g * 255 + 0.5), Int(b * 255 + 0.5)) }
    var iconComposer: String { String(format: "extended-srgb:%.5f,%.5f,%.5f,%.5f", r, g, b, a) }
}

// MARK: - Geometry (Icon Composer canvas: 1024 pt, y down)

/// Rounded rectangle with Apple's continuous ("squircle") corners.
func continuousRect(_ r: CGRect, radius: CGFloat) -> CGPath {
    let rad = min(radius, min(r.width, r.height) / 2 / 1.52866483)
    let corners: [(CGPoint, CGVector, CGVector)] = [  // corner, incoming edge direction, outgoing edge direction
        (CGPoint(x: r.maxX, y: r.minY), CGVector(dx: 1, dy: 0), CGVector(dx: 0, dy: 1)),
        (CGPoint(x: r.maxX, y: r.maxY), CGVector(dx: 0, dy: 1), CGVector(dx: -1, dy: 0)),
        (CGPoint(x: r.minX, y: r.maxY), CGVector(dx: -1, dy: 0), CGVector(dx: 0, dy: -1)),
        (CGPoint(x: r.minX, y: r.minY), CGVector(dx: 0, dy: -1), CGVector(dx: 1, dy: 0)),
    ]
    let p = CGMutablePath()
    for (i, (c, d1, d2)) in corners.enumerated() {
        func P(_ a: CGFloat, _ b: CGFloat) -> CGPoint {
            CGPoint(x: c.x + (-a * d1.dx + b * d2.dx) * rad, y: c.y + (-a * d1.dy + b * d2.dy) * rad)
        }
        if i == 0 { p.move(to: P(1.52866483, 0)) } else { p.addLine(to: P(1.52866483, 0)) }
        p.addCurve(to: P(0.66993427, 0.06549600), control1: P(1.08849323, 0), control2: P(0.86840689, 0))
        p.addLine(to: P(0.63149399, 0.07491100))
        p.addCurve(to: P(0.07491100, 0.63149399), control1: P(0.37282392, 0.16905899), control2: P(0.16905899, 0.37282392))
        p.addCurve(to: P(0, 1.52866483), control1: P(0, 0.86840689), control2: P(0, 1.08849323))
    }
    p.closeSubpath()
    return p
}

func roundedPolygon(_ pts: [CGPoint], radii: [CGFloat]) -> CGPath {
    let p = CGMutablePath()
    let last = pts[pts.count - 1]
    p.move(to: CGPoint(x: (last.x + pts[0].x) / 2, y: (last.y + pts[0].y) / 2))
    for i in pts.indices {
        p.addArc(tangent1End: pts[i], tangent2End: pts[(i + 1) % pts.count], radius: radii[i])
    }
    p.closeSubpath()
    return p
}

/// A stadium whose end caps are centred on `a` and `b`.
func capsule(from a: CGPoint, to b: CGPoint, width w: CGFloat) -> CGPath {
    var t = CGAffineTransform(translationX: a.x, y: a.y).rotated(by: atan2(b.y - a.y, b.x - a.x))
    let len = hypot(b.x - a.x, b.y - a.y)
    return CGPath(roundedRect: CGRect(x: -w / 2, y: -w / 2, width: len + w, height: w),
                  cornerWidth: w / 2, cornerHeight: w / 2, transform: &t)
}

/// Four-pointed sparkle; the horizontal arms are shorter than the vertical ones.
func sparkle(_ c: CGPoint, _ R: CGFloat) -> CGPath {
    let h = R * 0.78, k: CGFloat = 0.28
    let tips = [CGPoint(x: c.x, y: c.y - R), CGPoint(x: c.x + h, y: c.y), CGPoint(x: c.x, y: c.y + R), CGPoint(x: c.x - h, y: c.y)]
    let p = CGMutablePath()
    p.move(to: tips[0])
    for i in 0..<4 {
        let a = tips[i], b = tips[(i + 1) % 4]
        p.addCurve(to: b, control1: CGPoint(x: a.x + (c.x - a.x) * (1 - k), y: a.y + (c.y - a.y) * (1 - k)),
                   control2: CGPoint(x: b.x + (c.x - b.x) * (1 - k), y: b.y + (c.y - b.y) * (1 - k)))
    }
    p.closeSubpath()
    return p
}

// MacBook, front view: lid with an inset screen, and a wider base with the opening notch.
let lid = continuousRect(CGRect(x: 130, y: 244, width: 580, height: 388), radius: 44)
let screen = continuousRect(CGRect(x: 158, y: 272, width: 524, height: 326), radius: 20)
let base: CGPath = {
    let slab = roundedPolygon([CGPoint(x: 78, y: 644), CGPoint(x: 762, y: 644), CGPoint(x: 748, y: 700), CGPoint(x: 92, y: 700)],
                              radii: [12, 12, 26, 26])
    return slab.subtracting(continuousRect(CGRect(x: 356, y: 622, width: 128, height: 35), radius: 11), using: .evenOdd)
}()
let sparkles: CGPath = {
    let p = CGMutablePath()
    p.addPath(sparkle(CGPoint(x: 400, y: 450), 102))
    p.addPath(sparkle(CGPoint(x: 548, y: 352), 44))
    return p
}()

// Broom, drawn upright with the handle top at the origin, then tilted and set down to the right of the laptop.
let broomPlacement = CGAffineTransform(translationX: 778, y: 764).rotated(by: 15 * .pi / 180)
    .scaledBy(x: 0.82, y: 0.82).translatedBy(x: 0, y: -600)
func placed(_ p: CGPath) -> CGPath { var t = broomPlacement; return p.copy(using: &t)! }
let handle = placed(capsule(from: CGPoint(x: 0, y: 20), to: CGPoint(x: 0, y: 370), width: 40))
let band = placed(continuousRect(CGRect(x: -46, y: 338, width: 92, height: 56), radius: 18))
let bristles: CGPath = {
    let fan = roundedPolygon([CGPoint(x: -48, y: 402), CGPoint(x: 48, y: 402), CGPoint(x: 122, y: 600), CGPoint(x: -122, y: 600)],
                             radii: [12, 12, 24, 24])
    let apexY: CGFloat = 402 - 48 * (600 - 402) / (122 - 48)  // where the fan's sides meet
    let slits = CGMutablePath()
    for s: CGFloat in [-62, 0, 62] {
        func at(_ y: CGFloat) -> CGPoint { CGPoint(x: s * (y - apexY) / (600 - apexY), y: y) }
        slits.addPath(capsule(from: at(522), to: at(650), width: 10))
    }
    return placed(fan.subtracting(slits, using: .evenOdd))
}()

enum Style { case glass, screen }

struct Layer {
    let name, file: String
    let path: CGPath
    let top, bottom: RGBA            // fill colours (opaque); Icon Composer turns them into glass
    var opacity: (CGFloat, CGFloat) = (0.74, 0.5)  // tint opacity over the frosted backdrop, pre-rendered icon only
    var style = Style.glass
}

struct Group { let name: String; let layers: [Layer] }  // front to back, as Icon Composer lists them

let white = RGBA(0xFFFFFF)
let background = (top: RGBA(0x55CCFF), bottom: RGBA(0x0A6BF5))
let groups = [
    Group(name: "Broom", layers: [
        Layer(name: "Bristles", file: "broom-bristles.svg", path: bristles, top: RGBA(0xFFD84D), bottom: RGBA(0xFFA41C), opacity: (0.92, 0.88)),
        Layer(name: "Band", file: "broom-band.svg", path: band, top: RGBA(0xFF6B5E), bottom: RGBA(0xE8384F), opacity: (0.92, 0.88)),
        Layer(name: "Handle", file: "broom-handle.svg", path: handle, top: RGBA(0xFFB340), bottom: RGBA(0xF27A1A), opacity: (0.92, 0.88)),
    ]),
    Group(name: "Sparkles", layers: [
        Layer(name: "Sparkles", file: "sparkles.svg", path: sparkles, top: white, bottom: white, opacity: (0.96, 0.92)),
    ]),
    Group(name: "MacBook", layers: [
        Layer(name: "Screen", file: "macbook-screen.svg", path: screen, top: RGBA(0x24409A), bottom: RGBA(0x1A1C5C), opacity: (1, 1), style: .screen),
        Layer(name: "Lid", file: "macbook-lid.svg", path: lid, top: white, bottom: white),
        Layer(name: "Base", file: "macbook-base.svg", path: base, top: white, bottom: white),
    ]),
]

// MARK: - Icon Composer document

func svgPathData(_ path: CGPath) -> String {
    var d = ""
    func f(_ p: CGPoint) -> String { String(format: "%.2f %.2f", p.x, p.y) }
    path.applyWithBlock { el in
        let p = el.pointee.points
        switch el.pointee.type {
        case .moveToPoint: d += "M\(f(p[0]))"
        case .addLineToPoint: d += "L\(f(p[0]))"
        case .addQuadCurveToPoint: d += "Q\(f(p[0])) \(f(p[1]))"
        case .addCurveToPoint: d += "C\(f(p[0])) \(f(p[1])) \(f(p[2]))"
        case .closeSubpath: d += "Z"
        @unknown default: break
        }
    }
    return d
}

func writeIconDocument() throws {
    let doc = outDir.appendingPathComponent("AppIcon.icon")
    let assets = doc.appendingPathComponent("Assets")
    try? FileManager.default.removeItem(at: doc)
    try FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)
    for layer in groups.flatMap(\.layers) {
        let b = layer.path.boundingBox
        let svg = """
            <svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024" viewBox="0 0 1024 1024">
              <defs>
                <linearGradient id="fill" x1="0" y1="\(Int(b.minY))" x2="0" y2="\(Int(b.maxY))" gradientUnits="userSpaceOnUse">
                  <stop offset="0" stop-color="\(layer.top.hex)"/>
                  <stop offset="1" stop-color="\(layer.bottom.hex)"/>
                </linearGradient>
              </defs>
              <path fill="url(#fill)" fill-rule="evenodd" d="\(svgPathData(layer.path))"/>
            </svg>

            """
        try svg.write(to: assets.appendingPathComponent(layer.file), atomically: true, encoding: .utf8)
    }
    let json: [String: Any] = [
        "fill": ["linear-gradient": [background.top.iconComposer, background.bottom.iconComposer]],
        "groups": groups.map { g in [
            "name": g.name,
            "layers": g.layers.map { ["name": $0.name, "image-name": $0.file, "glass": $0.style == .glass] },
            "shadow": ["kind": "neutral", "opacity": 0.5],
            "translucency": ["enabled": true, "value": 0.5],
        ] },
        "supported-platforms": ["circles": ["watchOS"], "squares": "shared"],
    ]
    let data = try JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys])
    try data.write(to: doc.appendingPathComponent("icon.json"))
}

// MARK: - Pre-rendered icon (macOS grid: 824-px squircle centred on a 1024-px canvas)

let artToIcon = CGAffineTransform(translationX: 100, y: 100).scaledBy(x: 824.0 / 1024, y: 824.0 / 1024)
func onIcon(_ p: CGPath) -> CGPath { var t = artToIcon; return p.copy(using: &t)! }

let ctx = CGContext(data: nil, width: N, height: N, bitsPerComponent: 8, bytesPerRow: N * 4, space: sRGB,
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
ctx.translateBy(x: 0, y: CGFloat(N))
ctx.scaleBy(x: 1, y: -1)  // y down, like the art
let ci = CIContext(options: [.workingColorSpace: sRGB, .outputColorSpace: sRGB])

func clipped(to path: CGPath, _ draw: () -> Void) {
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip(using: .evenOdd)
    draw()
    ctx.restoreGState()
}

func verticalGradient(_ path: CGPath, _ top: RGBA, _ bottom: RGBA) {
    let b = path.boundingBox
    clipped(to: path) {
        let g = CGGradient(colorsSpace: sRGB, colors: [top.cg, bottom.cg] as CFArray, locations: nil)!
        ctx.drawLinearGradient(g, start: CGPoint(x: b.midX, y: b.minY), end: CGPoint(x: b.midX, y: b.maxY), options: [])
    }
}

func drawInDeviceSpace(_ image: CGImage) {
    ctx.saveGState()
    ctx.concatenate(ctx.ctm.inverted())
    ctx.draw(image, in: CGRect(x: 0, y: 0, width: N, height: N))
    ctx.restoreGState()
}

// Coverage masks are row-major from the top, matching the y-down art.
func mask(_ path: CGPath) -> [Float] {
    let m = CGContext(data: nil, width: N, height: N, bitsPerComponent: 8, bytesPerRow: N,
                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    m.translateBy(x: 0, y: CGFloat(N))
    m.scaleBy(x: 1, y: -1)
    m.setFillColor(gray: 1, alpha: 1)
    m.addPath(path)
    m.fillPath(using: .evenOdd)
    let px = m.data!.assumingMemoryBound(to: UInt8.self)
    return (0..<N * N).map { Float(px[$0]) / 255 }
}

func boxPass(_ src: [Float], _ r: Int, horizontal: Bool) -> [Float] {
    var out = [Float](repeating: 0, count: N * N)
    let norm = 1 / Float(2 * r + 1)
    src.withUnsafeBufferPointer { s in
        out.withUnsafeMutableBufferPointer { o in
            for line in 0..<N {
                let (start, step) = horizontal ? (line * N, 1) : (line, N)
                func at(_ k: Int) -> Float { s[start + min(max(k, 0), N - 1) * step] }
                var acc: Float = 0
                for k in -r...r { acc += at(k) }
                for k in 0..<N {
                    o[start + k * step] = acc * norm
                    acc += at(k + r + 1) - at(k - r)
                }
            }
        }
    }
    return out
}

/// Three box passes each way: close to a Gaussian with sigma ≈ r.
func blur(_ src: [Float], _ r: Int) -> [Float] {
    var a = src
    for _ in 0..<3 { a = boxPass(boxPass(a, r, horizontal: true), r, horizontal: false) }
    return a
}

func shiftedDown(_ a: [Float], by dy: Int) -> [Float] {
    (0..<N * N).map { i in i >= dy * N ? a[i - dy * N] : 0 }
}

func drawAlpha(_ alpha: [Float], _ color: RGBA) {
    var bytes = [UInt8](repeating: 0, count: N * N * 4)
    let rgb = [color.r, color.g, color.b].map(Float.init)
    for i in 0..<N * N {
        let a = min(max(alpha[i] * Float(color.a), 0), 1)
        guard a > 0 else { continue }
        for c in 0..<3 { bytes[i * 4 + c] = UInt8(rgb[c] * a * 255 + 0.5) }
        bytes[i * 4 + 3] = UInt8(a * 255 + 0.5)
    }
    let image = CGImage(width: N, height: N, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: N * 4, space: sRGB,
                        bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                        provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil, shouldInterpolate: false,
                        intent: .defaultIntent)!
    drawInDeviceSpace(image)
}

/// Light caught by a glass edge: strongest where the edge faces the light (top left), with a fainter
/// glint on the opposite side, fading out over `depth` px into the shape.
func edgeLight(_ m: [Float], depth: Int, front: Float, back: Float, light: (x: Float, y: Float) = (-0.5, -0.866)) -> [Float] {
    let b = blur(m, depth)
    var out = [Float](repeating: 0, count: N * N)
    for y in 1..<N - 1 {
        for x in 1..<N - 1 {
            let i = y * N + x
            guard m[i] > 0 else { continue }
            let gx = b[i + 1] - b[i - 1], gy = b[i + N] - b[i - N]
            let len = (gx * gx + gy * gy).squareRoot()
            guard len > 1e-4 else { continue }
            let facing = -(gx * light.x + gy * light.y) / len  // outward normal · light
            let edge = min(max(2 * (1 - b[i]), 0), 1)
            out[i] = m[i] * edge * edge * (front * pow(max(facing, 0), 1.5) + back * pow(max(-facing, 0), 1.5))
        }
    }
    return out
}

/// Frosted glass: whatever is already drawn behind the shape, blurred.
func frost(_ path: CGPath, sigma: Double) {
    let backdrop = CIImage(cgImage: ctx.makeImage()!).clampedToExtent().applyingGaussianBlur(sigma: sigma)
    let image = ci.createCGImage(backdrop, from: CGRect(x: 0, y: 0, width: N, height: N))!
    clipped(to: path) { drawInDeviceSpace(image) }
}

func renderIcon() -> CGImage {
    let shadowColor = RGBA(0x001A55)

    // Squircle body: soft drop shadow, gradient fill, a sheen at the top and a glass rim.
    let body = continuousRect(CGRect(x: 100, y: 100, width: 824, height: 824), radius: 185.4)
    let bodyMask = mask(body)
    drawAlpha(shiftedDown(blur(bodyMask, 10), by: 10), RGBA(0x000000, 0.32))
    verticalGradient(body, background.top, background.bottom)
    clipped(to: body) {
        let g = CGGradient(colorsSpace: sRGB, colors: [white.alpha(0.28).cg, white.alpha(0).cg] as CFArray, locations: nil)!
        ctx.drawRadialGradient(g, startCenter: CGPoint(x: 400, y: 120), startRadius: 0,
                               endCenter: CGPoint(x: 400, y: 120), endRadius: 620, options: [])
    }
    drawAlpha(edgeLight(bodyMask, depth: 2, front: 0.75, back: 0.45), white)
    drawAlpha(edgeLight(bodyMask, depth: 16, front: 0.22, back: 0.12), white)

    for group in groups.reversed() {
        let union = CGMutablePath()
        group.layers.forEach { union.addPath(onIcon($0.path)) }
        drawAlpha(shiftedDown(blur(mask(union), 12), by: 12), shadowColor.alpha(0.38))

        for layer in group.layers.reversed() {
            let path = onIcon(layer.path)
            let m = mask(path)
            switch layer.style {
            case .glass:
                if group.name == "Sparkles" { drawAlpha(blur(m, 14), white.alpha(0.55)) }
                frost(path, sigma: 9)
                verticalGradient(path, layer.top.alpha(layer.opacity.0), layer.bottom.alpha(layer.opacity.1))
                drawAlpha(edgeLight(m, depth: 12, front: 0.6, back: 0.4), white)
                drawAlpha(edgeLight(m, depth: 2, front: 1, back: 0.6), white)
            case .screen:
                verticalGradient(path, layer.top, layer.bottom)
                let b = path.boundingBox
                clipped(to: path) {
                    // Glow behind the sparkles, then a diagonal reflection across the glass.
                    let glow = CGGradient(colorsSpace: sRGB, colors: [RGBA(0x5AD8FF, 0.55).cg, RGBA(0x5AD8FF, 0).cg] as CFArray, locations: nil)!
                    let c = CGPoint(x: b.midX - 10, y: b.midY + 8)
                    ctx.drawRadialGradient(glow, startCenter: c, startRadius: 0, endCenter: c, endRadius: b.width * 0.55, options: [])
                    let sheen = CGMutablePath()
                    sheen.addLines(between: [CGPoint(x: b.minX, y: b.minY), CGPoint(x: b.minX + b.width * 0.62, y: b.minY),
                                             CGPoint(x: b.minX + b.width * 0.30, y: b.maxY), CGPoint(x: b.minX, y: b.maxY)])
                    ctx.addPath(sheen)
                    ctx.setFillColor(white.alpha(0.07).cg)
                    ctx.fillPath()
                }
                // Recessed into the lid: shaded under the top bezel, lit along the bottom.
                drawAlpha(edgeLight(m, depth: 10, front: 0.55, back: 0, light: (0, -1)), RGBA(0x000000))
                drawAlpha(edgeLight(m, depth: 2, front: 0, back: 0.5, light: (0, -1)), white)
            }
        }
    }
    return ctx.makeImage()!
}

func writePNG(_ image: CGImage, size: Int, to url: URL) {
    let c = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4, space: sRGB,
                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    c.interpolationQuality = .high
    c.draw(image, in: CGRect(x: 0, y: 0, width: size, height: size))
    let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, c.makeImage()!, nil)
    CGImageDestinationFinalize(dest)
}

func writeICNS(_ master: CGImage) throws {
    let iconset = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-\(getpid()).iconset")
    try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: iconset) }
    for points in [16, 32, 128, 256, 512] {
        writePNG(master, size: points, to: iconset.appendingPathComponent("icon_\(points)x\(points).png"))
        writePNG(master, size: points * 2, to: iconset.appendingPathComponent("icon_\(points)x\(points)@2x.png"))
    }
    let iconutil = Process()
    iconutil.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
    iconutil.arguments = ["-c", "icns", iconset.path, "-o", outDir.appendingPathComponent("AppIcon.icns").path]
    try iconutil.run()
    iconutil.waitUntilExit()
    guard iconutil.terminationStatus == 0 else { throw CocoaError(.fileWriteUnknown) }
}

try writeIconDocument()
try writeICNS(renderIcon())
print("Wrote Icon/AppIcon.icon and Icon/AppIcon.icns")
