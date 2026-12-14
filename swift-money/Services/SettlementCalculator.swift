import Foundation

nonisolated struct ParticipantBalance: Identifiable, Sendable {
    var id: String { name }
    let name: String
    let paid: Double
    let share: Double
    let settledDelta: Double

    init(name: String, paid: Double, share: Double, settledDelta: Double = 0) {
        self.name = name
        self.paid = paid
        self.share = share
        self.settledDelta = settledDelta
    }

    var net: Double {
        paid - share + settledDelta
    }
}

nonisolated struct SettlementTransfer: Identifiable, Sendable {
    let id = UUID()
    let from: String
    let to: String
    let amount: Double
}

enum SettlementCalculator {
    static func epsilon(for currency: CurrencyCode) -> Double {
        currency.allowsDecimals ? 0.01 : 1.0
    }

    private static func unitScale(for currency: CurrencyCode) -> Double {
        currency.allowsDecimals ? 100.0 : 1.0
    }

    static func displayTransferAmount(
        _ amount: Double,
        currency: CurrencyCode,
        roundVNDToThousand: Bool
    ) -> Double {
        if currency == .vnd && roundVNDToThousand && amount > 0 {
            return max(1_000, (amount / 1_000.0).rounded() * 1_000.0)
        }
        return amount
    }

    static func calculate(for trip: Trip) -> (balances: [ParticipantBalance], transfers: [SettlementTransfer]) {
        let members = trip.participants
        guard members.count > 1 else {
            return ([], [])
        }

        let scale = unitScale(for: trip.currency)
        var paidUnits: [String: Int] = Dictionary(uniqueKeysWithValues: members.map { ($0, 0) })
        var shareUnits: [String: Int] = Dictionary(uniqueKeysWithValues: members.map { ($0, 0) })
        var settledDeltaUnits: [String: Int] = Dictionary(uniqueKeysWithValues: members.map { ($0, 0) })
        let memberSet = Set(members)

        for expense in trip.expenses {
            let totalUnits = Int((expense.amount * scale).rounded())
            guard totalUnits > 0 else { continue }

            let payer = memberSet.contains(expense.paidBy) ? expense.paidBy : members[0]
            paidUnits[payer, default: 0] += totalUnits

            let validCustom = expense.validCustomSplits(in: trip)
            if !validCustom.isEmpty {
                let customSum = validCustom.values.reduce(0, +)
                if customSum > 0 {
                    let orderedMembers = members.filter { validCustom[$0] != nil }
                    var entries: [(index: Int, member: String, floorUnits: Int, fraction: Double)] = []
                    var allocated = 0
                    for (idx, person) in orderedMembers.enumerated() {
                        let raw = ((validCustom[person] ?? 0) / customSum) * Double(totalUnits)
                        let floored = Int(floor(raw))
                        allocated += floored
                        entries.append((idx, person, floored, raw - Double(floored)))
                    }
                    let remainder = totalUnits - allocated
                    let prioritized = entries.sorted { lhs, rhs in
                        if abs(lhs.fraction - rhs.fraction) > 1e-9 {
                            return lhs.fraction > rhs.fraction
                        }
                        return lhs.index < rhs.index
                    }
                    for (rank, entry) in prioritized.enumerated() {
                        let extra = rank < remainder ? 1 : 0
                        shareUnits[entry.member, default: 0] += entry.floorUnits + extra
                    }
                }
            } else {
                let validSplitTargets = expense.validSplitAmong(in: trip)
                let targets = validSplitTargets.isEmpty ? members : validSplitTargets
                let count = targets.count
                let base = totalUnits / count
                let remainder = totalUnits % count

                for person in targets {
                    shareUnits[person, default: 0] += base
                }

                if remainder > 0 {
                    if targets.contains(payer) && remainder == 1 {
                        shareUnits[payer, default: 0] += 1
                    } else if targets.contains(payer) && remainder == count - 1 {
                        for person in targets where person != payer {
                            shareUnits[person, default: 0] += 1
                        }
                    } else {
                        let ordered = targets.filter { $0 != payer } + (targets.contains(payer) ? [payer] : [])
                        for person in ordered.prefix(remainder) {
                            shareUnits[person, default: 0] += 1
                        }
                    }
                }
            }
        }

        for settlement in trip.settlements {
            let units = Int((settlement.amount * scale).rounded())
            guard memberSet.contains(settlement.from),
                  memberSet.contains(settlement.to),
                  settlement.from != settlement.to,
                  units > 0 else {
                continue
            }
            settledDeltaUnits[settlement.from, default: 0] += units
            settledDeltaUnits[settlement.to, default: 0] -= units
        }

        let balances = members.map { name in
            ParticipantBalance(
                name: name,
                paid: Double(paidUnits[name, default: 0]) / scale,
                share: Double(shareUnits[name, default: 0]) / scale,
                settledDelta: Double(settledDeltaUnits[name, default: 0]) / scale
            )
        }

        var debtors: [(name: String, units: Int)] = []
        var creditors: [(name: String, units: Int)] = []

        for name in members {
            let net = paidUnits[name, default: 0] - shareUnits[name, default: 0] + settledDeltaUnits[name, default: 0]
            if net < 0 {
                debtors.append((name, -net))
            } else if net > 0 {
                creditors.append((name, net))
            }
        }

        debtors.sort { $0.units > $1.units }
        creditors.sort { $0.units > $1.units }

        var transfers: [SettlementTransfer] = []
        var i = 0
        var j = 0

        while i < debtors.count && j < creditors.count {
            let transferUnits = min(debtors[i].units, creditors[j].units)
            if transferUnits > 0 {
                transfers.append(
                    SettlementTransfer(
                        from: debtors[i].name,
                        to: creditors[j].name,
                        amount: Double(transferUnits) / scale
                    )
                )
            }

            debtors[i].units -= transferUnits
            creditors[j].units -= transferUnits

            if debtors[i].units == 0 { i += 1 }
            if creditors[j].units == 0 { j += 1 }
        }

        return (balances, transfers)
    }

