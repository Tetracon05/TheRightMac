import SwiftUI
import Combine

#if canImport(Sparkle) && !APPSTORE
import Sparkle

/// GitHub sürümünün uygulama içi güncelleyicisi (Sparkle).
/// App Store sürümü Sparkle olmadan derlenir; o zaman `isAvailable` false olur ve arayüz gizlenir.
final class UpdaterModel: ObservableObject {
    static let isAvailable = true

    private let controller = SPUStandardUpdaterController(startingUpdater: true,
                                                          updaterDelegate: nil,
                                                          userDriverDelegate: nil)
    @Published private(set) var canCheck = false
    @Published var automaticallyChecks: Bool {
        didSet { controller.updater.automaticallyChecksForUpdates = automaticallyChecks }
    }

    init() {
        automaticallyChecks = controller.updater.automaticallyChecksForUpdates
        controller.updater.publisher(for: \.canCheckForUpdates).assign(to: &$canCheck)
    }

    var lastCheck: Date? { controller.updater.lastUpdateCheckDate }

    func checkForUpdates() { controller.checkForUpdates(nil) }
}
#else
final class UpdaterModel: ObservableObject {
    static let isAvailable = false
    @Published private(set) var canCheck = false
    @Published var automaticallyChecks = false
    var lastCheck: Date? { nil }
    func checkForUpdates() {}
}
#endif

/// Uygulama menüsündeki "Güncellemeleri Denetle…" öğesi.
struct CheckForUpdatesButton: View {
    @ObservedObject var updater: UpdaterModel

    var body: some View {
        Button(Loc.s("Güncellemeleri Denetle…", "Check for Updates…")) { updater.checkForUpdates() }
            .disabled(!updater.canCheck)
    }
}

/// Ayarlar ▸ Genel'deki güncelleme bölümü.
struct UpdateSettingsSection: View {
    @ObservedObject var updater: UpdaterModel

    var body: some View {
        Section {
            Toggle(Loc.s("Güncellemeleri otomatik denetle", "Automatically check for updates"),
                   isOn: $updater.automaticallyChecks)
            HStack {
                if let date = updater.lastCheck {
                    Text(Loc.s("Son denetim: ", "Last checked: ") + date.formatted(date: .abbreviated, time: .shortened))
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(Loc.s("Şimdi Denetle", "Check Now")) { updater.checkForUpdates() }
                    .disabled(!updater.canCheck)
            }
        }
    }
}
