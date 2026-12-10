import AppKit
import SwiftUI
import Studi0DiskCore

struct SelectionAction: Identifiable {
    let id: String
    let title: String
    let symbol: String
    var enabled = true
    let run: () -> Void
}

extension AppModel {
    func selectionActions(_ node: DiskNode) -> [SelectionAction] {
        func action(_ id: String, _ title: String, _ symbol: String, enabled: Bool = true, _ work: @escaping () -> Void) -> SelectionAction {
            SelectionAction(id: id, title: title, symbol: symbol, enabled: enabled) { self.selectedPath = node.path; work() }
        }
        var result = [action("ask", "Ask AI about this…", "text.bubble") { self.askAI(node) }]
        if node.directory { result.append(action("focus", "Focus this folder", "arrow.up.left.and.arrow.down.right") { self.focus(node) }) }
        if node.virtual != true {
            result.append(action("reveal", "Reveal in Finder", "folder") { self.reveal(node.path) })
            result.append(action("copy", "Copy path", "doc.on.doc") { self.copy(node.path) })
            result.append(action("item-cleanup", "Review cleanup…", "shield.lefthalf.filled", enabled: !working) { self.assessCleanup(node.path) })
        }
        if scope == .ai {
            if let tool = AIStorage.tool(for: node.path), tool != "Hugging Face" {
                result.append(action("owner", "Manage in owning tool", "arrow.up.forward.app") { self.openAITool() })
            }
            if AIStorage.tool(for: node.path) == "Claude" {
                result.append(action("claude", "Preview Claude project cleanup…", "text.magnifyingglass", enabled: !working) { self.previewClaudeCleanup() })
            }
            result.append(action("review", "Copy storage review request", "text.bubble") { self.copyAIReview() })
        } else {
            let path = node.directory ? node.path : URL(fileURLWithPath: node.path).deletingLastPathComponent().path
            result.append(action("cleanup", "Find old build artifacts…", "sparkles", enabled: !working && node.virtual != true && (try? PathSafety.safeRoot(path)) != nil) { self.preview(path) })
        }
        if scan?.detailDepth != nil, node.directory, node.children.isEmpty, node.files > 0, node.virtual != true {
            result.append(action("detail", "Scan folder in detail", "magnifyingglass", enabled: !scanning) { self.detailedScan() })
        }
        return result
    }
    func enclosingNodes(_ node: DiskNode) -> [DiskNode] {
        var result: [DiskNode] = [], current = node
        while result.count < 12, let parent = scan?.root.parent(of: current.path) {
            result.append(parent); current = parent
        }
        return result
    }
    func selectionMenu(_ path: String) -> NSMenu? {
        guard let node = scan?.root.find(path) else { return nil }
        selectedPath = path
        let menu = NSMenu(); menu.autoenablesItems = false
        for action in selectionActions(node) {
            let item = ClosureMenuItem(action)
            menu.addItem(item)
        }
        let parents = enclosingNodes(node)
        if !parents.isEmpty {
            let parentMenu = NSMenu(); parentMenu.autoenablesItems = false
            for parent in parents {
                parentMenu.addItem(ClosureMenuItem(SelectionAction(id: parent.path, title: parent.name + " · " + formatBytes(parent.allocated), symbol: "folder") { self.selectedPath = parent.path }))
            }
            let item = NSMenuItem(title: "Enclosing folders", action: nil, keyEquivalent: ""); item.submenu = parentMenu
            menu.addItem(.separator()); menu.addItem(item)
        }
        return menu
    }
    func askAI(_ node: DiskNode) {
        chat.attach(node, snapshot: scan)
        chat.showContext = false
        chatVisible = true
        section = "Overview"
    }
}

private final class ClosureMenuItem: NSMenuItem {
    private let work: () -> Void
    init(_ action: SelectionAction) {
        work = action.run
        super.init(title: action.title, action: #selector(invoke), keyEquivalent: "")
        target = self; isEnabled = action.enabled
        image = NSImage(systemSymbolName: action.symbol, accessibilityDescription: nil)
    }
    required init(coder: NSCoder) { fatalError("Not supported") }
    @objc private func invoke() { work() }
}

struct SelectionActionMenu: View {
    @EnvironmentObject var model: AppModel
    let node: DiskNode
    var body: some View {
        ForEach(model.selectionActions(node)) { action in
            Button(action: action.run) { Label(action.title, systemImage: action.symbol) }.disabled(!action.enabled)
        }
        let parents = model.enclosingNodes(node)
        if !parents.isEmpty {
            Divider()
            Menu("Enclosing folders") {
                ForEach(parents) { parent in
                    Button(parent.name + " · " + formatBytes(parent.allocated)) { model.selectedPath = parent.path }
                }
            }
        }
    }
}