    static func summaryText(for trip: Trip, roundVNDToThousand: Bool = false) -> String {
        let currency = trip.currency
        let eps = epsilon(for: currency)
        var lines: [String] = []
        lines.append("\(trip.emoji) \(trip.name)")
        lines.append("━━━━━━━━━━━━━━━━━━")

        var totalLine = "Tổng chi: \(currency.format(trip.totalSpent))"
        if currency != .vnd {
            totalLine += " (≈ \(CurrencyCode.vnd.format(trip.totalSpentVND)))"
        }
        lines.append(totalLine)
        lines.append("Số khoản: \(trip.expenses.count) · TB/ngày: \(currency.format(trip.dailyAverage))")

        if let remaining = trip.remainingBudget {
            let status = remaining >= 0 ? "Còn lại" : "Vượt ngân sách"
            lines.append("\(status): \(currency.format(abs(remaining))) / \(currency.format(trip.budget))")
        }

        // Category breakdown
        let grouped = Dictionary(grouping: trip.expenses, by: { $0.category })
        let sortedCategories = grouped
            .map { (category: $0.key, total: $0.value.reduce(0) { $0 + $1.amount }) }
            .sorted { $0.total > $1.total }

        if !sortedCategories.isEmpty {
            lines.append("")
            lines.append("📊 Theo danh mục:")
            for item in sortedCategories {
                let pct = trip.totalSpent > 0 ? Int((item.total / trip.totalSpent * 100).rounded()) : 0
                lines.append("• \(item.category.title): \(currency.format(item.total)) (\(pct)%)")
            }
        }

        // Group settlement
        if trip.isGroupTrip {
            let (balances, transfers) = calculate(for: trip)
            let memberSet = Set(trip.participants)
            let validSettlements = trip.settlements.filter {
                memberSet.contains($0.from) && memberSet.contains($0.to) && $0.from != $0.to && $0.amount > eps
            }

            lines.append("")
            lines.append("👥 Chia tiền nhóm (\(trip.participants.count) người):")
            for b in balances {
                let netStr: String
                if abs(b.net) <= eps / 2 {
                    netStr = currency.format(0)
                } else {
                    let netPrefix = b.net > 0 ? "+" : "-"
                    netStr = "\(netPrefix)\(currency.format(abs(b.net)))"
                }

                var detail = "• \(b.name): đã trả \(currency.format(b.paid)) | phần \(currency.format(b.share))"
                if abs(b.settledDelta) > eps / 2 {
                    let settledLabel = b.settledDelta > 0
                        ? "đã chuyển \(currency.format(b.settledDelta))"
                        : "đã nhận \(currency.format(abs(b.settledDelta)))"
                    detail += " | \(settledLabel)"
                }
                lines.append("\(detail) (\(netStr))")
            }

            if !validSettlements.isEmpty {
                lines.append("")
                lines.append("✅ Đã thanh toán:")
                for s in validSettlements {
                    lines.append("• \(s.from) → \(s.to): \(currency.format(s.amount))")
                }
            }

            if !transfers.isEmpty {
                lines.append("")
                let header = (currency == .vnd && roundVNDToThousand)
                    ? "💸 Chuyển khoản tối giản (làm tròn 1.000₫):"
                    : "💸 Chuyển khoản tối giản:"
                lines.append(header)
                for t in transfers {
                    let shownAmount = displayTransferAmount(
                        t.amount,
                        currency: currency,
                        roundVNDToThousand: roundVNDToThousand
                    )
                    lines.append("→ \(t.from) chuyển \(t.to): \(currency.format(shownAmount))")
                }
            } else if !trip.expenses.isEmpty {
                lines.append("✓ Cả nhóm đã cân bằng!")
            }
        }

        return lines.joined(separator: "\n")
    }

