import Cocoa
import CryptoKit
import FinderSync

class FinderSync: FIFinderSync {

    override init() {
        super.init()
        // Tüm diski izle ki menü her klasörde görünsün.
        FIFinderSyncController.default().directoryURLs = [URL(fileURLWithPath: "/")]
    }

    // MARK: - Menü

    override func menu(for menuKind: FIMenuKind) -> NSMenu {
        let menu = NSMenu(title: "")
        guard menuKind == .contextualMenuForContainer || menuKind == .contextualMenuForItems else { return menu }

        // Ayarlar her açılışta okunur; uygulamadaki değişiklikler (dil dahil) hemen yansır.
        let config = MenuConfigStore.load()
        Loc.language = config.language
        var builder = MenuBuilder(config: config,
                                  target: self,
                                  selector: #selector(handle(_:)),
                                  isAvailable: { [weak self] a in self?.isAvailable(a, menuKind: menuKind) ?? false })
        builder.titleFor = { [weak self] a in self?.title(for: a) ?? a.title }
        builder.build(into: menu)
        return menu
    }

    /// Uygulama eylemleri yalnızca uygulama yüklüyse görünür (Terminal her zaman vardır).
    /// "Panodan Dosya Oluştur" yalnızca panoda görsel ya da metin varsa (ve bir dosya kopyalanmamışsa) görünür.
    /// Kes ile işaretli dosyalar varsa yapıştırma aslında taşıma yapar; başlık da bunu söylesin.
    private func title(for action: MenuAction) -> String {
        guard action == .pasteHere, NSPasteboard.general.types?.contains(FileOps.cutMarker) == true else { return action.title }
        let count = NSPasteboard.general.pasteboardItems?.count ?? 1
        return count > 1 ? Loc.s("Öğeleri Taşı", "Move Items") : Loc.s("Öğeyi Taşı", "Move Item")
    }

    private func isAvailable(_ action: MenuAction, menuKind: FIMenuKind) -> Bool {
        if action == .terminal { return true }
        if action.appBundleID != nil { return appURL(for: action) != nil }
        if action == .newFromClipboard {
            return ClipboardKind.current() != nil
        }
        // Yalnızca panoda dosya varsa (bizim Kes'imiz ya da Finder'da ⌘C) göster.
        if action == .pasteHere {
            return NSPasteboard.general.types?.contains(.fileURL) == true
        }
        // Kes yalnızca bir öğeye sağ tıklanınca görünür; boş alana sağ tıkta (masaüstü dahil)
        // Finder önceki seçimi yine bildirebildiği için seçime değil menü türüne bakıyoruz.
        if action == .cut {
            return menuKind == .contextualMenuForItems && !selection.isEmpty
        }
        return true
    }

    private func appURL(for action: MenuAction) -> URL? { action.appURL }

    // MARK: - Hedefler

    private var selection: [URL] {
        FIFinderSyncController.default().selectedItemURLs() ?? []
    }

    /// İşlem yapılacak klasör: tek bir klasör seçiliyse o, yoksa açık olan pencerenin klasörü.
    /// Pencerenin gerçek bir klasörü yoksa (Son Kullanılanlar, arama sonuçları, etiketler)
    /// seçili ilk öğenin bulunduğu klasör kullanılır.
    private var targetDirectory: URL? {
        let sel = selection
        if sel.count == 1, isDirectory(sel[0]), !isPackage(sel[0]) { return sel[0] }
        if let target = FIFinderSyncController.default().targetedURL(), isDirectory(target) { return target }
        return sel.first?.deletingLastPathComponent()
    }

    /// Kopyalama eylemlerinin hedefi: seçili öğeler, seçim yoksa açık olan klasör.
    private var copyTargets: [URL] {
        let sel = selection
        return sel.isEmpty ? [FIFinderSyncController.default().targetedURL()].compactMap { $0 } : sel
    }

    // MARK: - Eylemler

