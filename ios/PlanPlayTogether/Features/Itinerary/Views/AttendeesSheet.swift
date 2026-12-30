import SwiftUI

/// Who's going to an event: everyone in the plan, or exactly the people picked.
struct AttendeesSheet: View {
    @State private var viewModel: AttendeesViewModel
    @Environment(\.dismiss) private var dismiss

    init(viewModel: AttendeesViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            AsyncStateView(viewModel.members, retry: { await viewModel.load() }) { members in
                List {
                    Section {
                        Toggle("Everyone's going", isOn: Binding(
                            get: { viewModel.isEveryone }, set: { viewModel.setEveryone($0) }))
                    } footer: {
                        Text("\u{201C}Everyone\u{201D} includes people who join the plan later.")
                    }
                    if !viewModel.isEveryone {
                        Section("Going") {
                            ForEach(members) { member in
                                AttendeeToggleRow(
                                    user: member.user, isGoing: viewModel.isGoing(member),
                                    toggle: { viewModel.toggle(member) })
                            }
                        }
                        if !viewModel.formerAttendees.isEmpty {
                            Section {
                                ForEach(viewModel.formerAttendees) { person in
                                    Text(person.name).foregroundStyle(.secondary)
                                }
                            } header: {
                                Text("Left the plan")
                            } footer: {
                                Text("They're taken off this event when you save.")
                            }
                        }
                    }
                    if let problem = viewModel.saveProblem {
                        Section {
                            Text(problem).foregroundStyle(.red)
                        }
                    }
                }
                .disabled(viewModel.isSaving)
            }
            .navigationTitle("Who's going")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                        .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Button("Save") { Task { await viewModel.save() } }
                            .disabled(!viewModel.hasChanges || viewModel.members.value == nil)
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSaving)
            .task { await viewModel.load() }
        }
    }
}

#Preview {
    AttendeesSheet(viewModel: AttendeesViewModel(
        event: ItineraryFixtures.tramDetail, context: ItineraryFixtures.context,
        repository: PreviewItineraryRepository(), onSaved: { _ in }))
}
