import Foundation

/// Dates describe observed modifications, not last use or deletion safety.
public enum StorageAgeBand: Int, CaseIterable, Identifiable, Sendable {
    case years, year, halfYear, months, recent, unknown
    public var id: Int { rawValue }
    public var title: String {
        switch self {
        case .years: return "2+ years"
        case .year: return "1–2 years"
        case .halfYear: return "6–12 months"
        case .months: return "1–6 months"
        case .recent: return "Past month"
        case .unknown: return "Unknown"
        }
    }
    public static func date(_ node: DiskNode) -> Date { node.directory ? node.newest : node.modified }
    public static func knownDate(_ node: DiskNode, now: Date) -> Date? {
        let date = date(node)
        return date.timeIntervalSince1970 > 0 && date <= now ? date : nil
    }
    public static func band(_ node: DiskNode, now: Date) -> Self {
        guard let date = knownDate(node, now: now) else { return .unknown }
        let days = now.timeIntervalSince(date) / 86_400
        switch days {
        case 730...: return .years
        case 365..<730: return .year
        case 180..<365: return .halfYear
        case 30..<180: return .months
        default: return .recent
        }
    }
}
public enum StorageEntrySort: String, CaseIterable, Identifiable, Sendable {
    case largest = "Largest", oldest = "Oldest", newest = "Newest"
    public var id: String { rawValue }
    public func sorted(_ nodes: [DiskNode], allocated: Bool, now: Date) -> [DiskNode] {
        nodes.sorted { a, b in
            if self != .largest {
                let ad = StorageAgeBand.knownDate(a, now: now), bd = StorageAgeBand.knownDate(b, now: now)
                if (ad != nil) != (bd != nil) { return ad != nil }
                if let ad, let bd, ad != bd { return self == .oldest ? ad < bd : ad > bd }
            }
            let ab = StorageCharts.bytes(a, allocated: allocated), bb = StorageCharts.bytes(b, allocated: allocated)
            return ab == bb ? a.path < b.path : ab > bb
        }
    }
}
