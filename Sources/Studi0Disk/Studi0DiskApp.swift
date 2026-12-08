import SwiftUI
import AppKit

@main struct Studi0DiskApp: App {
    @StateObject private var model = AppModel()
    var body: some Scene {
        WindowGroup("Studi0Disk") {
            ContentView().environmentObject(model).preferredColorScheme(.dark).tint(Brand.accent)
                .frame(minWidth: 1100, minHeight: 720)
                .alert("Studi0Disk", isPresented: Binding(get: { model.message != nil }, set: { if !$0 { model.message = nil } })) {
                    Button("OK") { model.message = nil }
                } message: { Text(model.message ?? "") }
        }
        .defaultSize(width: 1440, height: 920)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) { Button("Scan Folder…") { model.chooseFolder() }.keyboardShortcut("o") }
            CommandMenu("Disk") {
                Button("Full Disk") { model.selectScope(.fullDisk) }
                Button("Development") { model.selectScope(.development) }
                Button("AI Storage") { model.selectScope(.ai) }
                Button("Refresh Scan") { model.scanCurrentScope() }.keyboardShortcut("r")
                Button("Select Enclosing Folder") { model.selectParent() }.keyboardShortcut(.upArrow, modifiers: [.command])
                Button("Focus Selection") { if let node = model.selected { model.focus(node) } }.keyboardShortcut(.return, modifiers: [.command])
                Button("AI Connections…") { model.chat.showSettings = true }
                Button("Pause All Automation") { model.settings.paused = true; model.saveSettings() }
            }
        }
        MenuBarExtra("Studi0Disk", systemImage: "square.grid.3x3.square") {
            Text("\(model.free.formatted(.byteCount(style: .file))) free")
            Button("Show Studi0Disk") { NSApplication.shared.activate(ignoringOtherApps: true); NSApplication.shared.windows.first?.makeKeyAndOrderFront(nil) }
            Button("Scan Folder…") { model.chooseFolder() }
            Divider()
            Text(model.settings.paused ? "Automation paused" : "Automation monitoring")
            Button("Pause Automation") { model.settings.paused = true; model.saveSettings() }
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
    }
}
enum Brand {
    static let version = "v" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.4.0")
    static let accent = Color(red: 1, green: 250.0/255, blue: 122.0/255)
    // Shared slate family, sampled from the Stud0Gen reference.
    static let background = Color(red: 34/255.0, green: 38/255.0, blue: 43/255.0)
    static let sidebar = Color(red: 36/255.0, green: 41/255.0, blue: 48/255.0)
    static let panel = Color(red: 44/255.0, green: 48/255.0, blue: 55/255.0)
    static let raised = Color(red: 46/255.0, green: 51/255.0, blue: 58/255.0)
    static let text = Color(red: 221/255.0, green: 223/255.0, blue: 226/255.0)
    static let muted = Color(red: 155/255.0, green: 160/255.0, blue: 166/255.0)
    static let line = Color.white.opacity(0.10)
    static let palette: [Color] = [Color(red: 0.70, green: 0.75, blue: 0.36), Color(red: 0.35, green: 0.57, blue: 0.52), Color(red: 0.35, green: 0.48, blue: 0.64), Color(red: 0.70, green: 0.48, blue: 0.34), Color(red: 0.55, green: 0.47, blue: 0.65), Color(red: 0.67, green: 0.62, blue: 0.38)]
    static func color(_ path: String) -> Color {
        // Stable across launches, unlike Swift's randomized hashValue.
        let hash = path.utf8.reduce(UInt64(5381)) { ($0 &* 33) &+ UInt64($1) }
        return palette[Int(hash % UInt64(palette.count))]
    }
}