    static func csvText(for trip: Trip) -> String {
        let dateFormatter = ISO8601DateFormatter()
        dateFormatter.formatOptions = [.withFullDate, .withTime, .withDashSeparatorInDate, .withColonSeparatorInTime]

        var rows: [String] = ["Ngày,Danh mục,Ghi chú,Số tiền,Tiền tệ,Quy đổi VND,Người trả,Chia cho ai"]

        for expense in trip.sortedExpenses {
            let dateStr = dateFormatter.string(from: expense.date)
            let categoryStr = escapeCSV(expense.category.title)
            let noteStr = escapeCSV(expense.note)
            let amountStr = String(format: "%.2f", expense.amount)
            let currencyStr = trip.currency.rawValue
            let vndStr = String(format: "%.0f", expense.amount * trip.exchangeRateToVND)
            let payerStr = escapeCSV(trip.isGroupTrip ? expense.effectivePayer(in: trip) : expense.paidBy)
            let splitStr = escapeCSV(csvSplitDescription(for: expense, in: trip))
            rows.append("\(dateStr),\(categoryStr),\(noteStr),\(amountStr),\(currencyStr),\(vndStr),\(payerStr),\(splitStr)")
        }

        return rows.joined(separator: "\n")
    }

    private static func csvSplitDescription(for expense: Expense, in trip: Trip) -> String {
        guard trip.isGroupTrip else { return "" }
        let custom = expense.validCustomSplits(in: trip)
        if !custom.isEmpty {
            let parts = trip.participants.compactMap { member -> String? in
                guard let amt = custom[member] else { return nil }
                return "\(member): \(trip.currency.format(amt))"
            }
            return parts.joined(separator: "; ")
        }
        let validTargets = expense.validSplitAmong(in: trip)
        if !validTargets.isEmpty && validTargets.count < trip.participants.count {
            return validTargets.joined(separator: "; ")
        }
        return "Tất cả"
    }

    private static func escapeCSV(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") {
            return "\"\(escaped)\""
        }
        return escaped
    }
}
