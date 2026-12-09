import SwiftUI
import Studi0DiskCore

struct Studi0ButtonStyle: ButtonStyle {
    var primary = false
    @Environment(\.isEnabled) private var enabled
    func makeBody(configuration: Configuration) -> some View {
        Studi0ButtonBody(configuration: configuration, primary: primary, enabled: enabled)
    }
    private struct Studi0ButtonBody: View {
        let configuration: Configuration; let primary: Bool; let enabled: Bool
        @State private var hover = false
        var body: some View {
            configuration.label.font(.system(size: 11, weight: .medium))
                .padding(.horizontal, 11).padding(.vertical, 8).frame(minHeight: 31)
                .foregroundStyle(primary ? Brand.background : (hover ? Brand.accent : Color.white.opacity(0.82)))
                .background(primary ? Brand.accent.opacity(configuration.isPressed ? 0.72 : 0.96) : Color.white.opacity(configuration.isPressed ? 0.075 : hover ? 0.055 : 0.018), in: RoundedRectangle(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).stroke(primary ? Brand.accent : hover ? Brand.accent.opacity(0.55) : Color.white.opacity(0.17), lineWidth: 1))
                .opacity(enabled ? 1 : 0.34).contentShape(RoundedRectangle(cornerRadius: 6)).onHover { hover = $0 }
        }
    }
}
struct Studi0ToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button { configuration.isOn.toggle() } label: {
            HStack(spacing: 9) {
                RoundedRectangle(cornerRadius: 10).fill(configuration.isOn ? Brand.accent.opacity(0.85) : Brand.line)
                    .frame(width: 28, height: 16)
                    .overlay(Circle().fill(configuration.isOn ? Brand.background : Brand.muted).frame(width: 10, height: 10).offset(x: configuration.isOn ? 6 : -6))
                configuration.label
            }
        }.buttonStyle(.plain).accessibilityValue(configuration.isOn ? "On" : "Off")
    }
}
struct Studi0Stepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>
    var body: some View {
        HStack(spacing: 8) {
            Text(title); Spacer(minLength: 8)
            Button { value = max(range.lowerBound, value - 1) } label: { Image(systemName: "minus").frame(width: 10) }.disabled(value <= range.lowerBound).accessibilityLabel("Decrease " + title)
            Button { value = min(range.upperBound, value + 1) } label: { Image(systemName: "plus").frame(width: 10) }.disabled(value >= range.upperBound).accessibilityLabel("Increase " + title)
        }
    }
}
enum StorageHelp {
    static let allocated = "Allocated is the filesystem’s estimate of blocks used by these files. Compression and sparse files can reduce it; APFS clones can share blocks, so it is not guaranteed reclaimable space."
    static let logical = "Logical is the sum of file lengths: how much data the files represent before filesystem compression, sparse storage, or shared APFS blocks."
    static let volume = "Volume capacity comes from macOS, independently of the file scan. Used includes system storage, snapshots, and files the app cannot read. Free space can change while apps run; purgeable space may be reported differently by macOS Storage settings."
    static let fullDisk = "Maps the writable startup Data volume, including user folders, installed apps, and caches. External volumes, the sealed macOS system volume, APFS snapshots, and unreadable folders are not enumerated. Totals need not equal the volume’s used space. Grant Full Disk Access in System Settings for protected folders."
}
struct StudioSegments: View {
    let items: [String]
    @Binding var selection: String
    var explanations: [String: String] = [:]
    var body: some View {
        HStack(spacing: 3) {
            ForEach(items, id: \.self) { item in
                Button { selection = item } label: {
                    VStack(spacing: 6) {
                        Text(item).font(.system(size: 11, weight: selection == item ? .semibold : .regular)).foregroundStyle(selection == item ? Brand.accent : Brand.muted)
                        Capsule().fill(selection == item ? Brand.accent : Color.clear).frame(height: 1.5)
                    }.padding(.horizontal, 9).padding(.top, 5).contentShape(Rectangle())
                }.buttonStyle(.plain).studi0Help(explanations[item]).accessibilityAddTraits(selection == item ? .isSelected : [])
            }
        }.fixedSize(horizontal: true, vertical: false)
    }
}
struct VolumeCard: View {
    let usage: VolumeUsage
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack { Text("VOLUME CAPACITY").font(.system(size: 8, weight: .medium, design: .monospaced)).tracking(1.5).foregroundStyle(Brand.muted).studi0Help(StorageHelp.volume); Spacer() }
            HStack(spacing: 12) {
                ZStack {
                    Circle().stroke(Color.white.opacity(0.12), lineWidth: 4)
                    Circle().trim(from: 0, to: usage.fraction).stroke(Brand.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round)).rotationEffect(.degrees(-90))
                    Text(usage.total > 0 ? "\(Int((usage.fraction * 100).rounded()))%" : "—").font(.system(size: 10, weight: .medium, design: .rounded)).monospacedDigit()
                }.frame(width: 40, height: 40).accessibilityLabel("\(Int(usage.fraction * 100)) percent of volume used")
                VStack(spacing: 3) {
                    row("Used", usage.used, Brand.accent)
                    row("Free", usage.free, Color.white.opacity(0.28))
                    HStack { Text("Total"); Spacer(); Text(formatBytes(usage.total)).monospacedDigit() }.font(.system(size: 9)).foregroundStyle(Brand.muted)
                }
            }
        }.padding(.horizontal, 14).padding(.vertical, 10).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9)).overlay(RoundedRectangle(cornerRadius: 9).stroke(Brand.line))
    }
    func row(_ title: String, _ bytes: Int64, _ color: Color) -> some View {
        HStack(spacing: 5) { Circle().fill(color).frame(width: 5, height: 5); Text(title).foregroundStyle(Brand.muted); Spacer(minLength: 4); Text(formatBytes(bytes)).monospacedDigit() }.font(.system(size: 10))
    }
}

struct Studi0DiskMark: View {
    var body: some View {
        Canvas { context, size in
            let scale = size.width / 24
            var outline = Path(roundedRect: CGRect(x: 2 * scale, y: 2 * scale, width: 20 * scale, height: 20 * scale), cornerRadius: 4 * scale)
            outline.move(to: CGPoint(x: 10 * scale, y: 3 * scale)); outline.addLine(to: CGPoint(x: 10 * scale, y: 21 * scale))
            outline.move(to: CGPoint(x: 11 * scale, y: 12 * scale)); outline.addLine(to: CGPoint(x: 21 * scale, y: 12 * scale))
            context.stroke(outline, with: .color(.white.opacity(0.9)), style: StrokeStyle(lineWidth: 1.6 * scale, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: 5 * scale, y: 6 * scale, width: 3 * scale, height: 3 * scale)), with: .color(Brand.accent))
        }.frame(width: 25, height: 25).accessibilityLabel("Studi0Disk")
    }
}
