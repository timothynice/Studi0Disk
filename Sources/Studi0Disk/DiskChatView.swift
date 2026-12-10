import SwiftUI
import AppKit
import Studi0DiskCore

struct DiskChatView: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject var chat: DiskChatModel
    @State private var confirmSelection = false
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Label("Ask about this", systemImage: "text.bubble").font(.system(size: 14, weight: .medium))
                Spacer()
                Button { chat.showSettings = true } label: { Image(systemName: "slider.horizontal.3") }.help("AI connections")
                Button { model.chatVisible = false } label: { Image(systemName: "xmark") }.help("Close chat")
            }.padding(16)
            VStack(alignment: .leading, spacing: 7) {
                Text(chat.node?.name ?? "Selection").font(.system(size: 15, weight: .medium))
                Text(chat.node?.path ?? "").font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled).lineLimit(2).truncationMode(.middle)
                HStack {
                    Text(chat.settings.provider == "API / Local model" ? chat.settings.connection.model : chat.settings.provider).lineLimit(1)
                    Spacer()
                    Text("Read-only").foregroundStyle(Brand.accent)
                }.font(.system(size: 10))
                if model.selected?.path != chat.node?.path {
                    Button("Use current selection…") { confirmSelection = true }.disabled(chat.busy || chat.inspecting)
                }
            }.padding(.horizontal, 16).padding(.bottom, 12)
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        DisclosureGroup(isExpanded: $chat.showContext) {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Review or edit the metadata and attachments sent with every question. Editing this does not change files.").font(.caption).foregroundStyle(Brand.muted)
                                TextEditor(text: $chat.context).font(.system(size: 10, design: .monospaced)).frame(height: 150).scrollContentBackground(.hidden).padding(6).background(Brand.background, in: RoundedRectangle(cornerRadius: 6)).accessibilityLabel("Context being shared")
                                Text("Your background / priorities").font(.caption)
                                TextEditor(text: $chat.notes).font(.system(size: 12)).frame(height: 65).scrollContentBackground(.hidden).padding(6).background(Brand.background, in: RoundedRectangle(cornerRadius: 6)).accessibilityLabel("Additional context")
                                HStack {
                                    Button("Attach text…") { chat.attachText() }
                                    if chat.inspecting { Button("Cancel inspection") { chat.cancelInspection() } }
                                    else { Button("Inspect folder") { chat.inspect() }.disabled(chat.node?.directory != true || chat.node?.virtual == true) }
                                }.controlSize(.small)
                                if chat.inspecting { ProgressView("Reading folder metadata…").controlSize(.small) }
                                Text("Only the context shown here is shared. Codex and Claude connections send it to their service; local endpoints receive it on this Mac.").font(.system(size: 10)).foregroundStyle(Brand.muted)
                            }.disabled(chat.busy)
                        } label: { Text("Context being shared").font(.system(size: 12, weight: .medium)) }
                        if chat.turns.isEmpty {
                            Text("Understand this item before deciding what to remove.").font(.system(size: 13)).foregroundStyle(Brand.muted)
                            ForEach(["What is this file or folder?", "What accounts for its size?", "Can I delete it, and what would be impacted?", "What is the safest way to reclaim space here?"], id: \.self) { question in
                                Button(question) { chat.question = question; chat.send() }.font(.system(size: 12)).disabled(chat.busy || chat.inspecting)
                            }
                        }
                        ForEach(chat.turns) { turn in
                            VStack(alignment: .leading, spacing: 6) {
                                Text(turn.role == "user" ? "YOU" : "ASSISTANT").font(.system(size: 9, weight: .semibold, design: .monospaced)).foregroundStyle(turn.role == "user" ? Brand.accent : Brand.muted)
                                Text(turn.text).font(.system(size: 12)).textSelection(.enabled).fixedSize(horizontal: false, vertical: true)
                            }.padding(12).frame(maxWidth: .infinity, alignment: .leading).background(turn.role == "user" ? Brand.accent.opacity(0.05) : Brand.background.opacity(0.5), in: RoundedRectangle(cornerRadius: 8))
                        }
                        if chat.busy {
                            VStack(alignment: .leading, spacing: 8) {
                                ProgressView("Investigating supplied context…").controlSize(.small)
                                if !chat.answer.isEmpty { Text(chat.answer).font(.system(size: 12)).textSelection(.enabled) }
                            }
                        }
                        if let error = chat.error { Text(error).font(.system(size: 11)).foregroundStyle(.orange).textSelection(.enabled) }
                        Color.clear.frame(height: 1).id("end")
                    }.padding(16)
                }
                .onChange(of: chat.turns.count) { withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
                .onChange(of: chat.busy) { _, busy in if busy { withAnimation { proxy.scrollTo("end", anchor: .bottom) } } }
            }
            Divider()
            VStack(spacing: 9) {
                TextEditor(text: $chat.question).font(.system(size: 12)).frame(height: 65).scrollContentBackground(.hidden).padding(6).background(Brand.background, in: RoundedRectangle(cornerRadius: 6)).accessibilityLabel("Ask a question")
                HStack {
                    Button("New chat") { chat.newConversation() }.disabled(chat.busy)
                    Spacer()
                    if chat.busy { Button("Stop") { chat.stop() } }
                    else { Button("Ask AI") { chat.send() }.buttonStyle(Studi0ButtonStyle(primary: true)).disabled(chat.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || chat.inspecting) }
                }.controlSize(.small)
                Text("Answers do not authorize cleanup. Review exact targets in Cleanup.").font(.system(size: 10)).foregroundStyle(Brand.muted)
            }.padding(16)
        }.background(Brand.panel.opacity(0.35), ignoresSafeAreaEdges: []).overlayScrollbars()
        .confirmationDialog("Start a chat about the current selection? This replaces this conversation and its edited context.", isPresented: $confirmSelection) {
            Button("Use current selection") { if let node = model.selected { chat.attach(node, snapshot: model.scan) } }
        }
    }
}

