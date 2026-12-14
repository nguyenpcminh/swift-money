import SwiftUI

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let icon: String
    let tint: Color
    let canEdit: Bool
    let canUndo: Bool

    init(
        title: String,
        icon: String = "checkmark.circle.fill",
        tint: Color = .green,
        canEdit: Bool = false,
        canUndo: Bool = false
    ) {
        self.title = title
        self.icon = icon
        self.tint = tint
        self.canEdit = canEdit
        self.canUndo = canUndo
    }
}

struct UndoToastView: View {
    let message: ToastMessage
    let onEdit: (() -> Void)?
    let onUndo: (() -> Void)?
    let onDismiss: () -> Void

    init(
        message: ToastMessage,
        onEdit: (() -> Void)? = nil,
        onUndo: (() -> Void)? = nil,
        onDismiss: @escaping () -> Void
    ) {
        self.message = message
        self.onEdit = onEdit
        self.onUndo = onUndo
        self.onDismiss = onDismiss
    }

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: message.icon)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(message.tint)

            Text(message.title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.primary)
                .lineLimit(1)

            if message.canEdit, let onEdit {
                Divider()
                    .frame(height: 16)

                Button("Sửa") {
                    onEdit()
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.blue)
                .buttonStyle(.plain)
            }

            if message.canUndo, let onUndo {
                Divider()
                    .frame(height: 16)

                Button("Hoàn tác") {
                    onUndo()
                }
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.orange)
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(.ultraThickMaterial, in: Capsule())
        .overlay(
            Capsule()
                .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.12), radius: 10, x: 0, y: 4)
        .onTapGesture {
            onDismiss()
        }
        .transition(.move(edge: .top).combined(with: .opacity))
    }
}
