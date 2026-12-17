import SwiftUI

/// An event in the itinerary: when, what, where, and how many go, photos and spending.
struct EventRowView: View {
    let event: EventSummary
    @Environment(\.locale) private var locale

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(time)
                .font(.subheadline.monospacedDigit())
                .foregroundStyle(event.startTime == nil ? .tertiary : .secondary)
                .frame(minWidth: 52, alignment: .leading)
            VStack(alignment: .leading, spacing: 4) {
                Text(event.title)
                    .font(.body.weight(.medium))
                if let place = event.placeName ?? event.address {
                    Label(place, systemImage: "mappin")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                badges
            }
        }
        .padding(.vertical, 2)
    }

    private var time: String {
        guard let start = event.startTime else { return String(localized: "Any time") }
        return ClockTimeFormatter(locale: locale).string(from: start)
    }

    private var badges: some View {
        HStack(spacing: 12) {
            Label(event.everyoneGoing ? String(localized: "Everyone") : "\(event.attendeeCount)",
                  systemImage: "person.2")
            if event.photoCount > 0 {
                Label("\(event.photoCount)", systemImage: "photo")
            }
            if event.linkCount > 0 {
                Label("\(event.linkCount)", systemImage: "link")
            }
            if let total = event.expenseTotal {
                Label {
                    MoneyText(total)
                } icon: {
                    Image(systemName: "banknote")
                }
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
        .labelStyle(.titleAndIcon)
    }
}

#Preview {
    List {
        EventRowView(event: ItineraryFixtures.dinner)
        EventRowView(event: ItineraryFixtures.tram)
        EventRowView(event: ItineraryFixtures.sintra)
    }
}
