import Foundation

nonisolated struct ParsedQuickExpense: Sendable {
    let amount: Double
    let note: String
    let category: ExpenseCategory
    let detectedCategory: Bool
}

nonisolated enum QuickExpenseParser {
    private static let maxAmount: Double = 999_999_999_999

    /// Parses natural Vietnamese shorthand like:
    /// "cf 45k", "45k5 bánh mì", "1tr2 phòng", "1,5tr vé máy bay", "grab 120.000", "$12.5 lunch"
    static func parse(
        _ input: String,
        currency: CurrencyCode,
        fallbackCategory: ExpenseCategory
    ) -> ParsedQuickExpense? {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        // Match shorthand tokens with unit suffixes (tr, m, k) first, then plain numbers.
        // Examples:
        // - 1tr2, 1tr25 -> 1_200_000, 1_250_000
        // - 1.5tr, 1,2tr, 2m -> 1_500_000, 1_200_000, 2_000_000
        // - 45k5 -> 45_500
        // - 45k, 12.5k, 12,5k -> 45_000, 12_500
        // - 180.000, 180000, 12.50 -> 180_000, 12.5
        let pattern = #"(?i)(?:^|(?<=\s|[+\-:*@/]))(\$?\d+(?:[.,]\d+)?(?:tr|m|k)\d*|\$?\d{1,3}(?:[.,]\d{3})+|\$?\d+(?:[.,]\d+)?)(?=$|\s|[.,!?;:+\-*/)])"#

        guard let regex = try? NSRegularExpression(pattern: pattern) else { return nil }
        let nsRange = NSRange(trimmed.startIndex..<trimmed.endIndex, in: trimmed)
        let matches = regex.matches(in: trimmed, range: nsRange)
        guard let match = matches.first,
              let tokenRange = Range(match.range(at: 1), in: trimmed) else {
            return nil
        }

        let token = String(trimmed[tokenRange])
        guard let amount = parseAmountToken(token, allowsDecimals: currency.allowsDecimals),
              amount > 0 else {
            return nil
        }

        var noteBuilder = trimmed
        noteBuilder.removeSubrange(tokenRange)

        // Clean stray currency symbols/punctuation left behind by token removal.
        let cleanedNote = noteBuilder
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "-:;,.")))

        let detected = ExpenseCategory.detect(from: cleanedNote)
        return ParsedQuickExpense(
            amount: min(amount, maxAmount),
            note: cleanedNote,
            category: detected ?? fallbackCategory,
            detectedCategory: detected != nil
        )
    }

    private static func parseAmountToken(_ rawToken: String, allowsDecimals: Bool) -> Double? {
        var token = rawToken.lowercased()
        if token.hasPrefix("$") {
            token.removeFirst()
        }

        // Vietnamese shorthand: "1tr2", "1tr25", "1.5tr", "1,5tr", "2m"
        if let trRange = token.range(of: "tr") ?? token.range(of: "m") {
            let integerPartStr = String(token[..<trRange.lowerBound])
                .replacingOccurrences(of: ",", with: ".")
            let trailingPartStr = String(token[trRange.upperBound...])

            guard let base = Double(integerPartStr) else { return nil }
            var total = base * 1_000_000

            if !trailingPartStr.isEmpty {
                // "1tr2" => +200_000, "1tr25" => +250_000
                guard let trailingDigits = Double(trailingPartStr) else { return nil }
                let scale = pow(10.0, Double(trailingPartStr.count))
                total += (trailingDigits / scale) * 1_000_000
            }
            return total
        }

        // Vietnamese shorthand: "45k", "45k5", "12.5k", "12,5k"
        if let kRange = token.range(of: "k") {
            let integerPartStr = String(token[..<kRange.lowerBound])
                .replacingOccurrences(of: ",", with: ".")
            let trailingPartStr = String(token[kRange.upperBound...])

            guard let base = Double(integerPartStr) else { return nil }
            var total = base * 1_000

            if !trailingPartStr.isEmpty {
                // "45k5" => +500
                guard let trailingDigits = Double(trailingPartStr) else { return nil }
                let scale = pow(10.0, Double(trailingPartStr.count))
                total += (trailingDigits / scale) * 1_000
            }
            return total
        }

        // Plain numeric string: detect thousands grouping (e.g. 180.000 or 1,250,000) vs decimals (12.50)
        if let groupingMatch = token.range(of: #"^\d{1,3}([.,]\d{3})+$"#, options: .regularExpression) {
            _ = groupingMatch
            let digitsOnly = token.replacingOccurrences(of: ".", with: "")
                .replacingOccurrences(of: ",", with: "")
            return Double(digitsOnly)
        }

        let normalizedDecimal = token.replacingOccurrences(of: ",", with: ".")
        if let value = Double(normalizedDecimal) {
            return allowsDecimals ? value : value.rounded()
        }
        return nil
    }
}

