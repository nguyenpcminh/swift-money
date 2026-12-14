import Foundation
import SwiftData

enum SampleDataFactory {
    @discardableResult
    static func ensureInitialTrip(in context: ModelContext) -> Trip {
        let descriptor = FetchDescriptor<Trip>(
            predicate: #Predicate { !$0.isArchived },
            sortBy: [SortDescriptor(\Trip.createdAt, order: .reverse)]
        )
        if let existing = (try? context.fetch(descriptor))?.first {
            return existing
        }

        let anyDescriptor = FetchDescriptor<Trip>(
            sortBy: [SortDescriptor(\Trip.createdAt, order: .reverse)]
        )
        if let anyExisting = (try? context.fetch(anyDescriptor))?.first {
            anyExisting.isArchived = false
            try? context.save()
            return anyExisting
        }

        let defaultTrip = Trip(
            name: "Chuyến đi hiện tại",
            emoji: "✈️",
            colorName: TripAccentColor.blue.rawValue,
            currency: .vnd,
            budget: 0,
            startDate: Date()
        )
        context.insert(defaultTrip)
        try? context.save()
        return defaultTrip
    }

    @discardableResult
    static func createSampleDalatTrip(in context: ModelContext) -> Trip {
        let calendar = Calendar.current
        let now = Date()
        let twoDaysAgo = calendar.date(byAdding: .day, value: -2, to: now) ?? now
        let yesterday = calendar.date(byAdding: .day, value: -1, to: now) ?? now

        let trip = Trip(
            name: "Đà Lạt 3N2Đ",
            emoji: "🌲",
            colorName: TripAccentColor.emerald.rawValue,
            currency: .vnd,
            budget: 6_000_000,
            startDate: twoDaysAgo,
            endDate: now,
            participants: ["Tôi", "Minh", "Lan"]
        )
        context.insert(trip)

        let items: [(Double, ExpenseCategory, String, Date, String)] = [
            (960_000, .transport, "Xe Limousine khứ hồi", dateAt(twoDaysAgo, hour: 7, minute: 30), "Tôi"),
            (1_650_000, .lodging, "Homestay đồi thông 2 đêm", dateAt(twoDaysAgo, hour: 13, minute: 15), "Minh"),
            (180_000, .food, "Bánh căn Lệ", dateAt(twoDaysAgo, hour: 17, minute: 45), "Lan"),
            (215_000, .coffee, "Cà phê Túi Mơ To", dateAt(yesterday, hour: 9, minute: 20), "Tôi"),
            (300_000, .transport, "Thuê 2 xe máy + xăng", dateAt(yesterday, hour: 10, minute: 30), "Minh"),
            (450_000, .activity, "Vé máng trượt thác Datanla", dateAt(yesterday, hour: 14, minute: 10), "Tôi"),
            (540_000, .food, "Lẩu gà lá é Tao Ngộ", dateAt(yesterday, hour: 19, minute: 0), "Lan"),
            (360_000, .gift, "Dâu tây & mứt quà", dateAt(now, hour: 9, minute: 40), "Tôi"),
            (165_000, .coffee, "Trà sữa & bánh tráng nướng", dateAt(now, hour: 11, minute: 15), "Minh")
        ]

        for item in items {
            let expense = Expense(
                amount: item.0,
                category: item.1,
                note: item.2,
                date: item.3,
                paidBy: item.4,
                trip: trip
            )
            context.insert(expense)
        }

        try? context.save()
        return trip
    }

    private static func dateAt(_ base: Date, hour: Int, minute: Int) -> Date {
        Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: base) ?? base
    }
}
