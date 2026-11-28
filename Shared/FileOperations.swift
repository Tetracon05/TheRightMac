import AppKit
import CryptoKit

/// Dosyalara dokunan bir eylem isteği (yeni belge, panodan dosya, yapıştır/taşı, SHA-256, sembolik bağ, chmod,
/// ya da seçili öğeleri bir uygulamada açmak: sandbox, erişemediği dosyayı başka uygulamaya da açtırmaz).
///
/// - GitHub sürümünde Finder uzantısı isteği kendisi yürütür (`perform`).
/// - App Store sürümünde uzantının dosyalara erişimi yoktur: isteği URL'ye çevirip pencere açmayan
///   yardımcı uygulamaya (TheRightMac Helper) gönderir; yardımcı gerekirse klasör izni ister ve yürütür.
struct FileRequest: Codable {
    var action: String
    var directory: String?
    var items: [String] = []
    var isCut = false
    var language: AppLanguage?

    init(action: MenuAction, directory: URL?, items: [URL] = [], isCut: Bool = false) {
        self.action = action.rawValue
        self.directory = directory?.path
        self.items = items.map(\.path)
        self.isCut = isCut
        self.language = Loc.language
    }

    var menuAction: MenuAction? { MenuAction(rawValue: action) }
    var directoryURL: URL? { directory.map { URL(fileURLWithPath: $0) } }
    var itemURLs: [URL] { items.map { URL(fileURLWithPath: $0) } }

    /// İşlemin erişmesi gereken yollar (App Store yardımcısı bunlar için izin denetler).
    var accessPaths: [URL] {
        guard let a = menuAction else { return [] }
        switch a {
        case .pasteHere:
            // Kopyada kaynağın kendisi, taşımada bulunduğu klasör de yazılabilir olmalı.
            return [directoryURL].compactMap { $0 } + itemURLs.map { isCut ? $0.deletingLastPathComponent() : $0 }
        case _ where a.appBundleID != nil:
            return itemURLs
        case .copySHA256, .makeExecutable:
            return itemURLs
        case .makeSymlink:
            return itemURLs.map { $0.deletingLastPathComponent() }
        default:
            return [directoryURL].compactMap { $0 }
        }
    }

    /// İşi yapar. Arka planda süren işler (SHA-256) bitince `completion` çağrılır.
    func perform(completion: @escaping () -> Void = {}) {
        if let language { Loc.language = language }
        guard let a = menuAction else { completion(); return }
        if a.appBundleID != nil {
            if let app = a.appURL, !items.isEmpty { FileOps.open(itemURLs, with: app) } else { FileOps.fail() }
            completion()
            return
        }
        if let t = a.template {
            if let dir = directoryURL { FileOps.createDocument(t, in: dir) } else { FileOps.fail() }
            completion()
            return
        }
        switch a {
        case .newFromClipboard:
            if let dir = directoryURL { FileOps.createFromClipboard(in: dir) } else { FileOps.fail() }
        case .pasteHere:
            if let dir = directoryURL { FileOps.paste(itemURLs, isCut: isCut, into: dir) } else { FileOps.fail() }
        case .copySHA256:
            FileOps.copySHA256(itemURLs, completion: completion)
            return
        case .makeSymlink:
            FileOps.makeSymlinks(itemURLs)
        case .makeExecutable:
            FileOps.makeExecutable(itemURLs)
        default:
            NSLog("TheRightMac: dosya isteği olmayan eylem: \(action)")
        }
        completion()
    }

    // MARK: Yardımcıya gönderme (URL)

    static let helperScheme = "therightmac-helper"

    /// `therightmac-helper://run?r=<base64url JSON>`
    var url: URL? {
        guard let json = try? JSONEncoder().encode(self) else { return nil }
        let b64 = json.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        var c = URLComponents()
        c.scheme = Self.helperScheme
        c.host = "run"
        c.queryItems = [URLQueryItem(name: "r", value: b64)]
        return c.url
    }

    init?(url: URL) {
        guard url.scheme == Self.helperScheme, url.host == "run",
              var b64 = URLComponents(url: url, resolvingAgainstBaseURL: false)?
                .queryItems?.first(where: { $0.name == "r" })?.value else { return nil }
        b64 = b64.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64),
              let r = try? JSONDecoder().decode(FileRequest.self, from: data) else { return nil }
        self = r
    }
}

/// Dosya işlemleri. Hiçbiri var olan bir dosyanın üzerine yazmaz.
enum FileOps {
    /// "Kes" işareti: panoda dosya URL'lerinin yanında bu tür varsa Yapıştır taşır, yoksa kopyalar.
    static let cutMarker = NSPasteboard.PasteboardType("local.therightmac.cut")

    static func fail(_ message: String = "hedef bulunamadı") {
        NSLog("TheRightMac: \(message)")
        NSSound.beep()
    }

    // MARK: Uygulamada aç

    static func open(_ urls: [URL], with app: URL) {
        let config = NSWorkspace.OpenConfiguration()
        config.activates = true
        NSWorkspace.shared.open(urls, withApplicationAt: app, configuration: config) { _, error in
            if let error { NSLog("TheRightMac: açılamadı: \(error)") }
        }
    }

    // MARK: Yeni belge

