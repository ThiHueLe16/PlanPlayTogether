import SwiftUI

/// Sign in: enter an email address or phone number to get a code.
struct LoginView: View {
    @Bindable var viewModel: LoginViewModel
    @FocusState private var isFieldFocused: Bool

    var body: some View {
        Form {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Plan it. Live it. Split it.")
                        .font(.title2.bold())
                    Text("We'll send you a 6-digit code. No password needed.")
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            }

            Section {
                Picker("Sign in with", selection: $viewModel.channel) {
                    Text("Email").tag(SignInChannel.email)
                    Text("Phone").tag(SignInChannel.sms)
                }
                .pickerStyle(.segmented)

                identifierField
            } footer: {
                if let problem = viewModel.problem {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(problem.message)
                            .foregroundStyle(.red)
                        if problem.suggestsEmail && viewModel.channel == .sms {
                            Button("Use email instead") { viewModel.useEmailInstead() }
                        }
                    }
                }
            }

            Section {
                Button {
                    Task { await viewModel.sendCode() }
                } label: {
                    HStack {
                        Spacer()
                        if viewModel.isSending {
                            ProgressView()
                        } else {
                            Text("Send code").bold()
                        }
                        Spacer()
                    }
                }
                .disabled(!viewModel.canSend)
            }
        }
        .navigationTitle("Sign in")
        .onAppear { isFieldFocused = true }
    }

    @ViewBuilder
    private var identifierField: some View {
        switch viewModel.channel {
        case .email:
            TextField("you@example.com", text: $viewModel.identifier)
                .keyboardType(.emailAddress)
                .textContentType(.emailAddress)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($isFieldFocused)
                .submitLabel(.send)
                .onSubmit { Task { await viewModel.sendCode() } }
        case .sms:
            TextField("+49 151 1234 5678", text: $viewModel.identifier)
                .keyboardType(.phonePad)
                .textContentType(.telephoneNumber)
                .focused($isFieldFocused)
        }
    }
}

#Preview("Email") {
    NavigationStack {
        LoginView(viewModel: LoginViewModel(repository: PreviewAuthRepository()))
    }
}

#Preview("Phone") {
    let viewModel = LoginViewModel(repository: PreviewAuthRepository())
    viewModel.channel = .sms
    viewModel.identifier = "+49 151 1234 5678"
    return NavigationStack {
        LoginView(viewModel: viewModel)
    }
}
