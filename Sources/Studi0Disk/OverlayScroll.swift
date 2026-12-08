import SwiftUI
import AppKit

// Enforce overlay scrollers independently of macOS's “Always show” preference.
// Walk only this app's hosting subtree; do not change the global appearance proxy.
struct OverlayScrollStyle: NSViewRepresentable {
    func makeNSView(context: Context) -> NSView { let view = ScrollStyleProbe(); return view }
    func updateNSView(_ nsView: NSView, context: Context) { (nsView as? ScrollStyleProbe)?.apply() }
}
final class ScrollStyleProbe: NSView {
    override func viewDidMoveToWindow() { super.viewDidMoveToWindow(); apply() }
    func apply() {
        DispatchQueue.main.async { [weak self] in
            guard let parent = self?.superview else { return }
            func visit(_ view: NSView) {
                if let scroll = view as? NSScrollView { scroll.scrollerStyle = .overlay; scroll.autohidesScrollers = false }
                for child in view.subviews { visit(child) }
            }
            visit(parent)
        }
    }
}
extension View {
    func overlayScrollbars() -> some View { background(OverlayScrollStyle().frame(width: 0, height: 0)) }
}
