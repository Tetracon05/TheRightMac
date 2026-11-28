import AppKit

/// TheRightMac Helper: App Store sürümünün pencere açmayan yardımcısı.
///
/// Finder uzantısı App Store sandbox'ında dosyalara dokunamaz ve izin paneli de açamaz. Uzantı,
/// dosya işini `therightmac-helper://run?r=…` URL'siyle buraya gönderir; yardımcı gerekirse klasör
/// izni ister (FileAccess), işi ortak kodla yapar (FileRequest/FileOps) ve bir süre boşta kalınca kapanır.
/// Uygulama, ayarlardan önceden izin vermek için `therightmac-helper://grant` gönderir.
final class HelperDelegate: NSObject, NSApplicationDelegate {
    private var busy = 0
    private var quitTimer: Timer?

    func applicationDidFinishLaunching(_ notification: Notification) {
        scheduleQuit()
    }

    func application(_ application: NSApplication, open urls: [URL]) {
        urls.forEach(handle)
    }

    private func handle(_ url: URL) {
        Loc.language = MenuConfigStore.load().language
        switch url.host {
        case "grant":
            FileAccess.requestAccess()
            scheduleQuit()
        case "run":
            guard let request = FileRequest(url: url) else {
                FileOps.fail("yardımcı: geçersiz istek")
                return
            }
            guard FileAccess.ensure(request.accessPaths) else {
                scheduleQuit()
                return
            }
            busy += 1
            request.perform { [weak self] in
                self?.busy -= 1
                self?.scheduleQuit()
            }
        default:
            NSLog("TheRightMac Helper: bilinmeyen istek: \(url)")
        }
    }

    /// Son istekten 30 sn sonra (süren iş yoksa) kapan; sonraki istek yeniden başlatır.
    private func scheduleQuit() {
        quitTimer?.invalidate()
        quitTimer = Timer.scheduledTimer(withTimeInterval: 30, repeats: false) { [weak self] _ in
            guard let self else { return }
            if self.busy > 0 { self.scheduleQuit() } else { NSApp.terminate(nil) }
        }
    }
}

let delegate = HelperDelegate()
let app = NSApplication.shared
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
