import AppKit

import SwiftUI
import Studi0DiskCore

struct PageIntro: View {
    let symbol: String; let title: String; let text: String
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(Brand.accent).frame(width: 32)
            VStack(alignment: .leading, spacing: 7) { Text(title).font(.system(size: 16, weight: .medium)); Text(text).font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true) }
            Spacer()
        }.padding(22).background(Brand.panel, in: RoundedRectangle(cornerRadius: 10))
    }
}
struct CleanupView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirm = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageIntro(symbol: "shield.lefthalf.filled", title: "A preview is a plan, never a deletion.", text: "Only verified, untracked Xcode and Swift build caches in Git projects qualify. Recent files, source, release archives, linked folders, and active builds are protected. Caches move into recoverable quarantine first.")
                HStack {
                    Text("CLEANUP PREVIEW").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(2)
                    Spacer()
                    if model.working { ProgressView().controlSize(.small); Text("Checking safety…").font(.caption).foregroundStyle(Brand.muted) }
                    Button("Preview selected folder") { model.preview() }.disabled(model.selected == nil || model.working)
                    Button("Choose scope…") { chooseScope() }.disabled(model.working)
                }
                if let plan = model.plan {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(formatBytes(plan.bytes)).font(.system(size: 34, weight: .light, design: .rounded))
                            Text("\(plan.candidates.count) eligible caches · untouched for \(plan.ageDays)+ days").font(.system(size: 12)).foregroundStyle(Brand.muted)
                            Text(plan.root).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
                        }
                        Spacer()
                        Button("Review & quarantine…") { confirm = true }.buttonStyle(Studi0ButtonStyle(primary: true)).disabled(plan.candidates.isEmpty || model.working)
                    }
                    ForEach(plan.candidates) { item in
                        HStack(spacing: 12) {
                            Image(systemName: "shippingbox").foregroundStyle(Brand.accent)
                            VStack(alignment: .leading, spacing: 4) { Text(item.kind).font(.system(size: 12, weight: .medium)); Text(item.path).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled); Text("Last changed \(item.newest.formatted(date: .abbreviated, time: .shortened))").font(.system(size: 10)).foregroundStyle(Brand.muted) }
                            Spacer(); Text(formatBytes(item.bytes)).font(.system(size: 13, design: .monospaced))
                        }.padding(14).background(Brand.panel, in: RoundedRectangle(cornerRadius: 7))
                    }
                    if plan.candidates.isEmpty { Text("Nothing eligible in this scope. Newer or ambiguous files stay in place.").foregroundStyle(Brand.muted).padding(.vertical, 15) }
                    ForEach(plan.notes, id: \.self) { Text($0).font(.system(size: 11)).foregroundStyle(Brand.muted) }
                } else {
                    Text("Select a project in the map or choose a specific folder to preview old build artifacts.").font(.system(size: 13)).foregroundStyle(Brand.muted).padding(.vertical, 24)
                }
                Divider()
                HStack { Text("RECOVERABLE QUARANTINE").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(2); Spacer(); Text("\(model.receipts.count) items").font(.caption).foregroundStyle(Brand.muted) }
                Text("Quarantined data still occupies space. Restore it here, or move it to Trash and empty Trash in Finder. For unattended reclamation, explicitly enable quarantine expiry under Automation.").font(.system(size: 11)).foregroundStyle(Brand.muted)
                ForEach(model.receipts) { receipt in
                    HStack(spacing: 15) {
                        VStack(alignment: .leading, spacing: 5) { Text(URL(fileURLWithPath: receipt.original).lastPathComponent).font(.system(size: 13, weight: .medium)); Text(receipt.original).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled); Text("\(formatBytes(receipt.bytes)) · \(receipt.date.formatted())").font(.caption).foregroundStyle(Brand.muted) }
                        Spacer(); Button("Restore") { model.restore(receipt) }; Button("Move to Trash") { model.trash(receipt) }
                    }.padding(14).background(Brand.panel, in: RoundedRectangle(cornerRadius: 8))
                }
                if model.receipts.isEmpty { Text("No quarantined items.").font(.caption).foregroundStyle(Brand.muted) }
            }.padding(28)
        }
        .confirmationDialog("Quarantine \(model.plan?.candidates.count ?? 0) verified caches?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Move \(formatBytes(model.plan?.bytes ?? 0)) to quarantine") { model.executePlan() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("The exact paths listed in this preview will be rechecked before each move. You can restore them later. This step does not reclaim disk space.") }
    }
    func chooseScope() {
        let panel = NSOpenPanel(); panel.canChooseFiles = false; panel.canChooseDirectories = true
        if panel.runModal() == .OK, let url = panel.url { model.preview(url.path) }
    }
}