nonisolated struct KeypadExpressionEngine: Sendable, Equatable {
    private static let maxAmount: Double = 999_999_999_999
    private(set) var rawExpression: String = ""

    var isEmpty: Bool {
        rawExpression.isEmpty
    }

    var hasPendingOperator: Bool {
        rawExpression.contains("+") || rawExpression.contains("-")
    }

    mutating func appendDigit(_ digit: Int) {
        guard (0...9).contains(digit) else { return }
        let char = Character(String(digit))

        let currentSegment = currentOperandSegment()
        if currentSegment == "0" {
            if digit == 0 { return }
            rawExpression.removeLast()
        }

        if let dotIndex = currentSegment.firstIndex(of: ".") {
            let decimalsCount = currentSegment.distance(from: dotIndex, to: currentSegment.endIndex) - 1
            if decimalsCount >= 2 { return }
        } else if currentSegment.count >= 12 {
            return
        }

        rawExpression.append(char)
    }

    mutating func appendTripleZero() {
        let segment = currentOperandSegment()
        guard !segment.isEmpty, segment != "0", !segment.contains(".") else { return }
        guard segment.count + 3 <= 12 else { return }
        rawExpression.append("000")
    }

    mutating func appendDoubleZero() {
        let segment = currentOperandSegment()
        guard !segment.isEmpty, segment != "0", !segment.contains(".") else { return }
        guard segment.count + 2 <= 12 else { return }
        rawExpression.append("00")
    }

    mutating func appendDecimal() {
        let segment = currentOperandSegment()
        guard !segment.contains(".") else { return }
        if segment.isEmpty {
            rawExpression.append("0.")
        } else {
            rawExpression.append(".")
        }
    }

    mutating func appendOperator(_ op: Character) {
        guard op == "+" || op == "-" else { return }
        guard !rawExpression.isEmpty else { return }

        if let last = rawExpression.last, last == "+" || last == "-" {
            rawExpression.removeLast()
            rawExpression.append(op)
            return
        }

        if rawExpression.last == "." {
            rawExpression.removeLast()
        }

        // Collapse previous evaluation so expression stays short and predictable.
        if hasPendingOperator {
            commitEvaluation()
        }

        if evaluate() > 0 || !rawExpression.isEmpty {
            rawExpression.append(op)
        }
    }

    mutating func addQuickAmount(_ amount: Double) {
        guard amount > 0 else { return }
        let current = evaluate()
        let next = min(Self.maxAmount, max(0, current + amount))
        setValue(next)
    }

    mutating func replaceCurrentOperand(with value: Double) {
        let clamped = min(Self.maxAmount, max(0, value))
        let formatted = formatNumberString(clamped)
        if let lastOpIndex = rawExpression.lastIndex(where: { $0 == "+" || $0 == "-" }) {
            let prefix = rawExpression[...lastOpIndex]
            rawExpression = String(prefix) + formatted
        } else {
            rawExpression = formatted
        }
    }

    func suggestedAmounts(for currency: CurrencyCode) -> [Double] {
        let segment = currentOperandSegment()
        guard !segment.isEmpty,
              !segment.contains("."),
              let base = Double(segment),
              base > 0 else {
            return []
        }

        let multipliers: [Double]
        let maxSuggested: Double

        switch currency {
        case .vnd, .krw:
            maxSuggested = 50_000_000
            if base < 1_000 {
                multipliers = [1_000, 10_000, 100_000, 1_000_000]
            } else if base < 100_000 {
                multipliers = [10, 100, 1_000]
            } else {
                return []
            }
        case .jpy:
            maxSuggested = 1_000_000
            if base < 100 {
                multipliers = [10, 100, 1_000]
            } else if base < 10_000 {
                multipliers = [10, 100]
            } else {
                return []
            }
        case .thb, .twd:
            maxSuggested = 100_000
            if base < 100 {
                multipliers = [10, 100, 1_000]
            } else if base < 1_000 {
                multipliers = [10, 100]
            } else {
                return []
            }
        case .usd, .eur, .sgd:
            maxSuggested = 10_000
            if base < 100 {
                multipliers = [10, 100]
            } else {
                return []
            }
        }

        let results = multipliers
            .map { base * $0 }
            .filter { $0 > base && $0 <= maxSuggested }
        return Array(results.prefix(4))
    }

    mutating func setValue(_ value: Double) {
        let clamped = min(Self.maxAmount, max(0, value))
        if clamped == 0 {
            rawExpression = ""
            return
        }
        rawExpression = formatNumberString(clamped)
    }

    private func formatNumberString(_ value: Double) -> String {
        if value <= 0 { return "" }
        let roundedCents = (value * 100).rounded() / 100
        if abs(roundedCents.truncatingRemainder(dividingBy: 1)) < 0.001 {
            return String(format: "%.0f", roundedCents)
        } else {
            var formatted = String(format: "%.2f", roundedCents)
            while formatted.hasSuffix("0") {
                formatted.removeLast()
            }
            if formatted.hasSuffix(".") {
                formatted.removeLast()
            }
            return formatted
        }
    }

    mutating func backspace() {
        guard !rawExpression.isEmpty else { return }
        rawExpression.removeLast()
    }

    mutating func clear() {
        rawExpression = ""
    }

    func evaluate() -> Double {
        guard !rawExpression.isEmpty else { return 0 }

        var total: Double = 0
        var currentNumber = ""
        var currentOp: Character = "+"

        func applySegment() {
            guard !currentNumber.isEmpty, let value = Double(currentNumber) else { return }
            switch currentOp {
            case "+":
                total += value
            case "-":
                total -= value
            default:
                break
            }
            currentNumber = ""
        }

        for char in rawExpression {
            if char == "+" || char == "-" {
                applySegment()
                currentOp = char
            } else {
                currentNumber.append(char)
            }
        }
        applySegment()

        return min(Self.maxAmount, max(0, total))
    }

    mutating func commitEvaluation() {
        let result = evaluate()
        setValue(result)
    }

    func formattedDisplay(currency: CurrencyCode) -> String {
        if rawExpression.isEmpty {
            return currency.format(0)
        }

        // Preserve trailing decimal point while typing e.g. "12."
        if !hasPendingOperator, currency.allowsDecimals, rawExpression.hasSuffix(".") {
            let base = Double(String(rawExpression.dropLast())) ?? 0
            return currency.format(base) + "."
        }

        return currency.format(evaluate())
    }

    func formattedExpression(currency: CurrencyCode) -> String {
        guard hasPendingOperator else { return "" }
        let grouping = (currency == .vnd) ? "." : ","
        var parts: [String] = []
        var buffer = ""

        for char in rawExpression {
            if char == "+" || char == "-" {
                if !buffer.isEmpty {
                    parts.append(formatRawNumberToken(buffer, grouping: grouping))
                    buffer = ""
                }
                parts.append(char == "+" ? "+" : "−")
            } else {
                buffer.append(char)
            }
        }
        if !buffer.isEmpty {
            parts.append(formatRawNumberToken(buffer, grouping: grouping))
        }
        return parts.joined(separator: " ")
    }

    private func currentOperandSegment() -> String {
        if let lastOpIndex = rawExpression.lastIndex(where: { $0 == "+" || $0 == "-" }) {
            return String(rawExpression[rawExpression.index(after: lastOpIndex)...])
        }
        return rawExpression
    }

    private func formatRawNumberToken(_ token: String, grouping: String) -> String {
        let pieces = token.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = String(pieces[0])
        var grouped = ""
        for (idx, char) in intPart.reversed().enumerated() {
            if idx > 0 && idx % 3 == 0 {
                grouped.append(grouping)
            }
            grouped.append(char)
        }
        let intFormatted = String(grouped.reversed())
        if pieces.count > 1 {
            return "\(intFormatted).\(pieces[1])"
        }
        return intFormatted
    }
}
