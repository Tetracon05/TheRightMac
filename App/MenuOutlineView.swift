import SwiftUI
import AppKit

/// Menü ağacını düzenleyen NSOutlineView: sürükle-bırak ile sıralama ve gruplara taşıma,
/// onay kutusu ile göster/gizle, grup adını yerinde düzenleme.
struct MenuOutlineView: NSViewRepresentable {
    @ObservedObject var model: MenuConfigModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeNSView(context: Context) -> NSScrollView {
        let outline = NSOutlineView()
        let column = NSTableColumn(identifier: .init("node"))
        column.resizingMask = .autoresizingMask
        outline.addTableColumn(column)
        outline.outlineTableColumn = column
        outline.headerView = nil
        outline.rowHeight = 24
        outline.style = .inset
        outline.usesAlternatingRowBackgroundColors = false
        outline.allowsMultipleSelection = false
        outline.autoresizesOutlineColumn = false
        outline.columnAutoresizingStyle = .uniformColumnAutoresizingStyle
        outline.dataSource = context.coordinator
        outline.delegate = context.coordinator
        outline.registerForDraggedTypes([Coordinator.dragType])
        outline.setDraggingSourceOperationMask(.move, forLocal: true)
        outline.draggingDestinationFeedbackStyle = .regular

        let scroll = NSScrollView()
        scroll.documentView = outline
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        scroll.borderType = .bezelBorder

        context.coordinator.outline = outline
        context.coordinator.reload()
        return scroll
    }

    func updateNSView(_ nsView: NSScrollView, context: Context) {
        context.coordinator.model = model
        context.coordinator.syncIfNeeded()
    }

    final class Coordinator: NSObject, NSOutlineViewDataSource, NSOutlineViewDelegate, NSTextFieldDelegate {
        static let dragType = NSPasteboard.PasteboardType("local.therightmac.menunode")

        var model: MenuConfigModel
        weak var outline: NSOutlineView?
        /// NSOutlineView öğeleri kimliğe göre izler; aynı düğüm için hep aynı nesneyi döndürmeliyiz.
        private var refs: [UUID: NodeRef] = [:]
        private var shown: MenuConfig?
        private var collapsed: Set<UUID> = []
        private var isReloading = false

        init(model: MenuConfigModel) { self.model = model }

        final class NodeRef: NSObject {
            let id: UUID
            init(_ id: UUID) { self.id = id }
        }

        private func ref(_ id: UUID) -> NodeRef {
            if let r = refs[id] { return r }
            let r = NodeRef(id)
            refs[id] = r
            return r
        }

        private func node(_ item: Any?) -> MenuNode? {
            guard let r = item as? NodeRef else { return nil }
            return model.config.node(r.id)
        }

        // MARK: Yeniden yükleme

        func syncIfNeeded() {
            if shown != model.config {
                reload()
            } else {
                syncSelection()
            }
        }

        func reload() {
            guard let outline else { return }
            // Yerinde ad düzenleme sürüyorsa önce bitir; yoksa reloadData hücreyi atar ve yazılan ad kaybolur.
            if outline.currentEditor() != nil {
                outline.window?.makeFirstResponder(outline)
            }
            isReloading = true
            defer { isReloading = false }
            shown = model.config
            outline.reloadData()
            for n in model.config.items where n.kind == .group && !collapsed.contains(n.id) {
                outline.expandItem(ref(n.id))
            }
            syncSelection()
        }

        private func syncSelection() {
            guard let outline else { return }
            // Seçili öğe kapalı bir grubun içindeyse (ör. yeni eklendi) grubu aç ki görünsün.
            if let sel = model.selectedID, outline.row(forItem: ref(sel)) < 0,
               let parent = model.config.location(of: sel)?.parent {
                collapsed.remove(parent)
                outline.expandItem(ref(parent))
            }
            let row = model.selectedID.map { outline.row(forItem: ref($0)) } ?? -1
            if row != outline.selectedRow {
                isReloading = true
                if row >= 0 {
                    outline.selectRowIndexes([row], byExtendingSelection: false)
                    outline.scrollRowToVisible(row)
                } else {
                    outline.deselectAll(nil)
                }
                isReloading = false
            }
        }

        // MARK: Veri kaynağı

        func outlineView(_ outlineView: NSOutlineView, numberOfChildrenOfItem item: Any?) -> Int {
            if item == nil { return model.config.items.count }
            return node(item)?.children.count ?? 0
        }

