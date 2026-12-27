import SwiftUI
import SwiftData

// MARK: - 分类图标

struct KCategoryIcon: View {
    let icon: String
    let colorHex: String
    var size: CGFloat = 44

    var body: some View {
        Text(icon)
            .font(.system(size: size * 0.5))
            .frame(width: size, height: size)
            .kGlassSoft(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous), tint: Color(hex: colorHex).opacity(0.4))
    }
}

// MARK: - 胶囊小标签

struct KChip: View {
    let text: String
    var icon: String? = nil
    var selected: Bool = false
    var tint: Color = KTheme.primary

    var body: some View {
        HStack(spacing: 4) {
            if let icon {
                Text(icon).font(.k(13))
            }
            Text(text)
                .font(.k(13, .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(selected ? tint : KTheme.textPrimary.opacity(0.85))
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .kGlassSoft(Capsule(), tint: selected ? tint.opacity(0.45) : nil)
    }
}

// MARK: - 胶囊分段控制器

struct KPillSegmented<T: Hashable>: View {
    let items: [T]
    let title: (T) -> String
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.self) { item in
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(.k(14, .semibold))
                        .foregroundStyle(selection == item ? Color.white : KTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background {
                            if selection == item {
                                Capsule().fill(KTheme.primary)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .kGlass(Capsule())
    }
}

// MARK: - 进度条

struct KProgressBar: View {
    var progress: Double
    var tint: Color = KTheme.primary
    var height: CGFloat = 8

    var body: some View {
        GeometryReader { geo in
            let clamped = min(max(progress, 0), 1)
            ZStack(alignment: .leading) {
                Capsule().fill(KTheme.track)
                if clamped > 0 {
                    Capsule()
                        .fill(tint)
                        .frame(width: max(height, geo.size.width * clamped))
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - 多段彩色条

struct KSegment: Identifiable {
    let id = UUID()
    let value: Double
    let color: Color
}

struct KSegmentedBar: View {
    let segments: [KSegment]
    let total: Double
    var height: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let spacing: CGFloat = 2
            let usable = max(geo.size.width - CGFloat(max(segments.count - 1, 0)) * spacing, 1)
            ZStack(alignment: .leading) {
                Capsule().fill(KTheme.track)
                HStack(spacing: spacing) {
                    ForEach(segments) { seg in
                        let frac = total > 0 ? min(max(seg.value / total, 0), 1) : 0
                        RoundedRectangle(cornerRadius: 4)
                            .fill(seg.color)
                            .frame(width: max(usable * frac, 2))
                    }
                }
            }
        }
        .frame(height: height)
    }
}

// MARK: - 自定义键盘

struct KKeypad: View {
    let saveEnabled: Bool
    let onDigit: (String) -> Void
    let onDot: () -> Void
    let onDelete: () -> Void
    let onSave: () -> Void

    private let keyH: CGFloat = 52
    private let gap: CGFloat = 10

    var body: some View {
        GeometryReader { geo in
            let kw = (geo.size.width - gap * 3) / 4
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    digitKey("7", width: kw)
                    digitKey("8", width: kw)
                    digitKey("9", width: kw)
                    Button {
                        onDelete()
                    } label: {
                        Image(systemName: "delete.left")
                            .font(.system(size: 20, weight: .semibold))
                            .foregroundStyle(KTheme.textPrimary)
                            .frame(width: kw, height: keyH)
                            .kGlassSoft(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: gap) {
                    digitKey("4", width: kw)
                    digitKey("5", width: kw)
                    digitKey("6", width: kw)
                    digitKey("00", width: kw)
                }
                HStack(spacing: gap) {
                    digitKey("1", width: kw)
                    digitKey("2", width: kw)
                    digitKey("3", width: kw)
                    Button {
                        onDot()
                    } label: {
                        Text(".")
                            .font(.k(26, .bold))
                            .foregroundStyle(KTheme.textPrimary)
                            .frame(width: kw, height: keyH)
                            .kGlassSoft(RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                HStack(spacing: gap) {
                    digitKey("0", width: kw)
                    Button {
                        onSave()
                    } label: {
                        Text("保存")
                            .font(.k(18, .bold))
                            .foregroundStyle(Color.white)
                            .frame(width: kw * 3 + gap * 2, height: keyH)
                            .kGlass(RoundedRectangle(cornerRadius: 16, style: .continuous), tint: saveEnabled ? KTheme.primary : Color.gray.opacity(0.4), interactive: true)
                    }
                    .buttonStyle(.plain)
                    .disabled(!saveEnabled)
                }
            }
        }
        .frame(height: keyH * 4 + gap * 3)
    }

    private func digitKey(_ digit: String, width: CGFloat) -> some View {
        Button {
            onDigit(digit)
        } label: {
            Text(digit)
                .font(.k(digit.count > 1 ? 20 : 24, .bold))
                .foregroundStyle(KTheme.textPrimary)
                .frame(width: width, height: keyH)
                .kGlassSoft(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 按下缩放反馈

struct KPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.9 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

// MARK: - 悬浮胶囊 TabBar

struct KTabBar: View {
    @Binding var selected: RootTab
    var onPlus: () -> Void

    private let firstPair: [(RootTab, String, String)] = [
        (.home, "账单", "list.bullet.rectangle.portrait"),
        (.review, "复盘", "chart.pie.fill")
    ]
    private let secondPair: [(RootTab, String, String)] = [
        (.plan, "预算", "target"),
        (.me, "我的", "person.crop.circle")
    ]

    var body: some View {
        HStack(spacing: 0) {
            tabButton(firstPair[0])
            tabButton(firstPair[1])
            Button(action: onPlus) {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.white)
                    .frame(width: 52, height: 52)
                    .background(
                        Circle().fill(
                            LinearGradient(
                                colors: [Color(hex: "#3F8CFF"), KTheme.primaryDeep],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                    )
                    .overlay(
                        Circle().stroke(
                            LinearGradient(
                                colors: [Color.white.opacity(0.85), Color.white.opacity(0.15)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            lineWidth: 1
                        )
                    )
                    .shadow(color: KTheme.primary.opacity(0.45), radius: 12, x: 0, y: 6)
                    .contentShape(Circle())
            }
            .buttonStyle(KPressStyle())
            .frame(maxWidth: .infinity)
            tabButton(secondPair[0])
            tabButton(secondPair[1])
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .kGlass(Capsule())
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
    }

    private func tabButton(_ item: (RootTab, String, String)) -> some View {
        Button {
            selected = item.0
        } label: {
            VStack(spacing: 4) {
                Image(systemName: item.2)
                    .font(.system(size: 19, weight: .semibold))
                Text(item.1)
                    .font(.k(10, .semibold))
            }
            .foregroundStyle(selected == item.0 ? KTheme.primary : KTheme.textSecondary)
            .frame(maxWidth: .infinity, minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(maxWidth: .infinity)
    }
}

// MARK: - Toast

struct KToastView: View {
    let text: String

    var body: some View {
        Text(text)
            .font(.k(14, .semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .kGlass(Capsule(), tint: Color.black.opacity(0.5))
    }
}

// MARK: - 空状态

struct KEmptyState: View {
    let icon: String
    let text: String

    var body: some View {
        VStack(spacing: 10) {
            Text(icon).font(.system(size: 40))
            Text(text)
                .font(.k(14, .semibold))
                .foregroundStyle(KTheme.textSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .kCard(padding: 0, radius: 24)
    }
}

// MARK: - 账本切换菜单

struct BookSwitchMenu: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \Book.sortOrder) private var books: [Book]

    var body: some View {
        let current = resolveCurrentBook(books, appState.selectedBookUID)
        Menu {
            ForEach(books) { book in
                Button {
                    appState.selectedBookUID = book.uid.uuidString
                } label: {
                    Label("\(book.icon) \(book.name)", systemImage: book.uid == current?.uid ? "checkmark.circle.fill" : "circle")
                }
            }
            Divider()
            Button {
                appState.selectedTab = .me
            } label: {
                Label("管理账本", systemImage: "slider.horizontal.3")
            }
        } label: {
            HStack(spacing: 4) {
                Text("\(current?.icon ?? "🍀") \(current?.name ?? "总账本")")
                    .font(.k(15, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                Image(systemName: "chevron.down")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KTheme.textSecondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .kGlass(Capsule(), interactive: true)
        }
    }
}
