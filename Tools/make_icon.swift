// Uygulama simgesini Icon Composer (.icon) biçiminde üretir.
// Açık görünüm: açık zemin + siyah çizim. Koyu görünüm: koyu zemin + beyaz çizim.
// Yuvarlatılmış kare maskesini, gölgeyi ve cam efektini macOS kendisi uygular.
// Kullanım: swift Tools/make_icon.swift App/AppIcon.icon
import AppKit

let outDir = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icon")
guard outDir.pathExtension == "icon" else {
    FileHandle.standardError.write(Data("hata: hedef bir .icon klasörü olmalı (ör. App/AppIcon.icon), verilen: \(outDir.path)\n".utf8))
    exit(1)
}
let assets = outDir.appendingPathComponent("Assets")
// Yalnızca bu aracın ürettiği dosyaları sil; klasörün geri kalanına dokunma.
try? FileManager.default.removeItem(at: assets)
try? FileManager.default.removeItem(at: outDir.appendingPathComponent("icon.json"))
try! FileManager.default.createDirectory(at: assets, withIntermediateDirectories: true)

/// Saydam 1024'lük tuvale (sol üst köşe orijinli) yalnızca çizimi yerleştirir.
func glyph(_ fg: NSColor) -> Data {
    let size = 1024
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.current = ctx
    let cg = ctx.cgContext
    cg.translateBy(x: 0, y: 1024); cg.scaleBy(x: 1, y: -1)   // y aşağı doğru
    // Tuval macOS ızgarasıdır (gövde ~100..924); çizimi optik merkeze kaydır.
    cg.translateBy(x: 40, y: -24)

    // Bağlam menüsü paneli
    let panel = NSRect(x: 318, y: 250, width: 420, height: 480)
    let panelPath = NSBezierPath(roundedRect: panel, xRadius: 56, yRadius: 56)
    fg.setStroke(); panelPath.lineWidth = 30; panelPath.stroke()

    // Menü satırları; ikincisi seçili (dolu şerit, içindeki çizgi oyuk)
    let rowX = panel.minX + 62, rowW = panel.width - 124
    for (i, y) in [CGFloat(340), 460, 580].enumerated() {
        if i == 1 {
            fg.setFill()
            NSBezierPath(roundedRect: NSRect(x: panel.minX + 34, y: y - 44, width: panel.width - 68, height: 88),
                         xRadius: 28, yRadius: 28).fill()
            cg.setBlendMode(.clear)
            NSBezierPath(roundedRect: NSRect(x: rowX, y: y - 13, width: rowW * 0.78, height: 26),
                         xRadius: 13, yRadius: 13).fill()
            cg.setBlendMode(.normal)
        } else {
            fg.setFill()
            NSBezierPath(roundedRect: NSRect(x: rowX, y: y - 13, width: rowW * (i == 0 ? 0.62 : 0.70), height: 26),
                         xRadius: 13, yRadius: 13).fill()
        }
    }

    // İmleç oku: önce çevresini oyarak panelden ayır, sonra doldur.
    let arrow = NSBezierPath()
    let ox: CGFloat = 248, oy: CGFloat = 548
    let pts: [(CGFloat, CGFloat)] = [(0, 0), (0, 262), (62, 204), (104, 300), (146, 282), (104, 188), (186, 186)]
    arrow.move(to: NSPoint(x: ox + pts[0].0, y: oy + pts[0].1))
    for pt in pts.dropFirst() { arrow.line(to: NSPoint(x: ox + pt.0, y: oy + pt.1)) }
    arrow.close()
    arrow.lineJoinStyle = .round
    cg.setBlendMode(.clear); arrow.lineWidth = 36; arrow.stroke()
    cg.setBlendMode(.normal); fg.setFill(); arrow.fill()

    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

try! glyph(NSColor(white: 0.08, alpha: 1)).write(to: assets.appendingPathComponent("glyph-black.png"))
try! glyph(NSColor(white: 0.97, alpha: 1)).write(to: assets.appendingPathComponent("glyph-white.png"))

let iconJSON = """
{
  "fill-specializations" : [
    { "value" : { "automatic-gradient" : "extended-srgb:0.97000,0.97000,0.98000,1.00000" } },
    { "appearance" : "dark", "value" : { "automatic-gradient" : "extended-srgb:0.11000,0.11000,0.12000,1.00000" } }
  ],
  "groups" : [
    {
      "layers" : [
        {
          "name" : "glyph",
          "glass" : false,
          "image-name-specializations" : [
            { "value" : "glyph-black.png" },
            { "appearance" : "dark", "value" : "glyph-white.png" }
          ]
        }
      ],
      "shadow" : { "kind" : "neutral", "opacity" : 0.4 },
      "translucency" : { "enabled" : false, "value" : 0.5 }
    }
  ],
  "supported-platforms" : {
    "squares" : [ "macOS" ]
  }
}
"""
try! iconJSON.write(to: outDir.appendingPathComponent("icon.json"), atomically: true, encoding: .utf8)
print("ok: \(outDir.path)")
