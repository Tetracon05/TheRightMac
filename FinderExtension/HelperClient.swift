import AppKit

#if APPSTORE
/// App Store sürümü: dosya işini uygulama paketindeki yardımcıya gönderir (bkz. Helper/main.swift).
enum HelperClient {
    /// TheRightMac.app/Contents/PlugIns/FinderExtension.appex → TheRightMac.app/Contents/Library/LoginItems/…
    static var helperURL: URL {
        Bundle.main.bundleURL
            .deletingLastPathComponent()   // PlugIns
            .deletingLastPathComponent()   // Contents
            .appendingPathComponent("Library/LoginItems/TheRightMac Helper.app")
    }

    static func send(_ request: FileRequest) {
        guard let url = request.url else { FileOps.fail("istek kodlanamadı"); return }
        let cfg = NSWorkspace.OpenConfiguration()
        cfg.activates = false
        cfg.addsToRecentItems = false
        NSWorkspace.shared.open([url], withApplicationAt: helperURL, configuration: cfg) { _, error in
            if let error {
                DispatchQueue.main.async { FileOps.fail("yardımcı açılamadı: \(error)") }
            }
        }
    }
}
#endif
