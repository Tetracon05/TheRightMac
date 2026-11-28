import Foundation

/// Menü ağacındaki bir düğüm: yerleşik eylem, kullanıcı grubu (alt menü) ya da ayırıcı.
struct MenuNode: Codable, Hashable, Identifiable {
    enum Kind: String, Codable { case action, group, separator }

    var id = UUID()
    var kind: Kind
    /// `kind == .action` iken eylemin ham değeri. Bilinmeyen değerler `normalized()` ile atılır.
    var actionID: String? = nil
    /// Grup başlığı (eylemlerde kullanılmaz).
    var title: String = ""
    /// Yerleşik grup başlığı anahtarı (ör. "newDocument"). `title` boşsa başlık seçili dilde bundan üretilir.
    var titleKey: String? = nil
    /// Grup simgesi (SF Symbol adı).
    var symbol: String = "folder"
    var visible: Bool = true
    /// Yalnızca gruplarda; gruplar iç içe olamaz.
    var children: [MenuNode] = []

    var action: MenuAction? { actionID.flatMap(MenuAction.init(rawValue:)) }

    init(id: UUID = UUID(), kind: Kind, actionID: String? = nil, title: String = "", titleKey: String? = nil,
         symbol: String = "folder", visible: Bool = true, children: [MenuNode] = []) {
        self.id = id; self.kind = kind; self.actionID = actionID; self.title = title; self.titleKey = titleKey
        self.symbol = symbol; self.visible = visible; self.children = children
    }

    private enum CodingKeys: String, CodingKey { case id, kind, actionID, title, titleKey, symbol, visible, children }

    /// Hoşgörülü çözümleme: eksik alanlar varsayılanı alır. Bilinmeyen bir `kind` (ör. daha yeni bir sürümden)
    /// kimliksiz eylem olarak okunur ve `normalized()` onu atar; böylece tek bir düğüm yüzünden tüm ayarlar kaybolmaz.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decodeIfPresent(UUID.self, forKey: .id)) ?? UUID()
        let rawKind = (try? c.decodeIfPresent(String.self, forKey: .kind)) ?? ""
        if let k = Kind(rawValue: rawKind) {
            kind = k
            actionID = try? c.decodeIfPresent(String.self, forKey: .actionID)
        } else {
            kind = .action
            actionID = nil
        }
        title = (try? c.decodeIfPresent(String.self, forKey: .title)) ?? ""
        titleKey = try? c.decodeIfPresent(String.self, forKey: .titleKey)
        symbol = (try? c.decodeIfPresent(String.self, forKey: .symbol)) ?? "folder"
        visible = (try? c.decodeIfPresent(Bool.self, forKey: .visible)) ?? true
        children = (try? c.decodeIfPresent([MenuNode].self, forKey: .children)) ?? []
    }

    static func action(_ a: MenuAction, visible: Bool = true) -> MenuNode {
        MenuNode(kind: .action, actionID: a.rawValue, visible: visible)
    }
    static func group(_ title: String, symbol: String = "folder", _ children: [MenuNode]) -> MenuNode {
        MenuNode(kind: .group, title: title, symbol: symbol, children: children)
    }
    /// Başlığı seçili dile göre değişen yerleşik grup.
    static func builtinGroup(_ key: String, symbol: String, _ children: [MenuNode]) -> MenuNode {
        MenuNode(kind: .group, titleKey: key, symbol: symbol, children: children)
    }

    /// Yerleşik grup başlıkları.
    static func builtinTitle(_ key: String?) -> String? {
        switch key {
        case "newDocument": return Loc.s("Yeni Belge", "New Document")
        case "newGroup": return Loc.s("Yeni Grup", "New Group")
        default: return nil
        }
    }
    static func separator() -> MenuNode { MenuNode(kind: .separator) }

    var displayTitle: String {
        switch kind {
        case .action: return action?.title ?? "?"
        case .group:
            if !title.isEmpty { return title }
            return MenuNode.builtinTitle(titleKey) ?? Loc.s("Adsız Grup", "Untitled Group")
        case .separator: return Loc.s("Ayırıcı", "Separator")
        }
    }

    var displaySymbol: String {
        switch kind {
        case .action: return action?.symbol ?? "questionmark"
        case .group: return symbol
        case .separator: return "minus"
        }
    }
}

struct MenuConfig: Codable, Equatable {
    var version = 1
    var showIcons = true
    var language: AppLanguage = .system
    var items: [MenuNode]

    init(version: Int = 1, showIcons: Bool = true, language: AppLanguage = .system, items: [MenuNode]) {
        self.version = version; self.showIcons = showIcons; self.language = language; self.items = items
    }

