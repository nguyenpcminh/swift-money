import Charts
import Foundation
import SwiftData
import SwiftUI
import UniformTypeIdentifiers

private struct TripCSVExport: Transferable {
    let filename: String
    let csvContent: String

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .commaSeparatedText) { item in
            Data(item.csvContent.utf8)
        }
        .suggestedFileName { item in
            "\(item.filename).csv"
        }
    }
}

struct TripSummaryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.scenePhase) private var scenePhase

    let trip: Trip
    let onOpenTrips: () -> Void
    let onOpenTripSettings: () -> Void
    let onSwitchToQuickEntry: () -> Void
    let onCreateNewTrip: () -> Void

    @AppStorage("roundVNDTransfersToThousand") private var roundVNDTransfersToThousand = false
    @State private var referenceDate: Date = Date()
    @State private var showEndTripSheet = false
    @State private var toast: ToastMessage?
    @State private var toastDismissTask: Task<Void, Never>?

    private struct CategoryStat: Identifiable {
        var id: ExpenseCategory { category }
        let category: ExpenseCategory
        let total: Double
        let percentage: Double
    }

    private struct DailyStat: Identifiable {
        let id: Date
        let date: Date
        let label: String
        let total: Double
    }

    private var categoryStats: [CategoryStat] {
        let total = trip.totalSpent
        guard total > 0 else { return [] }

        let grouped = Dictionary(grouping: trip.expenses, by: { $0.category })
        return grouped
            .map { category, items in
                let sum = items.reduce(0) { $0 + $1.amount }
                return CategoryStat(
                    category: category,
                    total: sum,
                    percentage: sum / total
                )
            }
            .sorted { $0.total > $1.total }
    }

    private var dailyStats: [DailyStat] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: trip.expenses) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted().map { day in
            let sum = (grouped[day] ?? []).reduce(0) { $0 + $1.amount }
            let label = day.formatted(.dateTime.day().month())
            return DailyStat(id: day, date: day, label: label, total: sum)
        }
    }

    private var dateRangeText: String {
        let start = trip.startDate.formatted(.dateTime.day().month())
        if let end = trip.endDate {
            let endStr = end.formatted(.dateTime.day().month())
            return "\(start) – \(endStr)"
        }
        return "Từ \(start)"
    }

    private var safeCSVFilename: String {
        let cleaned = trip.name
            .replacingOccurrences(of: " ", with: "-")
            .replacingOccurrences(of: "/", with: "-")
        return cleaned.isEmpty ? "chi-tieu" : cleaned
    }

    var body: some View {
        ZStack(alignment: .top) {
            AppTheme.groupedBackground.ignoresSafeArea()

            VStack(spacing: 10) {
                TripPillHeader(trip: trip, onTapTrip: onOpenTrips) {
                    shareMenuButton
                }
                .padding(.horizontal, 14)
                .padding(.top, 6)

                ScrollView {
                    VStack(spacing: 14) {
                        if trip.isArchived {
                            endedTripBannerCard
                        } else if trip.hasNotStarted(asOf: referenceDate) {
                            upcomingTripBannerCard
                        }

                        heroSummaryCard

                        if trip.expenses.isEmpty {
                            emptySummaryCard
                        } else {
                            categoryBreakdownCard
                            dailyChartCard

                            if trip.isGroupTrip {
                                groupSettlementCard
                            }
                        }

                        if !trip.isArchived {
                            endTripActionCard
                        }
                    }
                    .padding(.horizontal, 14)
                    .padding(.bottom, 24)
                }
            }

            if let toast {
                UndoToastView(
                    message: toast,
                    onUndo: nil,
                    onDismiss: { dismissToast() }
                )
                .padding(.top, 52)
                .padding(.horizontal, 16)
                .zIndex(10)
            }
        }
        .animation(.spring(response: 0.28, dampingFraction: 0.85), value: toast)
        .onAppear {
            referenceDate = Date()
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                referenceDate = Date()
            }
        }
        .sheet(isPresented: $showEndTripSheet) {
            EndTripSheet(trip: trip, onCreateNewTrip: onCreateNewTrip)
        }
    }

    // MARK: - Header Share Menu

    private var shareMenuButton: some View {
        Menu {
            Button {
                copySummaryText()
            } label: {
                Label("Sao chép tóm tắt Zalo", systemImage: "doc.on.doc")
            }

            ShareLink(item: SettlementCalculator.summaryText(for: trip, roundVNDToThousand: roundVNDTransfersToThousand)) {
                Label("Chia sẻ tóm tắt", systemImage: "square.and.arrow.up")
            }

            ShareLink(
                item: TripCSVExport(
                    filename: safeCSVFilename,
                    csvContent: SettlementCalculator.csvText(for: trip)
                ),
                preview: SharePreview("\(trip.name).csv", icon: Image(systemName: "tablecells"))
            ) {
                Label("Xuất file CSV", systemImage: "tablecells")
            }

            Divider()

            Button {
                onOpenTripSettings()
            } label: {
                Label("Cài đặt chuyến đi", systemImage: "slider.horizontal.3")
            }

            if !trip.isArchived {
                Button {
                    showEndTripSheet = true
                } label: {
                    Label("Kết thúc chuyến đi", systemImage: "flag.checkered")
                }
            } else {
                Button {
                    reopenTrip()
                } label: {
                    Label("Mở lại chuyến đi", systemImage: "arrow.uturn.backward")
                }
            }
        } label: {
            Image(systemName: "square.and.arrow.up")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(trip.accentColor)
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(trip.accentColor.opacity(0.14), in: Capsule())
        }
    }

    // MARK: - Cards

    private var heroSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                HStack(spacing: 10) {
                    Text(trip.emoji)
                        .font(.system(size: 32))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(trip.name)
                            .font(.headline.weight(.bold))
                        Text(dateRangeText)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                Button {
                    onOpenTripSettings()
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.secondary)
                        .padding(8)
                        .background(AppTheme.tertiaryBackground, in: Circle())
                }
                .buttonStyle(.plain)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text("Tổng chi tiêu")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                Text(trip.currency.format(trip.totalSpent))
                    .font(.system(size: 34, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)

                if trip.currency != .vnd {
                    Text("≈ \(CurrencyCode.vnd.format(trip.totalSpentVND))")
                        .font(.subheadline.weight(.medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            HStack(spacing: 8) {
                statPill(title: "Số khoản", value: "\(trip.expenses.count)")
                statPill(title: "TB / ngày", value: trip.currency.formatCompact(trip.dailyAverage))

                if let remaining = trip.remainingBudget {
                    statPill(
                        title: remaining >= 0 ? "Còn lại" : "Vượt mức",
                        value: trip.currency.formatCompact(abs(remaining)),
                        valueColor: remaining >= 0 ? .green : .red
                    )
                }
            }

            if let progress = trip.budgetProgress {
                VStack(spacing: 6) {
                    GeometryReader { geo in
                        ZStack(alignment: .leading) {
                            Capsule()
                                .fill(AppTheme.tertiaryBackground)
                            Capsule()
                                .fill(progressColor(progress))
                                .frame(width: min(geo.size.width, max(0, geo.size.width * progress)))
                                .animation(.easeOut(duration: 0.35), value: progress)
                        }
                    }
                    .frame(height: 8)

                    HStack {
                        Text("Đã dùng \(Int((progress * 100).rounded()))% ngân sách")
                        Spacer()
                        Text(trip.currency.format(trip.budget))
                    }
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)

                    if !trip.isGroupTrip {
                        addParticipantsPillButton
                    }
                }
            } else {
                HStack(spacing: 8) {
                    Button {
                        onOpenTripSettings()
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "plus.circle.fill")
                            Text("Đặt ngân sách dự kiến")
                        }
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(trip.accentColor)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(trip.accentColor.opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)

                    if !trip.isGroupTrip {
                        addParticipantsPillButton
                    }
                }
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var addParticipantsPillButton: some View {
        Button {
            onOpenTripSettings()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "person.2.fill")
                Text("Thêm thành viên chia tiền")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppTheme.tertiaryBackground, in: Capsule())
        }
        .buttonStyle(.plain)
    }

    private func statPill(title: String, value: String, valueColor: Color = .primary) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(AppTheme.tertiaryBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptySummaryCard: some View {
        let isUpcoming = trip.hasNotStarted(asOf: referenceDate)
        return VStack(spacing: 12) {
            Image(systemName: isUpcoming ? "calendar.badge.clock" : "chart.pie")
                .font(.system(size: 38))
                .foregroundStyle(isUpcoming ? trip.accentColor : .secondary)
            Text(isUpcoming ? "Chuyến đi chưa bắt đầu" : "Chưa có dữ liệu thống kê")
                .font(.headline)
            Text(
                isUpcoming
                    ? "Chuyến đi bắt đầu từ \(trip.startDate.formatted(.dateTime.day().month().year())). Bạn có thể nhập khoản chi từ ngày đó trở đi."
                    : "Nhập vài khoản chi để xem biểu đồ danh mục, chi theo ngày và chia tiền nhóm."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            if isUpcoming {
                Button {
                    onOpenTripSettings()
                } label: {
                    Label("Đổi ngày bắt đầu", systemImage: "calendar")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(trip.accentColor)
            } else {
                Button {
                    onSwitchToQuickEntry()
                } label: {
                    Label("Nhập khoản chi đầu tiên", systemImage: "bolt.fill")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(trip.accentColor)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var categoryBreakdownCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Theo danh mục")
                .font(.headline.weight(.bold))

            if let top = categoryStats.first {
                Chart(categoryStats) { item in
                    SectorMark(
                        angle: .value("Chi", item.total),
                        innerRadius: .ratio(0.62),
                        angularInset: 2
                    )
                    .cornerRadius(4)
                    .foregroundStyle(item.category.color)
                }
                .frame(height: 190)
                .chartBackground { proxy in
                    GeometryReader { geo in
                        if let plotFrame = proxy.plotFrame {
                            let frame = geo[plotFrame]
                            VStack(spacing: 2) {
                                Image(systemName: top.category.icon)
                                    .font(.title3.weight(.semibold))
                                    .foregroundStyle(top.category.color)
                                Text(top.category.shortTitle)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(.secondary)
                                Text("\(Int((top.percentage * 100).rounded()))%")
                                    .font(.headline.weight(.bold).monospacedDigit())
                            }
                            .position(x: frame.midX, y: frame.midY)
                        }
                    }
                }
            }

            VStack(spacing: 10) {
                ForEach(categoryStats) { item in
                    HStack(spacing: 10) {
                        Circle()
                            .fill(item.category.color)
                            .frame(width: 10, height: 10)

                        Text(item.category.title)
                            .font(.subheadline.weight(.medium))

                        Spacer()

                        Text("\(Int((item.percentage * 100).rounded()))%")
                            .font(.caption.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 38, alignment: .trailing)

                        Text(trip.currency.format(item.total))
                            .font(.subheadline.weight(.bold).monospacedDigit())
                    }
                }
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var dailyChartCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Chi tiêu theo ngày")
                .font(.headline.weight(.bold))

            Chart(dailyStats) { day in
                BarMark(
                    x: .value("Ngày", day.label),
                    y: .value("Chi", day.total)
                )
                .foregroundStyle(trip.accentColor.gradient)
                .cornerRadius(6)
            }
            .frame(height: 165)
            .chartYAxis {
                AxisMarks(position: .leading) { value in
                    AxisGridLine()
                    AxisValueLabel {
                        if let amount = value.as(Double.self) {
                            Text(trip.currency.formatCompact(amount))
                                .font(.caption2)
                        }
                    }
                }
            }
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var groupSettlementCard: some View {
        let result = SettlementCalculator.calculate(for: trip)
        let eps = SettlementCalculator.epsilon(for: trip.currency)

        return VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Chia tiền nhóm")
                    .font(.headline.weight(.bold))
                Spacer()
                Text("\(trip.participants.count) thành viên")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }

            VStack(spacing: 8) {
                ForEach(result.balances) { balance in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(balance.name)
                                .font(.subheadline.weight(.semibold))
                            Text("Đã trả \(trip.currency.formatCompact(balance.paid)) · Phần \(trip.currency.formatCompact(balance.share))")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            if abs(balance.settledDelta) > eps {
                                let deltaText = balance.settledDelta > 0
                                    ? "Đã chuyển \(trip.currency.formatCompact(balance.settledDelta))"
                                    : "Đã nhận \(trip.currency.formatCompact(abs(balance.settledDelta)))"
                                Text(deltaText)
                                    .font(.caption2.weight(.medium))
                                    .foregroundStyle(trip.accentColor)
                            }
                        }
                        Spacer()

                        let isSettled = abs(balance.net) <= eps
                        let isPositive = balance.net >= 0
                        let netText = isSettled
                            ? trip.currency.format(0)
                            : "\(isPositive ? "+" : "-")\(trip.currency.format(abs(balance.net)))"
                        Text(netText)
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(isSettled ? Color.secondary : (isPositive ? Color.green : Color.red))
                    }
                    .padding(.vertical, 4)
                }
            }

            Divider()

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Đề xuất chuyển khoản (tối giản)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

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
                    }
                }

                if result.transfers.isEmpty {
                    Label(
                        trip.settlements.isEmpty ? "Mọi người đã cân bằng!" : "Cả nhóm đã thanh toán xong!",
                        systemImage: "checkmark.seal.fill"
                    )
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.green)
                } else {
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

                            Button {
                                recordSettlement(transfer)
                            } label: {
                                Text("Đã trả")
                                    .font(.caption2.weight(.bold))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(trip.accentColor, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 9)
                        .background(trip.accentColor.opacity(0.09), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }

            if !trip.settlements.isEmpty {
                Divider()

                VStack(alignment: .leading, spacing: 8) {
                    Text("Đã thanh toán (\(trip.settlements.count))")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)

                    ForEach(trip.settlements.sorted(by: { $0.date > $1.date })) { settlement in
                        HStack(spacing: 8) {
                            Image(systemName: "checkmark.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.green)
                            Text("\(settlement.from) → \(settlement.to)")
                                .font(.caption.weight(.semibold))
                            Spacer()
                            Text(trip.currency.format(settlement.amount))
                                .font(.caption.weight(.bold).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Button {
                                deleteSettlement(settlement)
                            } label: {
                                Text("Hoàn tác")
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(.orange)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(AppTheme.tertiaryBackground.opacity(0.65), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
                    }
                }
            }

            Button {
                copySummaryText()
            } label: {
                Label("Sao chép chia tiền (Zalo / Messenger)", systemImage: "doc.on.doc.fill")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 11)
            }
            .buttonStyle(.borderedProminent)
            .tint(trip.accentColor)
        }
        .padding(16)
        .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var upcomingTripBannerCard: some View {
        let days = trip.daysUntilStart(asOf: referenceDate)
        return HStack(spacing: 12) {
            Image(systemName: "calendar.badge.clock")
                .font(.title2)
                .foregroundStyle(trip.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("Chuyến đi chưa bắt đầu")
                    .font(.subheadline.weight(.bold))
                Text("Khởi hành \(trip.startDate.formatted(.dateTime.day().month().year())) · Còn \(days) ngày")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer(minLength: 4)

            Button("Đổi ngày") {
                onOpenTripSettings()
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.bordered)
            .tint(trip.accentColor)
        }
        .padding(14)
        .background(trip.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var endedTripBannerCard: some View {
        HStack(spacing: 12) {
            Image(systemName: "flag.checkered.circle.fill")
                .font(.title2)
                .foregroundStyle(trip.accentColor)

            VStack(alignment: .leading, spacing: 2) {
                Text("Chuyến đi đã kết thúc")
                    .font(.subheadline.weight(.bold))
                if let endDate = trip.endDate {
                    Text("Chốt sổ ngày \(endDate.formatted(.dateTime.day().month().year()))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                Button("Mở lại") {
                    reopenTrip()
                }
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .tint(trip.accentColor)

                Button("Chuyến mới") {
                    onCreateNewTrip()
                }
                .font(.caption.weight(.bold))
                .buttonStyle(.borderedProminent)
                .tint(trip.accentColor)
            }
        }
        .padding(14)
        .background(trip.accentColor.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var endTripActionCard: some View {
        Button {
            showEndTripSheet = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "flag.checkered")
                    .font(.headline.weight(.semibold))
                    .foregroundStyle(trip.accentColor)
                    .frame(width: 40, height: 40)
                    .background(trip.accentColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

                VStack(alignment: .leading, spacing: 2) {
                    Text("Kết thúc chuyến đi")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.primary)
                    Text("Chốt sổ, khoá nhập nhầm và lưu vào lịch sử chuyến đi")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                }

                Spacer()

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Helpers

    private func reopenTrip() {
        trip.isArchived = false
        try? modelContext.save()
    }

    private func recordSettlement(_ transfer: SettlementTransfer) {
        let record = RecordedSettlement(
            from: transfer.from,
            to: transfer.to,
            amount: transfer.amount
        )
        trip.settlements.append(record)
        try? modelContext.save()
        showSummaryToast(
            ToastMessage(
                title: "Đã ghi nhận \(transfer.from) chuyển \(transfer.to)",
                icon: "checkmark.circle.fill",
                tint: .green,
                canUndo: false
            )
        )
    }

    private func deleteSettlement(_ settlement: RecordedSettlement) {
        trip.settlements.removeAll { $0.id == settlement.id }
        try? modelContext.save()
    }

    private func copySummaryText() {
        let text = SettlementCalculator.summaryText(for: trip, roundVNDToThousand: roundVNDTransfersToThousand)
        AppTheme.copyToClipboard(text)
        showSummaryToast(
            ToastMessage(
                title: "Đã sao chép tóm tắt để dán vào Zalo",
                icon: "checkmark.circle.fill",
                tint: .green,
                canUndo: false
            )
        )
    }

    private func showSummaryToast(_ message: ToastMessage) {
        toastDismissTask?.cancel()
        withAnimation {
            toast = message
        }
        toastDismissTask = Task {
            try? await Task.sleep(for: .seconds(2.8))
            guard !Task.isCancelled else { return }
            withAnimation {
                toast = nil
            }
        }
    }

    private func dismissToast() {
        toastDismissTask?.cancel()
        withAnimation {
            toast = nil
        }
    }

    private func progressColor(_ progress: Double) -> Color {
        if progress > 1.0 { return .red }
        if progress >= 0.8 { return .orange }
        return trip.accentColor
    }
}
