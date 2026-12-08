import SwiftUI
import AppKit
import Studi0DiskCore

struct DiskBars: View {
    @EnvironmentObject var model: AppModel
    let root: DiskNode
    let selected: String?
    let allocated: Bool
    let select: (String) -> Void
    let focus: (String) -> Void
    let menu: (String) -> NSMenu?
    var nodes: [DiskNode] { StorageCharts.ranked(root, allocated: allocated) }
    var body: some View {
        GeometryReader { geometry in
            let maximum = max(1, nodes.first.map { StorageCharts.bytes($0, allocated: allocated) } ?? 1)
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
                                Text(formatBytes(StorageCharts.bytes(node, allocated: allocated))).font(.system(size: 10, design: .monospaced)).monospacedDigit().frame(width: 72, alignment: .trailing)
                            }.font(.system(size: 11)).padding(.horizontal, 12).padding(.vertical, 5).background(node.path == selected ? Brand.accent.opacity(0.07) : .clear, in: RoundedRectangle(cornerRadius: 5)).contentShape(Rectangle())
                        }.buttonStyle(.plain).contextMenu { SelectionActionMenu(node: node) }.simultaneousGesture(TapGesture(count: 2).onEnded { if node.directory { focus(node.path) } })
                            .help("\(node.name) · \(formatBytes(StorageCharts.bytes(node, allocated: allocated)))\n\(String(format: "%.1f", Double(StorageCharts.bytes(node, allocated: allocated)) / Double(max(1, StorageCharts.bytes(root, allocated: allocated))) * 100))% of this folder. Double-click a folder to focus.")
                    }
                    HStack { Text("0"); Spacer(); Text(formatBytes(maximum)) }.font(.system(size: 9, design: .monospaced)).foregroundStyle(Brand.muted).padding(.leading, min(180, geometry.size.width * 0.27) + 24).padding(.trailing, 96)
                    if nodes.count > 200 { Text("200 largest entries · filter the list below for more").font(.caption).foregroundStyle(Brand.muted) }
                }.padding(12)
            }
        }.accessibilityLabel("Largest entries, sorted by \(allocated ? "allocated" : "logical") size. All bars share the same zero and scale.")
    }
}
struct DiskOrbit: NSViewRepresentable {
    let root: DiskNode
    let selected: String?
    let allocated: Bool
    let select: (String) -> Void
    let focus: (String) -> Void
    let menu: (String) -> NSMenu?
    func makeNSView(context: Context) -> OrbitCanvas { let view = OrbitCanvas(); view.setAccessibilityElement(true); view.setAccessibilityRole(.image); return view }
    func updateNSView(_ view: OrbitCanvas, context: Context) {
        if view.root?.path != root.path || view.root?.allocated != root.allocated || view.root?.logical != root.logical || view.root?.newest != root.newest || view.allocated != allocated { view.allocated = allocated; view.sectors = StorageCharts.orbit(root, allocated: allocated) }
        view.root = root; view.selected = selected; view.select = select; view.focus = focus; view.contextMenuForPath = menu; view.needsDisplay = true
    }
}
final class OrbitCanvas: NSView {
    var root: DiskNode?
    var allocated = true
    var selected: String?
    var hovered: String?
    var sectors: [OrbitSector] = []
    var select: ((String) -> Void)?
    var focus: ((String) -> Void)?
    var contextMenuForPath: ((String) -> NSMenu?)?
    var tracking: NSTrackingArea?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    var center: NSPoint { NSPoint(x: bounds.midX, y: bounds.midY) }
    var outer: CGFloat { max(1, min(bounds.width, bounds.height) / 2 - 24) }
    var inner: CGFloat { min(outer * 0.65, max(40, outer * 0.36)) }
    var ring: CGFloat { max(1, (outer - inner) / 4) }
    func point(_ angle: Double, _ radius: CGFloat) -> NSPoint { NSPoint(x: center.x + sin(angle) * radius, y: center.y - cos(angle) * radius) }
    func shape(_ sector: OrbitSector) -> NSBezierPath {
        let path = NSBezierPath(), low = inner + CGFloat(sector.depth - 1) * ring + 1, high = inner + CGFloat(sector.depth) * ring - 1
        let steps = max(2, Int((sector.end - sector.start) * Double(high) / 4))
        for i in 0...steps { let p = point(sector.start + (sector.end - sector.start) * Double(i) / Double(steps), high); if i == 0 { path.move(to: p) } else { path.line(to: p) } }
        for i in (0...steps).reversed() { path.line(to: point(sector.start + (sector.end - sector.start) * Double(i) / Double(steps), low)) }
        path.close(); return path
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(Brand.background).setFill(); bounds.fill()
        for sector in sectors {
            let path = shape(sector)
            NSColor(Brand.color(sector.colorPath)).withAlphaComponent(0.95 - CGFloat(sector.depth - 1) * 0.13).setFill(); path.fill()
            if sector.path == selected || sector.path == hovered { (sector.path == selected ? NSColor(Brand.accent) : .white).setStroke(); path.lineWidth = 2; path.stroke() }
        }
        // Labels belong in the available margin rather than colliding inside
        // small rings. Hover keeps individual deep paths discoverable.
        let margin = bounds.width / 2 - outer - 30
        if margin > 112 {
            let first = sectors.filter { $0.depth == 1 }.prefix(6)
            for (index, sector) in first.enumerated() {
                let y = CGFloat(22 + index * 33)
                NSColor(Brand.color(sector.colorPath)).setFill()
                NSBezierPath(roundedRect: NSRect(x: 18, y: y + 3, width: 5, height: 13), xRadius: 2, yRadius: 2).fill()
                (sector.name as NSString).draw(in: NSRect(x: 31, y: y, width: min(150, margin - 12), height: 15), withAttributes: [.font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor.white.withAlphaComponent(0.8)])
                (formatBytes(sector.bytes) as NSString).draw(in: NSRect(x: 31, y: y + 15, width: margin - 12, height: 12), withAttributes: [.font: NSFont.monospacedDigitSystemFont(ofSize: 9, weight: .regular), .foregroundColor: NSColor(Brand.muted)])
            }
        }
        let node = hovered.flatMap { root?.find($0) } ?? root
        let name = (node?.name ?? "Folder") as NSString
        let value = formatBytes(node.map { StorageCharts.bytes($0, allocated: allocated) } ?? 0) as NSString
        let style = NSMutableParagraphStyle(); style.alignment = .center; style.lineBreakMode = .byTruncatingMiddle
        name.draw(in: NSRect(x: center.x - inner + 8, y: center.y - 22, width: inner * 2 - 16, height: 18), withAttributes: [.font: NSFont.systemFont(ofSize: 10, weight: .medium), .foregroundColor: NSColor(Brand.muted), .paragraphStyle: style])
        value.draw(in: NSRect(x: center.x - inner + 4, y: center.y, width: inner * 2 - 8, height: 24), withAttributes: [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.white, .paragraphStyle: style])
        setAccessibilityLabel("Orbit folder hierarchy. Inner rings are enclosing folders; outer rings are their contents. Use the folder list for keyboard navigation.")
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas(); if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area); tracking = area
    }
    func hit(_ event: NSEvent) -> OrbitSector? {
        let p = convert(event.locationInWindow, from: nil), dx = p.x - center.x, dy = p.y - center.y
        let radius = sqrt(dx * dx + dy * dy)
        guard radius >= inner, radius <= outer else { return nil }
        let depth = Int((radius - inner) / ring) + 1
        var angle = atan2(dx, -dy); if angle < 0 { angle += .pi * 2 }
        return sectors.first { $0.depth == depth && angle >= $0.start && angle <= $0.end }
    }
    override func mouseMoved(with event: NSEvent) {
        let sector = hit(event); hovered = sector?.path
        toolTip = sector.map { "\($0.path)\n\(formatBytes($0.bytes)) · ring \($0.depth). Click to select; double-click to focus." }; needsDisplay = true
    }
    override func mouseExited(with event: NSEvent) { hovered = nil; needsDisplay = true }
    override func menu(for event: NSEvent) -> NSMenu? {
        let p = convert(event.locationInWindow, from: nil)
        guard let path = hit(event)?.path ?? (hypot(p.x - center.x, p.y - center.y) < inner ? root?.path : nil) else { return nil }
        selected = path; select?(path); needsDisplay = true
        return contextMenuForPath?(path)
    }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        if let sector = hit(event) { if event.clickCount >= 2 { if let node = root?.find(sector.path) { focus?(node.directory ? node.path : URL(fileURLWithPath: node.path).deletingLastPathComponent().path) } } else { select?(sector.path) } }
        else if let root, hypot(convert(event.locationInWindow, from: nil).x - center.x, convert(event.locationInWindow, from: nil).y - center.y) < inner { select?(root.path) }
    }
}
