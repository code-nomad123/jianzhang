import SwiftUI

enum RootTab: String, CaseIterable {
    case home, review, plan, me
}

enum KTheme {
    static let primary = Color(hex: "#2F7BFF")
    static let primaryDeep = Color(hex: "#1D5FE0")
    static let purple = Color(hex: "#7C6BFF")
    static let orange = Color(hex: "#FF9F0A")
    static let green = Color(hex: "#34C759")
    static let red = Color(hex: "#FF453A")
    static let textPrimary = Color(hex: "#151A23")
    static let textSecondary = Color(hex: "#8A90A0")
    static let separator = Color(hex: "#F1F3F7")
    static let chipBg = Color(hex: "#F4F6FA")
    static let track = Color(hex: "#EDF0F6")
    static let bgTop = Color(hex: "#F4F8FF")
    static let bgBottom = Color(hex: "#F1EDFF")

    static let bookIcons = ["🍀", "💼", "🏠", "✈️", "🐱", "💰", "📚", "🎮", "🍜", "❤️"]
    static let bookColors = ["#2F7BFF", "#7C6BFF", "#FF9F0A", "#34C759", "#FF5C9A", "#5AB8FF", "#8A90A0", "#FF7A3D"]
}

struct AppBackground: View {
    var body: some View {
        LinearGradient(colors: [KTheme.bgTop, KTheme.bgBottom], startPoint: .top, endPoint: .bottom)
            .ignoresSafeArea()
    }
}

extension View {
    func kCard(padding: CGFloat = 18, radius: CGFloat = 24) -> some View {
        self
            .padding(padding)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: Color.black.opacity(0.05), radius: 16, x: 0, y: 8)
    }
}

extension Font {
    static func k(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
