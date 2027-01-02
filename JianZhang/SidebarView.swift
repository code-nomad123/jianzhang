import SwiftUI
import SwiftData
import UIKit

enum SidebarPage: String, Identifiable {
    case categories, aiModel, transfer, settings

    var id: String { rawValue }
}

/// 侧边栏：复盘、预算、流水分类、AI 模型配置、设置
struct SidebarView: View {
    @EnvironmentObject private var appState: AppState
    @State private var page: SidebarPage?

    private var sidebarWidth: CGFloat {
        min(UIScreen.main.bounds.width * 0.82, 340)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            topBar
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    section("记账") {
                        row(icon: "chart.pie.fill", tint: KTheme.purple, title: "复盘", subtitle: "周 / 月 / 年收支分析与洞察") {
                            appState.selectedTab = .review
                            close()
                        }
                        row(icon: "target", tint: KTheme.green, title: "预算与计划", subtitle: "月度预算、储蓄目标、固定支出") {
                            appState.selectedTab = .plan
                            close()
                        }
                    }
                    section("配置") {
                        row(icon: "tag.fill", tint: KTheme.primary, title: "流水分类", subtitle: "增删分类、图标颜色与归档") {
                            page = .categories
                        }
                        row(icon: "sparkles", tint: KTheme.orange, title: "AI 模型配置", subtitle: "系统模型 / 免费云端模型 / 本地规则") {
                            page = .aiModel
                        }
                        row(icon: "arrow.up.arrow.down", tint: KTheme.primary, title: "导入导出账单", subtitle: "导出 CSV / 导入微信、支付宝、猪猪简账账单") {
                            page = .transfer
                        }
                        row(icon: "gearshape.fill", tint: KTheme.textSecondary, title: "设置", subtitle: "数据、账户与导出") {
                            page = .settings
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.top, 4)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)
        }
        .frame(width: sidebarWidth, alignment: .leading)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(AppBackground().ignoresSafeArea())
        .sheet(item: $page) { item in
            pageView(item)
                .environmentObject(appState)
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            Text("🐷")
                .font(.system(size: 28))
                .frame(width: 52, height: 52)
                .background(
                    LinearGradient(colors: [Color(hex: "#FFE6EE"), Color(hex: "#FFD3E2")], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                )
            VStack(alignment: .leading, spacing: 2) {
                Text("猪猪简账")
                    .font(.k(20, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                Text("记账、复盘、问猪猪")
                    .font(.k(12))
                    .foregroundStyle(KTheme.textSecondary)
            }
            Spacer(minLength: 0)
            Button {
                close()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(width: 32, height: 32)
                    .contentShape(Circle())
                    .background(Color.white.opacity(0.65), in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18)
        .padding(.top, 18)
        .padding(.bottom, 16)
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.k(12, .semibold))
                .foregroundStyle(KTheme.textSecondary)
                .padding(.horizontal, 6)
            content()
        }
    }

    private func row(icon: String, tint: Color, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 40, height: 40)
                    .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.k(15, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                    Text(subtitle)
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(KTheme.textSecondary.opacity(0.6))
            }
            .padding(12)
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .kGlassSoft(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func pageView(_ item: SidebarPage) -> some View {
        switch item {
        case .categories:
            NavigationStack {
                CategoryListView()
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { page = nil }
                        }
                    }
            }
        case .aiModel:
            NavigationStack {
                ModelSettingsView(isSheet: true)
            }
        case .transfer:
            NavigationStack {
                ZStack {
                    AppBackground()
                    TransferView()
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { page = nil }
                    }
                }
            }
        case .settings:
            SettingsView(isSheet: true)
        }
    }

    private func close() {
        appState.showSidebar = false
    }
}
