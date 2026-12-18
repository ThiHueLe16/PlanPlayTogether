import PhotosUI
import SwiftUI

/// One event: when and where, who's going (and "I'm going"), notes, links, photos; editing and deleting it.
struct EventDetailView: View {
    private enum Sheet: Identifiable {
        case edit(EventDetail)
        case attendees(EventDetail)
        case photo(EventPhoto)

        var id: String {
            switch self {
            case .edit: "edit"
            case .attendees: "attendees"
            case .photo(let photo): "photo-\(photo.id)"
            }
        }
    }

    @State private var viewModel: EventDetailViewModel
    @State private var sheet: Sheet?
    @State private var isConfirmingDelete = false
    @State private var isPickingPhotos = false
    @State private var pickedPhotos: [PhotosPickerItem] = []
    @Environment(\.dismiss) private var dismiss
    @Environment(\.locale) private var locale
    @Environment(\.planLinks) private var links
    @Environment(PlanNavigation.self) private var navigation: PlanNavigation?

    private let services: ItineraryServices
    private let onDeleted: @MainActor (_ title: String, EventDeletionResult) -> Void
    private let onGone: @MainActor (_ title: String) -> Void

    /// - Parameters:
    ///   - onDeleted: I deleted the event (the screen has closed).
    ///   - onGone: someone else deleted it meanwhile (the screen has closed).
    init(
        viewModel: EventDetailViewModel,
        services: ItineraryServices,
        onDeleted: @escaping @MainActor (_ title: String, EventDeletionResult) -> Void = { _, _ in },
        onGone: @escaping @MainActor (_ title: String) -> Void = { _ in }
    ) {
        _viewModel = State(initialValue: viewModel)
        self.services = services
        self.onDeleted = onDeleted
        self.onGone = onGone
    }

