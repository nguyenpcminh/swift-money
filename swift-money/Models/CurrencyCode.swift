import Foundation

nonisolated enum CurrencyCode: String, CaseIterable, Identifiable, Codable, Sendable {
    case vnd = "VND"
    case usd = "USD"
    case jpy = "JPY"
    case krw = "KRW"
    case thb = "THB"
    case sgd = "SGD"
    case eur = "EUR"
    case twd = "TWD"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .vnd: return "₫"
        case .usd: return "$"
        case .jpy: return "¥"
        case .krw: return "₩"
        case .thb: return "฿"
        case .sgd: return "S$"
        case .eur: return "€"
        case .twd: return "NT$"
        }
    }

    var name: String {
        "\(rawValue) (\(symbol))"
    }

    var defaultRateToVND: Double {
        switch self {
        case .vnd: return 1
        case .usd: return 25_500
        case .jpy: return 165
        case .krw: return 18.5
        case .thb: return 750
        case .sgd: return 19_200
        case .eur: return 27_500
        case .twd: return 790
        }
    }

    var allowsDecimals: Bool {
        switch self {
        case .vnd, .jpy, .krw:
            return false
        case .usd, .thb, .sgd, .eur, .twd:
            return true
        }
    }

    var quickKeyLabel: String {
        switch self {
        case .vnd, .krw:
            return "000"
        case .jpy:
            return "00"
        case .usd, .thb, .sgd, .eur, .twd:
            return "."
        }
    }

    var quickAddAmounts: [Double] {
        switch self {
        case .vnd:
            return [20_000, 50_000, 100_000, 200_000, 500_000]
        case .usd, .eur, .sgd:
            return [5, 10, 20, 50, 100]
        case .jpy:
            return [500, 1_000, 2_000, 5_000, 10_000]
        case .krw:
            return [5_000, 10_000, 20_000, 50_000]
        case .thb, .twd:
            return [50, 100, 200, 500, 1_000]
        }
    }

    var defaultPresets: [(category: ExpenseCategory, note: String, amount: Double)] {
        switch self {
        case .vnd:
            return [
                (.coffee, "Cà phê", 45_000),
                (.food, "Ăn uống", 55_000),
                (.transport, "Grab / Taxi", 80_000),
                (.coffee, "Nước suối", 15_000)
            ]
        case .usd, .eur, .sgd:
            return [
                (.coffee, "Cà phê", 5),
                (.food, "Ăn uống", 15),
                (.transport, "Taxi / Vé", 12),
                (.shopping, "Mua nhanh", 20)
            ]
        case .jpy:
            return [
                (.coffee, "Cà phê / Nước", 400),
                (.food, "Ăn uống", 1_200),
                (.transport, "Tàu / Metro", 500),
                (.shopping, "7-Eleven", 800)
            ]
        case .krw:
            return [
                (.coffee, "Cà phê", 4_500),
                (.food, "Ăn uống", 12_000),
                (.transport, "Taxi / T-money", 8_000),
                (.shopping, "GS25 / CU", 6_000)
            ]
        case .thb, .twd:
            return [
                (.coffee, "Trà sữa / Nước", 60),
                (.food, "Ăn uống", 150),
                (.transport, "Grab / Bolt", 120),
                (.shopping, "7-Eleven", 100)
            ]
        }
    }

    func format(_ amount: Double) -> String {
        let formatter = NumberFormatter()
        formatter.numberStyle = .decimal
        formatter.groupingSeparator = (self == .vnd) ? "." : ","
        formatter.decimalSeparator = (self == .vnd) ? "," : "."

        if allowsDecimals {
            let rounded = (amount * 100).rounded() / 100
            let hasFraction = abs(rounded.truncatingRemainder(dividingBy: 1)) > 0.001
            formatter.minimumFractionDigits = hasFraction ? 2 : 0
            formatter.maximumFractionDigits = 2
            let numberString = formatter.string(from: NSNumber(value: rounded)) ?? "\(rounded)"
            return "\(symbol)\(numberString)"
        } else {
            let rounded = amount.rounded()
            formatter.maximumFractionDigits = 0
            let numberString = formatter.string(from: NSNumber(value: rounded)) ?? "\(Int(rounded))"
            if self == .vnd {
                return "\(numberString)\(symbol)"
            } else {
                return "\(symbol)\(numberString)"
            }
        }
    }

    func formatCompact(_ amount: Double) -> String {
        let absAmount = abs(amount)
        let sign = amount < 0 ? "-" : ""

        if self == .vnd {
            if absAmount >= 1_000_000 {
                let millions = absAmount / 1_000_000
                let formatted = formatCompactDecimal(millions, separator: ",")
                return "\(sign)\(formatted)tr"
            } else if absAmount >= 1_000 {
                let thousands = absAmount / 1_000
                let formatted = formatCompactDecimal(thousands, separator: ",")
                return "\(sign)\(formatted)k"
            } else {
                return "\(sign)\(Int(absAmount.rounded()))₫"
            }
        } else {
            if absAmount >= 1_000_000 {
                let millions = absAmount / 1_000_000
                return "\(sign)\(symbol)\(formatCompactDecimal(millions, separator: "."))M"
            } else if absAmount >= 1_000 {
                let thousands = absAmount / 1_000
                return "\(sign)\(symbol)\(formatCompactDecimal(thousands, separator: "."))k"
            } else if allowsDecimals {
                let rounded = (absAmount * 10).rounded() / 10
                if abs(rounded.truncatingRemainder(dividingBy: 1)) > 0.05 {
                    return "\(sign)\(symbol)\(String(format: "%.1f", rounded))"
                }
                return "\(sign)\(symbol)\(Int(absAmount.rounded()))"
            } else {
                return "\(sign)\(symbol)\(Int(absAmount.rounded()))"
            }
        }
    }

    private func formatCompactDecimal(_ value: Double, separator: String) -> String {
        let rounded = (value * 100).rounded() / 100
        if abs(rounded.truncatingRemainder(dividingBy: 1)) < 0.01 {
            return "\(Int(rounded))"
        }
        let oneDecimal = (value * 10).rounded() / 10
        if abs((rounded - oneDecimal)) < 0.01 {
            return String(format: "%.1f", oneDecimal).replacingOccurrences(of: ".", with: separator)
        }
        return String(format: "%.2f", rounded)
            .replacingOccurrences(of: "0$", with: "", options: .regularExpression)
            .replacingOccurrences(of: ".", with: separator)
    }
}
