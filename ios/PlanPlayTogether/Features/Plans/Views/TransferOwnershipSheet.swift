import SwiftUI

/// The owner picks who takes over the plan, then confirms.
struct TransferOwnershipSheet: View {
    let planTitle: String
    let members: [PlanMember]
    let onConfirm: (PlanMember) -> Void

    @State private var chosen: PlanMember?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(members) { member in
                        Button {
                            chosen = member
                        } label: {
                            MemberRowView(member: member)
                        }
                        .tint(.primary)
                    }
                } footer: {
                    Text("The new owner can edit, delete and manage the plan. You stay in it as a member.")
                }
            }
            .overlay {
                if members.isEmpty {
                    ContentUnavailableView(
                        "No one to hand over to", systemImage: "person.2",
                        description: Text("Invite someone first."))
                }
            }
            .navigationTitle("Transfer ownership")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
            .confirmationDialog(
                chosen.map { "Make \($0.user.name) the owner?" } ?? "",
                isPresented: Binding(get: { chosen != nil }, set: { if !$0 { chosen = nil } }),
                titleVisibility: .visible, presenting: chosen
            ) { member in
                Button("Make \(member.user.name) the owner", role: .destructive) {
                    onConfirm(member)
                    dismiss()
                }
            } message: { member in
                Text("You'll no longer be able to edit or delete \u{201C}\(planTitle)\u{201D}, or remove members. Only \(member.user.name) can hand it back.")
            }
        }
    }
}

#Preview {
    TransferOwnershipSheet(
        planTitle: PlanFixtures.lisbonDetail.title, members: Array(PlanFixtures.members.dropFirst()),
        onConfirm: { _ in })
}
