import SwiftUI
import AppKit
import Studi0DiskCore

struct DiskBars: View {
    @State private var sort = StorageEntrySort.largest
    private let now = Date()
    let root: DiskNode
    let selected: String?
    let allocated: Bool
    let select: (String) -> Void
    let focus: (String) -> Void
    let menu: (String) -> NSMenu?
    var nodes: [DiskNode] { sort.sorted(root.children, allocated: allocated, now: now) }
    var body: some View {
        VStack(spacing: 0) {
            StorageDateHeader(sort: $sort)
            GeometryReader { geometry in
                let maximum = max(1, nodes.map { StorageCharts.bytes($0, allocated: allocated) }.max() ?? 1)
                ScrollView {
                    LazyVStack(spacing: 3) {
                        ForEach(nodes.prefix(200)) { node in
                            Button { select(node.path) } label: {
                                HStack(spacing: 12) {
                                    HStack(spacing: 8) { Image(systemName: node.directory ? "folder" : "doc").foregroundStyle(Brand.muted); Text(node.name).lineLimit(1).truncationMode(.middle) }.frame(width: min(180, geometry.size.width * 0.27), alignment: .leading)
                                    GeometryReader { bar in
                                        ZStack(alignment: .leading) {
                                            RoundedRectangle(cornerRadius: 3).fill(Color.white.opacity(0.035))
                                            RoundedRectangle(cornerRadius: 3).fill(node.path == selected ? Brand.accent : Brand.color(node.path)).frame(width: max(1, bar.size.width * Double(StorageCharts.bytes(node, allocated: allocated)) / Double(maximum)))
                                        }
                                    }.frame(height: 13)
                                    StorageDateLabel(node: node, now: now).frame(width: 92, alignment: .trailing)
                                    Text(formatBytes(StorageCharts.bytes(node, allocated: allocated))).font(.system(size: 10, design: .monospaced)).monospacedDigit().frame(width: 72, alignment: .trailing)
                                }.font(.system(size: 11)).padding(.horizontal, 12).padding(.vertical, 5).background(node.path == selected ? Brand.accent.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
                            }.buttonStyle(.plain).contextMenu { SelectionActionMenu(node: node) }.simultaneousGesture(TapGesture(count: 2).onEnded { if node.directory { focus(node.path) } })
                                .help("\(node.name) · \(formatBytes(StorageCharts.bytes(node, allocated: allocated)))\n\(String(format: "%.1f", Double(StorageCharts.bytes(node, allocated: allocated)) / Double(max(1, StorageCharts.bytes(root, allocated: allocated))) * 100))% of this folder. Double-click a folder to focus.")
                        }
                        HStack { Text("0"); Spacer(); Text(formatBytes(maximum)) }.font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted).padding(.leading, min(180, geometry.size.width * 0.27) + 24).padding(.trailing, 200)
                        if nodes.count > 200 { Text("Showing 200 of \(nodes.count.formatted()) entries · change sort or focus a folder for more").font(.caption).foregroundStyle(Brand.muted) }
                    }.padding(12)
                }
            }
        }
    }
}
