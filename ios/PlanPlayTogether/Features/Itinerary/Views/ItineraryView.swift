import SwiftUI

/// A plan's itinerary: each day with its events, then Ideas. Events open; new ones are added per day or in Ideas.
struct ItineraryView: View {
    /// The form's purpose; identifiable so a new choice opens a new sheet.
    private struct FormRequest: Identifiable {
        let id = UUID()
        let dayDate: CalendarDate?
    }

    @State private var viewModel: ItineraryViewModel
    @State private var formRequest: FormRequest?
    @Environment(\.locale) private var locale
    @Environment(\.planLinks) private var links
    @Environment(PlanNavigation.self) private var navigation: PlanNavigation?

    private let services: ItineraryServices

    init(viewModel: ItineraryViewModel, services: ItineraryServices) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
    }

    var body: some View {
        AsyncStateView(viewModel.state, retry: { await viewModel.load() }) { itinerary in
            list(itinerary)
        }
        .navigationTitle("Itinerary")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if viewModel.state.value != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button("Add event", systemImage: "plus") {
                        formRequest = FormRequest(dayDate: viewModel.currentContext.days.first)
                    }
                }
            }
        }
        .navigationDestination(for: EventRoute.self) { route in
            switch route {
            case .event(let id):
                EventDetailView(
                    viewModel: EventDetailViewModel(
                        eventId: id, context: viewModel.currentContext, repository: services.repository,
                        currentUser: services.currentUser, uploader: services.uploader, realtime: services.realtime,
                        onChanged: { Task { await viewModel.load() } }),
                    services: services,
                    onDeleted: { title, result in
                        Task { await viewModel.eventDeleted(id: id, title: title, result: result) }
                    },
                    onGone: { title in
                        Task { await viewModel.eventGone(id: id, title: title) }
                    })
            }
        }
        .sheet(item: $formRequest) { request in
            EventFormSheet(viewModel: EventFormViewModel(
                mode: .create(dayDate: request.dayDate), context: viewModel.currentContext,
                repository: services.repository,
                onSaved: { _ in
                    formRequest = nil
                    await viewModel.load()
                }))
        }
        .alert(
            "Itinerary updated",
            isPresented: Binding(get: { viewModel.notice != nil }, set: { if !$0 { viewModel.notice = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.notice ?? "")
        }
        .task {
            if case .idle = viewModel.state { await viewModel.load() }
        }
        .task { await viewModel.followActivity() }
    }

    private func list(_ itinerary: Itinerary) -> some View {
        List {
            if let problem = viewModel.refreshProblem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle")
                        .foregroundStyle(.secondary)
                }
            }
            ForEach(itinerary.days) { day in
                Section {
                    ForEach(day.events) { event in
                        eventRow(event)
                    }
                    Button {
                        formRequest = FormRequest(dayDate: day.date)
                    } label: {
                        Label(day.events.isEmpty ? "Nothing planned yet: add an event" : "Add an event",
                              systemImage: "plus.circle")
                            .font(.subheadline)
                    }
                } header: {
                    dayHeader(day.date)
                }
            }
            Section {
                ForEach(itinerary.ideas) { event in
                    eventRow(event)
                }
                Button {
                    formRequest = FormRequest(dayDate: nil)
                } label: {
                    Label("Add an idea", systemImage: "lightbulb")
                        .font(.subheadline)
                }
            } header: {
                Text("Ideas")
            } footer: {
                Text("Things to do that aren't on a day yet. Move them to a day when you've decided.")
            }
        }
        .refreshable { await viewModel.load() }
    }

    private func dayHeader(_ date: CalendarDate) -> some View {
        HStack {
            if let number = viewModel.dayNumber(of: date) {
                Text("Day \(number)").bold()
            }
            Text(CalendarDateFormatter(locale: locale).string(from: date))
        }
    }

    /// An event opens from its row. With a tappable total the row is not a `NavigationLink`: a list row's link
    /// also fires for a button inside it, so the total would open the event instead of its expenses.
    @ViewBuilder
    private func eventRow(_ event: EventSummary) -> some View {
        if let navigation, let openExpenses = expensesOpener(for: event) {
            HStack {
                EventRowView(event: event, onOpenExpenses: openExpenses)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(Rectangle())
            .onTapGesture { navigation.push(EventRoute.event(id: event.id)) }
            // VoiceOver: the row is one element that opens the event; the total stays its own button.
            .accessibilityElement(children: .contain)
            .accessibilityAction { navigation.push(EventRoute.event(id: event.id)) }
        } else {
            NavigationLink(value: EventRoute.event(id: event.id)) {
                EventRowView(event: event)
            }
        }
    }

    /// An event with expenses opens them from its total, when the app provides that screen.
    private func expensesOpener(for event: EventSummary) -> (() -> Void)? {
        guard event.expenseTotal != nil, let navigation, links.eventExpenses != nil else { return nil }
        return { navigation.open(.eventExpenses(eventId: event.id, eventTitle: event.title)) }
    }
}

#Preview {
    NavigationStack {
        ItineraryView(
            viewModel: ItineraryViewModel(context: ItineraryFixtures.context, repository: PreviewItineraryRepository()),
            services: .preview)
    }
}