        func outlineView(_ outlineView: NSOutlineView, child index: Int, ofItem item: Any?) -> Any {
            let list = item == nil ? model.config.items : (node(item)?.children ?? [])
            // AppKit'in önbelleği modelin bir adım gerisinde kalırsa çökme yerine geçici bir öğe döndür.
            guard list.indices.contains(index) else { return NodeRef(UUID()) }
            return ref(list[index].id)
        }

        func outlineView(_ outlineView: NSOutlineView, isItemExpandable item: Any) -> Bool {
            node(item)?.kind == .group
        }

        // MARK: Hücreler

        func outlineView(_ outlineView: NSOutlineView, viewFor tableColumn: NSTableColumn?, item: Any) -> NSView? {
            guard let n = node(item) else { return nil }
            let cell = (outlineView.makeView(withIdentifier: NodeCell.id, owner: nil) as? NodeCell) ?? NodeCell()
            cell.configure(n, available: n.action?.isAppInstalled ?? true)
            cell.check.target = self
            cell.check.action = #selector(toggleVisible(_:))
            cell.label.delegate = self
            return cell
        }


        @objc private func toggleVisible(_ sender: NSButton) {
            guard let outline, case let row = outline.row(for: sender), row >= 0,
                  let r = outline.item(atRow: row) as? NodeRef else { return }
            model.config.update(r.id) { $0.visible = sender.state == .on }
        }

        func controlTextDidEndEditing(_ obj: Notification) {
            guard let field = obj.object as? NSTextField, let outline,
                  case let row = outline.row(for: field), row >= 0,
                  let r = outline.item(atRow: row) as? NodeRef else { return }
            let title = field.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            let id = r.id
            // Değişmediyse dokunma: yerleşik grubun (ör. "Yeni Belge") dile bağlı başlığı sabit metne dönüşmesin.
            if title == model.config.node(id)?.displayTitle { return }
            // reload() içinden (SwiftUI görünüm güncellemesi sırasında) çağrılabilir; modeli bir sonraki turda değiştir.
            DispatchQueue.main.async { [model] in
                model.config.update(id) { if $0.kind == .group { $0.title = title } }
            }
        }

        // MARK: Seçim ve açma/kapama

        func outlineViewSelectionDidChange(_ notification: Notification) {
            guard !isReloading, let outline else { return }
            let r = outline.item(atRow: outline.selectedRow) as? NodeRef
            if model.selectedID != r?.id { model.selectedID = r?.id }
        }

        func outlineViewItemDidCollapse(_ notification: Notification) {
            guard !isReloading, let r = notification.userInfo?["NSObject"] as? NodeRef else { return }
            collapsed.insert(r.id)
        }

        func outlineViewItemDidExpand(_ notification: Notification) {
            guard !isReloading, let r = notification.userInfo?["NSObject"] as? NodeRef else { return }
            collapsed.remove(r.id)
        }

        // MARK: Sürükle-bırak

        func outlineView(_ outlineView: NSOutlineView, pasteboardWriterForItem item: Any) -> NSPasteboardWriting? {
            guard let r = item as? NodeRef else { return nil }
            let p = NSPasteboardItem()
            p.setString(r.id.uuidString, forType: Self.dragType)
            return p
        }

        private func draggedID(_ info: NSDraggingInfo) -> UUID? {
            guard let items = info.draggingPasteboard.pasteboardItems, items.count == 1,
                  let s = items[0].string(forType: Self.dragType) else { return nil }
            return UUID(uuidString: s)
        }

        /// Önerilen bırakma yerini kurallara uyan bir yere çevirir: (üst grup, sıra).
        private func resolveDrop(_ dragged: MenuNode, item: Any?, index: Int) -> (parent: UUID?, index: Int)? {
            let cfg = model.config
            guard let target = node(item) else {
                // Kök seviyeye bırakma.
                return (nil, index == NSOutlineViewDropOnItemIndex ? cfg.items.count : index)
            }
            if target.id == dragged.id { return nil }
            if target.kind == .group {
                if dragged.kind == .group {
                    // Grup gruba giremez: grubun önüne/arkasına yerleştir.
                    guard let loc = cfg.location(of: target.id) else { return nil }
                    return (nil, index == NSOutlineViewDropOnItemIndex ? loc.index + 1 : (index == 0 ? loc.index : loc.index + 1))
                }
                return (target.id, index == NSOutlineViewDropOnItemIndex ? target.children.count : index)
            }
            // Eylem/ayırıcının üstüne bırakma: onun hemen arkasına koy.
            guard let loc = cfg.location(of: target.id) else { return nil }
            if dragged.kind == .group, loc.parent != nil {
                guard let ploc = cfg.location(of: loc.parent!) else { return nil }
                return (nil, ploc.index + 1)
            }
            return (loc.parent, loc.index + 1)
        }

