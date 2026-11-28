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
        guard action == .pasteHere, NSPasteboard.general.types?.contains(Self.cutMarker) == true else { return action.title }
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
        if let t = action.template {
            guard let dir = targetDirectory else { noTarget(); return }
            createDocument(t, in: dir)
            return
        }

        switch action {
        case .newFromClipboard:
            guard let dir = targetDirectory else { noTarget(); return }
            createFromClipboard(in: dir)
        case .copyPath:
            copyToPasteboard(copyTargets.map(\.path).joined(separator: "\n"))
        case .copyName:
            copyToPasteboard(copyTargets.map(\.lastPathComponent).joined(separator: "\n"))
        case .copyQuotedPath:
            copyToPasteboard(copyTargets.map { FileUtil.shellQuote($0.path) }.joined(separator: " "))
        case .copyFileURL:
            copyToPasteboard(copyTargets.map(\.absoluteString).joined(separator: "\n"))
        case .copySHA256:
            copySHA256()
        case .makeSymlink:
            makeSymlinks()
        case .makeExecutable:
            makeExecutable()
        case .cut:
            cutSelection()
        case .pasteHere:
            guard let dir = targetDirectory else { noTarget(); return }
            paste(into: dir)
        default:
            // Uygulama ve şablon eylemleri yukarıda ele alındı.
            NSLog("TheRightMac: işlenmeyen eylem: \(action.rawValue)")
        }
    }

    // MARK: Uygulamada aç

    private func openInApp(_ action: MenuAction) {
        guard let app = appURL(for: action) else { NSSound.beep(); return }
        switch action {
        case .terminal, .iterm:
            guard let dir = targetDirectory else { noTarget(); return }
            openWith(app: app, urls: [dir])
        case .textEdit:
            // Metin Düzenleyici klasör açamaz; yalnızca seçili normal dosyalar.
            let files = selection.filter(isRegularFile)
            guard !files.isEmpty else { noTarget(); return }
            openWith(app: app, urls: files)
        default:
            // Kod düzenleyicileri: seçim varsa onu, yoksa klasörü aç.
            let sel = selection
            let urls = sel.isEmpty ? [targetDirectory].compactMap { $0 } : sel
            guard !urls.isEmpty else { noTarget(); return }
            openWith(app: app, urls: urls)
        }
    }

    private func openWith(app: URL, urls: [URL]) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: config) { _, error in
            if let error { NSLog("TheRightMac: açılamadı: \(error)") }
        }
    }

    // MARK: Yeni belge

    private func createDocument(_ t: DocTemplate, in dir: URL) {
        var data = Data(t.content.utf8)
        if let res = t.resource {
            guard let src = Bundle.main.url(forResource: res, withExtension: t.ext),
                  let d = try? Data(contentsOf: src) else {
                NSLog("TheRightMac: şablon bulunamadı: \(res).\(t.ext)")
                NSSound.beep()
                return
            }
            data = d
        }
        let base = t.ext.isEmpty ? Loc.s("Adsız", "Untitled") : Loc.s("Adsız Belge", "Untitled Document")
        writeNewFile(data, base: base, ext: t.ext, in: dir, executable: t.executable, fixedName: t.fixedName)
    }

    /// Panodaki görseli .png, metni .txt olarak kaydeder (bkz. `ClipboardKind`).
    private func createFromClipboard(in dir: URL) {
        let pb = NSPasteboard.general
        let base = Loc.s("Pano", "Clipboard")
        switch ClipboardKind.current() {
        case .image:
            if let image = pb.readObjects(forClasses: [NSImage.self], options: nil)?.first as? NSImage,
               let tiff = image.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                writeNewFile(png, base: base, ext: "png", in: dir)
                return
            }
        case .text:
            if let text = pb.string(forType: .string) {
                writeNewFile(Data(text.utf8), base: base, ext: "txt", in: dir)
                return
            }
        case nil:
            break
        }
        NSLog("TheRightMac: panoda kaydedilecek görsel ya da metin yok")
        NSSound.beep()
    }

    /// Yeni dosyayı yazar ve Finder'da gösterir. Var olan bir dosyanın üzerine asla yazmaz.
    /// `fixedName` verilirse ad numaralandırılmaz; dosya zaten varsa yalnızca gösterilir.
    private func writeNewFile(_ data: Data, base: String, ext: String, in dir: URL,
                              executable: Bool = false, fixedName: String? = nil) {
        func name(_ n: Int) -> String {
            if let fixedName { return fixedName }
            let stem = n == 1 ? base : "\(base) \(n)"
            return ext.isEmpty ? stem : "\(stem).\(ext)"
        }
        // .withoutOverwriting ile yaz, ad o arada alınmışsa bir sonraki numarayı dene
        // (kontrol ile yazma arasındaki yarışı önler).
        var n = 1
        while true {
            let url = dir.appendingPathComponent(name(n))
            if FileUtil.exists(url) {
                if fixedName != nil { reveal(url, in: dir); return }
                n += 1
                continue
            }
            do {
                try data.write(to: url, options: .withoutOverwriting)
            } catch CocoaError.fileWriteFileExists {
                if fixedName != nil { reveal(url, in: dir); return }
                n += 1
                continue
            } catch {
                NSLog("TheRightMac: dosya oluşturulamadı: \(url.path): \(error)")
                NSSound.beep()
                return
            }
            if executable {
                do {
                    try FileManager.default.setAttributes([.posixPermissions: NSNumber(value: 0o755)],
                                                          ofItemAtPath: url.path)
                } catch {
                    NSLog("TheRightMac: çalıştırma izni verilemedi: \(url.path): \(error)")
                }
            }
            reveal(url, in: dir)
            return
        }
    }

    // MARK: Kes / Yapıştır

    /// "Kes" işareti: panoda dosya URL'lerinin yanında bu tür varsa Yapıştır taşır, yoksa kopyalar.
    private static let cutMarker = NSPasteboard.PasteboardType("local.therightmac.cut")

    /// Seçili öğeleri panoya dosya olarak koyar ve taşınacak diye işaretler.
    /// (Finder'da ⌘V bunları kopyalar, ⌥⌘V taşır; bizim Buraya Yapıştır taşır.)
    private func cutSelection() {
        let urls = selection
        guard !urls.isEmpty else { noTarget(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.writeObjects(urls as [NSURL])
        pb.addTypes([Self.cutMarker], owner: nil)
        pb.setString("1", forType: Self.cutMarker)
    }

    /// Panodaki dosyaları klasöre taşır (Kes ile işaretliyse) ya da kopyalar.
    /// Hedefte aynı ad varsa "ad 2", "ad 3"… olarak adlandırır; hiçbir şeyin üzerine yazmaz.
    private func paste(into dir: URL) {
        let pb = NSPasteboard.general
        let isCut = pb.types?.contains(Self.cutMarker) == true
        guard let urls = pb.readObjects(forClasses: [NSURL.self],
                                        options: [.urlReadingFileURLsOnly: true]) as? [URL], !urls.isEmpty else {
            noTarget(); return
        }
        let fm = FileManager.default
        let destDir = dir.standardizedFileURL
        var done: [URL] = []
        var failed = false
        for src in urls {
            let srcStd = src.standardizedFileURL
            // Aynı klasöre taşımak bir şey yapmaz; klasörü kendi içine taşımak/kopyalamak hatadır.
            if isCut && srcStd.deletingLastPathComponent().path == destDir.path { continue }
            if destDir.path == srcStd.path || destDir.path.hasPrefix(srcStd.path + "/") {
                NSLog("TheRightMac: klasör kendi içine taşınamaz/kopyalanamaz: \(src.path)")
                failed = true
                continue
            }
            let dest = uniqueDestination(for: src.lastPathComponent, in: dir)
            do {
                if isCut { try fm.moveItem(at: src, to: dest) } else { try fm.copyItem(at: src, to: dest) }
                done.append(dest)
            } catch {
                NSLog("TheRightMac: \(isCut ? "taşınamadı" : "kopyalanamadı"): \(src.path): \(error)")
                failed = true
            }
        }
        // Taşınan dosyaların eski yolları artık geçersiz; ikinci kez yapıştırılmasın.
        if isCut && !done.isEmpty { pb.clearContents() }
        if failed { NSSound.beep() }
        if !done.isEmpty && !isDesktop(dir) {
            NSWorkspace.shared.activateFileViewerSelecting(done)
        }
    }

    /// Klasörde kullanılmayan bir ad: "rapor.pdf", "rapor 2.pdf", "rapor 3.pdf"…
    private func uniqueDestination(for name: String, in dir: URL) -> URL {
        let first = dir.appendingPathComponent(name)
        guard FileUtil.exists(first) else { return first }
        let ext = (name as NSString).pathExtension
        let stem = ext.isEmpty ? name : (name as NSString).deletingPathExtension
        var n = 2
        while true {
            let candidate = dir.appendingPathComponent(ext.isEmpty ? "\(stem) \(n)" : "\(stem) \(n).\(ext)")
            if !FileUtil.exists(candidate) { return candidate }
            n += 1
        }
    }

    /// Öğeyi Finder'da seç (Enter ile hemen yeniden adlandırılabilir).
    /// Masaüstünde bunu yapmıyoruz; yoksa Finder dosyayı göstermek için yeni pencere açıyor.
    private func reveal(_ url: URL, in dir: URL) {
        if !isDesktop(dir) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    // MARK: Kopyala

    private func copyToPasteboard(_ string: String) {
        guard !string.isEmpty else { noTarget(); return }
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(string, forType: .string)
    }

    /// Seçili dosyaların SHA-256 özetini arka planda hesaplar. Tek dosyada yalnızca özet,
    /// birden çok dosyada shasum biçiminde "<özet>  <ad>" satırları.
    private func copySHA256() {
        let files = selection.filter(isRegularFile)
        guard !files.isEmpty else { noTarget(); return }
        // Büyük dosyalar sürebilir; bu arada kullanıcı başka bir şey kopyaladıysa onu ezme.
        let startCount = NSPasteboard.general.changeCount
        DispatchQueue.global(qos: .userInitiated).async {
            var lines: [String] = []
            for url in files {
                do {
                    let hash = try FileUtil.sha256Hex(of: url)
                    lines.append(files.count == 1 ? hash : "\(hash)  \(url.lastPathComponent)")
                } catch {
                    NSLog("TheRightMac: SHA-256 hesaplanamadı: \(url.path): \(error)")
                    DispatchQueue.main.async { NSSound.beep() }
                    return
                }
            }
            let result = lines.joined(separator: "\n")
            DispatchQueue.main.async {
                let pb = NSPasteboard.general
                guard pb.changeCount == startCount else {
                    NSLog("TheRightMac: SHA-256 hazır ama pano bu arada değişti; üzerine yazılmadı")
                    NSSound.beep()
                    return
                }
                pb.clearContents()
                pb.setString(result, forType: .string)
                // Hesaplama bitti: kısa bir ses ver (büyük dosyalarda ne zaman hazır olduğu belli olsun).
                NSSound(named: "Tink")?.play()
            }
        }
    }

    // MARK: Dosya işlemleri

    /// Her seçili öğe için aynı klasörde "<ad> bağlantısı" adlı sembolik bağ oluşturur.
    private func makeSymlinks() {
        let sel = selection
        guard !sel.isEmpty else { noTarget(); return }
        let fm = FileManager.default
        let suffix = Loc.s("bağlantısı", "link")
        var created: [URL] = []
        var failed = false
        for item in sel {
            let dir = item.deletingLastPathComponent()
            let base = "\(item.lastPathComponent) \(suffix)"
            var n = 1
            while true {
                let link = dir.appendingPathComponent(n == 1 ? base : "\(base) \(n)")
                if FileUtil.exists(link) { n += 1; continue }
                do {
                    // Bağ öğenin yanında olduğundan göreli hedef yeter; klasör taşınsa da bağ bozulmaz.
                    try fm.createSymbolicLink(atPath: link.path, withDestinationPath: item.lastPathComponent)
                    created.append(link)
                } catch CocoaError.fileWriteFileExists {
                    n += 1
                    continue
                } catch {
                    NSLog("TheRightMac: sembolik bağ oluşturulamadı: \(link.path): \(error)")
                    failed = true
                }
                break
            }
        }
        if failed { NSSound.beep() }
        if let first = created.first {
            reveal(first, in: first.deletingLastPathComponent())
        }
    }

    /// Seçili normal dosyalara çalıştırma izni ekler (chmod +x).
    private func makeExecutable() {
        let files = selection.filter(isRegularFile)
        guard !files.isEmpty else { noTarget(); return }
        let fm = FileManager.default
        var failed = false
        for url in files {
            // attributesOfItem bağları izlemez; bağın hedefinin iznini değiştirmek için çözülmüş yolu kullan.
            let path = url.resolvingSymlinksInPath().path
            do {
                let attrs = try fm.attributesOfItem(atPath: path)
                let perms = (attrs[.posixPermissions] as? NSNumber)?.uint16Value ?? 0o644
                try fm.setAttributes([.posixPermissions: NSNumber(value: perms | 0o111)], ofItemAtPath: path)
            } catch {
                NSLog("TheRightMac: çalıştırma izni verilemedi: \(path): \(error)")
                failed = true
            }
        }
        if failed { NSSound.beep() }
    }

    // MARK: - Yardımcılar

    private func noTarget() {
        NSLog("TheRightMac: hedef klasör bulunamadı")
        NSSound.beep()
    }

    /// Sandbox içinde NSHomeDirectory() kapsayıcı klasörünü döndürür; gerçek ev klasörünü passwd'den alıyoruz.
    /// iCloud "Masaüstü ve Belgeler" açıksa Finder masaüstünü iCloud Drive içindeki yoluyla da bildirebilir.
    private func isDesktop(_ dir: URL) -> Bool {
        guard let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir else { return false }
        let homeURL = URL(fileURLWithPath: String(cString: home))
        let candidates = [
            homeURL.appendingPathComponent("Desktop"),
            homeURL.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Desktop"),
        ]
        func norm(_ u: URL) -> String { u.resolvingSymlinksInPath().standardizedFileURL.path.lowercased() }
        let target = norm(dir)
        if candidates.contains(where: { norm($0) == target }) { return true }
        // Yol farklı yazılmış olsa bile aynı klasörse (ör. bağlantı) dosya kimliği eşleşir.
        guard let id = try? dir.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
        else { return false }
        return candidates.contains { c in
            guard let cid = try? c.resourceValues(forKeys: [.fileResourceIdentifierKey]).fileResourceIdentifier
            else { return false }
            return cid.isEqual(id)
        }
    }

    private func isDirectory(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
    }

    private func isPackage(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isPackageKey]).isPackage) ?? false
    }

    /// Normal dosya mı (klasör ve paket değil). Sembolik bağlar hedeflerine göre değerlendirilir.
    private func isRegularFile(_ url: URL) -> Bool {
        (try? url.resolvingSymlinksInPath().resourceValues(forKeys: [.isRegularFileKey]).isRegularFile) ?? false
    }
}

