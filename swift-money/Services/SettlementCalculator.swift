import Foundation

nonisolated struct ParticipantBalance: Identifiable, Sendable {
    var id: String { name }
    let name: String
    let paid: Double
    let share: Double

    var net: Double {
        paid - share
    }
}

nonisolated struct SettlementTransfer: Identifiable, Sendable {
    let id = UUID()
    let from: String
    let to: String
    let amount: Double
}

enum SettlementCalculator {
    static func calculate(for trip: Trip) -> (balances: [ParticipantBalance], transfers: [SettlementTransfer]) {
        let members = trip.participants
        guard members.count > 1 else {
            return ([], [])
        }

        var paidMap: [String: Double] = Dictionary(uniqueKeysWithValues: members.map { ($0, 0.0) })
        var shareMap: [String: Double] = Dictionary(uniqueKeysWithValues: members.map { ($0, 0.0) })
        let memberSet = Set(members)

        for expense in trip.expenses {
            let payer = memberSet.contains(expense.paidBy) ? expense.paidBy : members[0]
            paidMap[payer, default: 0] += expense.amount

            let validSplitTargets = expense.splitAmong.filter { memberSet.contains($0) }
            let targets = validSplitTargets.isEmpty ? members : validSplitTargets
            let perPersonShare = expense.amount / Double(targets.count)

            for person in targets {
                shareMap[person, default: 0] += perPersonShare
            }
        }

        let balances = members.map { name in
            ParticipantBalance(
                name: name,
                paid: paidMap[name, default: 0],
                share: shareMap[name, default: 0]
            )
        }

        let epsilon: Double = trip.currency.allowsDecimals ? 0.01 : 1.0
        var debtors: [(name: String, amount: Double)] = balances
            .filter { $0.net < -epsilon }
            .map { ($0.name, -$0.net) }
            .sorted { $0.amount > $1.amount }

        var creditors: [(name: String, amount: Double)] = balances
            .filter { $0.net > epsilon }
            .map { ($0.name, $0.net) }
            .sorted { $0.amount > $1.amount }

        var transfers: [SettlementTransfer] = []
        var i = 0
        var j = 0

        while i < debtors.count && j < creditors.count {
            let transferAmount = min(debtors[i].amount, creditors[j].amount)
            if transferAmount > epsilon {
                transfers.append(
                    SettlementTransfer(
                        from: debtors[i].name,
                        to: creditors[j].name,
                        amount: transferAmount
                    )
                )
            }

            debtors[i].amount -= transferAmount
            creditors[j].amount -= transferAmount

            if debtors[i].amount <= epsilon { i += 1 }
            if creditors[j].amount <= epsilon { j += 1 }
        }

        return (balances, transfers)
    }

    static func summaryText(for trip: Trip) -> String {
        let currency = trip.currency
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
            lines.append("")
            lines.append("👥 Chia tiền nhóm (\(trip.participants.count) người):")
            for b in balances {
                let netPrefix = b.net >= 0 ? "+" : "-"
                lines.append("• \(b.name): đã trả \(currency.format(b.paid)) | phần \(currency.format(b.share)) (\(netPrefix)\(currency.format(abs(b.net))))")
            }

            if !transfers.isEmpty {
                lines.append("")
                lines.append("💸 Chuyển khoản tối giản:")
                for t in transfers {
                    lines.append("→ \(t.from) chuyển \(t.to): \(currency.format(t.amount))")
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

        var rows: [String] = ["Ngày,Danh mục,Ghi chú,Số tiền,Tiền tệ,Quy đổi VND,Người trả"]

        for expense in trip.sortedExpenses {
            let dateStr = dateFormatter.string(from: expense.date)
            let categoryStr = escapeCSV(expense.category.title)
            let noteStr = escapeCSV(expense.note)
            let amountStr = String(format: "%.2f", expense.amount)
            let currencyStr = trip.currency.rawValue
            let vndStr = String(format: "%.0f", expense.amount * trip.exchangeRateToVND)
            let payerStr = escapeCSV(expense.paidBy)
            rows.append("\(dateStr),\(categoryStr),\(noteStr),\(amountStr),\(currencyStr),\(vndStr),\(payerStr)")
        }

        return rows.joined(separator: "\n")
    }

    private static func escapeCSV(_ value: String) -> String {
        let escaped = value.replacingOccurrences(of: "\"", with: "\"\"")
        if escaped.contains(",") || escaped.contains("\"") || escaped.contains("\n") {
            return "\"\(escaped)\""
        }
        return escaped
    }
}
