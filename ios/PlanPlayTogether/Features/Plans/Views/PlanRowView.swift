import SwiftUI

/// A plan in the list: cover, title, where and when, who, unread messages and where I stand.
struct PlanRowView: View {
    let plan: PlanSummary
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            PlanCoverView(url: plan.coverUrl)
                .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(plan.title)
                    .font(.headline)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                AvatarStackView(users: plan.memberAvatars, total: plan.memberCount, size: 20)
                    .padding(.top, 2)
            }

            Spacer(minLength: 8)

            VStack(alignment: .trailing, spacing: 2) {
                if plan.showsBalance {
                    Text(BalanceTone(plan.myNetBalance).caption)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if !plan.myNetBalance.isZero {
                        MoneyText(plan.myNetBalance, style: .balance)
                            .font(.subheadline.bold())
                    }
                }
                UnreadBadge(count: plan.unread.total, kind: .news)
                    .padding(.top, 4)
            }
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        let dates = CalendarDateFormatter(locale: locale).string(from: plan.startDate, to: plan.endDate)
        guard let destination = plan.destination else { return dates }
        return "\(destination) · \(dates)"
    }
}

#Preview {
    List {
        PlanRowView(plan: PlanFixtures.lisbon)
        PlanRowView(plan: PlanFixtures.tokyo)
        PlanRowView(plan: PlanFixtures.hike)
    }
}
