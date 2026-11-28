import AppKit

/// Uygulama Uygulamalar klasöründe değilse taşımayı önerir.
///
/// Başka yerden (İndirilenler, takılı DMG, macOS'un geçici "translocation" konumu) çalışınca:
/// - Finder uzantısı o konumdan da kaydolur; Uygulamalar'a taşınınca menü öğeleri iki kez görünür,
/// - Sparkle salt okunur konumdaki uygulamayı güncelleyemez.
///
/// Uygulama sandbox'lı olduğu için kendini sessizce taşıyamaz: kullanıcı Uygulamalar klasörünü
/// bir kez açma panelinde seçer (bu, o klasöre yazma izni verir), uygulama kendini oraya kopyalar
/// ve yeni kopyayı açıp kapanır.
enum InstallLocation {
    /// /Applications ya da ~/Applications altında mı (sembolik bağlar çözülerek).
    static var isInApplications: Bool {
        let path = Bundle.main.bundleURL.resolvingSymlinksInPath().path
        var roots = ["/Applications/"]
        if let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir {
            roots.append(String(cString: home) + "/Applications/")
        }
        return roots.contains { path.hasPrefix($0) }
    }

    static func offerMoveIfNeeded() {
        // App Store kurulumu zaten Uygulamalar'a yapılır; kendini taşıyan kod orada olmamalı.
        #if DEBUG || APPSTORE
        return
        #else
        guard !isInApplications else { return }
        // Uygulama modeli henüz yüklenmemiş olabilir; uyarı doğru dilde çıksın.
        Loc.language = MenuConfigStore.load().language

        NSApp.activate(ignoringOtherApps: true)
        let alert = NSAlert()
        alert.messageText = Loc.s("TheRightMac'i Uygulamalar klasörüne taşıyın",
                                  "Move TheRightMac to the Applications folder")
        alert.informativeText = Loc.s(
            "Finder menüsünün düzgün çalışması ve güncellemelerin kurulabilmesi için uygulama Uygulamalar klasöründe olmalı.",
            "TheRightMac needs to be in the Applications folder for the Finder menu to work properly and for updates to install.")
        alert.addButton(withTitle: Loc.s("Uygulamalar'a Taşı…", "Move to Applications…"))
        alert.addButton(withTitle: Loc.s("Şimdi Değil", "Not Now"))
        guard alert.runModal() == .alertFirstButtonReturn else { return }
        moveToApplications()
        #endif
    }

    private static func moveToApplications() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.allowsMultipleSelection = false
        panel.canCreateDirectories = false
        panel.prompt = Loc.s("Buraya Taşı", "Move Here")
        panel.message = Loc.s("Uygulamalar klasörünü seçip Buraya Taşı'ya tıklayın.",
                              "Select the Applications folder and click Move Here.")
        guard panel.runModal() == .OK, let dir = panel.url else { return }
        guard dir.lastPathComponent == "Applications" else {
            showError(Loc.s("Lütfen Uygulamalar klasörünü seçin.", "Please choose the Applications folder."))
            return
        }

        let scoped = dir.startAccessingSecurityScopedResource()
        defer { if scoped { dir.stopAccessingSecurityScopedResource() } }

        let fm = FileManager.default
        let dest = dir.appendingPathComponent(Bundle.main.bundleURL.lastPathComponent)
        do {
            // Eski bir kopya varsa silmek yerine Çöp Sepeti'ne at (geri alınabilir).
            if fm.fileExists(atPath: dest.path) {
                try fm.trashItem(at: dest, resultingItemURL: nil)
            }
            try fm.copyItem(at: Bundle.main.bundleURL, to: dest)
        } catch {
            NSLog("TheRightMac: Uygulamalar'a taşınamadı: \(error)")
            showError(error.localizedDescription)
            return
        }

        // Yeni kopyayı aç, bu kopyayı kapat.
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.createsNewApplicationInstance = true
        NSWorkspace.shared.openApplication(at: dest, configuration: cfg) { _, error in
            DispatchQueue.main.async {
                if let error {
                    NSLog("TheRightMac: taşınan kopya açılamadı: \(error)")
                    showError(error.localizedDescription)
                } else {
                    NSApp.terminate(nil)
                }
            }
        }
    }

    private static func showError(_ text: String) {
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.messageText = Loc.s("Taşınamadı", "Couldn't move the app")
        alert.informativeText = text
        alert.runModal()
    }
}

/// Açılışta konum denetimini yapmak için.
final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // Pencereler açıldıktan sonra sor.
        DispatchQueue.main.async { InstallLocation.offerMoveIfNeeded() }
    }
}
