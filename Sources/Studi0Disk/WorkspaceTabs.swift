import SwiftUI
import AppKit
import Studi0DiskCore

/// A real NSToolbar places the workspace rail beside the macOS window controls.
struct WorkspaceTitlebar: NSViewRepresentable {
    let model: AppModel
    func makeCoordinator() -> Coordinator { Coordinator(model: model) }
    func makeNSView(context: Context) -> WindowAnchor {
        let view = WindowAnchor(); view.attach = { [weak coordinator = context.coordinator] in coordinator?.install(on: $0) }; return view
    }
    func updateNSView(_ view: WindowAnchor, context: Context) { if let window = view.window { context.coordinator.install(on: window) } }
    final class WindowAnchor: NSView {
        var attach: ((NSWindow) -> Void)?
        override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); if let window { attach?(window) } }
    }
    final class Coordinator: NSObject, NSToolbarDelegate {
        let model: AppModel
        weak var installedWindow: NSWindow?
        let railID = NSToolbarItem.Identifier("com.studi0disk.workspace-tabs")
        init(model: AppModel) { self.model = model }
        func install(on window: NSWindow) {
            guard installedWindow !== window else { return }
            installedWindow = window
            let toolbar = NSToolbar(identifier: "com.studi0disk.workspace")
            toolbar.delegate = self; toolbar.displayMode = .iconOnly; toolbar.allowsUserCustomization = false
            window.titleVisibility = .hidden; window.titlebarAppearsTransparent = true
            window.toolbarStyle = .unifiedCompact; window.toolbar = toolbar
            window.backgroundColor = NSColor(Brand.background)
        }
        func toolbarDefaultItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [railID] }
        func toolbarAllowedItemIdentifiers(_ toolbar: NSToolbar) -> [NSToolbarItem.Identifier] { [railID] }
        func toolbar(_ toolbar: NSToolbar, itemForItemIdentifier id: NSToolbarItem.Identifier, willBeInsertedIntoToolbar flag: Bool) -> NSToolbarItem? {
            guard id == railID else { return nil }
            let item = NSToolbarItem(itemIdentifier: id)
            item.label = "Workspaces"; item.isNavigational = true
            let rail = NSHostingView(rootView: WorkspaceTabRail().environmentObject(model).environment(\.colorScheme, .dark))
            rail.frame = NSRect(x: 0, y: 0, width: 1000, height: 36)
            rail.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([rail.widthAnchor.constraint(greaterThanOrEqualToConstant: 450), rail.widthAnchor.constraint(lessThanOrEqualToConstant: 10000), rail.heightAnchor.constraint(equalToConstant: 36)])
            let preferred = rail.widthAnchor.constraint(equalToConstant: 1000); preferred.priority = .defaultLow; preferred.isActive = true
            item.view = rail
            return item
        }
    }
}

struct WorkspaceTabRail: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                ForEach([StorageScope.fullDisk, .development, .ai], id: \.rawValue) { scope in
                    tab(name: scope.title, symbol: scope.symbol, active: model.scope == scope && model.activeFolderID == nil) { model.selectScope(scope) }
                        .help(scope == .fullDisk ? StorageHelp.fullDisk : scope == .development ? model.preferences.developmentFolder : "Local AI storage, grouped by tool.")
                }
                ForEach(model.folderTabs) { folder in
                    WorkspaceTab(name: folder.name, symbol: folder.path.hasPrefix("/Volumes/") ? "externaldrive" : "folder", active: model.activeFolderID == folder.id, action: { model.selectFolder(folder.id) }, closeAction: { model.closeFolder(folder.id) })
                    .contextMenu {
                        Button("Edit folder tab…") { model.editingFolderID = folder.id }
                        Menu("Watch folder · while app is open") {
                            ForEach([0, 15, 60, 240], id: \.self) { minutes in
                                Button((folder.watchMinutes == minutes ? "✓ " : "") + (minutes == 0 ? "Manual scans" : "Every \(minutes) minutes")) { model.updateFolder(folder.id, name: folder.name, path: folder.path, watchMinutes: minutes) }
                            }
                        }
                        Divider(); Button("Remove tab") { model.closeFolder(folder.id) }
                    }.help(folder.path + (folder.watchMinutes > 0 ? " · Watched every \(folder.watchMinutes) minutes while the app is open. Scanning only." : " · Manual scans"))
                }
                HStack(spacing: 0) {
                    Button { model.scanViewedFolder() } label: { Image(systemName: "plus").font(.system(size: 12)).foregroundStyle(Brand.muted).padding(9) }
                        .buttonStyle(.plain).accessibilityLabel("Scan viewed folder in a tab").help(model.viewedFolderScanHelp)
                        .disabled(model.scanning || model.loadingScope || model.folderOffline)
                    FolderPickerMenu().environmentObject(model)
                }
            }.padding(.horizontal, 4)
        }.scrollIndicators(.visible).overlayScrollbars().frame(height: 36).background(Brand.background)
    }
    func tab(name: String, symbol: String, active: Bool, action: @escaping () -> Void) -> some View {
        WorkspaceTab(name: name, symbol: symbol, active: active, action: action)
    }
}

