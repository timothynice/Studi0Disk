import AppKit
import SwiftUI
import Studi0DiskCore

struct DiskMap: NSViewRepresentable {
    let root: DiskNode
    let selected: String?
    let allocated: Bool
    let select: (String) -> Void
    let focus: (String) -> Void
    let menu: (String) -> NSMenu?
    func makeNSView(context: Context) -> MapCanvas { let view = MapCanvas(); view.setAccessibilityElement(true); view.setAccessibilityRole(.image); view.setAccessibilityLabel("Disk treemap. Click a tile to select; double click a folder to focus. Use the folder list and inspector for accessible navigation."); return view }
    func updateNSView(_ view: MapCanvas, context: Context) {
        let changed = view.root?.path != root.path || view.root?.allocated != root.allocated || view.root?.logical != root.logical || view.root?.newest != root.newest || view.allocated != allocated
        view.root = root; view.selected = selected; view.allocated = allocated; view.select = select; view.focus = focus; view.contextMenuForPath = menu
        if changed { view.rebuild() }; view.needsDisplay = true
    }
}
final class MapCanvas: NSView {
    var root: DiskNode?
    var selected: String?
    var hovered: String?
    var allocated = true
    var rectangles: [MapRect] = []
    var select: ((String) -> Void)?
    var focus: ((String) -> Void)?
    var contextMenuForPath: ((String) -> NSMenu?)?
    var tracking: NSTrackingArea?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func setFrameSize(_ newSize: NSSize) { super.setFrameSize(newSize); rebuild() }
    func rebuild() {
        rectangles = root.map { Treemap.layout($0, width: bounds.width, height: bounds.height) } ?? []
        needsDisplay = true
    }
    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let tracking { removeTrackingArea(tracking) }
        let area = NSTrackingArea(rect: bounds, options: [.activeInKeyWindow, .mouseMoved, .mouseEnteredAndExited, .inVisibleRect], owner: self)
        addTrackingArea(area); tracking = area
    }
    func rect(_ item: MapRect) -> NSRect { NSRect(x: item.x, y: item.y, width: item.width, height: item.height) }
    override func draw(_ dirtyRect: NSRect) {
        NSColor(Brand.background).setFill(); bounds.fill()
        for item in rectangles {
            let frame = rect(item)
            guard frame.intersects(dirtyRect), item.depth > 0 else { continue }
            let color = NSColor(Brand.color(item.path))
            let alpha = item.directory ? 0.63 : 0.9
            color.withAlphaComponent(alpha).setFill()
            frame.insetBy(dx: 0.65, dy: 0.65).fill()
            if item.directory {
                NSColor.black.withAlphaComponent(0.35).setStroke(); let outline = NSBezierPath(rect: frame); outline.lineWidth = 1; outline.stroke()
            }
        }
        // Labels for immediate enclosing folders remain legible above the file grid.
        for item in rectangles where item.depth == 1 && item.width > 74 && item.height > 44 {
            let title = item.name as NSString
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 11, weight: .semibold), .foregroundColor: NSColor.white.withAlphaComponent(0.92)]
            let box = NSRect(x: item.x + 6, y: item.y + 6, width: min(item.width - 12, title.size(withAttributes: attributes).width + 14), height: 22)
            NSColor.black.withAlphaComponent(0.65).setFill(); NSBezierPath(roundedRect: box, xRadius: 4, yRadius: 4).fill()
            title.draw(in: box.insetBy(dx: 7, dy: 4), withAttributes: attributes)
        }
        for (path, color, width) in [(hovered, NSColor.white.withAlphaComponent(0.7), 1.5), (selected, NSColor(Brand.accent), 3.0)] {
            guard let path, let item = rectangles.first(where: { $0.path == path }) else { continue }
            color.setStroke(); let outline = NSBezierPath(rect: rect(item).insetBy(dx: width / 2, dy: width / 2)); outline.lineWidth = width; outline.stroke()
        }
    }
    func hit(_ event: NSEvent) -> MapRect? { let point = convert(event.locationInWindow, from: nil); return rectangles.reversed().first { rect($0).contains(point) } }
    override func menu(for event: NSEvent) -> NSMenu? {
        guard let item = hit(event) else { return nil }
        selected = item.path; select?(item.path); needsDisplay = true
        return contextMenuForPath?(item.path)
    }
    override func mouseDown(with event: NSEvent) {
        guard let item = hit(event) else { return }; window?.makeFirstResponder(self)
        if event.clickCount >= 2 {
            // Double click focuses the enclosing directory when the tile is a file.
            focus?(item.directory ? item.path : URL(fileURLWithPath: item.path).deletingLastPathComponent().path)
        } else { select?(item.path) }
    }
    override func mouseMoved(with event: NSEvent) { hovered = hit(event)?.path; toolTip = hovered; needsDisplay = true }
    override func mouseExited(with event: NSEvent) { hovered = nil; needsDisplay = true }
}
