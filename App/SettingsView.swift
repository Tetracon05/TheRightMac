import SwiftUI
import AppKit
import FinderSync
import Combine

/// Ayarlar penceresi: Genel (dil, uzantı durumu) ve Menü (sağ tık menüsünü düzenleme) sekmeleri.
struct SettingsView: View {
    @EnvironmentObject private var model: MenuConfigModel

    var body: some View {
        TabView(selection: $model.settingsTab) {
            GeneralSettingsView()
                .tabItem { Label(Loc.s("Genel", "General"), systemImage: "gearshape") }
                .tag(MenuConfigModel.SettingsTab.general)
            MenuSettingsView()
                .tabItem { Label(Loc.s("Menü", "Menu"), systemImage: "contextualmenu.and.cursorarrow") }
                .tag(MenuConfigModel.SettingsTab.menu)
        }
        .padding(.top, 8)
        .frame(minWidth: 500, idealWidth: 520, minHeight: 560, idealHeight: 640)
        .navigationTitle(Loc.s("TheRightMac Ayarları", "TheRightMac Settings"))
    }
}

// MARK: - Genel

struct GeneralSettingsView: View {
    @EnvironmentObject private var model: MenuConfigModel
    @EnvironmentObject private var updater: UpdaterModel
    @State private var extensionEnabled = FIFinderSyncController.isExtensionEnabled
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return b == v || b == "?" ? v : "\(v) (\(b))"
    }

    var body: some View {
        Form {
            Section {
                Picker(Loc.s("Dil", "Language"), selection: $model.config.language) {
                    ForEach(AppLanguage.allCases) { lang in
                        Text(lang.displayName).tag(lang)
                    }
                }
                if model.needsRelaunch {
                    HStack {
                        Text(Loc.s("Menü çubuğu ve sistem düğmeleri (Çık, Vazgeç…) uygulama yeniden açılınca değişir.",
                                   "The menu bar and system buttons (Quit, Cancel…) change after the app relaunches."))
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Button(Loc.s("Yeniden Aç", "Relaunch")) { model.relaunch() }
                    }
                }
            }

            Section {
                HStack {
                    Circle()
                        .fill(extensionEnabled ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                    Text(extensionEnabled ? Loc.s("Finder uzantısı etkin", "Finder extension is on")
                                          : Loc.s("Finder uzantısı kapalı", "Finder extension is off"))
                    Spacer()
                    Button(extensionEnabled ? Loc.s("Uzantı Ayarları", "Extension Settings")
                                            : Loc.s("Uzantıyı Etkinleştir", "Turn On Extension")) {
                        FIFinderSyncController.showExtensionManagementInterface()
                    }
                }
                HStack {
                    Text(Loc.s("Sağ tık menüsü", "Right-click menu"))
                    Spacer()
                    Button(Loc.s("Menüyü Özelleştir…", "Customize Menu…")) { model.settingsTab = .menu }
                }
            }

            if UpdaterModel.isAvailable {
                UpdateSettingsSection(updater: updater)
            }

            #if APPSTORE
            FileAccessSection()
            #endif

            Section {
                LabeledContent(Loc.s("Sürüm", "Version"), value: version)
            }

            if model.saveFailed {
                SaveFailedNote()
            }
        }
        .formStyle(.grouped)
        .onReceive(timer) { _ in extensionEnabled = FIFinderSyncController.isExtensionEnabled }
    }
}

#if APPSTORE
/// App Store sürümü: Finder uzantısının dosya eylemleri için kullanıcının verdiği klasör izni.
/// İzni uzantı kendisi ister ve saklar (bkz. FinderExtension/FileAccess.swift); burada yalnızca sıfırlanır.
struct FileAccessSection: View {
    @State private var count = Self.grantedCount()

    private static var defaults: UserDefaults? { MenuConfigStore.groupID.flatMap { UserDefaults(suiteName: $0) } }
    private static func grantedCount() -> Int { (defaults?.array(forKey: "grantedFolderBookmarks") as? [Data])?.count ?? 0 }

