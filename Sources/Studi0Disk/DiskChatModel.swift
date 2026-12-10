import AppKit
import Security
import SwiftUI
import Studi0DiskCore

struct ChatTurn: Identifiable {
    let id = UUID()
    let role: String
    let text: String
}
struct DiskAISettings: Codable {
    var provider = "Codex"
    var connection = AIConnection()
}

@MainActor final class DiskChatModel: ObservableObject {
    @Published var settings = DiskAISettings()
    @Published var node: DiskNode?
    @Published var context = ""
    @Published var notes = ""
    @Published var question = ""
    @Published var turns: [ChatTurn] = []
    @Published var answer = ""
    @Published var busy = false
    @Published var inspecting = false
    @Published var error: String?
    @Published var showSettings = false
    @Published var showContext = false
    private var task: Task<Void, Never>?
    private var scanner: DiskScanner?
    private var generatedContext = ""
    private let file: URL
    private let client = AIChatClient()
    init(directory: URL) {
        file = directory.appendingPathComponent("ai-connection.json")
        if let data = try? Data(contentsOf: file), let value = try? JSONDecoder().decode(DiskAISettings.self, from: data) { settings = value }
    }
    func attach(_ value: DiskNode, snapshot: ScanSnapshot?) {
        // Reopening the same selection retains its conversation and edited context.
        if node?.path == value.path { return }
        stop(); scanner?.cancel(); scanner = nil; inspecting = false
        node = value; notes = ""; question = ""; turns = []; error = nil
        context = DiskChatContext.describe(value, date: snapshot?.date ?? Date(), complete: snapshot?.complete ?? false, omitted: snapshot?.omitted ?? 0)
        generatedContext = context
        showContext = false
    }
    func newConversation() { stop(); turns = []; error = nil }
    func stop() {
        task?.cancel(); task = nil
        if busy, turns.last?.role == "user" { question = turns.removeLast().text }
        busy = false; answer = ""
    }
    func cancelInspection() { scanner?.cancel() }
    func inspect() {
        guard let node, node.directory, node.virtual != true, !inspecting, !busy else { return }
        let scanner = DiskScanner(); self.scanner = scanner; inspecting = true; error = nil
        Task {
            do {
                let snapshot = try await Task.detached(priority: .utility) { try scanner.scan(node.path, limit: 200_000, storedDepth: 4) }.value
                guard self.scanner === scanner else { return }
                let fresh = DiskChatContext.describe(snapshot.root, date: snapshot.date, complete: snapshot.complete, omitted: snapshot.omitted)
                if !generatedContext.isEmpty, let range = context.range(of: generatedContext) { context.replaceSubrange(range, with: fresh) }
                else { context += "\n\nFRESH INSPECTION (newest evidence):\n" + fresh }
                generatedContext = fresh
            } catch { if self.scanner === scanner { self.error = error.localizedDescription } }
            if self.scanner === scanner { inspecting = false; self.scanner = nil }
        }
    }
    func attachText() {
        let panel = NSOpenPanel(); panel.allowsMultipleSelection = false; panel.canChooseDirectories = false
        panel.message = "Attach a UTF-8 text file (up to 128 KB). Its text will be visible in the editable context and sent with your question."
        guard panel.runModal() == .OK, let url = panel.url else { return }
        do {
            let handle = try FileHandle(forReadingFrom: url); defer { try? handle.close() }
            let data = try handle.read(upToCount: 131_073) ?? Data()
            guard data.count <= 131_072, let text = String(data: data, encoding: .utf8), !text.contains("\0") else { throw DiskError.message("Choose a UTF-8 text file no larger than 128 KB.") }
            context += "\n\nATTACHED TEXT: \(url.lastPathComponent)\n\(text)"
        } catch { self.error = error.localizedDescription }
    }
    private func keyQuery(_ connection: AIConnection) throws -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: "com.studi0disk.ai", kSecAttrAccount as String: try connection.endpoint.absoluteString, kSecAttrSynchronizable as String: false]
    }
    func key(_ connection: AIConnection) -> String? {
        guard var query = try? keyQuery(connection) else { return nil }
        query[kSecReturnData as String] = true; query[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
    func save(_ value: DiskAISettings, newKey: String, removeKey: Bool) throws {
        if value.provider == "API / Local model" { try value.connection.validate() }
        if removeKey || !newKey.isEmpty {
            let query = try keyQuery(value.connection)
            let status: OSStatus
            if removeKey { status = SecItemDelete(query as CFDictionary) }
            else {
                let update = [kSecValueData as String: Data(newKey.utf8)]
                let previous = SecItemUpdate(query as CFDictionary, update as CFDictionary)
                if previous == errSecItemNotFound {
                    var item = query; item.merge(update) { _, new in new }; item[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
                    status = SecItemAdd(item as CFDictionary, nil)
                } else { status = previous }
            }
            guard status == errSecSuccess || (removeKey && status == errSecItemNotFound) else { throw DiskError.message("Keychain could not save this credential (\(status)).") }
        }
        try JSONEncoder().encode(value).write(to: file, options: .atomic)
        try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
        settings = value; showSettings = false
    }
    func send() {
        let question = question.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !busy, !inspecting, node != nil else { return }
        guard context.utf8.count + notes.utf8.count + turns.reduce(0, { $0 + $1.text.utf8.count }) + question.utf8.count < 700_000 else { error = "Context and conversation are too large. Shorten the context or start a new conversation."; return }
        let settings = settings
        if settings.provider == "API / Local model" {
            do { try settings.connection.validate() } catch { self.error = error.localizedDescription; showSettings = true; return }
        }
        let messages = DiskChatContext.messages(context: context, notes: notes, conversation: turns.map { AIChatMessage(role: $0.role, content: $0.text) } + [AIChatMessage(role: "user", content: question)])
        let key = key(settings.connection)
        turns.append(ChatTurn(role: "user", text: question)); self.question = ""; busy = true; error = nil; answer = ""
        task = Task { [self] in
            do {
                let result: String
                if settings.provider == "API / Local model" {
                    result = try await client.complete(connection: settings.connection, key: key, messages: messages)
                } else {
                    result = try await DiskChatProcess.complete(provider: settings.provider, messages: messages) { text in if !Task.isCancelled { self.answer = text } }
                }
                try Task.checkCancellation()
                turns.append(ChatTurn(role: "assistant", text: result)); busy = false; answer = ""; task = nil
            } catch {
                guard !Task.isCancelled else { return }
                self.error = error.localizedDescription; busy = false; answer = ""; task = nil
                // Failed or cancelled turns are not represented as answered.
                if turns.last?.role == "user" { turns.removeLast(); self.question = question }
            }
        }
    }
}

@MainActor enum DiskChatProcess {
    static func executable(_ provider: String) -> String? {
        let name = provider == "Claude Code" ? "claude" : "codex"
        return [NSHomeDirectory() + "/.local/bin/" + name, NSHomeDirectory() + "/.claude/local/" + name, "/opt/homebrew/bin/" + name, "/usr/local/bin/" + name, "/Applications/Codex.app/Contents/Resources/codex", "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex"].first { FileManager.default.isExecutableFile(atPath: $0) && ($0 as NSString).lastPathComponent == name }
    }
    static func complete(provider: String, messages: [AIChatMessage], update: @escaping (String) -> Void) async throws -> String {
        guard let executable = executable(provider) else { throw DiskError.message("\(provider) CLI was not found. Install and sign in to it first, or choose a local model in AI connections.") }
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("Studi0Disk-Ask-" + UUID().uuidString)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        defer { try? FileManager.default.removeItem(at: directory) }
        let input = directory.appendingPathComponent("input.txt"), output = directory.appendingPathComponent("output.txt"), errors = directory.appendingPathComponent("error.txt")
        let prompt = messages.map { "\($0.role.uppercased()):\n\($0.content)" }.joined(separator: "\n\n")
        try Data(prompt.utf8).write(to: input, options: .atomic)
        FileManager.default.createFile(atPath: output.path, contents: nil, attributes: [.posixPermissions: 0o600])
        FileManager.default.createFile(atPath: errors.path, contents: nil, attributes: [.posixPermissions: 0o600])
        let stdin = try FileHandle(forReadingFrom: input), stdout = try FileHandle(forWritingTo: output), stderr = try FileHandle(forWritingTo: errors)
        defer { try? stdin.close(); try? stdout.close(); try? stderr.close() }
        let process = Process(); process.executableURL = URL(fileURLWithPath: executable)
        process.arguments = DiskChatContext.cliArguments(provider: provider); process.currentDirectoryURL = directory
        process.standardInput = stdin; process.standardOutput = stdout; process.standardError = stderr
        let inherited = ProcessInfo.processInfo.environment
        let permitted = Set(["HOME", "USER", "LOGNAME", "TMPDIR", "LANG", "OPENAI_API_KEY", "ANTHROPIC_API_KEY"])
        var environment = inherited.filter { permitted.contains($0.key) }
        environment["PATH"] = NSHomeDirectory() + "/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        process.environment = environment
        try process.run()
        let started = Date()
        do {
            while process.isRunning {
                try Task.checkCancellation()
                guard Date().timeIntervalSince(started) < 300 else { throw DiskError.message("The AI request timed out. Check the CLI connection and try again.") }
                let size = (try? output.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                let errorSize = (try? errors.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                guard size < 8_388_608, errorSize < 8_388_608 else { throw DiskError.message("The CLI response exceeded the size limit.") }
                if provider == "Claude Code", let text = try? String(contentsOf: output, encoding: .utf8) { update(text) }
                try await Task.sleep(for: .milliseconds(150))
            }
            guard process.terminationStatus == 0 else { throw DiskError.message("\(provider) could not complete the request (exit \(process.terminationStatus)). Check CLI sign-in and update to a version supporting isolated, read-only requests. No broader-permission fallback was attempted.") }
            let data = try Data(contentsOf: output)
            guard data.count < 8_388_608 else { throw DiskError.message("The CLI response exceeded the size limit.") }
            let text = String(decoding: data, as: UTF8.self)
            let result: String
            if provider == "Codex" {
                result = text.split(separator: "\n").compactMap { line -> String? in
                    guard let data = String(line).data(using: .utf8), let event = try? JSONSerialization.jsonObject(with: data) as? [String: Any], event["type"] as? String == "item.completed", let item = event["item"] as? [String: Any], item["type"] as? String == "agent_message" else { return nil }
                    return item["text"] as? String
                }.joined(separator: "\n\n")
            } else { result = text }
            guard !result.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw DiskError.message("The CLI returned no answer. Check its connection and supported output format.") }
            return result
        } catch {
            if process.isRunning { process.terminate() }
            // Finish shutdown even when the enclosing chat task has been cancelled.
            await Task.detached {
                let deadline = Date().addingTimeInterval(3)
                while process.isRunning && Date() < deadline { try? await Task.sleep(for: .milliseconds(50)) }
                if process.isRunning { kill(process.processIdentifier, SIGKILL) }
                process.waitUntilExit()
            }.value
            throw error
        }
    }
}