struct DiskAIConnectionView: View {
    @ObservedObject var chat: DiskChatModel
    @Environment(\.dismiss) private var dismiss
    @State private var draft = DiskAISettings()
    @State private var key = ""
    @State private var removeKey = false
    @State private var error: String?
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("AI connections").font(.system(size: 20, weight: .medium))
            Text("Use your signed-in CLI or your own model server, as in Feather.").font(.system(size: 12)).foregroundStyle(Brand.muted)
            Picker("Provider", selection: $draft.provider) {
                Text("Codex").tag("Codex")
                Text("Claude Code").tag("Claude Code")
                Text("API / Local model").tag("API / Local model")
            }
            if draft.provider == "API / Local model" {
                TextField("API base URL", text: $draft.connection.baseURL)
                HStack {
                    Button("Ollama") { draft.connection.baseURL = "http://localhost:11434/v1" }
                    Button("LM Studio") { draft.connection.baseURL = "http://localhost:1234/v1" }
                    Button("Import Feather…") { importFeather() }
                }.controlSize(.small)
                TextField("Model identifier", text: $draft.connection.model)
                SecureField("API key — blank keeps saved key", text: $key)
                Toggle("Remove this endpoint’s saved key", isOn: $removeKey)
                Text("OpenAI-compatible Chat Completions. Start your local server and load a model separately. Keys are stored in this Mac’s Keychain. Import copies connection settings only.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            } else {
                Text("Requires a current, signed-in \(draft.provider) CLI. Requests run in an isolated temporary folder, with filesystem tools and external MCP connections disabled. Existing CLI authentication is reused.").font(.system(size: 12)).foregroundStyle(Brand.muted)
                Text(DiskChatProcess.executable(draft.provider) == nil ? "CLI not found" : "CLI found on this Mac").font(.caption).foregroundStyle(DiskChatProcess.executable(draft.provider) == nil ? .orange : Brand.accent)
            }
            Text("Remote providers receive your conversation and the context you choose to share. Provider usage charges or account limits may apply; API access can be separate from chat subscriptions.").font(.system(size: 11)).foregroundStyle(Brand.muted)
            if let error { Text(error).foregroundStyle(.orange).font(.caption) }
            HStack {
                Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
                Spacer()
                Button("Save connection") {
                    do { try chat.save(draft, newKey: key.trimmingCharacters(in: .whitespacesAndNewlines), removeKey: removeKey); dismiss() }
                    catch { self.error = error.localizedDescription }
                }.buttonStyle(Studi0ButtonStyle(primary: true)).keyboardShortcut(.defaultAction)
            }
        }.textFieldStyle(.roundedBorder).padding(24).frame(width: 490).background(Brand.panel).foregroundStyle(Brand.text)
        .onAppear { draft = chat.settings }
        .onChange(of: draft.connection.baseURL) { key = ""; removeKey = false }
        .onChange(of: key) { _, value in if !value.isEmpty { removeKey = false } }
    }
    private func importFeather() {
        let panel = NSOpenPanel(); panel.canChooseDirectories = false
        panel.directoryURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Feather")
        panel.message = "Choose Feather’s AIConnection.json. API keys are not copied."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do { draft.connection = try JSONDecoder().decode(AIConnection.self, from: Data(contentsOf: url)); key = ""; removeKey = false }
        catch { self.error = "Could not read Feather connection settings." }
    }
}

// One observed presentation owner serves both the inspector and the AI Tools page.
struct AIConnectionPresentation: View {
    @ObservedObject var chat: DiskChatModel
    var body: some View {
        Color.clear.frame(width: 0, height: 0)
            .sheet(isPresented: $chat.showSettings) { DiskAIConnectionView(chat: chat) }
    }
}