    private enum CodingKeys: String, CodingKey { case version, showIcons, language, items }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = (try? c.decodeIfPresent(Int.self, forKey: .version)) ?? 1
        showIcons = (try? c.decodeIfPresent(Bool.self, forKey: .showIcons)) ?? true
        language = (try? c.decodeIfPresent(AppLanguage.self, forKey: .language)) ?? .system
        // `items` okunamıyorsa bu gerçek bir bozulmadır; hata yukarı çıksın ki dosya yedeklensin.
        items = try c.decode([MenuNode].self, forKey: .items)
    }

    /// Varsayılan menü. Sonradan eklenen eylemler burada yoktur; kullanıcı Ayarlar ▸ Ekle ile ekler.
    /// 2: Kes / Buraya Yapıştır varsayılan menüye eklendi.
    static let currentVersion = 2

    static var `default`: MenuConfig {
        MenuConfig(items: [
            .action(.terminal),
            .action(.vscode),
            .builtinGroup("newDocument", symbol: "doc.badge.plus", [
                .action(.newDocx), .action(.newXlsx), .action(.newPptx),
                .action(.newTxt), .action(.newMd), .action(.newRtf), .action(.newEmpty),
            ]),
            .action(.copyPath),
            .action(.cut),
            .action(.pasteHere),
        ]).with(version: MenuConfig.currentVersion)
    }

    /// Bozuk ya da eski ayarları onarır: bilinmeyen/yinelenen eylemleri atar, iç içe grupları düzleştirir.
    /// Menüde olmayan eylemler eklenmez; ayarlar penceresindeki "Ekle" menüsünde sunulur.
    func normalized() -> MenuConfig {
        var seen = Set<MenuAction>()
        var seenIDs = Set<UUID>()

        func clean(_ nodes: [MenuNode], depth: Int) -> [MenuNode] {
            var out: [MenuNode] = []
            for var n in nodes {
                if seenIDs.contains(n.id) { n.id = UUID() }
                seenIDs.insert(n.id)
                switch n.kind {
                case .action:
                    guard let a = n.action, !seen.contains(a) else { continue }
                    seen.insert(a)
                    n.children = []
                    out.append(n)
                case .separator:
                    n.children = []
                    out.append(n)
                case .group:
                    // 1.0'da varsayılan grup sabit Türkçe başlıkla kaydediliyordu; dile göre değişen anahtara çevir.
                    if n.titleKey == nil, n.title == "Yeni Belge" || n.title == "New Document" {
                        n.title = ""
                        n.titleKey = "newDocument"
                    }
                    if depth > 0 {
                        // İç içe grup: içindekileri bu seviyeye al.
                        out.append(contentsOf: clean(n.children, depth: depth))
                    } else {
                        n.children = clean(n.children, depth: depth + 1)
                        out.append(n)
                    }
                }
            }
            return out
        }

        var c = self
        c.items = clean(items, depth: 0)
        // Sürüm 1 ayarları: Kes / Buraya Yapıştır yeni varsayılanlar olduğundan bir kez menünün sonuna ekle.
        if c.version < 2 {
            for a in [MenuAction.cut, .pasteHere] where !seen.contains(a) {
                c.items.append(.action(a))
            }
            c.version = 2
        }
        return c
    }

    func with(version: Int) -> MenuConfig { var c = self; c.version = version; return c }

    /// Menü ağacında henüz bulunmayan, "Ekle" ile eklenebilecek eylemler.
    var availableActions: [MenuAction] {
        var present = Set<MenuAction>()
        for n in items {
            if let a = n.action { present.insert(a) }
            for c in n.children { if let a = c.action { present.insert(a) } }
        }
        return MenuAction.allCases.filter { !present.contains($0) }
    }
}

/// Ayarlar, uygulama ile uzantının ortak App Group klasöründe JSON olarak tutulur.
/// Uzantı menüyü her açılışta dosyayı yeniden okur; bu yüzden değişiklikler anında yansır.
enum MenuConfigStore {
    /// Info.plist'teki `TRMAppGroup` (derlemede `$(DEVELOPMENT_TEAM).local.therightmac` olur).
    static var groupID: String? { Bundle.main.object(forInfoDictionaryKey: "TRMAppGroup") as? String }

    static var fileURL: URL? {
        guard let id = groupID,
              let dir = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) else { return nil }
        return dir.appendingPathComponent("menu.json")
    }

    static func load() -> MenuConfig {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return .default }
        do {
            return try JSONDecoder().decode(MenuConfig.self, from: data).normalized()
        } catch {
            // Okunamayan dosyayı sonraki kayıt ezmeden önce yedekle.
            let backup = url.deletingPathExtension().appendingPathExtension("bozuk.json")
            try? FileManager.default.removeItem(at: backup)
            try? FileManager.default.copyItem(at: url, to: backup)
            NSLog("TheRightMac: ayarlar okunamadı, varsayılan kullanılıyor (yedek: \(backup.lastPathComponent)): \(error)")
            return .default
        }
    }

    @discardableResult
    static func save(_ config: MenuConfig) -> Bool {
        guard let url = fileURL else {
            NSLog("TheRightMac: App Group klasörü yok, ayarlar kaydedilemedi")
            return false
        }
        do {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            let enc = JSONEncoder()
            enc.outputFormatting = [.prettyPrinted, .sortedKeys]
            try enc.encode(config).write(to: url, options: .atomic)
            return true
        } catch {
            NSLog("TheRightMac: ayarlar kaydedilemedi: \(error)")
            return false
        }
    }
}
