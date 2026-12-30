import SwiftUI

/// Enter the 6-digit code; a complete code is checked right away.
struct OtpVerifyView: View {
    @State private var viewModel: OtpVerifyViewModel
    @FocusState private var isCodeFocused: Bool

    init(viewModel: OtpVerifyViewModel) {
        _viewModel = State(initialValue: viewModel)
    }

    var body: some View {
        Form {
            Section {
                TextField("123456", text: $viewModel.code)
                    .keyboardType(.numberPad)
                    .textContentType(.oneTimeCode)
                    .font(.title.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .focused($isCodeFocused)
                    .disabled(viewModel.needsNewCode)
            } header: {
                Text("Enter the code we sent to \(viewModel.identifier.masked).")
                    .textCase(nil)
            } footer: {
                messageView
            }

            Section {
                Button {
                    Task { await viewModel.verify() }
                } label: {
                    HStack {
                        Spacer()
                        if viewModel.isVerifying {
                            ProgressView()
                        } else {
                            Text("Continue").bold()
                        }
                        Spacer()
                    }
                }
                .disabled(!viewModel.canVerify)
            }

            Section {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    let wait = viewModel.secondsUntilResend(at: context.date)
                    Button {
                        Task { await viewModel.resend() }
                    } label: {
                        if viewModel.isResending {
                            ProgressView()
                        } else if wait > 0 {
                            Text("Send a new code in \(wait) s")
                        } else {
                            Text("Send a new code")
                        }
                    }
                    .disabled(!viewModel.canResend(at: context.date))
                }
            }
        }
        .navigationTitle("Enter code")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { isCodeFocused = true }
        .onChange(of: viewModel.code) {
            Task { await viewModel.codeChanged() }
        }
    }

    @ViewBuilder
    private var messageView: some View {
        switch viewModel.message {
        case .info(let text)?:
            Text(text)
        case .problem(let text)?:
            Text(text).foregroundStyle(.red)
        case nil:
            EmptyView()
        }
    }
}

#Preview {
    NavigationStack {
        OtpVerifyView(viewModel: OtpVerifyViewModel(
            pending: PendingSignIn(
                identifier: SignInIdentifier("anna@mail.com", channel: .email)!,
                challenge: OtpChallenge(challengeId: "preview", expiresAt: .now.addingTimeInterval(600)),
                sentAt: .now),
            repository: PreviewAuthRepository(),
            onSignedIn: { _ in }))
    }
}
