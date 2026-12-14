import SwiftUI

struct CategoryBadge: View {
    let category: ExpenseCategory
    var size: CGFloat = 38

    var body: some View {
        Image(systemName: category.icon)
            .font(.system(size: size * 0.44, weight: .semibold))
            .foregroundStyle(category.color)
            .frame(width: size, height: size)
            .background(category.color.opacity(0.14), in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
