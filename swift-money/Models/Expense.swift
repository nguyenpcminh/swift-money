import Foundation
import SwiftData

nonisolated enum SplitMode: String, CaseIterable, Identifiable, Sendable {
    case equal = "Chia đều"
    case custom = "Theo số tiền"

    var id: String { rawValue }
}

@Model
final class Expense {
    var id: UUID
    var amount: Double
    var categoryRaw: String
    var note: String
    var date: Date
    var paidBy: String
    var splitAmong: [String]
    var customSplits: [String: Double] = [:]
    var createdAt: Date
    var trip: Trip?

    init(
        id: UUID = UUID(),
        amount: Double,
        category: ExpenseCategory = .food,
        note: String = "",
        date: Date = Date(),
        paidBy: String = "",
        splitAmong: [String] = [],
        customSplits: [String: Double] = [:],
        createdAt: Date = Date(),
        trip: Trip? = nil
    ) {
        self.id = id
        self.amount = amount
        self.categoryRaw = category.rawValue
        self.note = note
        self.date = date
        self.paidBy = paidBy
        self.splitAmong = splitAmong
        self.customSplits = customSplits
        self.createdAt = createdAt
        self.trip = trip
    }

    var category: ExpenseCategory {
        get { ExpenseCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var displayTitle: String {
        let trimmed = note.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? category.title : trimmed
    }

    func effectivePayer(in trip: Trip) -> String {
        if trip.participants.contains(paidBy) {
            return paidBy
        }
        return trip.participants.first ?? ""
    }

    func validCustomSplits(in trip: Trip) -> [String: Double] {
        let memberSet = Set(trip.participants)
        var result: [String: Double] = [:]
        for (member, value) in customSplits where memberSet.contains(member) && value > 0 {
            result[member] = value
        }
        return result
    }

    func validSplitAmong(in trip: Trip) -> [String] {
        let memberSet = Set(trip.participants)
        var seen = Set<String>()
        var result: [String] = []
        for member in splitAmong where memberSet.contains(member) && seen.insert(member).inserted {
            result.append(member)
        }
        return result
    }

    func splitSummaryLabel(in trip: Trip) -> String? {
        guard trip.isGroupTrip else { return nil }
        let custom = validCustomSplits(in: trip)
        if !custom.isEmpty {
            return "Tuỳ chỉnh (\(custom.count)/\(trip.participants.count))"
        }
        let valid = validSplitAmong(in: trip)
        if !valid.isEmpty && valid.count < trip.participants.count {
            if valid.count == 1 {
                return "Riêng \(valid[0])"
            }
            return "Chia \(valid.count)/\(trip.participants.count)"
        }
        return nil
    }
}
