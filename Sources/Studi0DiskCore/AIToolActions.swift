import Foundation

public enum AIToolActions {
    public static var claudeExecutable: String? {
        [NSHomeDirectory() + "/.local/bin/claude", "/opt/homebrew/bin/claude", "/usr/local/bin/claude"].first { FileManager.default.isExecutableFile(atPath: $0) }
    }
    public static func claudePreview(project: String) throws -> String {
        let root = PathSafety.canonical(project)
        guard PathSafety.contains(root, in: NSHomeDirectory()), root != NSHomeDirectory(), !root.contains("/@studi0disk/") else { throw DiskError.message("Choose a specific project inside your home folder.") }
        guard (try URL(fileURLWithPath: root).resourceValues(forKeys: [.isDirectoryKey])).isDirectory == true else { throw DiskError.message("Choose an existing project folder.") }
        guard let cli = claudeExecutable else { throw DiskError.message("Claude Code CLI was not found. Manage this data in Claude, or install its CLI first.") }
        // Fixed arguments, no shell, no --all, no deletion. Unsupported CLI versions
        // fail closed rather than falling back to direct filesystem removal.
        let (code, output) = try Command.run(cli, ["purge", "--dry-run", root], captureError: true)
        if code == 1, output.hasPrefix("No Claude Code project data found for " + root + " under ") {
            return "Nothing to clean. Claude Code has no saved project data for this folder. No files were changed."
        }
        guard code == 0 else { throw DiskError.message("This Claude Code CLI could not produce a purge dry-run. Update Claude Code or manage storage in the owning tool. No cleanup command was run.") }
        return output.isEmpty ? "Claude returned no eligible project data." : output
    }
    public static func interactiveClaudeCommand(project: String) -> String {
        func quote(_ text: String) -> String { "'" + text.replacingOccurrences(of: "'", with: "'\"'\"'") + "'" }
        return quote(claudeExecutable ?? "claude") + " purge --interactive " + quote(PathSafety.canonical(project))
    }
}