    var body: some View {
        AsyncStateView(viewModel.detail, retry: { await viewModel.load() }) { event in
            content(event)
        }
        .navigationTitle(viewModel.detail.value?.summary.title ?? "")
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(viewModel.isDeleting)
        .toolbar { toolbar }
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .edit(let event):
                EventFormSheet(viewModel: EventFormViewModel(
                    mode: .edit(event), context: viewModel.context, repository: services.repository,
                    onSaved: { updated in
                        viewModel.apply(updated)
                        self.sheet = nil
                    }))
            case .attendees(let event):
                AttendeesSheet(viewModel: AttendeesViewModel(
                    event: event, context: viewModel.context, repository: services.repository,
                    onSaved: { updated in
                        viewModel.apply(updated)
                        self.sheet = nil
                    }))
            case .photo(let photo):
                EventPhotoSheet(photo: photo, canDelete: viewModel.canDelete(photo)) {
                    Task { await viewModel.deletePhoto(photo) }
                }
            }
        }
        .photosPicker(isPresented: $isPickingPhotos, selection: $pickedPhotos,
                      maxSelectionCount: max(1, min(10, viewModel.photoRoom)), matching: .images)
        .onChange(of: pickedPhotos) { _, items in
            guard !items.isEmpty else { return }
            pickedPhotos = []
            Task { await addPhotos(items) }
        }
        .onChange(of: viewModel.deletion) { _, result in
            guard let result else { return }
            let title = viewModel.detail.value?.summary.title ?? ""
            dismiss()
            onDeleted(title, result)
        }
        .onChange(of: viewModel.isGone) { _, isGone in
            guard isGone else { return }
            let title = viewModel.detail.value?.summary.title ?? ""
            dismiss()
            onGone(title)
        }
        .confirmationDialog(
            "Delete \u{201C}\(viewModel.detail.value?.summary.title ?? "")\u{201D}?",
            isPresented: $isConfirmingDelete, titleVisibility: .visible
        ) {
            Button("Delete event", role: .destructive) {
                Task { await viewModel.delete(deleteExpenses: false) }
            }
            if viewModel.detail.value?.summary.expenseTotal != nil {
                Button("Delete event and its expenses", role: .destructive) {
                    Task { await viewModel.delete(deleteExpenses: true) }
                }
            }
        } message: {
            Text(deleteImpact)
        }
        .alert(
            "Not possible right now",
            isPresented: Binding(get: { viewModel.problem != nil }, set: { if !$0 { viewModel.problem = nil } })
        ) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(viewModel.problem ?? "")
        }
        .task { await viewModel.load() }
        .task { await viewModel.followActivity() }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if let event = viewModel.detail.value {
            ToolbarItem(placement: .primaryAction) {
                Button("Edit") { sheet = .edit(event) }
                    .disabled(viewModel.isDeleting)
            }
            if viewModel.canDelete {
                ToolbarItem(placement: .secondaryAction) {
                    Button("Delete event", systemImage: "trash", role: .destructive) { isConfirmingDelete = true }
                        .disabled(viewModel.isDeleting)
                }
            }
        }
    }

    private func content(_ event: EventDetail) -> some View {
        List {
            Section {
                header(event)
            }
            goingSection(event)
            if let notes = event.notes {
                Section("Notes") {
                    Text(notes)
                }
            }
            if !event.links.isEmpty {
                Section("Links") {
                    ForEach(event.links, id: \.self) { link in
                        Link(destination: link.url) {
                            Label(link.label ?? link.url.host() ?? link.url.absoluteString, systemImage: "link")
                        }
                    }
                }
            }
            if let total = event.summary.expenseTotal {
                Section {
                    if let navigation, links.eventExpenses != nil {
                        Button {
                            navigation.open(.eventExpenses(eventId: event.id, eventTitle: event.summary.title))
                        } label: {
                            HStack {
                                LabeledContent("Spent at this event") { MoneyText(total).bold() }
                                Image(systemName: "chevron.right")
                                    .font(.footnote.weight(.semibold))
                                    .foregroundStyle(.tertiary)
                                    .accessibilityHidden(true)
                            }
                        }
                        .tint(.primary)
                        .accessibilityIdentifier("event-expenses")
                        .accessibilityHint("Shows this event's expenses")
                    } else {
                        LabeledContent("Spent at this event") { MoneyText(total).bold() }
                    }
                }
            }
            photosSection(event)
        }
        .refreshable { await viewModel.load() }
    }

    private func header(_ event: EventDetail) -> some View {
        let summary = event.summary
        return VStack(alignment: .leading, spacing: 8) {
            Text(summary.title)
                .font(.title2.bold())
            Label(whenText(summary), systemImage: summary.dayDate == nil ? "lightbulb" : "calendar")
                .foregroundStyle(.secondary)
            if let place = summary.placeName ?? summary.address {
                if let url = summary.mapsURL {
                    Link(destination: url) {
                        Label(place, systemImage: "mappin.and.ellipse")
                    }
                } else {
                    Label(place, systemImage: "mappin.and.ellipse")
                        .foregroundStyle(.secondary)
                }
            }
            if summary.placeName != nil, let address = summary.address {
                Text(address)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 28)
            }
            Text("Added by \(event.createdBy.name)")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding(.vertical, 4)
    }

    private func goingSection(_ event: EventDetail) -> some View {
        Section {
            if let isGoing = viewModel.isGoing {
                Toggle("I'm going", isOn: Binding(
                    get: { isGoing },
                    set: { going in Task { await viewModel.setGoing(going) } }))
                    .disabled(viewModel.isChangingGoing)
            }
            if event.summary.everyoneGoing {
                Label("Everyone in the plan", systemImage: "person.3")
            } else if event.attendees.isEmpty {
                Text("Nobody yet").foregroundStyle(.secondary)
            } else {
                ForEach(event.attendees) { person in
                    HStack(spacing: 12) {
                        AvatarView(user: person, size: 28)
                        Text(person.name)
                        if person.isFormerMember {
                            Text("Left the plan")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            Button("Change who's going") { sheet = .attendees(event) }
        } header: {
            Text("Who's going (\(event.summary.attendeeCount))")
        }
    }

    private func photosSection(_ event: EventDetail) -> some View {
        Section {
            if !event.photos.isEmpty {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 4)], spacing: 4) {
                    ForEach(event.photos) { photo in
                        Button {
                            sheet = .photo(photo)
                        } label: {
                            thumbnail(photo)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .listRowInsets(EdgeInsets(top: 8, leading: 8, bottom: 8, trailing: 8))
            }
            if viewModel.isUploadingPhotos {
                HStack {
                    ProgressView()
                    Text("Adding photos…").foregroundStyle(.secondary)
                }
            }
            if viewModel.failedPhotoCount > 0 {
                VStack(alignment: .leading, spacing: 8) {
                    Text("^[\(viewModel.failedPhotoCount) photo](inflect: true) couldn't be added.")
                        .foregroundStyle(.red)
                    if let reason = firstFailure {
                        Text(reason).font(.footnote).foregroundStyle(.secondary)
                    }
                    HStack {
                        if viewModel.photosBlocked == nil {
                            Button("Try again") { Task { await viewModel.retryFailedPhotos() } }
                        }
                        Spacer()
                        Button("Discard", role: .destructive) { viewModel.discardFailedPhotos() }
                    }
                    .buttonStyle(.borderless)
                }
            }
            if viewModel.photoRoom > 0 {
                Button("Add photos", systemImage: "photo.badge.plus") { isPickingPhotos = true }
            } else if !viewModel.isUploadingPhotos {
                Text("This event has as many photos as it can hold (\(EventDetail.maxPhotos)).")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Photos (\(event.photos.count))")
        }
    }

    private func thumbnail(_ photo: EventPhoto) -> some View {
        AsyncImage(url: photo.thumbUrl ?? photo.url) { phase in
            if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Rectangle().fill(.quaternary)
            }
        }
        .frame(minWidth: 96, minHeight: 96)
        .aspectRatio(1, contentMode: .fill)
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .overlay {
            if viewModel.deletingPhotoIds.contains(photo.id) {
                ProgressView()
            }
        }
        .accessibilityLabel(Text("Photo by \(photo.uploadedBy.name)"))
    }

    private var firstFailure: String? {
        for photo in viewModel.pendingPhotos {
            if case .failed(let reason) = photo.status { return reason }
        }
        return nil
    }

    private func whenText(_ summary: EventSummary) -> String {
        guard let day = summary.dayDate else { return String(localized: "Idea, not on a day yet") }
        var text = CalendarDateFormatter(locale: locale).string(from: day)
        if let number = viewModel.context.days.firstIndex(of: day).map({ $0 + 1 }) {
            text = String(localized: "Day \(number)") + " · " + text
        }
        if let start = summary.startTime {
            text += " · " + ClockTimeFormatter(locale: locale).string(from: start, to: summary.endTime)
        }
        return text
    }

    private var deleteImpact: String {
        guard let event = viewModel.detail.value else { return "" }
        var parts: [String] = []
        if !event.photos.isEmpty {
            parts.append(String(localized: "Its photos (\(event.photos.count)) are removed for everyone."))
        }
        if event.summary.expenseTotal != nil {
            parts.append(String(localized: "Its expenses become plan expenses, unless you delete them with it (only those you may delete)."))
        }
        return parts.isEmpty ? String(localized: "It's removed for everyone in the plan.") : parts.joined(separator: " ")
    }

    /// Copies the picked photos out of the library as temporary files (never whole into memory), then hands them
    /// over in order.
    private func addPhotos(_ items: [PhotosPickerItem]) async {
        var files: [URL] = []
        for item in items {
            if let picked = try? await item.loadTransferable(type: PickedImageFile.self) { files.append(picked.url) }
        }
        if files.count < items.count {
            viewModel.problem = String(localized: "Some photos couldn't be read from your library.")
        }
        guard !files.isEmpty else { return }
        await viewModel.addPhotos(files)
    }
}

#Preview {
    NavigationStack {
        EventDetailView(
            viewModel: EventDetailViewModel(
                eventId: ItineraryFixtures.dinner.id, context: ItineraryFixtures.context,
                repository: PreviewItineraryRepository(), currentUser: PreviewCurrentUserProvider(),
                uploader: PreviewMediaUploader()),
            services: .preview)
    }
}
