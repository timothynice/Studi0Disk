import SwiftUI
import Studi0DiskCore

struct ContentView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                sidebar
                Rectangle().fill(Brand.line).frame(width: 1)
                Group {
                    switch model.section {
                    case "Cleanup": CleanupView()
                    case "Automation": AutomationView()
                    case "Activity": ActivityView()
                    case "AI Tools": AIToolsView()
                    default: overview
                    }
                }.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            footer
        }
        .overlay(alignment: .top) {
            Rectangle().fill(Brand.line).frame(height: 1).allowsHitTesting(false)
        }
        .background(WorkspaceTitlebar(model: model)).background(Brand.background).foregroundStyle(Brand.text).buttonStyle(Studi0ButtonStyle()).toggleStyle(Studi0ToggleStyle()).overlayScrollbars().studi0TooltipSurface()
        .toolbarBackground(Brand.background, for: .windowToolbar)
        .toolbarBackground(.visible, for: .windowToolbar)
        .sheet(isPresented: Binding(get: { model.aiPreview != nil }, set: { if !$0 { model.aiPreview = nil } })) { ClaudeStoragePreview().environmentObject(model) }
        .sheet(isPresented: Binding(get: { model.editingFolderID != nil }, set: { if !$0 { model.editingFolderID = nil } })) {
            if let folder = model.folderTabs.first(where: { $0.id == model.editingFolderID }) { FolderTabEditor(folder: folder).environmentObject(model) }
        }
        .background(AIConnectionPresentation(chat: model.chat))
        .onAppear { if model.scan == nil, !model.scanning, !model.loadingScope { model.scanCurrentScope() } }
    }
    var sidebar: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 9) {
                Studi0DiskMark()
                VStack(alignment: .leading, spacing: 0) { Text("Studi0").font(.system(size: 20, weight: .bold)); Text("DISK").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(5).foregroundStyle(Brand.muted) }
            }.padding(.top, 44).padding(.bottom, 35).padding(.horizontal, 22)
            Text("WORKSPACE").font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(Brand.muted).padding(.horizontal, 24).padding(.bottom, 10)
            ForEach(Array(zip(["Overview", "Cleanup", "Automation", "Activity", "AI Tools"], ["square.grid.2x2", "sparkles", "slider.horizontal.3", "waveform.path", "terminal"])), id: \.0) { name, symbol in
                Button { model.section = name } label: {
                    HStack(spacing: 12) { Image(systemName: symbol).frame(width: 16); Text(name).font(.system(size: 12, weight: .medium)); Spacer(); if name == "Cleanup", let count = model.plan?.candidates.count, count > 0 { Text("\(count)").font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.accent) } }
                        .foregroundStyle(model.section == name ? Brand.accent : Color.white.opacity(0.56))
                        .padding(.horizontal, 14).padding(.vertical, 11)
                        .background(model.section == name ? Brand.accent.opacity(0.08) : .clear, in: RoundedRectangle(cornerRadius: 7))
                }.buttonStyle(.plain).padding(.horizontal, 10).padding(.bottom, 3)
            }
            Spacer()
            VStack(alignment: .leading, spacing: 12) {
                HStack { Circle().fill(model.settings.paused ? Color.orange : Brand.accent).frame(width: 6, height: 6); Text(model.settings.paused ? "AUTOMATION PAUSED" : "MONITORING ENABLED").font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(1) }
                Text(model.settings.paused ? "Your disk. Your rules." : "Quietly keeping watch.").font(.system(size: 12, weight: .medium))
                Text(model.schedulerInstalled ? "Background monitor installed" : "Background monitor not installed").font(.system(size: 10)).foregroundStyle(Brand.muted)
                Button("Manage rules →") { model.section = "Automation" }.font(.system(size: 11)).buttonStyle(.plain).foregroundStyle(Brand.accent)
            }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 10)).padding(12)
        }.frame(width: 200).background(Brand.sidebar, ignoresSafeAreaEdges: [])
    }
    var overview: some View {
        HStack(spacing: 0) {
            VStack(spacing: 10) {
                HStack(spacing: 12) {
                    MetricCard(label: model.scanning && model.scan?.complete == false ? "MAPPED SO FAR" : "MAPPED SIZE", value: formatBytes(model.allocated ? model.scan?.root.allocated ?? 0 : model.scan?.root.logical ?? 0), detail: model.allocated ? "Allocated · APFS estimate" : "Logical · file lengths", symbol: "square.stack.3d.up")
                    MetricCard(label: "FILES", value: (model.scan?.root.files ?? 0).formatted(), detail: model.scan?.complete == true ? "Readable files counted" : "Coverage shown below", symbol: "doc.on.doc")
                    VolumeCard(usage: model.volume)
                }.frame(height: 80)
                VStack(spacing: 0) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 12) { folderBreadcrumb; Spacer(minLength: 12); chartSelectors; scanActions }
                        VStack(spacing: 10) {
                            HStack { folderBreadcrumb; Spacer(minLength: 8); scanActions }
                            HStack { Spacer(); chartSelectors }
                        }
                    }.padding(12).background(Brand.panel)
                    if let root = model.focused, root.allocated > 0 || root.logical > 0 {
                        Group {
                            switch model.visualization {
                            case "Bars": DiskBars(root: root, selected: model.selectedPath, allocated: model.allocated, select: { model.selectedPath = $0 }, focus: focus, menu: model.selectionMenu)
                            case "Age": DiskAgeView(root: root, selected: model.selectedPath, allocated: model.allocated, select: { model.selectedPath = $0 }, focus: focus)
                            default: DiskMap(root: root, selected: model.selectedPath, allocated: model.allocated, select: { model.selectedPath = $0 }, focus: focus, menu: model.selectionMenu)
                            }
                        }.frame(maxWidth: .infinity, maxHeight: .infinity).frame(minHeight: 230)
                        .overlay(alignment: .topTrailing) {
                            if model.scanning, model.scanningScope == model.scope, model.scanningFolderID == model.activeFolderID {
                                HStack(spacing: 8) { ScanSearchlight(compact: true); Text("Scanning…").font(.system(size: 10)).foregroundStyle(Brand.muted) }.padding(8).background(Brand.background.opacity(0.94), in: RoundedRectangle(cornerRadius: 6)).padding(10).allowsHitTesting(false)
                            } else if model.folderOffline { Text("Offline · saved view").font(.system(size: 10)).foregroundStyle(Brand.muted).padding(10).background(Brand.background.opacity(0.95), in: RoundedRectangle(cornerRadius: 5)).padding(10).allowsHitTesting(false) }
                        }
                    } else {
                        ScanLoadingView()
                    }
                    HStack(spacing: 12) {
                        Label("Click to select", systemImage: "cursorarrow"); Text("·"); Text("Double-click to focus"); Spacer(); Text(model.visualization == "Age" ? "AGE ≠ DELETION SAFETY" : model.visualization == "Bars" ? "SHARED SCALE · ZERO BASELINE" : "AREA = \(model.allocated ? "ALLOCATED" : "LOGICAL") BYTES").tracking(1)
                    }.font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted).padding(11).background(Brand.panel)
                }.clipShape(RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.line))
                folderList.frame(height: 150)
            }.padding(.horizontal, 24).padding(.top, 16).padding(.bottom, 16)
            Rectangle().fill(Brand.line).frame(width: 1)
            if model.chatVisible { DiskChatView(chat: model.chat).frame(width: 410) }
            else { inspector.frame(width: 265) }
        }
    }
    var folderList: some View {
        VStack(spacing: 0) {
            HStack {
                Text("IN THIS FOLDER").font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1.5)
                Spacer()
                TextField("Filter names…", text: $model.search).textFieldStyle(.plain).font(.system(size: 11)).frame(width: 130)
                Image(systemName: "magnifyingglass").font(.system(size: 10)).foregroundStyle(Brand.muted)
            }.padding(.bottom, 10)
            ScrollView {
                LazyVStack(spacing: 1) {
                    ForEach(model.visibleChildren.prefix(500)) { node in
                        HStack(spacing: 9) {
                            Button { model.selectedPath = node.path } label: {
                                HStack(spacing: 9) {
                                    RoundedRectangle(cornerRadius: 2).fill(Brand.color(node.path)).frame(width: 6, height: 18)
                                    Image(systemName: node.directory ? "folder" : "doc").foregroundStyle(Brand.muted)
                                    Text(node.name).lineLimit(1).truncationMode(.middle)
                                    Spacer()
                                    Text(formatBytes(model.allocated ? node.allocated : node.logical)).monospacedDigit().foregroundStyle(.white.opacity(0.75)).frame(width: 85, alignment: .trailing)
                                }.contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("\(node.name), \(formatBytes(model.allocated ? node.allocated : node.logical)), \(node.directory ? "folder" : "file")")
                            if node.directory {
                                Button { model.focus(node) } label: { Image(systemName: "arrow.up.left.and.arrow.down.right") }.buttonStyle(.plain).help("Focus folder")
                            }
                        }.font(.system(size: 11)).padding(.horizontal, 9).padding(.vertical, 7)
                            .background(model.selectedPath == node.path ? Brand.accent.opacity(0.09) : Color.white.opacity(0.015), in: RoundedRectangle(cornerRadius: 4))
                            .contentShape(Rectangle()).contextMenu { SelectionActionMenu(node: node) }

                    }
                    if model.visibleChildren.count > 500 { Text("Showing the 500 largest entries. Filter names to narrow the list.").font(.caption).foregroundStyle(Brand.muted) }
                }
            }
        }
    }
    var inspector: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("INSPECTOR").font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(2).foregroundStyle(Brand.muted)
                if let selected = model.selected {
                    Image(systemName: selected.directory ? "folder" : "doc").font(.system(size: 30, weight: .light)).foregroundStyle(Brand.accent).padding(.top, 6)
                    Text(selected.name).font(.system(size: 18, weight: .medium)).textSelection(.enabled)
                    Text(formatBytes(model.allocated ? selected.allocated : selected.logical)).font(.system(size: 30, weight: .light, design: .rounded)).monospacedDigit()
                    Text(selected.virtual == true ? "Grouped storage locations" : selected.path).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    detail("Allocated", formatBytes(selected.allocated), help: StorageHelp.allocated); detail("Logical", formatBytes(selected.logical), help: StorageHelp.logical); detail("Files", selected.files.formatted())
                    if model.scope == .ai { Text(AIStorage.category(selected)).font(.system(size: 10)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true) }
                    if let root = model.scan?.root, root.allocated > 0 { detail("Of scan", String(format: "%.2f%%", Double(selected.allocated) / Double(root.allocated) * 100)) }
                    Divider()
                    Text("ENCLOSING FOLDERS").font(.system(size: 8, weight: .semibold, design: .monospaced)).tracking(1.3).foregroundStyle(Brand.muted)
                    ForEach(ancestors(selected.path), id: \.self) { path in
                        Button { model.selectedPath = path } label: { HStack { Image(systemName: "folder"); Text(model.scan?.root.find(path)?.name ?? URL(fileURLWithPath: path).lastPathComponent).lineLimit(1); Spacer(); if let n = model.scan?.root.find(path) { Text(formatBytes(n.allocated)).font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted) } }.font(.system(size: 11)) }.buttonStyle(.plain).contextMenu { if let node = model.scan?.root.find(path) { SelectionActionMenu(node: node) } }
                    }
                    VStack(spacing: 9) {
                        ForEach(model.selectionActions(selected)) { action in
                            Button(action: action.run) { Label(action.title, systemImage: action.symbol).frame(maxWidth: .infinity) }
                                .disabled(!action.enabled)
                        }
                    }.controlSize(.small)
                    Text("File sizes can share APFS blocks. Allocated totals are estimates, not guaranteed reclaimable space.").font(.system(size: 10)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                } else { Text("Select a tile or folder to see its place in the bigger picture.").font(.caption).foregroundStyle(Brand.muted) }
            }.padding(22).frame(maxWidth: .infinity, alignment: .leading)
        }.background(Brand.panel.opacity(0.35), ignoresSafeAreaEdges: [])
    }
    func focus(_ path: String) { if let node = model.scan?.root.find(path) { model.focus(node) } }
    var folderBreadcrumb: some View {
        HStack(spacing: 9) {
            if model.canGoBack {
                Button { model.up() } label: { Image(systemName: "chevron.left").font(.system(size: 12, weight: .medium)).frame(width: 20, height: 24) }
                    .disabled(model.loadingScope).buttonStyle(.plain).accessibilityLabel("Up one folder").studi0Help("Go up one folder")
            }
            Image(systemName: "folder").foregroundStyle(Brand.accent)
            Text(model.focused.map { $0.virtual == true || $0.path == "/" ? $0.name : $0.path.replacingOccurrences(of: NSHomeDirectory(), with: "~") } ?? (model.loadingScope ? model.loadingLocation : model.activeFolder?.name ?? model.scope.title))
                .font(.system(size: 10, design: .monospaced)).lineLimit(1).truncationMode(.middle).frame(minWidth: 80, maxWidth: .infinity, alignment: .leading)
        }
    }
    var chartSelectors: some View {
        HStack(spacing: 5) {
            StudioSegments(items: ["Map", "Bars", "Age"], selection: $model.visualization)
            Rectangle().fill(Brand.line).frame(width: 1, height: 16).padding(.horizontal, 5)
            StudioSegments(items: ["Allocated", "Logical"], selection: Binding(get: { model.allocated ? "Allocated" : "Logical" }, set: { model.allocated = $0 == "Allocated" }), explanations: ["Allocated": StorageHelp.allocated, "Logical": StorageHelp.logical])
        }
    }
    var scanActions: some View {
        HStack(spacing: 8) {
            if model.scanning {
                ScanSearchlight(compact: true).studi0Help(model.progress)
                Button("Cancel scan") { model.scanner?.cancel() }
            } else {
                if model.scope == .development { Button { model.chooseDevelopmentFolder() } label: { Image(systemName: "folder.badge.gearshape") }.studi0Help("Change development folder") }
                if let folder = model.activeFolder { Button { model.editingFolderID = folder.id } label: { Image(systemName: "slider.horizontal.3") }.accessibilityLabel("Edit folder tab") }
                Button { model.loadingScope ? model.rescanInstead() : model.scanCurrentScope() } label: { Image(systemName: "arrow.clockwise") }.accessibilityLabel("Rescan current folder").studi0Help(model.folderOffline ? "Reconnect this folder to rescan" : "Rescan current folder").disabled(model.folderOffline)
                Button { model.scanViewedFolder() } label: { Label("Scan folder", systemImage: "plus") }
                    .buttonStyle(Studi0ButtonStyle(primary: true)).studi0Help(model.viewedFolderScanHelp)
                    .disabled(model.loadingScope || model.folderOffline)
                Button { model.chooseFolder() } label: { Image(systemName: "folder") }
                    .accessibilityLabel("Choose another folder").studi0Help("Choose another folder…")
            }
        }.fixedSize()
    }
    func ancestors(_ path: String) -> [String] {
        guard let root = model.scan?.root else { return [] }
        func trail(_ node: DiskNode, _ parents: [String]) -> [String]? {
            if node.path == path { return parents }
            guard node.virtual == true || PathSafety.contains(path, in: node.path) else { return nil }
            for child in node.children { if let found = trail(child, parents + [node.path]) { return found } }
            return nil
        }
        return Array((trail(root, []) ?? []).reversed().prefix(12))
    }
    func detail(_ label: String, _ value: String, help: String? = nil) -> some View {
        HStack(spacing: 5) { Text(label).foregroundStyle(Brand.muted).studi0Help(help); Spacer(); Text(value).monospacedDigit() }.font(.system(size: 11))
    }
    var footerStatus: String {
        if model.loadingScope { return "Loading scan…" }
        if model.scanning { return "Scanning…" }
        return model.scan.map { $0.complete ? "Scan complete" : "Partial scan" } ?? "Ready to scan"
    }
    var footerDetails: String {
        if model.scanning { return model.progress }
        guard let scan = model.scan else { return "Choose a folder to map its disk usage." }
        var details = "\(scan.omitted.formatted()) entries omitted · \(String(format: "%.1f", scan.duration)) seconds\nScanned \(scan.date.formatted(date: .abbreviated, time: .shortened))"
        if scan.detailDepth != nil { details += "\nDeep folders are summarized. Select a summarized folder and scan it in detail for a breakdown." }
        return details
    }
    var footer: some View {
        HStack(spacing: 8) {
            Circle().fill(model.scanning || model.loadingScope ? Brand.accent : model.scan == nil ? Brand.muted : model.scan?.complete == true ? Color.green.opacity(0.7) : Color.orange).frame(width: 5, height: 5)
            Text(footerStatus).studi0Help(footerDetails)
            Spacer(minLength: 16)
            if let scan = model.scan, !model.scanning, !model.loadingScope {
                Text("Scanned " + scan.date.formatted(.relative(presentation: .named, unitsStyle: .abbreviated)))
                    .studi0Help(scan.date.formatted(date: .complete, time: .shortened))
                if !scan.warnings.isEmpty {
                    Rectangle().fill(Brand.line).frame(width: 1, height: 12).padding(.horizontal, 4)
                    Button { model.message = scan.warnings.joined(separator: "\n\n") } label: {
                        Label("\(scan.warnings.count) warnings", systemImage: "exclamationmark.triangle")
                    }.buttonStyle(.plain).foregroundStyle(.orange)
                }
            }
        }
        .font(.system(size: 10)).foregroundStyle(Brand.muted)
        .padding(.horizontal, 16).frame(height: 32)
        .background(Brand.panel)
        .overlay(alignment: .top) { Rectangle().fill(Brand.line).frame(height: 1) }
    }

}
struct MetricCard: View {
    let label: String; let value: String; let detail: String; let symbol: String
    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack { Text(label).font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(1.5).foregroundStyle(Brand.muted); Spacer(); Image(systemName: symbol).font(.system(size: 12)).foregroundStyle(Brand.accent.opacity(0.7)) }
            Text(value).font(.system(size: 22, weight: .light, design: .rounded)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text(detail).font(.system(size: 10)).foregroundStyle(Brand.muted)
        }.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.line))
    }
}