    private let refresh = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    /// TheRightMac.app/Contents/Library/LoginItems/TheRightMac Helper.app
    private static var helperURL: URL {
        Bundle.main.bundleURL.appendingPathComponent("Contents/Library/LoginItems/TheRightMac Helper.app")
    }

    var body: some View {
        Section {
            HStack {
                Text(count > 0 ? Loc.s("Dosya erişimi: izin verildi", "File access: granted")
                               : Loc.s("Dosya erişimi: ilk dosya işleminde sorulur", "File access: asked on first file action"))
                Spacer()
                Button(count > 0 ? Loc.s("Başka Klasör Ekle…", "Add Folder…") : Loc.s("İzin Ver…", "Grant Access…")) {
                    // İzni yardımcı ister ve saklar; uzantı da dosya işlerini ona gönderir.
                    let cfg = NSWorkspace.OpenConfiguration()
                    cfg.activates = true
                    NSWorkspace.shared.open([URL(string: "\(FileRequest.helperScheme)://grant")!],
                                            withApplicationAt: Self.helperURL, configuration: cfg)
                }
                Button(Loc.s("Sıfırla", "Reset")) {
                    Self.defaults?.removeObject(forKey: "grantedFolderBookmarks")
                    count = Self.grantedCount()
                }
                .disabled(count == 0)
            }
        }
        .onAppear { count = Self.grantedCount() }
        .onReceive(refresh) { _ in count = Self.grantedCount() }
    }
}
#endif

struct SaveFailedNote: View {
    /// Dil değişince yeniden çizilsin diye modele bağlı.
    @EnvironmentObject private var model: MenuConfigModel

    var body: some View {
        Label(Loc.s("Ayarlar kaydedilemiyor: paylaşılan App Group klasörüne erişilemedi. Uygulamayı yeniden derleyip imzalayın.",
                    "Settings can't be saved: the shared App Group folder isn't reachable. Rebuild and re-sign the app."),
              systemImage: "exclamationmark.triangle.fill")
            .foregroundStyle(.orange)
            .font(.callout)
    }
}

// MARK: - Menü

struct MenuSettingsView: View {
    @EnvironmentObject private var model: MenuConfigModel
    @State private var confirmReset = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            MenuOutlineView(model: model)
                .frame(minHeight: 280)

            toolbar

