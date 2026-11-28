import AppKit
import Combine

/// Uygulamanın tek ayar durumu (tüm pencereler aynı örneği paylaşır).
/// Her değişiklik App Group klasörüne kaydedilir; Finder uzantısı oradan okur.
final class MenuConfigModel: ObservableObject {
    enum SettingsTab: Hashable { case general, menu }

    @Published var config: MenuConfig {
        didSet {
            guard config != oldValue else { return }
            Loc.language = config.language
            if config.language != oldValue.language { Self.applySystemLanguage(config.language) }
            saveFailed = !MenuConfigStore.save(config)
        }
    }
    @Published var selectedID: UUID?
    @Published var settingsTab: SettingsTab = .general
    @Published private(set) var saveFailed = false
    /// Uygulama açıldığındaki dil. Sistem metinleri (menü çubuğu, Vazgeç düğmeleri) ancak yeniden açılınca değişir.
    let launchLanguage: AppLanguage

    init() {
        let loaded = MenuConfigStore.load()
        config = loaded
        launchLanguage = loaded.language.resolved
        Loc.language = loaded.language
        Self.applySystemLanguage(loaded.language)
        saveFailed = MenuConfigStore.fileURL == nil
    }

    var selectedNode: MenuNode? { selectedID.flatMap(config.node) }

    /// Seçilen dil, uygulama açıldığındaki dilden farklıysa sistem metinleri için yeniden başlatma gerekir.
    var needsRelaunch: Bool { config.language.resolved != launchLanguage }

    /// AppKit/SwiftUI'nin kendi metinleri bu uygulamada hangi dilde olsun (sonraki açılıştan itibaren).
    static func applySystemLanguage(_ lang: AppLanguage) {
        switch lang {
        case .system: UserDefaults.standard.removeObject(forKey: "AppleLanguages")
        case .tr, .en: UserDefaults.standard.set([lang.rawValue], forKey: "AppleLanguages")
        }
    }

    /// Uygulamayı yeniden açar (yeni örnek açılınca bu örnek kapanır).
    func relaunch() {
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: Bundle.main.bundleURL, configuration: cfg) { _, error in
            DispatchQueue.main.async {
                if let error { NSLog("TheRightMac: yeniden açılamadı: \(error)") } else { NSApp.terminate(nil) }
            }
        }
    }

    // MARK: - Düzenleme

    func addGroup() {
        let g = MenuNode.builtinGroup("newGroup", symbol: "folder", [])
        // Gruplar iç içe olamaz: seçili öğenin kök seviyedeki atasının hemen arkasına ekle.
        var index = config.items.count
        if let sel = selectedID, let loc = config.location(of: sel) {
            let rootID = loc.parent ?? sel
            if let r = config.location(of: rootID) { index = r.index + 1 }
        }
        config.insert(g, parent: nil, at: index)
        selectedID = g.id
    }

    func addSeparator() {
        let s = MenuNode.separator()
        if let sel = selectedID, let node = config.node(sel), let loc = config.location(of: sel) {
            if node.kind == .group {
                config.insert(s, parent: nil, at: loc.index + 1)
            } else {
                config.insert(s, parent: loc.parent, at: loc.index + 1)
            }
        } else {
            config.insert(s, parent: nil, at: config.items.count)
        }
        selectedID = s.id
    }

    /// Bir eylemi menüye ekler:
    /// - Bir grup ya da grubun içindeki bir öğe seçiliyse o gruba (seçili öğenin arkasına) eklenir.
    /// - Değilse yeni belge türleri görünür durumdaki "Yeni Belge" grubunun sonuna gider.
    /// - Diğer durumlarda seçili öğenin arkasına ya da menünün sonuna eklenir.
    func addAction(_ a: MenuAction) {
        let n = MenuNode.action(a)
        let selNode = selectedID.flatMap(config.node)
        let selLoc = selectedID.flatMap(config.location)
        if let node = selNode, node.kind == .group {
            config.insert(n, parent: node.id, at: node.children.count)
        } else if let loc = selLoc, let parent = loc.parent {
            config.insert(n, parent: parent, at: loc.index + 1)
        } else if a.category == .newDocument,
                  let g = config.items.first(where: { $0.kind == .group && $0.titleKey == "newDocument" && $0.visible }) {
            config.insert(n, parent: g.id, at: g.children.count)
        } else if let loc = selLoc {
            config.insert(n, parent: nil, at: loc.index + 1)
        } else {
            config.insert(n, parent: nil, at: config.items.count)
        }
        selectedID = n.id
    }

    /// Seçili öğeyi menüden kaldırır. Eylemler "Ekle" listesine geri döner;
    /// bir grup kaldırılınca içindekiler grubun yerine taşınır.
    func removeSelected() {
        guard let sel = selectedID, let node = config.node(sel),
              let loc = config.location(of: sel) else { return }
        var c = config
        _ = c.remove(sel)
        if node.kind == .group {
            for (i, child) in node.children.enumerated() {
                c.insert(child, parent: nil, at: loc.index + i)
            }
        }
        config = c
        selectedID = nil
    }

    func shiftSelected(by delta: Int) {
        guard let sel = selectedID else { return }
        config.shift(sel, by: delta)
    }

    /// Menü düzenini varsayılana döndürür; dil ve simge tercihi korunur.
    func resetToDefault() {
        var c = MenuConfig.default
        c.language = config.language
        c.showIcons = config.showIcons
        config = c
        selectedID = nil
    }
}

