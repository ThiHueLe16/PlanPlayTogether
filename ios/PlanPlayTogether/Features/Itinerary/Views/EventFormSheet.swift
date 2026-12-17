import SwiftUI

/// Adding or editing an event: what, which day (or Ideas), when, where, notes, links; who's going for a new one.
struct EventFormSheet: View {
    @State private var viewModel: EventFormViewModel
    @State private var isConfirmingDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale

    init(viewModel: EventFormViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                if let notice = viewModel.conflictNotice {
                    Section {
                        Label(notice, systemImage: "arrow.triangle.2.circlepath")
                            .foregroundStyle(.orange)
                    }
                }
                Group {
                    whatSection
                    whenSection
                    whereSection
                    notesSection
                    linksSection
                    if !viewModel.isEditing {
                        attendeesSection
                    }
                }
                .disabled(viewModel.isSaving)
                if let problem = viewModel.saveProblem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(viewModel.isEditing ? "Edit event" : "New event")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        if viewModel.hasChanges { isConfirmingDiscard = true } else { dismiss() }
                    }
                    .disabled(viewModel.isSaving)
                }
                ToolbarItem(placement: .confirmationAction) {
                    if viewModel.isSaving {
                        ProgressView()
                    } else {
                        Button(viewModel.isEditing ? "Save" : "Add") { Task { await viewModel.save() } }
                            .disabled(!viewModel.canSave || (viewModel.isEditing && !viewModel.hasChanges))
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSaving || viewModel.hasChanges)
            .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
            }
            .task { await viewModel.loadMembers() }
        }
    }

    private var whatSection: some View {
        Section {
            TextField("Title, e.g. Dinner at the harbour", text: $viewModel.draft.title)
            problemText(.title)
        }
    }

    private var whenSection: some View {
        Section("When") {
            Picker("Day", selection: $viewModel.draft.dayDate) {
                ForEach(viewModel.selectableDays, id: \.self) { day in
                    Text(dayLabel(day)).tag(Optional(day))
                }
                Text("Ideas (no day yet)").tag(CalendarDate?.none)
            }
            problemText(.dayDate)
            Toggle("Start time", isOn: Binding(
                get: { viewModel.draft.startTime != nil },
                set: { viewModel.setStartTime($0 ? ClockTime(hour: 12, minute: 0) : nil) }))
            if let start = viewModel.draft.startTime {
                DatePicker("Starts", selection: timeBinding(start) { viewModel.setStartTime($0) },
                           displayedComponents: .hourAndMinute)
                problemText(.startTime)
                Toggle("End time", isOn: Binding(
                    get: { viewModel.draft.endTime != nil },
                    set: { viewModel.draft.endTime = $0 ? Self.anHourAfter(start) : nil }))
                    .disabled(Self.anHourAfter(start) == nil)
                if let end = viewModel.draft.endTime {
                    DatePicker("Ends", selection: timeBinding(end) { viewModel.draft.endTime = $0 },
                               displayedComponents: .hourAndMinute)
                }
            }
            problemText(.endTime)
        }
    }

    private var whereSection: some View {
        Section("Where (optional)") {
            TextField("Place, e.g. Time Out Market", text: $viewModel.draft.placeName)
            problemText(.placeName)
            TextField("Address", text: $viewModel.draft.address, axis: .vertical)
                .lineLimit(1...3)
                .textContentType(.fullStreetAddress)
            problemText(.address)
        }
    }

    private var notesSection: some View {
        Section("Notes (optional)") {
            TextField("Bookings, what to bring …", text: $viewModel.draft.notes, axis: .vertical)
                .lineLimit(3...8)
            problemText(.notes)
        }
    }

    private var linksSection: some View {
        Section {
            ForEach($viewModel.draft.links) { $link in
                EventLinkEditorRow(link: $link, problem: viewModel.problem(for: .link(link.id)))
                    .swipeActions {
                        Button("Remove", role: .destructive) { viewModel.removeLink(id: link.id) }
                    }
            }
            if viewModel.canAddLink {
                Button("Add a link", systemImage: "link.badge.plus") { viewModel.addLink() }
            }
            problemText(.links)
        } header: {
            Text("Links (optional)")
        } footer: {
            if !viewModel.draft.links.isEmpty {
                Text("Swipe a link to remove it.")
            }
        }
    }

    @ViewBuilder
    private var attendeesSection: some View {
        Section {
            Toggle("Everyone's going", isOn: Binding(
                get: { viewModel.draft.attendees == .everyone },
                set: { viewModel.setEveryoneGoing($0) }))
                .disabled(viewModel.members.value == nil)
            if viewModel.draft.attendees != .everyone {
                switch viewModel.members {
                case .idle, .loading:
                    ProgressView().frame(maxWidth: .infinity)
                case .failed(let error):
                    VStack(alignment: .leading, spacing: 8) {
                        Text(error.message).foregroundStyle(.secondary)
                        if error.canRetry {
                            Button("Try again") { Task { await viewModel.loadMembers() } }
                        }
                    }
                case .loaded(let members):
                    ForEach(members) { member in
                        AttendeeToggleRow(
                            user: member.user, isGoing: viewModel.draft.attendees.contains(member.id),
                            toggle: { viewModel.toggleAttendee(member.id) })
                    }
                }
            }
            problemText(.attendees)
        } header: {
            Text("Who's going")
        } footer: {
            Text("\u{201C}Everyone\u{201D} includes people who join the plan later.")
        }
    }

    @ViewBuilder
    private func problemText(_ field: EventField) -> some View {
        if let problem = viewModel.problem(for: field) {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private func timeBinding(_ time: ClockTime, set: @escaping (ClockTime) -> Void) -> Binding<Date> {
        Binding(get: { time.date() }, set: { set(ClockTime($0)) })
    }

    /// The default end: an hour after the start, at most 23:59; `nil` when no later time is left.
    private static func anHourAfter(_ start: ClockTime) -> ClockTime? {
        let minutes = min(start.minutesSinceMidnight + 60, 23 * 60 + 59)
        guard minutes > start.minutesSinceMidnight else { return nil }
        return ClockTime(hour: minutes / 60, minute: minutes % 60)
    }

    private func dayLabel(_ day: CalendarDate) -> String {
        let date = CalendarDateFormatter(locale: locale).string(from: day)
        guard let index = viewModel.context.days.firstIndex(of: day) else { return date }
        return String(localized: "Day \(index + 1) · \(date)")
    }
}

#Preview("New") {
    EventFormSheet(viewModel: EventFormViewModel(
        mode: .create(dayDate: ItineraryFixtures.days[0]), context: ItineraryFixtures.context,
        repository: PreviewItineraryRepository(), onSaved: { _ in }))
}

#Preview("Edit") {
    EventFormSheet(viewModel: EventFormViewModel(
        mode: .edit(ItineraryFixtures.dinnerDetail), context: ItineraryFixtures.context,
        repository: PreviewItineraryRepository(), onSaved: { _ in }))
}