        func outlineView(_ outlineView: NSOutlineView, validateDrop info: NSDraggingInfo,
                         proposedItem item: Any?, proposedChildIndex index: Int) -> NSDragOperation {
            guard let id = draggedID(info), let dragged = model.config.node(id),
                  let drop = resolveDrop(dragged, item: item, index: index) else { return [] }
            // Bir öğeyi grubun üstüne bırakmak geçerli: grubu vurgulamak için yeniden hedefleme.
            if index == NSOutlineViewDropOnItemIndex, dragged.kind != .group, node(item)?.kind == .group {
                return .move
            }
            let proposedParent = (item as? NodeRef)?.id
            if drop.parent != proposedParent || drop.index != index {
                outlineView.setDropItem(drop.parent.map(ref), dropChildIndex: drop.index)
            }
            return .move
        }

        func outlineView(_ outlineView: NSOutlineView, acceptDrop info: NSDraggingInfo,
                         item: Any?, childIndex index: Int) -> Bool {
            guard let id = draggedID(info), let dragged = model.config.node(id),
                  let drop = resolveDrop(dragged, item: item, index: index) else { return false }
            if let p = drop.parent { collapsed.remove(p) }
            model.config.move(id, toParent: drop.parent, index: drop.index)
            model.selectedID = id
            // SwiftUI'nin sonraki güncellemesini beklemeden ağacı modelle eşitle.
            reload()
            return true
        }
    }
}

/// Satır görünümü: [onay kutusu] [simge] [başlık]
final class NodeCell: NSTableCellView {
    static let id = NSUserInterfaceItemIdentifier("NodeCell")

    let check = NSButton(checkboxWithTitle: "", target: nil, action: nil)
    let icon = NSImageView()
    let label = NSTextField(labelWithString: "")
    private let note = NSTextField(labelWithString: "")

    init() {
        super.init(frame: .zero)
        identifier = Self.id
        textField = label
        imageView = icon
        icon.symbolConfiguration = .init(pointSize: 13, weight: .regular)
        icon.setContentHuggingPriority(.required, for: .horizontal)
        check.setContentHuggingPriority(.required, for: .horizontal)
        label.lineBreakMode = .byTruncatingTail
        // Düzenlenebilir NSTextField doğal genişlik bildirmez; satırı doldurması için esnek bırak.
        label.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        label.setContentHuggingPriority(.defaultLow, for: .horizontal)
        note.textColor = .tertiaryLabelColor
        note.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        note.setContentHuggingPriority(.required, for: .horizontal)

        let stack = NSStackView(views: [check, icon, label, note])
        stack.spacing = 6
        stack.translatesAutoresizingMaskIntoConstraints = false
        addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -4),
            stack.centerYAnchor.constraint(equalTo: centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 18),
        ])
    }

    required init?(coder: NSCoder) { fatalError() }

    func configure(_ n: MenuNode, available: Bool) {
        let isSeparator = n.kind == .separator
        check.isHidden = isSeparator
        check.state = n.visible ? .on : .off
        check.toolTip = n.visible ? Loc.s("Menüde görünüyor", "Shown in menu") : Loc.s("Menüde gizli", "Hidden from menu")
        icon.image = NSImage(systemSymbolName: n.displaySymbol, accessibilityDescription: nil)
        label.stringValue = isSeparator ? "───────  " + n.displayTitle : n.displayTitle
        label.isEditable = n.kind == .group
        // isEditable=false seçilebilirliği geri almaz; yeniden kullanılan hücrede eylem metni seçilebilir kalmasın.
        label.isSelectable = n.kind == .group
        label.font = n.kind == .group ? .boldSystemFont(ofSize: NSFont.systemFontSize) : .systemFont(ofSize: NSFont.systemFontSize)
        label.textColor = isSeparator ? .secondaryLabelColor : .labelColor
        label.toolTip = n.kind == .group ? Loc.s("Yeniden adlandırmak için çift tıklayın", "Double-click to rename")
                                         : n.action?.help
        note.stringValue = available ? "" : Loc.s("yüklü değil", "not installed")
        let dim = !n.visible || !available
        icon.alphaValue = dim ? 0.4 : 1
        label.alphaValue = dim ? 0.5 : 1
    }
}
