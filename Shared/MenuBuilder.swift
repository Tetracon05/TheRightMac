import AppKit

/// Ayarlardaki ağaçtan NSMenu kurar. Hem Finder uzantısı hem de ayarlar penceresindeki önizleme kullanır.
struct MenuBuilder {
    var config: MenuConfig
    var target: AnyObject?
    var selector: Selector?
    /// Eylem şu an kullanılabilir mi (ör. VS Code yüklü mü). Kullanılamayanlar menüye eklenmez.
    var isAvailable: (MenuAction) -> Bool = { _ in true }
    /// Duruma göre değişen başlıklar için (ör. Kes'ten sonra "Öğeyi Taşı"). Varsayılan: eylemin kendi başlığı.
    var titleFor: (MenuAction) -> String = { $0.title }

    func build(into menu: NSMenu) {
        add(config.items, to: menu)
    }

    private func add(_ nodes: [MenuNode], to menu: NSMenu) {
        var items: [NSMenuItem] = []
        for n in nodes where n.visible {
            switch n.kind {
            case .action:
                guard let a = n.action, isAvailable(a) else { continue }
                let it = NSMenuItem(title: titleFor(a), action: selector, keyEquivalent: "")
                it.target = target
                it.tag = a.tag
                if config.showIcons { it.image = MenuIcon.make(a.symbol) }
                items.append(it)
            case .separator:
                items.append(.separator())
            case .group:
                let sub = NSMenu(title: n.displayTitle)
                add(n.children, to: sub)
                // Boş (tüm öğeleri gizli ya da kullanılamaz) grupları gösterme.
                guard sub.items.contains(where: { !$0.isSeparatorItem }) else { continue }
                let it = NSMenuItem(title: n.displayTitle, action: nil, keyEquivalent: "")
                if config.showIcons { it.image = MenuIcon.make(n.symbol) }
                it.submenu = sub
                items.append(it)
            }
        }
        // Baştaki, sondaki ve art arda gelen ayırıcıları at.
        var cleaned: [NSMenuItem] = []
        for it in items {
            if it.isSeparatorItem && (cleaned.isEmpty || cleaned.last!.isSeparatorItem) { continue }
            cleaned.append(it)
        }
        while cleaned.last?.isSeparatorItem == true { cleaned.removeLast() }
        cleaned.forEach(menu.addItem)
    }
}

extension MenuAction {
    /// "…'da Aç" eylemlerinin uygulaması yüklü mü. Terminal her zaman vardır; uygulama gerektirmeyen eylemler için true.
    var isAppInstalled: Bool {
        guard appBundleID != nil else { return true }
        return appURL != nil
    }

    /// Eylemin açacağı uygulamanın konumu. Terminal bulunamazsa sistemdeki yerine düşer.
    var appURL: URL? {
        for id in appBundleIDs {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: id) { return url }
        }
        if self == .terminal { return URL(fileURLWithPath: "/System/Applications/Utilities/Terminal.app") }
        return nil
    }
}

enum MenuIcon {
    /// Gruplar için seçilebilecek simgeler.
    static let groupSymbols: [String] = [
        "folder", "doc.badge.plus", "square.grid.2x2", "star", "bolt", "wrench.and.screwdriver",
        "terminal", "doc.on.doc", "tray", "archivebox", "paperplane", "ellipsis.circle",
    ]

    /// Finder, uzantıdan gelen simgelerin "şablon" (temaya göre renklenme) özelliğini her zaman korumuyor.
    /// Bu yüzden SF Symbol'ü o anki temaya göre siyah ya da beyaz olarak boyayıp bitmap'e çeviriyoruz.
    static func make(_ name: String) -> NSImage? {
        let appearance = NSApp?.effectiveAppearance ?? NSAppearance.currentDrawing()
        let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
        let color: NSColor = isDark ? .white : .black
        let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .regular)
            .applying(.init(paletteColors: [color]))
        guard let symbol = (NSImage(systemSymbolName: name, accessibilityDescription: nil)
                            ?? NSImage(systemSymbolName: "doc", accessibilityDescription: nil))?
                .withSymbolConfiguration(config) else { return nil }

        // Tüm simgeler aynı kutuya ortalanır ki metinler hizalı dursun.
        let box = NSSize(width: 18, height: 16)
        let scale: CGFloat = 2
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil,
                                         pixelsWide: Int(box.width * scale), pixelsHigh: Int(box.height * scale),
                                         bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        rep.size = box
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        let s = symbol.size
        let f = min(1, box.width / s.width, box.height / s.height)
        let w = s.width * f, h = s.height * f
        symbol.draw(in: NSRect(x: (box.width - w) / 2, y: (box.height - h) / 2, width: w, height: h))
        NSGraphicsContext.restoreGraphicsState()

        let img = NSImage(size: box)
        img.addRepresentation(rep)
        return img
    }
}
