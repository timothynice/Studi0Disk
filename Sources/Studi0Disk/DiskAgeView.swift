import SwiftUI
import Studi0DiskCore

struct StorageDateHeader: View {
    @EnvironmentObject var model: AppModel
    @Binding var sort: StorageEntrySort
    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Latest change").font(.system(size: 11, weight: .medium))
                if let scan = model.scan {
                    Text("As scanned \(scan.date.formatted(date: .abbreviated, time: .omitted))\(scan.complete ? "" : " · partial coverage")")
                        .font(.system(size: 9)).foregroundStyle(Brand.muted)
                }
            }
                .help("Files: modification date. Folders: newest observed modification in the folder or its descendants, including the folder itself. Dates are from the saved scan, not last-opened dates. Unreadable or omitted contents can hide newer changes.")
            Spacer(minLength: 4)
            Picker("Sort", selection: $sort) {
                ForEach(StorageEntrySort.allCases) { Text($0.rawValue).tag($0) }
            }.pickerStyle(.segmented).frame(width: 200).labelsHidden().accessibilityLabel("Sort entries")
        }.padding(.horizontal, 16).padding(.vertical, 10)
    }
}
struct StorageDateLabel: View {
    let node: DiskNode
    let now: Date
    var body: some View {
        Group {
            if let date = StorageAgeBand.knownDate(node, now: now) {
                Text(date, format: .dateTime.month(.abbreviated).day().year())
            } else { Text("Unknown date") }
        }.font(.system(size: 10, design: .monospaced)).foregroundStyle(Brand.muted).lineLimit(1)
            .help(node.directory ? "Newest observed change, including descendants and the folder itself" : "File modification date")
    }
}

/// Storage has a time dimension: each shelf shares one byte scale, oldest first.
struct DiskAgeView: View {
    let root: DiskNode
    let selected: String?
    let allocated: Bool
    let select: (String) -> Void
    let focus: (String) -> Void
    @State private var band: StorageAgeBand?
    @State private var sort = StorageEntrySort.oldest
    private let now = Date()
    private var groups: [StorageAgeBand: [DiskNode]] {
        Dictionary(grouping: root.children) { StorageAgeBand.band($0, now: now) }
    }
    private func bytes(_ nodes: [DiskNode]) -> Int64 { nodes.reduce(0) { $0 + StorageCharts.bytes($1, allocated: allocated) } }
    private func color(_ band: StorageAgeBand) -> Color {
        switch band {
        case .years: return Color(red: 0.90, green: 0.67, blue: 0.43)
        case .year: return Color(red: 0.81, green: 0.71, blue: 0.48)
        case .halfYear: return Color(red: 0.65, green: 0.73, blue: 0.54)
        case .months: return Color(red: 0.43, green: 0.70, blue: 0.66)
        case .recent: return Color(red: 0.42, green: 0.62, blue: 0.76)
        case .unknown: return Brand.muted
        }
    }
    var body: some View {
        let grouped = groups
        let bands = StorageAgeBand.allCases.filter { $0 != .unknown || grouped[.unknown] != nil }
        let maximum = max(1, bands.map { bytes(grouped[$0] ?? []) }.max() ?? 1)
        let visible = sort.sorted(band.map { grouped[$0] ?? [] } ?? root.children, allocated: allocated, now: now)
        VStack(spacing: 0) {
            StorageDateHeader(sort: $sort)
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .bottom, spacing: 8) {
                        ForEach(bands) { age in
                            let entries = grouped[age] ?? []
                            let total = bytes(entries)
                            Button { band = band == age ? nil : age } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text(formatBytes(total)).font(.system(size: 12, weight: .medium, design: .monospaced)).monospacedDigit()
                                    ZStack(alignment: .bottom) {
                                        RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(0.035))
                                        RoundedRectangle(cornerRadius: 4).fill(color(age).opacity(band == nil || band == age ? 0.85 : 0.25))
                                            .frame(height: total > 0 ? max(2, 70 * Double(total) / Double(maximum)) : 0)
                                    }.frame(height: 70)
                                    Text(age.title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.8)
                                    Text("\(entries.count.formatted()) \(entries.count == 1 ? "item" : "items")").font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted)
                                }.padding(8).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(band == age ? color(age).opacity(0.12) : .clear, in: RoundedRectangle(cornerRadius: 7))
                                    .overlay(RoundedRectangle(cornerRadius: 7).stroke(band == age ? color(age) : .clear))
                                    .contentShape(Rectangle())
                            }.buttonStyle(.plain).accessibilityLabel("\(age.title), \(entries.count) \(entries.count == 1 ? "item" : "items"), \(formatBytes(total)). Filter this age.")
                        }
                    }
                    HStack {
                        Label("Older changes", systemImage: "arrow.left")
                        Spacer()
                        Text("BAR HEIGHT = \(allocated ? "ALLOCATED" : "LOGICAL") SIZE")
                        Spacer()
                        Label("Recent changes", systemImage: "arrow.right")
                    }.font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted)
                    Text("Folder dates include their own and descendants’ newest observed change. Age is not last use; personal files and backups may stay valuable for years. Missing scan coverage can hide newer changes.")
                        .font(.system(size: 10)).foregroundStyle(Brand.muted).fixedSize(horizontal: false, vertical: true)
                    Divider()
                    HStack {
                        Text(band.map { "\($0.title) · \(visible.count.formatted()) \(visible.count == 1 ? "item" : "items")" } ?? "All ages · \(visible.count.formatted()) items").font(.system(size: 11, weight: .medium))
                        Spacer()
                        if band != nil { Button("Show all ages") { band = nil }.font(.system(size: 10)) }
                    }
                    LazyVStack(spacing: 3) {
                        ForEach(visible.prefix(200)) { node in
                            Button { select(node.path) } label: {
                                HStack(spacing: 10) {
                                    RoundedRectangle(cornerRadius: 2).fill(color(StorageAgeBand.band(node, now: now))).frame(width: 3, height: 26)
                                    Image(systemName: node.directory ? "folder" : "doc").foregroundStyle(Brand.muted)
                                    Text(node.name).font(.system(size: 11)).lineLimit(1).truncationMode(.middle)
                                    Spacer(minLength: 8)
                                    StorageDateLabel(node: node, now: now).frame(width: 92, alignment: .trailing)
                                    Text(formatBytes(StorageCharts.bytes(node, allocated: allocated))).font(.system(size: 10, design: .monospaced)).monospacedDigit().frame(width: 72, alignment: .trailing)
                                }.padding(8).background(selected == node.path ? Brand.accent.opacity(0.08) : Color.white.opacity(0.02), in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
                            }.buttonStyle(.plain).contextMenu { SelectionActionMenu(node: node) }
                                .simultaneousGesture(TapGesture(count: 2).onEnded { if node.directory { focus(node.path) } })
                        }
                        if visible.isEmpty { Text("No entries in this age range.").font(.system(size: 11)).foregroundStyle(Brand.muted).padding(16) }
                        if visible.count > 200 { Text("Showing 200 of \(visible.count.formatted()) items · change sort or focus a folder for more").font(.caption).foregroundStyle(Brand.muted) }
                    }
                }.padding(16)
            }
        }.onChange(of: root.path) { band = nil }
    }
}
