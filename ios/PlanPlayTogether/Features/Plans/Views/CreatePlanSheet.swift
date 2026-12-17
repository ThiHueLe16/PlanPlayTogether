import PhotosUI
import SwiftUI

/// "New plan": title, dates and currency, optionally a destination, a description and a cover photo.
struct CreatePlanSheet: View {
    @State private var viewModel: CreatePlanViewModel
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isPickingCover = false
    @State private var coverPreview: Image?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    init(viewModel: CreatePlanViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            Form {
                coverSection

                PlanFormSections(
                    draft: $viewModel.draft, setStartDate: { viewModel.setStartDate($0) },
                    problem: { viewModel.problem(for: $0) })
                .disabled(viewModel.isSaving)

                if let problem = viewModel.saveProblem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("New plan")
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
                        Button("Create") { Task { await viewModel.save() } }
                            .disabled(!viewModel.canSave)
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSaving)
        }
    }

    private var coverSection: some View {
        Section {
            Button {
                isPickingCover = true
            } label: {
                ZStack {
                    if let coverPreview {
                        coverPreview.resizable().scaledToFill()
                    } else {
                        PlanCoverView(url: nil, cornerRadius: 0)
                    }
                    if viewModel.isLoadingCover {
                        ProgressView()
                    }
                }
                .frame(height: 140)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Text(coverPreview == nil ? "Add cover" : "Change cover")
                        .font(.caption.bold())
                        .padding(6)
                        .background(.thinMaterial, in: Capsule())
                        .padding(8)
                }
            }
            .listRowInsets(EdgeInsets())
            .disabled(viewModel.isSaving)
            .photosPicker(isPresented: $isPickingCover, selection: $pickedPhoto, matching: .images)
            .onChange(of: pickedPhoto) { _, item in
                Task { await loadPickedPhoto(item) }
            }
            if coverPreview != nil {
                Button("Remove cover", role: .destructive) {
                    pickedPhoto = nil
                }
                .disabled(viewModel.isSaving)
            }
            problemText(.coverMediaId)
        }
    }

    @ViewBuilder
    private func problemText(_ field: PlanField) -> some View {
        if let problem = viewModel.problem(for: field) {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    /// Reads the picked photo from the library (local, not the network) and shows a preview of it.
    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else {
            if viewModel.setCover(nil) { coverPreview = nil }
            return
        }
        viewModel.beginCoverLoad()
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            if pickedPhoto == item { viewModel.coverFailedToLoad() }
            return
        }
        guard pickedPhoto == item else { return }
        let thumbnail = await PhotoThumbnail.make(from: data, points: 500, scale: displayScale)
        guard pickedPhoto == item, viewModel.setCover(data) else { return }
        coverPreview = thumbnail.map(Image.init(uiImage:))
    }
}

#Preview {
    CreatePlanSheet(viewModel: CreatePlanViewModel(
        repository: PreviewPlansRepository(), uploader: PreviewMediaUploader(), onCreated: { _ in },
        onAlreadyCreated: {}))
}
