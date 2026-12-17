import SwiftUI

/// The plan fields both plan forms share: title and destination, dates, currency, description.
struct PlanFormSections: View {
    @Binding var draft: PlanDraft
    let setStartDate: (CalendarDate) -> Void
    let problem: (PlanField) -> String?
    var currencyFooter: LocalizedStringKey = "Balances are kept in this currency. Expenses in other currencies are converted."

    @Environment(\.locale) private var locale

    var body: some View {
        Section {
            TextField("Title, e.g. Lisbon long weekend", text: $draft.title)
            problemText(.title)
            TextField("Destination (optional)", text: $draft.destination)
            problemText(.destination)
        }

        Section("When") {
            DatePicker("Starts", selection: startDate, displayedComponents: .date)
            DatePicker("Ends", selection: endDate, in: draft.startDate.date()..., displayedComponents: .date)
            problemText(.startDate)
            problemText(.endDate)
        }

        Section {
            Picker("Currency", selection: $draft.currency) {
                ForEach(CurrencyMinorUnits.supportedCodes, id: \.self) { code in
                    Text(currencyLabel(code)).tag(code)
                }
            }
            problemText(.currency)
        } footer: {
            Text(currencyFooter)
        }

        Section("Description (optional)") {
            TextField("What's the plan?", text: $draft.description, axis: .vertical)
                .lineLimit(3...8)
            problemText(.description)
        }
    }

    @ViewBuilder
    private func problemText(_ field: PlanField) -> some View {
        if let problem = problem(field) {
            Text(problem)
                .font(.footnote)
                .foregroundStyle(.red)
        }
    }

    private var startDate: Binding<Date> {
        Binding(
            get: { draft.startDate.date() },
            set: { setStartDate(CalendarDate($0)) })
    }

    private var endDate: Binding<Date> {
        Binding(
            get: { draft.endDate.date() },
            set: { draft.endDate = CalendarDate($0) })
    }

    private func currencyLabel(_ code: String) -> String {
        guard let name = locale.localizedString(forCurrencyCode: code) else { return code }
        return "\(code) – \(name)"
    }
}

#Preview {
    @Previewable @State var draft = PlanDraft(plan: PlanFixtures.lisbonDetail)
    Form {
        PlanFormSections(draft: $draft, setStartDate: { draft.startDate = $0 }, problem: { _ in nil })
    }
}
