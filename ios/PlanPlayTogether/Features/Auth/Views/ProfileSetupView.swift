import PhotosUI
import SwiftUI

/// After the first sign-in: display name, handle and an optional photo.
struct ProfileSetupView: View {
    @State private var viewModel: ProfileSetupViewModel
    @State private var pickedPhoto: PhotosPickerItem?
    @State private var isPickingPhoto = false
    @State private var avatarPreview: Image?
    @State private var isConfirmingSignOut = false
    @Environment(\.displayScale) private var displayScale

    init(viewModel: ProfileSetupViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        NavigationStack {
            AsyncStateView(viewModel.profile, retry: { await viewModel.load() }) { _ in
                form
            }
            .navigationTitle("Your profile")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Sign out") { isConfirmingSignOut = true }
                        .disabled(viewModel.isSaving)
                }
            }
            .confirmationDialog("Sign out?", isPresented: $isConfirmingSignOut, titleVisibility: .visible) {
                Button("Sign out", role: .destructive) { Task { await viewModel.signOut() } }
            } message: {
                Text("Your profile isn't finished. You can sign in again with the same email or phone number and continue.")
            }
        }
        .task {
            if case .idle = viewModel.profile { await viewModel.load() }
        }
    }

    private var form: some View {
        Form {
            Section {
                avatarPicker
                    .frame(maxWidth: .infinity)
                    .listRowBackground(Color.clear)
            }

            Section {
                TextField("Display name", text: $viewModel.displayName)
                    .textContentType(.name)
                    .disabled(viewModel.namesSaved)
            } header: {
                Text("Name")
            } footer: {
                if let problem = viewModel.displayNameProblem {
                    Text(problem).foregroundStyle(.red)
                } else {
                    Text("How friends see you in plans and chats.")
                }
            }

            Section {
                HStack(spacing: 2) {
                    Text("@").foregroundStyle(.secondary)
                    TextField("handle", text: $viewModel.handle)
                        .textContentType(.username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .disabled(viewModel.namesSaved)
                }
            } header: {
                Text("Handle")
            } footer: {
                handleFooter
            }

            if case .avatarFailed(let message) = viewModel.phase {
                Section {
                    Button("Try again") { Task { await viewModel.save() } }
                    Button("Skip for now") { Task { await viewModel.skipAvatar() } }
                } header: {
                    Text("Photo not saved")
                } footer: {
                    Text(message)
                }
            } else {
                Section {
                    Button {
                        Task { await viewModel.save() }
                    } label: {
                        HStack {
                            Spacer()
                            if viewModel.isSaving {
                                ProgressView()
                            } else {
                                Text("Continue").bold()
                            }
                            Spacer()
                        }
                    }
                    .disabled(!viewModel.canSave)
                } footer: {
                    if let problem = viewModel.saveProblem {
                        Text(problem).foregroundStyle(.red)
                    }
                }
            }
        }
        .task(id: viewModel.handle) { await viewModel.checkHandle() }
    }

    private var avatarPicker: some View {
        Button {
            isPickingPhoto = true
        } label: {
            VStack(spacing: 8) {
                Group {
                    if let avatarPreview {
                        avatarPreview.resizable().scaledToFill()
                    } else {
                        Image(systemName: "person.crop.circle.fill")
                            .resizable()
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(width: 96, height: 96)
                .clipShape(Circle())
                if viewModel.isLoadingPhoto {
                    ProgressView()
                } else {
                    Text(avatarPreview == nil ? "Add photo" : "Change photo")
                        .font(.subheadline)
                }
                if let problem = viewModel.photoProblem {
                    Text(problem)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
        }
        .disabled(viewModel.isSaving)
        .photosPicker(isPresented: $isPickingPhoto, selection: $pickedPhoto, matching: .images)
        .onChange(of: pickedPhoto) { _, item in
            Task { await loadPickedPhoto(item) }
        }
    }

    @ViewBuilder
    private var handleFooter: some View {
        if let problem = viewModel.handleProblem {
            Text(problem).foregroundStyle(.red)
        } else {
            switch viewModel.handleStatus {
            case .empty, .unknown:
                Text("3–30 letters, digits, “_” or “.”. Friends can find you by it.")
            case .invalid:
                Text("Use 3–30 letters, digits, “_” or “.”.").foregroundStyle(.red)
            case .checking:
                Text("Checking…")
            case .available:
                Label("Available", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .taken:
                Label("Already taken", systemImage: "xmark.circle.fill").foregroundStyle(.red)
            }
        }
    }

    /// Reads the picked photo from the library (local, not the network) and shows a small preview of it.
    private func loadPickedPhoto(_ item: PhotosPickerItem?) async {
        guard let item else {
            if viewModel.setAvatar(nil) { avatarPreview = nil }
            return
        }
        viewModel.beginPhotoLoad()
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            if pickedPhoto == item { viewModel.photoFailedToLoad() }
            return
        }
        guard pickedPhoto == item else { return }
        // Decoding a large HEIC takes a moment: not on the main thread.
        let thumbnail = await PhotoThumbnail.make(from: data, points: 200, scale: displayScale)
        guard pickedPhoto == item, viewModel.setAvatar(data) else { return }
        avatarPreview = thumbnail.map(Image.init(uiImage:))
    }
}

#Preview("New user") {
    ProfileSetupView(viewModel: ProfileSetupViewModel(
        repository: PreviewProfileSetupRepository(), uploader: PreviewMediaUploader(),
        onComplete: {}, onSignOut: {}))
}

#Preview("Prefilled") {
    ProfileSetupView(viewModel: ProfileSetupViewModel(
        repository: PreviewProfileSetupRepository(
            profile: UserProfile(id: "preview-user", handle: "anna_s", email: "anna@mail.com", profileComplete: false)),
        uploader: PreviewMediaUploader(), onComplete: {}, onSignOut: {}))
}
