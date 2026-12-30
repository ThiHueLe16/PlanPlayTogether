import SwiftUI

/// One link being edited in the event form: an optional label and the address.
struct EventLinkEditorRow: View {
    @Binding var link: EventLinkDraft
    let problem: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField("Label (optional), e.g. Menu", text: $link.label)
            TextField("https://…", text: $link.url)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textContentType(.URL)
            if let problem {
                Text(problem)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }
}

#Preview {
    @Previewable @State var link = EventLinkDraft(label: "Menu", url: "https://example.com")
    Form {
        EventLinkEditorRow(link: $link, problem: nil)
        EventLinkEditorRow(link: .constant(EventLinkDraft(url: "example")), problem: "Enter a full web address.")
    }
}
