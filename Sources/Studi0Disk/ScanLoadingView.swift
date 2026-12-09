import SwiftUI

/// Adapted from Reach's quiet searchlight field. Only the dots redraw.
struct ScanSearchlight: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var compact = false
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 20, paused: reduceMotion)) { timeline in
            Canvas { context, size in
                let time = reduceMotion ? 2 : timeline.date.timeIntervalSinceReferenceDate
                let columns = compact ? 19 : 33, rows = compact ? 9 : 23
                let spacing = min(size.width / CGFloat(columns), size.height / CGFloat(rows))
                let hx = (sin(time * 0.56) * 0.5 + 0.5) * Double(columns - 1)
                let hy = (cos(time * 0.79) * 0.5 + 0.5) * Double(rows - 1)
                for row in 0..<rows { for column in 0..<columns {
                    let distance = hypot(Double(column) - hx, Double(row) - hy)
                    let light = exp(-distance * distance / 9)
                    let wave = (sin(Double(column) * 0.57 - Double(row) * 0.42 + time * 1.1) + 1) / 2
                    let nx = Double(column) / Double(columns - 1) * 2 - 1
                    let ny = Double(row) / Double(rows - 1) * 2 - 1
                    let fade = compact ? 1 : pow(max(0, 1 - nx * nx - ny * ny), 1.4)
                    let diameter: CGFloat = compact ? 1.3 : 2.3
                    let x = (size.width - CGFloat(columns - 1) * spacing) / 2 + CGFloat(column) * spacing
                    let y = (size.height - CGFloat(rows - 1) * spacing) / 2 + CGFloat(row) * spacing
                    context.fill(Path(ellipseIn: CGRect(x: x - diameter / 2, y: y - diameter / 2, width: diameter, height: diameter)), with: .color((light > 0.2 ? Brand.accent : Brand.text).opacity((0.08 + light * 0.75 + wave * 0.08) * fade)))
                } }
            }
        }.frame(width: compact ? 70 : 396, height: compact ? 30 : 276).accessibilityHidden(true)
    }
}
struct SnapshotLoadingBar: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion)) { timeline in
            GeometryReader { geometry in
                let phase = reduceMotion ? 0.5 : (sin(timeline.date.timeIntervalSinceReferenceDate * 1.8) + 1) / 2
                Capsule().fill(Brand.line).overlay(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: [Brand.accent.opacity(0.1), Brand.accent.opacity(0.8), Brand.accent.opacity(0.1)], startPoint: .leading, endPoint: .trailing)).frame(width: geometry.size.width * 0.38).offset(x: (geometry.size.width * 0.62) * phase)
                }
            }
        }.frame(width: 220, height: 3).accessibilityLabel("Loading saved snapshot")
    }
}
struct ScanLoadingView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        VStack(spacing: 16) {
            if model.loadingScope {
                Text("Opening saved view").font(.system(size: 16, weight: .medium))
                SnapshotLoadingBar()
                Text("Restoring folders and their measured sizes.").font(.system(size: 11)).foregroundStyle(Brand.muted)
                Button("Rescan instead") { model.rescanInstead() }.disabled(model.scanning)
            } else if model.scanning {
                VStack(spacing: 16) {
                    Text("Reading file sizes").font(.system(size: 16, weight: .medium))
                    VStack(spacing: 6) {
                        Text(model.scanProgressScope).frame(maxWidth: .infinity).frame(height: 14)
                        Text("\(model.scanProgressCount.formatted()) entries").monospacedDigit().frame(maxWidth: .infinity).frame(height: 14)
                        Text(model.scanProgressName).frame(maxWidth: .infinity).frame(height: 14)
                    }
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(Brand.muted)
                    .lineLimit(1)
                    .truncationMode(.middle)
                    .frame(width: 360)
                }
                .background { ScanSearchlight().offset(y: -70).allowsHitTesting(false) }
                .padding(.top, 100)
            } else if model.folderOffline {
                Image(systemName: "externaldrive.badge.exclamationmark").font(.system(size: 28, weight: .light)).foregroundStyle(Brand.muted)
                Text("This folder is offline").font(.system(size: 16, weight: .medium))
                Text("Reconnect the drive, or edit the folder location. Your tab is saved.").font(.system(size: 11)).foregroundStyle(Brand.muted)
                Button("Edit folder…") { model.editingFolderID = model.activeFolderID }
            } else {
                Text("Space, made visible.").font(.system(size: 16, weight: .medium))
                Button("Scan this folder") { model.scanCurrentScope() }
            }
        }.padding(24).frame(maxWidth: .infinity, maxHeight: .infinity).frame(minHeight: 230).buttonStyle(Studi0ButtonStyle())
    }
}
