// DMG penceresinin arka planını üretir (640×400 nokta; 1x ve 2x → tek .tiff).
// Kullanım: swift Tools/make_dmg_background.swift Tools/dmg
//
// Arka plan orta tonlu tutulur: Finder simge etiketlerini açık görünümde siyah, koyu görünümde beyaz
// çizer; ikisi de bu zeminde okunur.
// Simge merkezleri Tools/dmg/settings.py'deki icon_locations ile aynı olmalı: (160, 190) ve (480, 190).
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "Tools/dmg")
try! FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

let size = CGSize(width: 640, height: 400)
let appCenter = CGPoint(x: 160, y: 190)
let appsCenter = CGPoint(x: 480, y: 190)

func render(scale: CGFloat) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                               pixelsWide: Int(size.width * scale), pixelsHigh: Int(size.height * scale),
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    rep.size = size
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    // Üst sol köşe orijinli çiz (Finder koordinatlarıyla aynı).
    cg.translateBy(x: 0, y: size.height)
    cg.scaleBy(x: 1, y: -1)

    // Zemin: arduvaz grisi dikey geçiş + üstte hafif ışık.
    let bg = NSGradient(colors: [NSColor(srgbRed: 0.49, green: 0.53, blue: 0.61, alpha: 1),
                                 NSColor(srgbRed: 0.37, green: 0.41, blue: 0.49, alpha: 1)])!
    bg.draw(in: NSRect(origin: .zero, size: size), angle: 90)
    let glow = NSGradient(colors: [NSColor(white: 1, alpha: 0.16), NSColor(white: 1, alpha: 0)])!
    glow.draw(fromCenter: CGPoint(x: size.width / 2, y: 0), radius: 0,
              toCenter: CGPoint(x: size.width / 2, y: 0), radius: 360, options: [])

    // Simgelerin oturduğu yumuşak kutular.
    for c in [appCenter, appsCenter] {
        let r = NSRect(x: c.x - 92, y: c.y - 86, width: 184, height: 186)
        let path = NSBezierPath(roundedRect: r, xRadius: 28, yRadius: 28)
        NSColor(white: 1, alpha: 0.09).setFill()
        path.fill()
        NSColor(white: 1, alpha: 0.16).setStroke()
        path.lineWidth = 1
        path.stroke()
    }

    // Ok: uygulamadan Uygulamalar'a.
    let y = appCenter.y - 6
    let x0 = appCenter.x + 108, x1 = appsCenter.x - 108
    let shaft = NSBezierPath()
    shaft.move(to: CGPoint(x: x0, y: y))
    shaft.line(to: CGPoint(x: x1 - 4, y: y))
    shaft.lineWidth = 5
    shaft.lineCapStyle = .round
    let head = NSBezierPath()
    head.move(to: CGPoint(x: x1 - 20, y: y - 15))
    head.line(to: CGPoint(x: x1, y: y))
    head.line(to: CGPoint(x: x1 - 20, y: y + 15))
    head.lineWidth = 5
    head.lineCapStyle = .round
    head.lineJoinStyle = .round
    NSColor(white: 1, alpha: 0.85).setStroke()
    shaft.stroke()
    head.stroke()

    // Metinler.
    func text(_ s: String, size: CGFloat, weight: NSFont.Weight, alpha: CGFloat, centerY: CGFloat) {
        let para = NSMutableParagraphStyle()
        para.alignment = .center
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(white: 0, alpha: 0.25)
        shadow.shadowOffset = NSSize(width: 0, height: -1)
        shadow.shadowBlurRadius = 2
        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: size, weight: weight),
            .foregroundColor: NSColor(white: 1, alpha: alpha),
            .paragraphStyle: para,
            .shadow: shadow,
        ]
        let str = NSAttributedString(string: s, attributes: attrs)
        let h = str.size().height
        // Çevrilmiş bağlamda metin ters çizilmesin diye o bölgede geri çevir.
        NSGraphicsContext.saveGraphicsState()
        cg.translateBy(x: 0, y: centerY + h / 2)
        cg.scaleBy(x: 1, y: -1)
        str.draw(in: NSRect(x: 0, y: 0, width: 640, height: h))
        NSGraphicsContext.restoreGraphicsState()
    }
    text("TheRightMac", size: 26, weight: .semibold, alpha: 1, centerY: 44)
    text("Kurmak için uygulamayı Uygulamalar klasörüne sürükleyin", size: 13, weight: .medium, alpha: 0.85, centerY: 336)
    text("Drag the app to Applications to install", size: 12, weight: .regular, alpha: 0.65, centerY: 356)

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let png1 = outDir.appendingPathComponent("background.png")
let png2 = outDir.appendingPathComponent("background@2x.png")
try! render(scale: 1).write(to: png1)
try! render(scale: 2).write(to: png2)

// Retina için iki çözünürlüğü tek .tiff'te birleştir; Finder ekrana uygun olanı seçer.
let tiff = outDir.appendingPathComponent("background.tiff")
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/bin/tiffutil")
p.arguments = ["-cathidpicheck", png1.path, png2.path, "-out", tiff.path]
try! p.run()
p.waitUntilExit()
try? FileManager.default.removeItem(at: png1)
try? FileManager.default.removeItem(at: png2)
print("ok: \(tiff.path)")
