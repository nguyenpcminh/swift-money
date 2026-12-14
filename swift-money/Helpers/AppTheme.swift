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

    static func dismissKeyboard() {
        #if canImport(UIKit) && !os(watchOS)
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
        #endif
    }
}

#if os(iOS)
private struct KeyboardDismissInstaller: UIViewRepresentable {
    final class InstallerUIView: UIView {
        var onAttach: ((UIView) -> Void)?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                onAttach?(self)
            }
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var attachedView: UIView?

        lazy var tapRecognizer: UITapGestureRecognizer = {
            let recognizer = UITapGestureRecognizer(target: self, action: #selector(handleTap))
            recognizer.cancelsTouchesInView = false
            recognizer.delegate = self
            return recognizer
        }()

        func attachIfNeeded(from view: UIView) {
            var responder: UIResponder? = view
            while let current = responder {
                if let vc = current as? UIViewController, let targetView = vc.view {
                    if attachedView !== targetView {
                        detach()
                        targetView.addGestureRecognizer(tapRecognizer)
                        attachedView = targetView
                    }
                    return
                }
                responder = current.next
            }
        }

        func detach() {
            attachedView?.removeGestureRecognizer(tapRecognizer)
            attachedView = nil
        }

        @objc func handleTap() {
            AppTheme.dismissKeyboard()
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            var current: UIView? = touch.view
            while let view = current {
                if view is UITextField || view is UITextView {
                    return false
                }
                current = view.superview
            }
            return true
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> InstallerUIView {
        let view = InstallerUIView(frame: .zero)
        view.isHidden = true
        view.isUserInteractionEnabled = false
        let coordinator = context.coordinator
        view.onAttach = { [weak coordinator] host in
            coordinator?.attachIfNeeded(from: host)
        }
        return view
    }

    func updateUIView(_ uiView: InstallerUIView, context: Context) {
        let coordinator = context.coordinator
        uiView.onAttach = { [weak coordinator] host in
            coordinator?.attachIfNeeded(from: host)
        }
        if uiView.window != nil {
            coordinator.attachIfNeeded(from: uiView)
        }
    }

    static func dismantleUIView(_ uiView: InstallerUIView, coordinator: Coordinator) {
        coordinator.detach()
    }
}
#endif

extension View {
    @ViewBuilder
    func dismissKeyboardOnTapOutside() -> some View {
        #if os(iOS)
        self.background(
            KeyboardDismissInstaller()
                .frame(width: 0, height: 0)
        )
        #else
        self
        #endif
    }

    @ViewBuilder
    func keyboardDoneToolbar() -> some View {
        #if os(iOS)
        self.toolbar {
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Xong") {
                    AppTheme.dismissKeyboard()
                }
                .fontWeight(.semibold)
            }
        }
        #else
        self
        #endif
    }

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
