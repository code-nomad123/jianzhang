import SwiftUI
import SwiftData

@main
struct JianZhangApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([Account.self, Category.self, LedgerEntry.self, Budget.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("数据容器初始化失败: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .onAppear {
                    seedIfNeeded(context: sharedModelContainer.mainContext)
                }
        }
        .modelContainer(sharedModelContainer)
    }
}

struct RootTabView: View {
    var body: some View {
        TabView {
            HomeView()
                .tabItem { Label("流水", systemImage: "list.bullet.rectangle") }
            StatisticsView()
                .tabItem { Label("统计", systemImage: "chart.pie") }
            BudgetView()
                .tabItem { Label("预算", systemImage: "target") }
            SettingsView()
                .tabItem { Label("设置", systemImage: "gearshape") }
        }
    }
}
