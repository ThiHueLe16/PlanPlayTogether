import PhotosUI
import SwiftUI

/// The owner edits a plan's details and cover. Only what changed is sent.
struct EditPlanSheet: View {
    @State private var viewModel: EditPlanViewModel
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isPickingCover = false
    @State private var coverPreview: Image?
    @State private var isConfirmingDiscard = false
    @Environment(\.dismiss) private var dismiss
    @Environment(\.displayScale) private var displayScale

    init(viewModel: EditPlanViewModel) {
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

                coverSection

                PlanFormSections(
                    draft: $viewModel.draft, setStartDate: { viewModel.setStartDate($0) },
                    problem: { viewModel.problem(for: $0) },
                    currencyFooter: "Can be changed only while the plan has no expenses or payments.")
                .disabled(viewModel.isSaving)

                if let problem = viewModel.saveProblem {
                    Section {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle("Edit plan")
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
                        Button("Save") { Task { await viewModel.save() } }
                            .disabled(!viewModel.canSave || !viewModel.hasChanges)
                    }
                }
            }
            .interactiveDismissDisabled(viewModel.isSaving || viewModel.hasChanges)
            .confirmationDialog("Discard your changes?", isPresented: $isConfirmingDiscard, titleVisibility: .visible) {
                Button("Discard changes", role: .destructive) { dismiss() }
            } message: {
                Text("The plan stays as it was.")
            }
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
                        PlanCoverView(url: viewModel.showsCurrentCover ? viewModel.plan.coverUrl : nil, cornerRadius: 0)
                    }
                    if viewModel.isLoadingCover {
                        ProgressView()
                    }
                }
                .frame(height: 140)
                .frame(maxWidth: .infinity)
                .clipped()
                .overlay(alignment: .bottomTrailing) {
                    Text(viewModel.hasCover ? "Change cover" : "Add cover")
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
            if viewModel.hasCover {
                Button("Remove cover", role: .destructive) {
                    pickedPhoto = nil
                    coverPreview = nil
                    viewModel.removeCover()
                }
                .disabled(viewModel.isSaving)
            } else if viewModel.cover == .remove {
                Button("Keep the current cover") { viewModel.keepCover() }
                    .disabled(viewModel.isSaving)
            }
            if let problem = viewModel.problem(for: .coverMediaId) {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }


    /// Reads the picked photo from the library (local, not the network) and shows a preview of it.
    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else { return }
        viewModel.beginCoverLoad()
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            if pickedPhoto == item { viewModel.coverFailedToLoad() }
            return
        }
        guard pickedPhoto == item else { return }
        let thumbnail = await PhotoThumbnail.make(from: data, points: 500, scale: displayScale)
        guard pickedPhoto == item, viewModel.replaceCover(with: data) else { return }
        coverPreview = thumbnail.map(Image.init(uiImage:))
    }
}

#Preview {
    EditPlanSheet(viewModel: EditPlanViewModel(
        plan: PlanFixtures.lisbonDetail, settings: PreviewPlanSettingsRepository(), plans: PreviewPlansRepository(),
        uploader: PreviewMediaUploader(), onSaved: { _ in }))
}
