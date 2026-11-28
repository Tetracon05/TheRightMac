import SwiftUI
import FinderSync
import Combine

@main
struct TheRightMacApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    /// Tüm pencereler aynı ayar durumunu paylaşır; dil değişince hepsi birlikte yenilenir.
    @StateObject private var model = MenuConfigModel()
    @StateObject private var updater = UpdaterModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(model)
        }
        .windowResizability(.contentSize)
        .commands {
            SettingsCommand(model: model)
            if UpdaterModel.isAvailable {
                CommandGroup(after: .appInfo) {
                    CheckForUpdatesButton(updater: updater)
                }
            }
        }

        Window("TheRightMac", id: "settings") {
            SettingsView()
                .environmentObject(model)
                .environmentObject(updater)
        }
        .defaultSize(width: 520, height: 640)
    }
}

/// Uygulama menüsündeki "Ayarlar…" (⌘,) öğesini kendi ayarlar penceremize bağlar.
private struct SettingsCommand: Commands {
    @ObservedObject var model: MenuConfigModel
    @Environment(\.openWindow) private var openWindow

    var body: some Commands {
        CommandGroup(replacing: .appSettings) {
            Button(Loc.s("Ayarlar…", "Settings…")) {
                model.settingsTab = .general
                openWindow(id: "settings")
            }
            .keyboardShortcut(",", modifiers: .command)
        }
    }
}

struct ContentView: View {
    @EnvironmentObject private var model: MenuConfigModel
    @Environment(\.openWindow) private var openWindow
    @State private var enabled = FIFinderSyncController.isExtensionEnabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    /// Menüde şu an görünen öğe sayısı (gruplar içindekiler dahil).
    private var visibleCount: Int {
        model.config.items.filter(\.visible).reduce(0) { sum, n in
            sum + (n.kind == .action ? 1 : n.children.filter { $0.visible && $0.kind == .action }.count)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 12) {
                Image(systemName: "contextualmenu.and.cursorarrow")
                    .font(.system(size: 36))
                    .foregroundStyle(.tint)
                VStack(alignment: .leading) {
                    Text("TheRightMac").font(.title2.bold())
                    Text(Loc.s("Finder sağ tık menüsüne kısayollar ekler.", "Adds shortcuts to the Finder right-click menu."))
                        .foregroundStyle(.secondary)
                }
            }

            GroupBox {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Loc.s("Menünüzde \(visibleCount) öğe var. Hangi öğelerin görüneceğini, sırasını, gruplarını ve simgeleri ayarlardan seçebilirsiniz.",
                               "Your menu has \(visibleCount) items. Choose which items appear, their order, groups and icons in Settings."))
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Button {
                            model.settingsTab = .menu
                            openWindow(id: "settings")
                        } label: {
                            Label(Loc.s("Menüyü Özelleştir…", "Customize Menu…"), systemImage: "slider.horizontal.3")
                        }
                        Button {
                            model.settingsTab = .general
                            openWindow(id: "settings")
                        } label: {
                            Label(Loc.s("Ayarlar…", "Settings…"), systemImage: "gearshape")
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(4)
            }

            HStack {
                Circle()
                    .fill(enabled ? Color.green : Color.orange)
                    .frame(width: 10, height: 10)
                Text(enabled ? Loc.s("Finder uzantısı etkin", "Finder extension is on")
                             : Loc.s("Finder uzantısı kapalı", "Finder extension is off"))
                Spacer()
                Button(enabled ? Loc.s("Uzantı Ayarları", "Extension Settings")
                               : Loc.s("Uzantıyı Etkinleştir", "Turn On Extension")) {
                    FIFinderSyncController.showExtensionManagementInterface()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(20)
        .frame(width: 440)
        .onReceive(timer) { _ in enabled = FIFinderSyncController.isExtensionEnabled }
    }
}
