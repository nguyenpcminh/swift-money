import SwiftUI

struct CustomKeypadView: View {
    let currency: CurrencyCode
    let accentColor: Color
    let canSave: Bool
    let onDigit: (Int) -> Void
    let onQuickKey: () -> Void
    let onBackspace: () -> Void
    let onClear: () -> Void
    let onSave: () -> Void

    @State private var tapFeedbackCount = 0

    var body: some View {
        VStack(spacing: 7) {
            HStack(spacing: 8) {
                digitButton(7)
                digitButton(8)
                digitButton(9)
            }
            HStack(spacing: 8) {
                digitButton(4)
                digitButton(5)
                digitButton(6)
            }
            HStack(spacing: 8) {
                digitButton(1)
                digitButton(2)
                digitButton(3)
            }
            HStack(spacing: 8) {
                quickKeyButton
                digitButton(0)
                backspaceButton
            }

            saveButton
                .padding(.top, 2)
        }
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: tapFeedbackCount)
    }

    private func digitButton(_ digit: Int) -> some View {
        Button {
            tapFeedbackCount += 1
            onDigit(digit)
        } label: {
            Text("\(digit)")
                .font(.title2.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(KeypadPressStyle())
    }

    private var quickKeyButton: some View {
        Button {
            tapFeedbackCount += 1
            onQuickKey()
        } label: {
            Text(currency.quickKeyLabel)
                .font(.title3.weight(.semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(AppTheme.cardBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(KeypadPressStyle())
    }

    private var backspaceButton: some View {
        Button {
            tapFeedbackCount += 1
            onBackspace()
        } label: {
            Image(systemName: "delete.left.fill")
                .font(.title3.weight(.medium))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .frame(height: 46)
                .background(AppTheme.tertiaryBackground, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        }
        .buttonStyle(KeypadPressStyle())
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                tapFeedbackCount += 1
                onClear()
            }
        )
    }

    private var saveButton: some View {
        Button {
            tapFeedbackCount += 1
            onSave()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "checkmark")
                    .font(.subheadline.weight(.bold))
                Text("Lưu")
                    .font(.headline.weight(.bold))
            }
            .foregroundStyle(canSave ? .white : .secondary)
            .frame(maxWidth: .infinity)
            .frame(height: 46)
            .background(
                canSave ? accentColor : AppTheme.tertiaryBackground,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
        .disabled(!canSave)
        .buttonStyle(KeypadPressStyle())
    }
}

private struct KeypadPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1.0)
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}
