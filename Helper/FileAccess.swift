import AppKit

/// App Store yardımcısının dosya erişimi.
///
/// App Store sürümünde tüm diske erişim istisnası yasak; Finder uzantısı da izin paneli açamaz
/// (FIFinderSync istisna fırlatıyor). Bu yüzden izni bu yardımcı ister: kullanıcı bir klasöre
/// (önerilen: ev klasörü) bir kez açma panelinde izin verir, yardımcı bunu güvenlik kapsamlı
/// yer imi olarak saklar ve sonraki isteklerde kullanır. Yer imini yalnızca onu oluşturan süreç
/// çözebildiği için izni de dosya işini de yardımcı yapar.
enum FileAccess {
    private static let bookmarksKey = "grantedFolderBookmarks"
    /// Bu süreçte erişimi başlatılmış klasörler (süreç boyunca açık tutulur; arka plandaki
    /// SHA-256 gibi işler bitene kadar erişim sürsün).
    private static var activeRoots: [URL] = []

    private static var defaults: UserDefaults {
        (MenuConfigStore.groupID.flatMap { UserDefaults(suiteName: $0) }) ?? .standard
    }

    /// İzin verilmiş klasörlerin yolları (ayarlar penceresinde göstermek için).
    static var grantedPaths: [String] { activeRootsAfterLoading().map(\.path) }

    static func revokeAll() {
        defaults.removeObject(forKey: bookmarksKey)
        activeRoots.forEach { $0.stopAccessingSecurityScopedResource() }
        activeRoots = []
    }

    private static func activeRootsAfterLoading() -> [URL] {
        guard activeRoots.isEmpty else { return activeRoots }
        let datas = defaults.array(forKey: bookmarksKey) as? [Data] ?? []
        var fresh: [Data] = []
        for data in datas {
            var stale = false
            guard let url = try? URL(resolvingBookmarkData: data, options: .withSecurityScope,
                                     relativeTo: nil, bookmarkDataIsStale: &stale) else { continue }
            if url.startAccessingSecurityScopedResource() {
                activeRoots.append(url)
            }
            // Eskimiş yer imini yenile.
            if stale, let renewed = try? url.bookmarkData(options: .withSecurityScope,
                                                          includingResourceValuesForKeys: nil, relativeTo: nil) {
                fresh.append(renewed)
            } else {
                fresh.append(data)
            }
        }
        if fresh != datas { defaults.set(fresh, forKey: bookmarksKey) }
        return activeRoots
    }

    private static func covered(_ url: URL, by roots: [URL]) -> Bool {
        let p = url.standardizedFileURL.resolvingSymlinksInPath().path
        return roots.contains { root in
            let r = root.standardizedFileURL.resolvingSymlinksInPath().path
            return p == r || p.hasPrefix(r.hasSuffix("/") ? r : r + "/")
        }
    }

    /// Verilen yolların hepsine erişim var mı; yoksa izin ister. Erişim sağlanırsa true.
    static func ensure(_ urls: [URL]) -> Bool {
        let needed = urls.filter { !$0.path.isEmpty }
        if needed.allSatisfy({ covered($0, by: activeRootsAfterLoading()) }) { return true }
        guard requestAccess() else { return false }
        if needed.allSatisfy({ covered($0, by: activeRoots) }) { return true }
        let alert = NSAlert()
        alert.messageText = Loc.s("Bu klasör izin verilen klasörün dışında", "This folder is outside the allowed folder")
        alert.informativeText = Loc.s("Burada çalışmak için bu klasörü ya da onu içeren bir klasörü (ör. ev klasörünüz) seçin.",
                                      "To work here, choose this folder or one that contains it (e.g. your home folder).")
        alert.runModal()
        return false
    }

    /// Klasör izni paneli. Kullanıcı bir klasör seçerse yer imini saklar ve true döndürür.
    @discardableResult
    static func requestAccess() -> Bool {
        NSApp.activate(ignoringOtherApps: true)
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.directoryURL = FileOps.realHome
        panel.prompt = Loc.s("İzin Ver", "Allow")
        panel.message = Loc.s(
            "TheRightMac'in bu klasördeki dosyalarla çalışabilmesi için erişim izni verin. Her yerde çalışması için ev klasörünüzü seçin.",
            "Allow TheRightMac to work with files in this folder. Choose your home folder so it works everywhere.")
        guard panel.runModal() == .OK, let picked = panel.url else { return false }
        do {
            let data = try picked.bookmarkData(options: .withSecurityScope,
                                               includingResourceValuesForKeys: nil, relativeTo: nil)
            var all = defaults.array(forKey: bookmarksKey) as? [Data] ?? []
            all.append(data)
            defaults.set(all, forKey: bookmarksKey)
            if picked.startAccessingSecurityScopedResource() { activeRoots.append(picked) }
            return true
        } catch {
            NSLog("TheRightMac: klasör izni kaydedilemedi: \(error)")
            return false
        }
    }
}