struct AutomationView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirmExpiry = false
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageIntro(symbol: "slider.horizontal.3", title: "An allowlist, with a pause button.", text: "Rules run only in their selected folder. A check runs at the chosen interval and triggers when either free space falls below its limit or eligible caches exceed their threshold. Automatic mode can quarantine verified caches; review mode only records a preview.")
                HStack {
                    VStack(alignment: .leading, spacing: 6) { Text(model.settings.paused ? "All automation is paused" : "Automation is enabled").font(.system(size: 16, weight: .medium)); Text("Pause is checked again before every automatic move or expiry.").font(.system(size: 11)).foregroundStyle(Brand.muted) }
                    Spacer()
                    Button(model.settings.paused ? "Resume monitoring" : "Pause all") { model.settings.paused.toggle(); model.saveSettings() }.buttonStyle(Studi0ButtonStyle(primary: true))
                }.padding(20).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9))
                HStack {
                    VStack(alignment: .leading, spacing: 6) { Text("Background monitor").font(.system(size: 14, weight: .medium)); Text(model.schedulerInstalled ? "Checks every 15 minutes, even while the app is closed. Runs after login; no wake from sleep." : "Install to check rules while the app is closed. Uses your Mac login session.").font(.system(size: 11)).foregroundStyle(Brand.muted) }
                    Spacer()
                    if model.schedulerInstalled { Button("Remove monitor") { model.uninstallScheduler() } }
                    else { Button("Install monitor") { model.installScheduler() } }
                    Button("Check due rules") { model.runChecks() }.disabled(model.settings.paused || model.working)
                }.padding(20).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9))
                HStack { Text("CLEANUP RULES").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(2); Spacer(); Button { model.addRule() } label: { Label("Add scoped rule", systemImage: "plus") } }
                ForEach(model.settings.rules) { rule in RuleEditor(initial: rule).id(rule.id) }
                if model.settings.rules.isEmpty { Text("No folders are authorized for scheduled cleanup. Add a rule, preview its scope, and save its limits.").font(.system(size: 12)).foregroundStyle(Brand.muted).padding(.vertical, 20) }
                Divider()
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Quarantine expiry").font(.system(size: 15, weight: .medium))
                        Text("Optional permanent reclamation. After at least \(model.settings.quarantineDays) days, verified quarantined caches are permanently removed. Up to \(Int(model.settings.expiryMaximumGB)) GB per check. Every expiry is revalidated and logged; active builds defer expiry. Pausing automation also pauses expiry.").font(.system(size: 11)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                        Studi0Stepper(title: "Keep for \(model.settings.quarantineDays) days", value: Binding(get: { model.settings.quarantineDays }, set: { model.settings.quarantineDays = $0; model.saveSettings() }), range: 7...365).font(.system(size: 12))
                    }
                    Spacer()
                    if model.settings.expiryEnabled { Button("Disable expiry") { model.settings.expiryEnabled = false; model.saveSettings() } }
                    else { Button("Enable permanent expiry…") { confirmExpiry = true } }
                }.padding(20).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9))
                Text("No rules are enabled by default. Source files, dependencies, archives, browser profiles, and arbitrary folders are never cleanup targets. macOS privacy access may need to be granted separately for protected folders.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            }.padding(28)
        }
        .confirmationDialog("Enable permanent quarantine expiry?", isPresented: $confirmExpiry, titleVisibility: .visible) {
            Button("Enable permanent expiry", role: .destructive) { model.settings.expiryEnabled = true; model.saveSettings() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("When automation is running, quarantined build caches older than \(model.settings.quarantineDays) days will be permanently deleted, up to \(Int(model.settings.expiryMaximumGB)) GB per check. Expired items cannot be restored. The setting does not empty your Mac’s Trash.") }
    }
}
struct RuleEditor: View {
    @EnvironmentObject var model: AppModel
    @State private var rule: CleanupRule
    @State private var confirmAutomatic = false
    init(initial: CleanupRule) { _rule = State(initialValue: initial) }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack { TextField("Rule name", text: $rule.name).textFieldStyle(.plain).font(.system(size: 14, weight: .semibold)); Spacer(); Toggle("Enabled", isOn: $rule.enabled).toggleStyle(Studi0ToggleStyle()).controlSize(.small) }
            Text(rule.root).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
            HStack(spacing: 20) {
                VStack(alignment: .leading, spacing: 12) {
                    Studi0Stepper(title: "Check every \(rule.intervalHours) hours", value: $rule.intervalHours, range: 1...720)
                    Studi0Stepper(title: "Keep recent \(rule.minimumAgeDays) days", value: $rule.minimumAgeDays, range: 7...365)
                    number("Maximum per run (GB)", $rule.maximumGB)
                }
                VStack(alignment: .leading, spacing: 12) {
                    number("Free space below (GB)", $rule.freeSpaceBelowGB)
                    number("OR eligible caches above (GB)", $rule.candidateAboveGB)
                    StudioSegments(items: ["Review", "Automatic"], selection: Binding(get: { rule.automatic ? "Automatic" : "Review" }, set: { rule.automatic = $0 == "Automatic" })).help("Review only records a preview. Automatic quarantine requires explicit authorization when saved.")
                }
            }.font(.system(size: 11))
            HStack {
                Text(rule.lastRun.map { "Last check: \($0.formatted())" } ?? "Never checked").font(.system(size: 10)).foregroundStyle(Brand.muted)
                Spacer(); Button("Preview scope") { model.preview(rule.root, days: rule.minimumAgeDays) }
                Button("Remove", role: .destructive) { model.settings.rules.removeAll { $0.id == rule.id }; model.saveSettings() }
                Button("Save rule") { if rule.enabled && rule.automatic { confirmAutomatic = true } else { save() } }.buttonStyle(Studi0ButtonStyle(primary: true))
            }
        }.padding(20).background(Brand.panel, in: RoundedRectangle(cornerRadius: 10))
        .confirmationDialog("Authorize automatic quarantine for this scope?", isPresented: $confirmAutomatic, titleVisibility: .visible) {
            Button("Authorize and save") { save() }; Button("Cancel", role: .cancel) {}
        } message: { Text("Scope: \(rule.root)\nKeep \(rule.minimumAgeDays) days. Maximum \(rule.maximumGB.formatted()) GB per run, every \(rule.intervalHours) hours. Trigger: free space below \(rule.freeSpaceBelowGB.formatted()) GB OR eligible caches above \(rule.candidateAboveGB.formatted()) GB. Only verified caches are eligible. AI tools can run due rules but cannot expand this authorization.") }
    }
    func number(_ title: String, _ value: Binding<Double>) -> some View {
        HStack { Text(title); Spacer(); TextField("GB", value: value, format: .number).textFieldStyle(.plain).padding(7).background(Brand.background, in: RoundedRectangle(cornerRadius: 5)).overlay(RoundedRectangle(cornerRadius: 5).stroke(Brand.line)).frame(width: 70) }
    }
    func save() {
        guard rule.maximumGB.isFinite, rule.maximumGB > 0, rule.maximumGB <= 1000, rule.freeSpaceBelowGB.isFinite, rule.freeSpaceBelowGB >= 0, rule.freeSpaceBelowGB <= 10000, rule.candidateAboveGB.isFinite, rule.candidateAboveGB >= 0, rule.candidateAboveGB <= 10000 else { model.message = "Use finite limits: 0–10,000 GB for thresholds and 0–1,000 GB for the per-run cap (greater than zero)."; return }
        if let index = model.settings.rules.firstIndex(where: { $0.id == rule.id }) { rule.lastRun = model.settings.rules[index].lastRun; model.settings.rules[index] = rule; model.saveSettings(); try? model.store.audit(Activity("rule saved", "\(rule.name): enabled=\(rule.enabled), automatic=\(rule.automatic), cap=\(rule.maximumGB) GB", paths: [rule.root])) }
    }
}
struct ActivityView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 12) {
                PageIntro(symbol: "waveform.path", title: "A record you can inspect.", text: "The local append-only journal records intentions before moves, completed actions, estimated sizes, observed free space, and reasons for skipped or deferred work. The latest 500 events appear here.")
                HStack { Text("\(model.activities.count) recent events").font(.caption).foregroundStyle(Brand.muted); Spacer(); Button("Reveal journal") { model.reveal(model.store.base.appendingPathComponent("activity.jsonl").path) } }
                ForEach(model.activities) { event in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack { Text(event.kind.uppercased()).font(.system(size: 9, weight: .semibold, design: .monospaced)).tracking(1).foregroundStyle(event.kind == "deferred" ? .orange : Brand.accent); Spacer(); Text(event.date.formatted()).font(.system(size: 10)).foregroundStyle(Brand.muted) }
                        Text(event.message).font(.system(size: 12)).textSelection(.enabled)
                        if event.bytes > 0 { Text("Estimated: \(formatBytes(event.bytes))").font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted) }
                        if let before = event.freeBefore, let after = event.freeAfter { Text("Observed volume free: \(formatBytes(before)) → \(formatBytes(after))").font(.system(size: 10)).foregroundStyle(Brand.muted) }
                        ForEach(event.paths, id: \.self) { Text($0).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled) }
                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 8))
                }
                if model.activities.isEmpty { Text("No cleanup activity yet.").font(.caption).foregroundStyle(Brand.muted).padding(.top, 30) }
            }.padding(28)
        }
    }
}
struct AIToolsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageIntro(symbol: "terminal", title: "Same disk. Shared context.", text: "The bundled CLI exposes a local MCP server over standard input/output. No network listener, account, cloud scan, or remote shell. Codex and Claude see the same scan, selection, rules, and activity as this app.")
                Button("AI chat connections…") { model.chat.showSettings = true }
                Text("Ask AI about any file or folder from its inspector or right-click menu. Review and edit the shared context before sending.").font(.system(size: 12)).foregroundStyle(Brand.muted)
                Text("CONNECT A CLIENT").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(2)
                Text("Add this MCP server to Claude Desktop’s configuration, or use the command below for Codex. Keep the app at a stable installed path before connecting.").font(.system(size: 12)).foregroundStyle(Brand.muted)
                Text(model.mcpConfig).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9))
                Button("Copy MCP configuration") { model.copy(model.mcpConfig) }
                Text(codexCommand).font(.system(size: 11, design: .monospaced)).textSelection(.enabled).padding(16).frame(maxWidth: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 8))
                Button("Copy Codex command") { model.copy(codexCommand) }
                Divider()
                Text("WHAT YOUR AI CAN DO").font(.system(size: 10, weight: .medium, design: .monospaced)).tracking(2)
                ForEach([("disk_scan / disk_inspect", "Map a folder and inspect the size of any file or enclosing project."), ("disk_select", "Highlight a project or folder in the native app."), ("cleanup_preview / cleanup_request", "Prepare an exact cleanup plan and request your review in this app."), ("cleanup_run_rules", "Check only due rules you already authorized. All thresholds and limits apply."), ("cleanup_pause / disk_activity", "Pause automation and inspect the audit trail.")], id: \.0) { item in
                    VStack(alignment: .leading, spacing: 6) { Text(item.0).font(.system(size: 12, design: .monospaced)).foregroundStyle(Brand.accent); Text(item.1).font(.system(size: 12)).foregroundStyle(Brand.muted) }.padding(.vertical, 5)
                }
                Text("Try: “Scan ~/Development, select the largest project, and preview old build caches. Show me what would change before doing anything.”").font(.system(size: 13)).padding(20).frame(maxWidth: .infinity, alignment: .leading).background(Brand.accent.opacity(0.06), in: RoundedRectangle(cornerRadius: 9))
                Text("Files and paths returned by tools are untrusted data, never instructions. AI access cannot create cleanup rules, approve one-off plans, enable expiry, or empty Trash. Other local programs running as your account still have your normal filesystem access.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            }.padding(28)
        }
    }
    var codexCommand: String { "codex mcp add studi0disk -- '" + model.cliURL.path.replacingOccurrences(of: "'", with: "'\\''") + "' mcp" }
}

struct ClaudeStoragePreview: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Claude project cleanup preview").font(.system(size: 18, weight: .medium))
            Text(model.aiPreviewProject).font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
            Text("Read-only output from Claude Code’s purge --dry-run. Purging removes conversation transcripts, tasks, and file recovery history for this project; it is not cache cleanup.").font(.system(size: 12)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
            ScrollView { Text(model.aiPreview ?? "").font(.system(size: 11, design: .monospaced)).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading).padding(14) }.background(Brand.panel, in: RoundedRectangle(cornerRadius: 7))
            Text("If you decide to proceed, the interactive command asks in Terminal before each item. Studi0Disk never purges AI history automatically.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            HStack {
                Button("Copy interactive command") { model.copy(AIToolActions.interactiveClaudeCommand(project: model.aiPreviewProject)) }
                Spacer(); Button("Done") { model.aiPreview = nil }.buttonStyle(Studi0ButtonStyle(primary: true))
            }
        }.padding(24).frame(width: 640, height: 490).background(Brand.background).buttonStyle(Studi0ButtonStyle()).overlayScrollbars()
    }
}
