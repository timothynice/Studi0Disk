import Foundation
import Darwin

// Foundation's URL enumerator asks for extra attributes on every entry. On very
// large archives (and provider-backed folders), that can dominate a volume scan.
// readdir lists names only; lstat below remains the single source of size/type.
private func directoryNames(_ path: String) throws -> [String] {
    guard let directory = opendir(path) else { throw DiskError.message("Cannot list folder (\(String(cString: strerror(errno))))") }
    defer { closedir(directory) }
    var result: [String] = []
    while true {
        errno = 0
        guard let entry = readdir(directory) else {
            if errno != 0 { throw DiskError.message("Folder enumeration failed (\(String(cString: strerror(errno))))") }
            break
        }
        let name: String? = withUnsafeBytes(of: entry.pointee.d_name) { bytes in
            String(validatingCString: bytes.baseAddress!.assumingMemoryBound(to: CChar.self))
        }
        guard let name else { throw DiskError.message("Folder contains an unsupported filename encoding.") }
        if name != "." && name != ".." { result.append(name) }
    }
    return result.sorted()
}

public final class DiskScanner: @unchecked Sendable {
    private let lock = NSLock()
    private var stopped = false
    public init() {}
    public func cancel() { lock.lock(); stopped = true; lock.unlock() }
    private var cancelled: Bool { lock.lock(); defer { lock.unlock() }; return stopped }
    public func scan(_ path: String, limit: Int = .max, storedDepth: Int? = nil, presentationRoot: String? = nil, progress: (@Sendable (Int, String) -> Void)? = nil) throws -> ScanSnapshot {
        try scan(path, limit: limit, storedDepth: storedDepth, presentationRoot: presentationRoot, partial: nil, progress: progress)
    }
    public func scan(_ path: String, limit: Int = .max, storedDepth: Int? = nil, presentationRoot: String? = nil, partial: (@Sendable (ScanSnapshot) -> Void)?, progress: (@Sendable (Int, String) -> Void)? = nil) throws -> ScanSnapshot {
        let started = Date(), root = PathSafety.canonical(path)
        var rootStat = stat()
        guard lstat(root, &rootStat) == 0, [S_IFDIR, S_IFREG].contains(rootStat.st_mode & S_IFMT) else { throw DiskError.message("Cannot read file or folder: \(root)") }
        var count = 0, omitted = 0, warnings: [String] = [], seen = Set<String>(), complete = true
        func visit(_ path: String, _ depth: Int = 0) -> DiskNode? {
            autoreleasepool {
            if cancelled || count >= limit { complete = false; omitted += 1; return nil }
            var st = stat()
            guard lstat(path, &st) == 0 else { complete = false; omitted += 1; if warnings.count < 50 { warnings.append("Cannot inspect \(path)") }; return nil }
            let type = st.st_mode & S_IFMT
            guard type != S_IFLNK else { omitted += 1; return nil }
            // Stay on this volume. Never traverse a mounted volume through a folder scan.
            guard st.st_dev == rootStat.st_dev else { omitted += 1; return nil }
            count += 1
            if count % 2000 == 0 { progress?(count, path) }
            let modified = Date(timeIntervalSince1970: Double(st.st_mtimespec.tv_sec) + Double(st.st_mtimespec.tv_nsec) / 1_000_000_000)
            let displayPath = presentationRoot.map { base in
                let suffix = String(path.dropFirst(root.count))
                return base == "/" ? (suffix.isEmpty ? "/" : suffix) : base + suffix
            } ?? path
            if type != S_IFDIR {
                let key = "\(st.st_dev):\(st.st_ino)"
                let unique = st.st_nlink > 1 ? seen.insert(key).inserted : true
                return DiskNode(path: displayPath, directory: false, logical: unique ? Int64(st.st_size) : 0, allocated: unique ? Int64(st.st_blocks) * 512 : 0, modified: modified, files: 1)
            }
            var children: [DiskNode] = []
            var logical: Int64 = 0, allocated: Int64 = 0, files = 0, newest = modified
            do {
                let names = try directoryNames(path)
                for name in names {
                    let child = path == "/" ? "/" + name : path + "/" + name
                    if cancelled || count >= limit { complete = false; omitted += 1; break }
                    if let node = visit(child, depth + 1) {
                        logical += node.logical; allocated += node.allocated; files += node.files; newest = max(newest, node.newest)
                        if storedDepth == nil || depth < storedDepth! { children.append(node) }
                        if depth == 0, let partial {
                            let preview = DiskNode(path: displayPath, directory: true, logical: logical, allocated: allocated, modified: modified, children: children.sorted { $0.allocated > $1.allocated }, files: files, newest: newest)
                            partial(ScanSnapshot(root: preview, warnings: warnings, omitted: omitted, complete: false, duration: Date().timeIntervalSince(started), detailDepth: storedDepth))
                        }
                    }
                }
            } catch {
                complete = false; omitted += 1
                if warnings.count < 50 { warnings.append("\(path): \(error.localizedDescription)") }
            }
            children.sort { $0.allocated == $1.allocated ? $0.path < $1.path : $0.allocated > $1.allocated }
            return DiskNode(path: displayPath, directory: true, logical: logical, allocated: allocated, modified: modified, children: children, files: files, newest: newest)
            }
        }
        guard let node = visit(root) else { throw DiskError.message("Scan cancelled.") }
        if cancelled { throw DiskError.message("Scan cancelled. Previous scan preserved.") }
        if count >= limit { warnings.append("Scan stopped at \(limit) entries. Focus on a smaller folder for a complete scan.") }
        return ScanSnapshot(root: node, warnings: warnings, omitted: omitted, complete: complete, duration: Date().timeIntervalSince(started), detailDepth: storedDepth)
    }
}

