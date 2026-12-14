import SwiftUI

struct TripPillHeader<Trailing: View>: View {
    let trip: Trip
    let onTapTrip: () -> Void
    @ViewBuilder let trailing: () -> Trailing

    init(
        trip: Trip,
        onTapTrip: @escaping () -> Void,
        @ViewBuilder trailing: @escaping () -> Trailing = { EmptyView() }
    ) {
        self.trip = trip
        self.onTapTrip = onTapTrip
        self.trailing = trailing
    }

    var body: some View {
        HStack(spacing: 10) {
            Button(action: onTapTrip) {
                HStack(spacing: 8) {
                    Text(trip.emoji)
                        .font(.system(size: 16))

                    Text(trip.name)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                        .foregroundStyle(.primary)

                    if trip.isArchived {
                        Image(systemName: "flag.checkered")
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(.secondary)
                    }

                    Text("·")
                        .foregroundStyle(.tertiary)

                    Text(trip.currency.formatCompact(trip.totalSpent))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(trip.accentColor)

                    Image(systemName: "chevron.down")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.cardBackground, in: Capsule())
                .overlay(
                    Capsule()
                        .strokeBorder(trip.accentColor.opacity(0.22), lineWidth: 1)
                )
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            trailing()
        }
    }
}
