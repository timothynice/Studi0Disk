import SwiftUI
import Studi0DiskCore

struct ItemCleanupCard: View {
    @EnvironmentObject var model: AppModel
    let item: ItemCleanupAssessment
    @State private var choice: CleanupDisposition = .skip
    @State private var confirm = false
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(item.directory ? "Folder assessment" : "File assessment", systemImage: item.directory ? "folder" : "doc")
                Spacer()
                Text(formatBytes(item.bytes)).monospacedDigit()
            }.font(.system(size: 16, weight: .medium))
            Text(item.path).font(.system(size: 11, design: .monospaced)).foregroundStyle(Brand.muted).textSelection(.enabled)
            if let blocked = item.blockedReason {
                Label("Protected · no cleanup action", systemImage: "lock.shield").foregroundStyle(.orange)
                Text(blocked).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
            } else {
                Text(item.risk.title).font(.system(size: 13, weight: .semibold)).foregroundStyle(item.risk == .rebuildable ? Brand.accent : .orange)
                Text(item.explanation).font(.system(size: 12)).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 18) {
                    ForEach(item.choices, id: \.self) { option in
                        Button { choice = option } label: {
                            Label(option.title, systemImage: choice == option ? "largecircle.fill.circle" : "circle")
                        }.buttonStyle(.plain).foregroundStyle(choice == option ? Brand.accent : Brand.muted)
                            .accessibilityAddTraits(choice == option ? .isSelected : [])
                    }
                }.font(.system(size: 12)).disabled(model.working)
                Text(choice == .delete ? "Permanent deletion cannot be undone in Studi0Disk. Actual freed space may be lower because of APFS sharing or snapshots." : choice == .quarantine ? "Moving an item can affect applications that use it. Quarantine keeps a recovery copy on the same volume and frees no space. This item will not expire automatically." : "This item will stay where it is.").font(.system(size: 11)).foregroundStyle(Brand.muted)
                HStack {
                    Spacer()
                    Button(choice == .skip ? "Select an action" : choice == .delete ? "Delete permanently…" : "Move to quarantine…") { confirm = true }
                        .buttonStyle(Studi0ButtonStyle(primary: true)).disabled(choice == .skip || model.working)
                }
            }
        }.padding(20).background(Brand.panel, in: RoundedRectangle(cornerRadius: 9))
        .onAppear { choice = item.recommended }
        .confirmationDialog(choice == .delete ? "Permanently delete this item?" : "Move this item to quarantine?", isPresented: $confirm, titleVisibility: .visible) {
            Button(choice == .delete ? "Delete permanently" : "Move to quarantine", role: choice == .delete ? .destructive : nil) { model.cleanItem(item, choice: choice) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("\(item.path)\n\(formatBytes(item.bytes)) allocated\n\(item.explanation)\n" + (choice == .delete ? "This cannot be undone here." : "You can restore it from Quarantine. It will not expire automatically.") + "\nThe item will be checked again before acting.")
        }
    }
}