// Squarified treemap: the same byte total determines both layout and inspector values.
public struct MapRect: Sendable {
    public var path: String
    public var x: Double; public var y: Double; public var width: Double; public var height: Double
    public var depth: Int
    public var directory: Bool
    public var name: String
}
public enum Treemap {
    public static func layout(_ root: DiskNode, width: Double, height: Double, allocated: Bool = true, maximumDepth: Int = 12) -> [MapRect] {
        var result: [MapRect] = []
        func walk(_ node: DiskNode, _ x: Double, _ y: Double, _ w: Double, _ h: Double, _ depth: Int) {
            guard w > 0.8, h > 0.8 else { return }
            result.append(MapRect(path: node.path, x: x, y: y, width: w, height: h, depth: depth, directory: node.directory, name: node.name))
            guard depth < maximumDepth, !node.children.isEmpty else { return }
            let children = node.children.filter { (allocated ? $0.allocated : $0.logical) > 0 }.sorted { (allocated ? $0.allocated : $0.logical) > (allocated ? $1.allocated : $1.logical) }
            let total = children.reduce(0.0) { $0 + Double(allocated ? $1.allocated : $1.logical) }
            guard total > 0 else { return }
            let inset = depth == 0 ? 0.0 : 1.5
            var rx = x + inset, ry = y + inset, rw = max(0, w - inset * 2), rh = max(0, h - inset * 2)
            let scale = rw * rh / total
            var index = 0
            func worst(_ row: [Double], _ side: Double) -> Double {
                guard let low = row.min(), let high = row.max(), low > 0, side > 0 else { return .infinity }
                let sum = row.reduce(0, +)
                return max(side * side * high / (sum * sum), sum * sum / (side * side * low))
            }
            while index < children.count && rw > 0 && rh > 0 {
                var row: [DiskNode] = [], areas: [Double] = []
                let side = min(rw, rh)
                while index < children.count {
                    let next = children[index], area = Double(allocated ? next.allocated : next.logical) * scale
                    if !areas.isEmpty && worst(areas + [area], side) > worst(areas, side) { break }
                    row.append(next); areas.append(area); index += 1
                }
                let sum = areas.reduce(0, +)
                if rw >= rh {
                    let strip = min(rw, sum / rh); var cursor = ry
                    for (n, a) in zip(row, areas) { let hh = a / max(strip, 0.001); walk(n, rx, cursor, strip, hh, depth + 1); cursor += hh }
                    rx += strip; rw -= strip
                } else {
                    let strip = min(rh, sum / rw); var cursor = rx
                    for (n, a) in zip(row, areas) { let ww = a / max(strip, 0.001); walk(n, cursor, ry, ww, strip, depth + 1); cursor += ww }
                    ry += strip; rh -= strip
                }
            }
        }
        walk(root, 0, 0, width, height, 0)
        return result
    }
}
