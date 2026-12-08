import SwiftUI

private struct TooltipPayload {
    let anchor: Anchor<CGRect>
    let text: String
}
private struct TooltipPreference: PreferenceKey {
    static var defaultValue: TooltipPayload? = nil
    static func reduce(value: inout TooltipPayload?, nextValue: () -> TooltipPayload?) { if let next = nextValue() { value = next } }
}
extension View {
    func studi0Help(_ text: String?) -> some View { modifier(Studi0HelpModifier(text: text)) }
    /// Draw once above the full content tree, so chart and scroll clipping never cut off a hint.
    func studi0TooltipSurface() -> some View {
        overlayPreferenceValue(TooltipPreference.self) { payload in
            GeometryReader { geometry in
                if let payload {
                    let anchor = geometry[payload.anchor]
                    let width = min(CGFloat(310), geometry.size.width - 24)
                    let x = max(12, min(anchor.midX - width / 2, geometry.size.width - width - 12))
                    let y = anchor.maxY + 10 > geometry.size.height - 150 ? max(12, anchor.minY - 150) : anchor.maxY + 10
                    HStack(alignment: .top, spacing: 10) {
                        Rectangle().fill(Brand.accent).frame(width: 2)
                        Text(payload.text).font(.system(size: 11)).foregroundStyle(Brand.text).lineSpacing(3).fixedSize(horizontal: false, vertical: true)
                    }.padding(12).frame(width: width, alignment: .leading).fixedSize(horizontal: false, vertical: true)
                        .background(Brand.raised, in: RoundedRectangle(cornerRadius: 7))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(Brand.line))
                        .shadow(color: .black.opacity(0.22), radius: 12, y: 5)
                        .offset(x: x, y: y).accessibilityHidden(true)
                }
            }.allowsHitTesting(false)
        }
    }
}
private struct Studi0HelpModifier: ViewModifier {
    let text: String?
    @State private var hovering = false
    @State private var visible = false
    func body(content: Content) -> some View {
        content.onContinuousHover { phase in
            switch phase {
            case .active: hovering = true
            case .ended: hovering = false; visible = false
            }
        }
            .task(id: hovering) {
                guard hovering, text != nil else { visible = false; return }
                do { try await Task.sleep(for: .milliseconds(180)); try Task.checkCancellation(); visible = true }
                catch { visible = false }
            }
            .anchorPreference(key: TooltipPreference.self, value: .bounds) { anchor in
                visible && hovering ? text.map { TooltipPayload(anchor: anchor, text: $0) } : nil
            }.accessibilityHint(text ?? "")
    }
}