struct FolderPickerMenu: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        Menu {
            Button("Choose another folder…") { model.chooseFolder() }
        } label: {
            Image(systemName: "chevron.down").font(.system(size: 9)).foregroundStyle(Brand.muted)
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .accessibilityLabel("More folder scan options").help("Choose another folder…")
        .disabled(model.scanning)
    }
}

private struct WorkspaceTab: View {
    let name: String
    let symbol: String
    let active: Bool
    let action: () -> Void
    var closeAction: (() -> Void)? = nil
    @State private var hovered = false
    @State private var closeHovered = false

    private var showsClose: Bool { hovered && closeAction != nil }

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: symbol)
                    .frame(width: 16)
                    .opacity(showsClose ? 0 : 1)
                Text(name).lineLimit(1).truncationMode(.middle).frame(maxWidth: 150)
            }
            .font(.system(size: 11, weight: active ? .medium : .regular))
            .foregroundStyle(active ? Brand.accent : Brand.muted)
            .padding(.horizontal, 12).padding(.vertical, 9)
            .contentShape(Rectangle())
            .overlay(alignment: .bottom) {
                if active { Rectangle().fill(Brand.accent).frame(height: 2).padding(.horizontal, 12) }
            }
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(active ? .isSelected : [])
        .overlay(alignment: .leading) {
            if showsClose, let closeAction {
                Button(action: closeAction) {
                    Image(systemName: "xmark")
                        .font(.system(size: 10))
                        .foregroundStyle(active != closeHovered ? Brand.accent : Brand.muted)
                        .frame(width: 24, height: 30)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .onHover { closeHovered = $0 }
                .padding(.leading, 8)
                .accessibilityLabel("Remove \(name) tab")
            }
        }
        .onHover {
            hovered = $0
            if !$0 { closeHovered = false }
        }
    }
}

struct FolderTabEditor: View {
    @EnvironmentObject var model: AppModel
    let folder: FolderWorkspace
    @State private var name: String
    @State private var path: String
    @State private var interval: Int
    init(folder: FolderWorkspace) { self.folder = folder; _name = State(initialValue: folder.name); _path = State(initialValue: folder.path); _interval = State(initialValue: folder.watchMinutes) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("Your folder, kept in view.").font(.system(size: 20, weight: .medium))
            field("Tab name", text: $name)
            VStack(alignment: .leading, spacing: 8) {
                Text("FOLDER").font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted)
                HStack { Text(path).font(.system(size: 11, design: .monospaced)).lineLimit(2).truncationMode(.middle); Spacer(); Button("Change…") { choosePath() } }
            }
            Text("Watch this folder").font(.system(size: 12, weight: .medium))
            HStack(spacing: 7) {
                ForEach([0, 15, 60, 240], id: \.self) { minutes in
                    Button(minutes == 0 ? "Manual" : minutes < 60 ? "15 min" : "\(minutes / 60) hr") { interval = minutes }.buttonStyle(Studi0ButtonStyle(primary: interval == minutes))
                }
            }
            Text("Automatic rescans run while Studi0Disk is open. Offline drives keep their last snapshot and resume when reconnected. Watching never authorizes cleanup.").font(.system(size: 11)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            HStack { Button("Remove tab") { model.closeFolder(folder.id); model.editingFolderID = nil }; Spacer(); Button("Cancel") { model.editingFolderID = nil }; Button("Save") { model.updateFolder(folder.id, name: name, path: path, watchMinutes: interval) }.buttonStyle(Studi0ButtonStyle(primary: true)) }
        }.padding(26).frame(width: 490).foregroundStyle(Brand.text).background(Brand.background).buttonStyle(Studi0ButtonStyle())
    }
    func field(_ title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 8) { Text(title.uppercased()).font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted); TextField(title, text: text).textFieldStyle(.plain).padding(10).background(Brand.panel, in: RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).stroke(Brand.line)) }
    }
    func choosePath() {
        let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true
        panel.directoryURL = URL(fileURLWithPath: path)
        if panel.runModal() == .OK, let url = panel.url { path = url.path }
    }
}