// MARK: - Ağaç işlemleri

extension MenuConfig {
    func children(of parent: UUID?) -> [MenuNode] {
        guard let parent else { return items }
        return node(parent)?.children ?? []
    }

    func node(_ id: UUID) -> MenuNode? {
        for n in items {
            if n.id == id { return n }
            if let c = n.children.first(where: { $0.id == id }) { return c }
        }
        return nil
    }

    /// Düğümün üst grubu (kökteyse nil) ve o seviyedeki sırası.
    func location(of id: UUID) -> (parent: UUID?, index: Int)? {
        for (i, n) in items.enumerated() {
            if n.id == id { return (nil, i) }
            if let j = n.children.firstIndex(where: { $0.id == id }) { return (n.id, j) }
        }
        return nil
    }

    mutating func update(_ id: UUID, _ change: (inout MenuNode) -> Void) {
        for i in items.indices {
            if items[i].id == id { change(&items[i]); return }
            if let j = items[i].children.firstIndex(where: { $0.id == id }) {
                change(&items[i].children[j]); return
            }
        }
    }

    @discardableResult
    mutating func remove(_ id: UUID) -> MenuNode? {
        guard let loc = location(of: id) else { return nil }
        if let p = loc.parent, let pi = items.firstIndex(where: { $0.id == p }) {
            return items[pi].children.remove(at: loc.index)
        }
        return items.remove(at: loc.index)
    }

    mutating func insert(_ node: MenuNode, parent: UUID?, at index: Int) {
        if let parent {
            guard node.kind != .group, let pi = items.firstIndex(where: { $0.id == parent }) else { return }
            let i = max(0, min(index, items[pi].children.count))
            items[pi].children.insert(node, at: i)
        } else {
            items.insert(node, at: max(0, min(index, items.count)))
        }
    }

    /// `index`, taşımadan önceki dizine göre hedef konumdur (NSOutlineView bırakma dizini gibi).
    mutating func move(_ id: UUID, toParent parent: UUID?, index: Int) {
        guard let node = node(id), let loc = location(of: id) else { return }
        if parent == id { return }
        if let parent {
            // Gruplar iç içe olamaz; hedef de bir grup olmalı.
            guard node.kind != .group, self.node(parent)?.kind == .group else { return }
        }
        var i = index
        if loc.parent == parent && loc.index < index { i -= 1 }
        var c = self
        c.remove(id)
        c.insert(node, parent: parent, at: i)
        self = c
    }

    /// Bir yukarı/aşağı taşır. Grubun ilk/son öğesi ise gruptan çıkarıp grubun önüne/arkasına koyar.
    mutating func shift(_ id: UUID, by delta: Int) {
        guard let loc = location(of: id) else { return }
        let siblings = children(of: loc.parent)
        let target = loc.index + delta
        if siblings.indices.contains(target) {
            move(id, toParent: loc.parent, index: delta > 0 ? target + 1 : target)
        } else if let p = loc.parent, let ploc = location(of: p) {
            move(id, toParent: nil, index: delta > 0 ? ploc.index + 1 : ploc.index)
        }
    }
}