    /// Şablonlar (Templates/Blank.*) hem uzantının hem yardımcının paketinde bulunur.
    static func createDocument(_ t: DocTemplate, in dir: URL) {
        var data = Data(t.content.utf8)
        if let res = t.resource {
            guard let src = Bundle.main.url(forResource: res, withExtension: t.ext),
                  let d = try? Data(contentsOf: src) else {
                fail("şablon bulunamadı: \(res).\(t.ext)")
                return
            }
            data = d
        }
        let base = t.ext.isEmpty ? Loc.s("Adsız", "Untitled") : Loc.s("Adsız Belge", "Untitled Document")
        writeNewFile(data, base: base, ext: t.ext, in: dir, executable: t.executable, fixedName: t.fixedName)
    }

    /// Panodaki görseli .png, metni .txt olarak kaydeder (bkz. `ClipboardKind`).
    static func createFromClipboard(in dir: URL) {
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
        fail("panoda kaydedilecek görsel ya da metin yok")
    }

    /// Yeni dosyayı yazar ve Finder'da gösterir.
    /// `fixedName` verilirse ad numaralandırılmaz; dosya zaten varsa yalnızca gösterilir.
    static func writeNewFile(_ data: Data, base: String, ext: String, in dir: URL,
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
                fail("dosya oluşturulamadı: \(url.path): \(error)")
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

    // MARK: Yapıştır / taşı

    /// Dosyaları klasöre taşır (`isCut`) ya da kopyalar.
    /// Hedefte aynı ad varsa "ad 2", "ad 3"… olarak adlandırır; hiçbir şeyin üzerine yazmaz.
    static func paste(_ urls: [URL], isCut: Bool, into dir: URL) {
        guard !urls.isEmpty else { fail(); return }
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
        if isCut && !done.isEmpty { NSPasteboard.general.clearContents() }
        if failed { NSSound.beep() }
        if !done.isEmpty && !isDesktop(dir) {
            NSWorkspace.shared.activateFileViewerSelecting(done)
        }
    }

    /// Klasörde kullanılmayan bir ad: "rapor.pdf", "rapor 2.pdf", "rapor 3.pdf"…
    static func uniqueDestination(for name: String, in dir: URL) -> URL {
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

    // MARK: SHA-256, bağ, chmod

    /// Normal dosyaların SHA-256 özetini arka planda hesaplayıp panoya koyar.
    /// Tek dosyada yalnızca özet, birden çok dosyada shasum biçiminde "<özet>  <ad>" satırları.
    static func copySHA256(_ items: [URL], completion: @escaping () -> Void = {}) {
        let files = items.filter(isRegularFile)
        guard !files.isEmpty else { fail(); completion(); return }
        // Büyük dosyalar sürebilir; bu arada kullanıcı başka bir şey kopyaladıysa onu ezme.
        let startCount = NSPasteboard.general.changeCount
        DispatchQueue.global(qos: .userInitiated).async {
            var lines: [String] = []
            for url in files {
                do {
                    let hash = try FileUtil.sha256Hex(of: url)
                    lines.append(files.count == 1 ? hash : "\(hash)  \(url.lastPathComponent)")
                } catch {
                    DispatchQueue.main.async { fail("SHA-256 hesaplanamadı: \(url.path): \(error)"); completion() }
                    return
                }
            }
            let result = lines.joined(separator: "\n")
            DispatchQueue.main.async {
                defer { completion() }
                let pb = NSPasteboard.general
                guard pb.changeCount == startCount else {
                    fail("SHA-256 hazır ama pano bu arada değişti; üzerine yazılmadı")
                    return
                }
                pb.clearContents()
                pb.setString(result, forType: .string)
                // Hesaplama bitti: kısa bir ses ver (büyük dosyalarda ne zaman hazır olduğu belli olsun).
                NSSound(named: "Tink")?.play()
            }
        }
    }

    /// Her öğe için aynı klasörde "<ad> bağlantısı" adlı sembolik bağ oluşturur.
    static func makeSymlinks(_ items: [URL]) {
        guard !items.isEmpty else { fail(); return }
        let fm = FileManager.default
        let suffix = Loc.s("bağlantısı", "link")
        var created: [URL] = []
        var failed = false
        for item in items {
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

    /// Normal dosyalara çalıştırma izni ekler (chmod +x).
    static func makeExecutable(_ items: [URL]) {
        let files = items.filter(isRegularFile)
        guard !files.isEmpty else { fail(); return }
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

    // MARK: Yardımcılar

    /// Öğeyi Finder'da seç (Enter ile hemen yeniden adlandırılabilir).
    /// Masaüstünde bunu yapmıyoruz; yoksa Finder dosyayı göstermek için yeni pencere açıyor.
    static func reveal(_ url: URL, in dir: URL) {
        if !isDesktop(dir) {
            NSWorkspace.shared.activateFileViewerSelecting([url])
        }
    }

    /// Kullanıcının gerçek ev klasörü (sandbox içinde NSHomeDirectory kapsayıcıyı döndürür).
    static var realHome: URL {
        if let pw = getpwuid(getuid()), let home = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: home))
        }
        return URL(fileURLWithPath: NSHomeDirectory())
    }

    /// iCloud "Masaüstü ve Belgeler" açıksa Finder masaüstünü iCloud Drive içindeki yoluyla da bildirebilir.
    static func isDesktop(_ dir: URL) -> Bool {
        let candidates = [
            realHome.appendingPathComponent("Desktop"),
            realHome.appendingPathComponent("Library/Mobile Documents/com~apple~CloudDocs/Desktop"),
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

    /// Normal dosya mı (klasör ve paket değil). Sembolik bağlar hedeflerine göre değerlendirilir.
    static func isRegularFile(_ url: URL) -> Bool {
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