// BEGIN FileUtil
/// Arayüzden bağımsız dosya yardımcıları (ayrı bir betikle de denetlenebilsin diye ayrı tutuldu).
enum FileUtil {
    /// zsh/bash'e yapıştırılabilir tek tırnaklı yol: ' karakteri '\'' olarak kaçırılır.
    static func shellQuote(_ s: String) -> String {
        "'" + s.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    /// Dosyanın SHA-256 özeti, küçük harfli onaltılık. Dosya 1 MB'lık parçalar halinde okunur.
    static func sha256Hex(of url: URL) throws -> String {
        let handle = try FileHandle(forReadingFrom: url)
        defer { try? handle.close() }
        var hasher = SHA256()
        while true {
            let chunk: Data? = try autoreleasepool { try handle.read(upToCount: 1 << 20) }
            guard let chunk, !chunk.isEmpty else { break }
            hasher.update(data: chunk)
        }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    /// Yolda bir öğe var mı; bağları izlemez (kırık bir sembolik bağ da "var" sayılır).
    static func exists(_ url: URL) -> Bool {
        var st = stat()
        return lstat(url.path, &st) == 0
    }
}
// END FileUtil

/// Panoda ne kaydedilebilir. Yalnızca türlere bakar (içeriği okumaz).
/// - Finder'da kopyalanmış bir dosya varsa (dosya URL'si ve simgesi) hiçbir şey kaydetmeyiz.
/// - Görsel yalnızca panonun ilk (asıl) türü görselse seçilir; Excel/Numbers hücreleri gibi
///   metnin yanında resim de koyan kaynaklarda metin tercih edilir.
enum ClipboardKind {
    case image, text

    static func current() -> ClipboardKind? {
        let types = NSPasteboard.general.types ?? []
        if types.contains(.fileURL) { return nil }
        let imageTypes: Set<NSPasteboard.PasteboardType> = [.png, .tiff, .init("public.jpeg"), .init("public.heic")]
        if let first = types.first, imageTypes.contains(first) { return .image }
        if types.contains(.string) { return .text }
        if types.contains(where: imageTypes.contains) { return .image }
        return nil
    }
}
