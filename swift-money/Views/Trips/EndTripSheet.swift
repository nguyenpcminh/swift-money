import Foundation
import SwiftData
import SwiftUI

struct EndTripSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let trip: Trip
    let onCreateNewTrip: () -> Void

    @AppStorage("roundVNDTransfersToThousand") private var roundVNDTransfersToThousand = false
    @State private var copiedSummary = false
    @State private var endFeedbackCount = 0

    private var effectiveEndDate: Date {
        trip.endDate ?? Date()
    }

    private var dateRangeText: String {
        let start = trip.startDate.formatted(.dateTime.day().month())
        let end = effectiveEndDate.formatted(.dateTime.day().month())
        return "\(start) – \(end)"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    recapHeaderCard

                    if trip.isGroupTrip {
                        groupSettlementPreviewCard
                    }

                    actionButtonsSection
                }
                .padding(16)
            }
            .background(AppTheme.groupedBackground.ignoresSafeArea())
            .navigationTitle("Kết thúc chuyến đi")
            .inlineNavigationTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Để sau") {
                        dismiss()
                    }
                }
            }
            .sensoryFeedback(.success, trigger: endFeedbackCount)
        }
    }

    private var recapHeaderCard: some View {
        VStack(spacing: 14) {
            Text(trip.emoji)
                .font(.system(size: 46))
                .frame(width: 72, height: 72)
                .background(trip.accentColor.opacity(0.14), in: Circle())

            VStack(spacing: 4) {
                Text(trip.name)
                    .font(.title3.weight(.bold))
                Text(dateRangeText)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            Divider()

            VStack(spacing: 4) {
                Text("Tổng chi tiêu")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Text(trip.currency.format(trip.totalSpent))
                    .font(.system(size: 32, weight: .bold, design: .rounded).monospacedDigit())
                    .minimumScaleFactor(0.65)
                    .lineLimit(1)

                if trip.currency != .vnd {
                    Text("≈ \(CurrencyCode.vnd.format(trip.totalSpentVND))")
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 10) {
                statBox(title: "Số khoản", value: "\(trip.expenses.count)")
                statBox(title: "Số ngày", value: "\(trip.activeDayCount)")
                statBox(title: "TB / ngày", value: trip.currency.formatCompact(trip.dailyAverage))
            }
        }
        .padding(18)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func statBox(title: String, value: String) -> some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .background(AppTheme.tertiaryBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private var groupSettlementPreviewCard: some View {
        let result = SettlementCalculator.calculate(for: trip)

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label("Chốt chia tiền nhóm", systemImage: "person.2.fill")
                    .font(.subheadline.weight(.bold))
                Spacer()
                if trip.currency == .vnd && !result.transfers.isEmpty {
                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            roundVNDTransfersToThousand.toggle()
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: roundVNDTransfersToThousand ? "checkmark.circle.fill" : "circle")
                                .font(.caption2)
                            Text("Làm tròn 1k")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(roundVNDTransfersToThousand ? .white : .secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(
                            roundVNDTransfersToThousand ? trip.accentColor : AppTheme.tertiaryBackground,
                            in: Capsule()
                        )
                    }
                    .buttonStyle(.plain)
                } else {
                    Text("\(trip.participants.count) người")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if result.transfers.isEmpty {
                let emptyMessage: String = if trip.expenses.isEmpty {
                    "Chưa có khoản chi nào để chia."
                } else if !trip.settlements.isEmpty {
                    "Cả nhóm đã thanh toán xong!"
                } else {
                    "Cả nhóm đã cân bằng!"
                }
                Label(emptyMessage, systemImage: "checkmark.seal.fill")
                    .font(.subheadline)
                    .foregroundStyle(trip.expenses.isEmpty ? Color.secondary : Color.green)
            } else {
                VStack(spacing: 8) {
                    ForEach(result.transfers) { transfer in
                        let shownAmount = SettlementCalculator.displayTransferAmount(
                            transfer.amount,
                            currency: trip.currency,
                            roundVNDToThousand: roundVNDTransfersToThousand
                        )
                        HStack(spacing: 8) {
                            Text(transfer.from)
                                .font(.subheadline.weight(.semibold))
                            Image(systemName: "arrow.right")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(trip.accentColor)
                            Text(transfer.to)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(trip.currency.format(shownAmount))
                                .font(.subheadline.weight(.bold).monospacedDigit())
                                .foregroundStyle(trip.accentColor)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(trip.accentColor.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            Button {
                AppTheme.copyToClipboard(SettlementCalculator.summaryText(for: trip, roundVNDToThousand: roundVNDTransfersToThousand))
                withAnimation {
                    copiedSummary = true
                }
            } label: {
                Label(
                    copiedSummary ? "Đã sao chép tóm tắt Zalo" : "Sao chép chia tiền Zalo",
                    systemImage: copiedSummary ? "checkmark.circle.fill" : "doc.on.doc"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
            }
            .buttonStyle(.bordered)
            .tint(copiedSummary ? .green : trip.accentColor)
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var actionButtonsSection: some View {
        VStack(spacing: 10) {
            Button {
                finishTrip()
                dismiss()
            } label: {
                Label("Kết thúc chuyến đi", systemImage: "flag.checkered")
                    .font(.headline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
            }
            .buttonStyle(.borderedProminent)
            .tint(trip.accentColor)

            Button {
                finishTrip()
                dismiss()
                onCreateNewTrip()
            } label: {
                Label("Kết thúc & Tạo chuyến đi mới", systemImage: "plus.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .buttonStyle(.bordered)
            .tint(trip.accentColor)

            Text("Chuyến đi sẽ được chốt sổ và chuyển sang mục Đã kết thúc. Bạn vẫn có thể xem lại hoặc mở lại bất cứ lúc nào.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
        }
    }

    private func finishTrip() {
        trip.isArchived = true
        if trip.endDate == nil {
            trip.endDate = Date()
        }
        try? modelContext.save()
        endFeedbackCount += 1
    }
}
