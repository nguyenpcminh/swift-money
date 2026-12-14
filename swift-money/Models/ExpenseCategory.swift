import Foundation
import SwiftUI

nonisolated enum ExpenseCategory: String, CaseIterable, Identifiable, Codable, Sendable {
    case food
    case coffee
    case transport
    case lodging
    case activity
    case shopping
    case gift
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .food: return "Ăn uống"
        case .coffee: return "Cà phê & Nước"
        case .transport: return "Di chuyển"
        case .lodging: return "Lưu trú"
        case .activity: return "Vui chơi & Vé"
        case .shopping: return "Mua sắm"
        case .gift: return "Quà cáp"
        case .other: return "Khác"
        }
    }

    var shortTitle: String {
        switch self {
        case .food: return "Ăn uống"
        case .coffee: return "Cà phê"
        case .transport: return "Di chuyển"
        case .lodging: return "Lưu trú"
        case .activity: return "Vui chơi"
        case .shopping: return "Mua sắm"
        case .gift: return "Quà cáp"
        case .other: return "Khác"
        }
    }

    var icon: String {
        switch self {
        case .food: return "fork.knife"
        case .coffee: return "cup.and.saucer.fill"
        case .transport: return "car.fill"
        case .lodging: return "bed.double.fill"
        case .activity: return "ticket.fill"
        case .shopping: return "bag.fill"
        case .gift: return "gift.fill"
        case .other: return "ellipsis.circle.fill"
        }
    }

    var color: Color {
        switch self {
        case .food: return .orange
        case .coffee: return .brown
        case .transport: return .blue
        case .lodging: return .indigo
        case .activity: return .pink
        case .shopping: return .purple
        case .gift: return .red
        case .other: return .teal
        }
    }

    /// Detects the best matching category from a Vietnamese or English note/keyword.
    static func detect(from text: String) -> ExpenseCategory? {
        let normalized = text
            .replacingOccurrences(of: "đ", with: "d")
            .replacingOccurrences(of: "Đ", with: "D")
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .lowercased()
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !normalized.isEmpty else { return nil }

        let tokens = Set(
            normalized.components(separatedBy: CharacterSet.alphanumerics.inverted)
                .filter { !$0.isEmpty }
        )

        func matches(_ keywords: [String]) -> Bool {
            for keyword in keywords {
                if keyword.contains(" ") {
                    if normalized.contains(keyword) { return true }
                } else if tokens.contains(keyword) || normalized.contains(keyword) {
                    return true
                }
            }
            return false
        }

        // Order matters: more specific travel/drink terms before broad food/shopping terms.
        if matches(["cf", "cafe", "coffee", "ca phe", "tra sua", "tra da", "sinh to", "nuoc", "matcha", "latte", "espresso", "highlands", "phuc long", "starbucks", "katinat", "boba"]) {
            return .coffee
        }
        if matches(["grab", "taxi", "xanh sm", "xanhsm", "xang", "do xang", "may bay", "ve may bay", "flight", "tau", "xe buyt", "bus", "metro", "gui xe", "thue xe", "xe may", "limousine", "xe khach", "ferry", "pha", "cao toc", "uber", "bolt", "gojek"]) {
            return .transport
        }
        if matches(["khach san", "hotel", "homestay", "resort", "airbnb", "hostel", "villa", "nha nghi", "dat phong", "check in", "checkin", "ks"]) {
            return .lodging
        }
        if matches(["cap treo", "bao tang", "museum", "tour", "spa", "massage", "cinema", "phim", "cong vien", "vui choi", "tham quan", "ticket", "thac", "vuon", "show", "nhac", "ve"]) {
            return .activity
        }
        if matches(["qua", "dac san", "souvenir", "mut", "dau tay", "banh pia", "tang", "gift", "keo"]) {
            return .gift
        }
        if matches(["sieu thi", "7-11", "711", "circle k", "gs25", "winmart", "tap hoa", "shopping", "mua sam", "ao", "giay", "quan", "non", "mu", "kinh", "tui", "kem chong nang", "my pham", "uniqlo", "zara"]) {
            return .shopping
        }
        if matches(["pho", "bun", "com", "lau", "nuong", "banh", "nhau", "bia", "buffet", "hai san", "oc", "mi", "chao", "xoi", "dimsum", "sushi", "ramen", "pizza", "burger", "bbq", "ga", "bo", "ca", "an sang", "an trua", "an toi", "an vat", "an"]) {
            return .food
        }
        return nil
    }
}
