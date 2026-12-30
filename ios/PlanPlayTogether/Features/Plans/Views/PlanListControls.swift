import SwiftUI

/// The plan list's status chips (All · Ongoing · Upcoming · Past) and its sort menu. Only shows the choice and
/// reports a new one; the screen decides what happens.
struct PlanListControls: View {
    let sort: PlanListSort
    let status: PlanStatusFilter
    /// A new choice is loading.
    let isUpdating: Bool
    let onSort: (PlanListSort) -> Void
    let onStatus: (PlanStatusFilter) -> Void

    var body: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(PlanStatusFilter.allCases, id: \.self) { chip($0) }
                }
            }
            if isUpdating {
                ProgressView().controlSize(.small)
            }
            Menu {
                Picker("Sort", selection: Binding(get: { sort }, set: { onSort($0) })) {
                    ForEach(PlanListSort.allCases, id: \.self) { Text($0.title).tag($0) }
                }
            } label: {
                Label("Sort", systemImage: "arrow.up.arrow.down")
                    .labelStyle(.iconOnly)
            }
            .accessibilityLabel(String(localized: "Sort: \(sort.title)"))
            .accessibilityIdentifier("plan-sort")
        }
    }

    @ViewBuilder
    private func chip(_ filter: PlanStatusFilter) -> some View {
        let selected = filter == status
        let button = Button(filter.title) { onStatus(filter) }
            .buttonBorderShape(.capsule)
            .controlSize(.small)
            .accessibilityIdentifier("plan-filter-\(filter.rawValue)")
            .accessibilityAddTraits(selected ? .isSelected : [])
        if selected {
            button.buttonStyle(.borderedProminent)
        } else {
            button.buttonStyle(.bordered)
        }
    }
}

#Preview {
    List {
        PlanListControls(sort: .smart, status: .all, isUpdating: false, onSort: { _ in }, onStatus: { _ in })
        PlanListControls(sort: .newestFirst, status: .upcoming, isUpdating: true, onSort: { _ in }, onStatus: { _ in })
    }
}
