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

/// 浅色渐变 + 柔光色块（玻璃质感需要有颜色的底）
struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [KTheme.bgTop, KTheme.bgBottom], startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                Circle()
                    .fill(Color(hex: "#8EC5FF").opacity(0.55))
                    .frame(width: 330, height: 330)
                    .blur(radius: 70)
                    .offset(x: -90, y: -70)
                Circle()
                    .fill(Color(hex: "#D7C4FF").opacity(0.55))
                    .frame(width: 320, height: 320)
                    .blur(radius: 80)
                    .offset(x: geo.size.width - 150, y: geo.size.height * 0.26)
                Circle()
                    .fill(Color(hex: "#FFD1E1").opacity(0.5))
                    .frame(width: 300, height: 300)
                    .blur(radius: 80)
                    .offset(x: 30, y: geo.size.height * 0.6)
                Circle()
                    .fill(Color(hex: "#BFF3E4").opacity(0.5))
                    .frame(width: 260, height: 260)
                    .blur(radius: 70)
                    .offset(x: geo.size.width - 190, y: geo.size.height - 190)
            }
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// 苹果玻璃质感：iOS 26+ 用系统原生 Liquid Glass，低版本 / 旧 Xcode 退回毛玻璃 + 高光描边
    @ViewBuilder
    func kGlass<S: Shape>(_ shape: S, tint: Color? = nil, interactive: Bool = false) -> some View {
        #if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if let tint {
                self.glassEffect(interactive ? .regular.tint(tint).interactive() : .regular.tint(tint), in: shape)
            } else {
                self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
            }
        } else {
            kGlassFallback(shape, tint: tint)
        }
        #else
        kGlassFallback(shape, tint: tint)
        #endif
    }

    private func kGlassFallback<S: Shape>(_ shape: S, tint: Color?) -> some View {
        self
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay { shape.fill((tint ?? Color.white).opacity(tint == nil ? 0.2 : 0.35)) }
                    .overlay {
                        shape.stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.95), Color.white.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                    }
            }
            .shadow(color: Color.black.opacity(0.08), radius: 14, x: 0, y: 6)
    }

    /// 列表行等大量重复元素用的轻量玻璃：外观接近，但不做实时折射，滚动更稳
    func kGlassSoft<S: Shape>(_ shape: S, tint: Color? = nil) -> some View {
        self
            .background {
                shape
                    .fill(.ultraThinMaterial)
                    .overlay { shape.fill((tint ?? Color.white).opacity(tint == nil ? 0.38 : 0.5)) }
                    .overlay {
                        shape.stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.95), Color.white.opacity(0.25)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                    }
            }
            .shadow(color: Color.black.opacity(0.06), radius: 10, x: 0, y: 5)
    }

    func kCard(padding: CGFloat = 18, radius: CGFloat = 24) -> some View {
        self
            .padding(padding)
            .kGlass(RoundedRectangle(cornerRadius: radius, style: .continuous))
    }
}

extension Font {
    static func k(_ size: CGFloat, _ weight: Font.Weight = .regular) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }
}
