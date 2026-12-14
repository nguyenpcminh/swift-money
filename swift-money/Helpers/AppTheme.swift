import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#elseif canImport(AppKit)
import AppKit
#endif

nonisolated enum TripAccentColor: String, CaseIterable, Identifiable, Codable, Sendable {
    case blue
    case emerald
    case orange
    case rose
    case indigo
    case teal
    case amber
    case purple

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .blue: return .blue
        case .emerald: return Color(red: 0.08, green: 0.68, blue: 0.45)
        case .orange: return .orange
        case .rose: return .pink
        case .indigo: return .indigo
        case .teal: return .teal
        case .amber: return Color(red: 0.92, green: 0.62, blue: 0.08)
        case .purple: return .purple
        }
    }

    var displayName: String {
        switch self {
        case .blue: return "Xanh dương"
        case .emerald: return "Xanh ngọc"
        case .orange: return "Cam"
        case .rose: return "Hồng"
        case .indigo: return "Chàm"
        case .teal: return "Xanh biển"
        case .amber: return "Vàng"
        case .purple: return "Tím"
        }
    }
}

enum AppTheme {
    static var groupedBackground: Color {
        #if canImport(UIKit)
        #if os(watchOS)
        return Color.black
        #else
        return Color(uiColor: .systemGroupedBackground)
        #endif
        #elseif canImport(AppKit)
        return Color(nsColor: .windowBackgroundColor)
        #else
        return Color.gray.opacity(0.1)
        #endif
    }

    static var cardBackground: Color {
        #if canImport(UIKit)
        #if os(watchOS)
        return Color.gray.opacity(0.2)
        #else
        return Color(uiColor: .secondarySystemGroupedBackground)
        #endif
        #elseif canImport(AppKit)
        return Color(nsColor: .controlBackgroundColor)
        #else
        return Color.white
        #endif
    }

    static var tertiaryBackground: Color {
        #if canImport(UIKit)
        #if os(watchOS)
        return Color.gray.opacity(0.3)
        #else
        return Color(uiColor: .tertiarySystemGroupedBackground)
        #endif
        #elseif canImport(AppKit)
        return Color(nsColor: .quaternaryLabelColor).opacity(0.25)
        #else
        return Color.gray.opacity(0.15)
        #endif
    }

    static func copyToClipboard(_ text: String) {
        #if canImport(UIKit) && !os(watchOS)
        UIPasteboard.general.string = text
        #elseif canImport(AppKit)
        let pasteboard = NSPasteboard.general
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        #endif
    }
}

extension View {
    @ViewBuilder
    func inlineNavigationTitleDisplayMode() -> some View {
        #if os(iOS)
        self.navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    @ViewBuilder
    func decimalKeyboardIfAvailable() -> some View {
        #if os(iOS)
        self.keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    @ViewBuilder
    func insetGroupedListStyleIfAvailable() -> some View {
        #if os(iOS)
        self.listStyle(.insetGrouped)
        #else
        self.listStyle(.inset)
        #endif
    }
}