            if let node = model.selectedNode, node.kind == .group {
                groupEditor(node)
                    // Seçim başka gruba geçince alan yeniden kurulsun; yoksa bir grubun adı diğerine yazılabilir.
                    .id(node.id)
            } else if let help = model.selectedNode?.action?.help {
                Text(help)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Divider()

            HStack {
                Toggle(Loc.s("Menüde simgeleri göster", "Show icons in menu"), isOn: $model.config.showIcons)
                Spacer()
                Button(Loc.s("Önizle", "Preview")) { showPreview() }
                    .help(Loc.s("Menünün Finder'da nasıl görüneceğini göster", "Show how the menu will look in Finder"))
            }

            if model.saveFailed {
                SaveFailedNote()
            }
        }
        .padding(20)
        .confirmationDialog(Loc.s("Menü varsayılan düzene dönsün mü?", "Reset the menu to the default layout?"),
                            isPresented: $confirmReset) {
            Button(Loc.s("Varsayılana Dön", "Reset to Default"), role: .destructive) { model.resetToDefault() }
        } message: {
            Text(Loc.s("Oluşturduğunuz gruplar, eklediğiniz öğeler ve sıralama silinir.",
                       "Your groups, added items and ordering will be removed."))
        }
    }

    private var toolbar: some View {
        let sel = model.selectedNode
        let available = model.config.availableActions
        return HStack(spacing: 8) {
            Menu {
                ForEach(ActionCategory.allCases, id: \.self) { cat in
                    let actions = available.filter { $0.category == cat }
                    if !actions.isEmpty {
                        Menu {
                            ForEach(actions, id: \.self) { a in
                                Button { model.addAction(a) } label: {
                                    Label(a.isAppInstalled ? a.title : a.title + " — " + Loc.s("yüklü değil", "not installed"),
                                          systemImage: a.symbol)
                                }
                            }
                        } label: {
                            Label(cat.title, systemImage: cat.symbol)
                        }
                    }
                }
                if available.isEmpty {
                    Text(Loc.s("Tüm öğeler menüde", "All items are in the menu"))
                }
                Divider()
                Button { model.addGroup() } label: {
                    Label(Loc.s("Grup", "Group"), systemImage: "folder.badge.plus")
                }
                Button { model.addSeparator() } label: {
                    Label(Loc.s("Ayırıcı", "Separator"), systemImage: "minus")
                }
            } label: {
                Label(Loc.s("Ekle", "Add"), systemImage: "plus")
            }
            .fixedSize()
            .help(Loc.s("Menüye öğe, grup ya da ayırıcı ekle", "Add an item, group or separator to the menu"))

            Button {
                model.removeSelected()
            } label: {
                Label(Loc.s("Kaldır", "Remove"), systemImage: "minus")
            }
            .disabled(sel == nil)
            .help(sel?.kind == .group
                  ? Loc.s("Grubu kaldır (içindekiler korunur)", "Remove the group (its items are kept)")
                  : Loc.s("Menüden kaldır (Ekle ile geri eklenebilir)", "Remove from the menu (add it back with Add)"))

            Divider().frame(height: 16)

            Button { model.shiftSelected(by: -1) } label: { Image(systemName: "arrow.up") }
                .disabled(sel == nil)
                .help(Loc.s("Yukarı taşı", "Move up"))
            Button { model.shiftSelected(by: 1) } label: { Image(systemName: "arrow.down") }
                .disabled(sel == nil)
                .help(Loc.s("Aşağı taşı", "Move down"))

            Spacer()

            Button(Loc.s("Varsayılana Dön", "Reset to Default")) { confirmReset = true }
        }
        .labelStyle(.titleAndIcon)
    }

    private func groupEditor(_ node: MenuNode) -> some View {
        HStack(spacing: 8) {
            Text(Loc.s("Grup:", "Group:"))
            TextField(node.displayTitle, text: Binding(
                get: { model.selectedNode?.title ?? "" },
                set: { v in model.config.update(node.id) { $0.title = v } }))
                .textFieldStyle(.roundedBorder)
            Picker(Loc.s("Simge", "Icon"), selection: Binding(
                get: { model.selectedNode?.symbol ?? "folder" },
                set: { v in model.config.update(node.id) { $0.symbol = v } })) {
                ForEach(symbolChoices(including: node.symbol), id: \.self) { s in
                    Label(s, systemImage: s).labelStyle(.iconOnly).tag(s)
                }
            }
            .frame(width: 110)
        }
    }

    private func symbolChoices(including current: String) -> [String] {
        MenuIcon.groupSymbols.contains(current) ? MenuIcon.groupSymbols : [current] + MenuIcon.groupSymbols
    }

    /// Menüyü Finder'daki gibi fare konumunda açar (öğeler burada bir şey yapmaz).
    private func showPreview() {
        let menu = NSMenu()
        menu.autoenablesItems = false
        MenuBuilder(config: model.config, target: nil, selector: nil, isAvailable: { $0.isAppInstalled })
            .build(into: menu)
        if menu.items.isEmpty {
            menu.addItem(withTitle: Loc.s("(Menü boş: tüm öğeler gizli)", "(Menu is empty: all items hidden)"),
                         action: nil, keyEquivalent: "").isEnabled = false
        }
        menu.popUp(positioning: nil, at: NSEvent.mouseLocation, in: nil)
    }
}
