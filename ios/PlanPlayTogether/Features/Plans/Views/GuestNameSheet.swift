import SwiftUI

/// Adds a guest (someone without an account yet) by name, or renames one.
struct GuestNameSheet: View {
    /// `nil`: a new guest.
    let guest: PlanMember?
    /// Sends the name; answers a problem to show, or `nil` when done.
    let onSave: (String) async -> String?

    @State private var name: String
    @State private var problem: String?
    @State private var isSaving = false
    @FocusState private var isFocused: Bool
    @Environment(\.dismiss) private var dismiss

    init(guest: PlanMember?, onSave: @escaping (String) async -> String?) {
        self.guest = guest
        self.onSave = onSave
        _name = State(initialValue: guest?.user.displayName ?? "")
    }

    private var trimmed: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Anna", text: $name)
                        .textContentType(.name)
                        .focused($isFocused)
                        .submitLabel(.done)
                        .onSubmit { Task { await save() } }
                        .accessibilityIdentifier("guest-name")
                    if let problem {
                        Text(problem)
                            .font(.footnote)
                            .foregroundStyle(.red)
                    }
                } footer: {
                    if guest == nil {
                        Text("For someone who isn't in the app yet: you can add them to expenses and events now. They can't settle up until they join.")
                    }
                }
            }
            .navigationTitle(guest == nil ? "Add guest" : "Rename guest")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSaving {
                        ProgressView()
                    } else {
                        Button(guest == nil ? "Add" : "Save") { Task { await save() } }
                            .disabled(trimmed.isEmpty || trimmed == guest?.user.displayName)
                    }
                }
            }
            .interactiveDismissDisabled(isSaving)
            .onAppear { isFocused = true }
        }
    }

    private func save() async {
        guard !trimmed.isEmpty, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        problem = await onSave(trimmed)
        if problem == nil { dismiss() }
    }
}

#Preview("Add") {
    GuestNameSheet(guest: nil, onSave: { _ in nil })
}

#Preview("Rename") {
    GuestNameSheet(guest: PlanFixtures.guest, onSave: { _ in "Enter a name of up to 60 characters." })
}