    @objc func handle(_ sender: NSMenuItem) {
        guard let action = MenuAction(tag: sender.tag) else { return }
        // Menü açıldıktan sonra uzantı yeniden başlatılmış olabilir; şablon metinleri doğru dilde olsun.
        Loc.language = MenuConfigStore.load().language

        if action.appBundleID != nil {
            openInApp(action)
            return
        }
        if action.template != nil {
            guard let dir = targetDirectory else { noTarget(); return }
            run(FileRequest(action: action, directory: dir))
            return
        }

        switch action {
        case .newFromClipboard:
            guard let dir = targetDirectory else { noTarget(); return }
            run(FileRequest(action: action, directory: dir))
        case .copyPath:
            copyToPasteboard(copyTargets.map(\.path).joined(separator: "\n"))
        case .copyName:
            copyToPasteboard(copyTargets.map(\.lastPathComponent).joined(separator: "\n"))
        case .copyQuotedPath:
            copyToPasteboard(copyTargets.map { FileUtil.shellQuote($0.path) }.joined(separator: " "))
        case .copyFileURL:
            copyToPasteboard(copyTargets.map(\.absoluteString).joined(separator: "\n"))
        case .copySHA256, .makeSymlink, .makeExecutable:
            let sel = selection
            guard !sel.isEmpty else { noTarget(); return }
            run(FileRequest(action: action, directory: nil, items: sel))
        case .cut:
            cutSelection()
        case .pasteHere:
            guard let dir = targetDirectory else { noTarget(); return }
            let pb = NSPasteboard.general
            let isCut = pb.types?.contains(FileOps.cutMarker) == true
            guard let urls = pb.readObjects(forClasses: [NSURL.self],
                                            options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else {
                noTarget(); return
            }
            run(FileRequest(action: action, directory: dir, items: urls, isCut: isCut))
        default:
            // Uygulama ve şablon eylemleri yukarıda ele alındı.
            NSLog("TheRightMac: işlenmeyen eylem: \(action.rawValue)")
        }
    }

    /// Dosyalara dokunan işi yürütür. App Store sürümünde uzantının dosya erişimi olmadığından
    /// iş, klasör iznini tutan yardımcı uygulamaya gönderilir (bkz. HelperClient).
    private func run(_ request: FileRequest) {
        #if APPSTORE
        HelperClient.send(request)
        #else
        request.perform()
        #endif
    }

    // MARK: Uygulamada aç

    private func openInApp(_ action: MenuAction) {
        guard appURL(for: action) != nil else { NSSound.beep(); return }
        let urls: [URL]
        switch action {
        case .terminal, .iterm:
            urls = [targetDirectory].compactMap { $0 }
        case .textEdit:
            // Metin Düzenleyici klasör açamaz; yalnızca seçili normal dosyalar.
            urls = selection.filter(FileOps.isRegularFile)
        default:
            // Kod düzenleyicileri: seçim varsa onu, yoksa klasörü aç.
            let sel = selection
            urls = sel.isEmpty ? [targetDirectory].compactMap { $0 } : sel
        }
        guard !urls.isEmpty else { noTarget(); return }
        run(FileRequest(action: action, directory: nil, items: urls))
    }

    // MARK: Kopyala / Kes

    private func copyToPasteboard(_ string: String) {
        guard !string.isEmpty else { noTarget(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
    }

    /// Seçili öğeleri panoya dosya olarak koyar ve taşınacak diye işaretler.
    /// (Finder'da ⌘V bunları kopyalar, ⌥⌘V taşır; bizim Buraya Yapıştır taşır.)
    private func cutSelection() {
        let urls = selection
        guard !urls.isEmpty else { noTarget(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        pb.addTypes([FileOps.cutMarker], owner: nil)
        pb.setString("1", forType: FileOps.cutMarker)
    }

    // MARK: - Yardımcılar

    private func noTarget() {
        FileOps.fail("hedef klasör bulunamadı")
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func isPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
    }
}
