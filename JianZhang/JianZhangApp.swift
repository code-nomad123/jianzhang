import SwiftUI
import SwiftData

@main
struct JianZhangApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Account.self,
            Category.self,
            LedgerEntry.self,
            Budget.self,
            Book.self
        ])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            fatalError("数据容器初始化失败: \(error)")
        }
    }()

    var body: some Scene {
        WindowGroup {
            RootView()
                .preferredColorScheme(.light)
        }
        .modelContainer(sharedModelContainer)
    }
}

// MARK: - 应用状态

struct ToastMessage: Identifiable, Equatable {
    let id = UUID()
    let text: String
}

struct RecordContext: Identifiable {
    let id = UUID()
    var entry: LedgerEntry? = nil
    var kind: RecordKind? = nil
    var category: Category? = nil
    var amountText: String? = nil
    var account: Account? = nil
    var note: String? = nil

    init(
        entry: LedgerEntry? = nil,
        kind: RecordKind? = nil,
        category: Category? = nil,
        amountText: String? = nil,
        account: Account? = nil,
        note: String? = nil
    ) {
        self.entry = entry
        self.kind = kind
        self.category = category
        self.amountText = amountText
        self.account = account
        self.note = note
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab: RootTab = .home
    @Published var selectedBookUID: String = ""
    @Published var recordContext: RecordContext? = nil
    @Published var toast: ToastMessage? = nil

    func openRecord(_ context: RecordContext = RecordContext()) {
        recordContext = context
    }

    func showToast(_ text: String) {
        let message = ToastMessage(text: text)
        withAnimation(.spring(response: 0.35, dampingFraction: 0.85)) {
            toast = message
        }
        Task {
            try? await Task.sleep(nanoseconds: 1_800_000_000)
            if toast?.id == message.id {
                withAnimation(.easeOut(duration: 0.2)) {
                    toast = nil
                }
            }
        }
    }
}

// MARK: - 根视图

struct RootView: View {
    @Environment(\.modelContext) private var context
    @StateObject private var appState = AppState()
    @Query(sort: \Book.sortOrder) private var books: [Book]

    var body: some View {
        ZStack {
            AppBackground()
            Group {
                switch appState.selectedTab {
                case .home:
                    HomeView()
                case .review:
                    ReviewView()
                case .plan:
                    PlanView()
                case .me:
                    MyView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .safeAreaInset(edge: .bottom) {
                KTabBar(selected: $appState.selectedTab) {
                    appState.openRecord()
                }
            }
        }
        .environmentObject(appState)
        .overlay(alignment: .bottom) {
            if let message = appState.toast {
                KToastView(text: message.text)
                    .padding(.bottom, 104)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: appState.toast)
        .fullScreenCover(item: $appState.recordContext) { record in
            RecordView(context: record)
                .environmentObject(appState)
        }
        .onAppear {
            seedIfNeeded(context: context)
            if appState.selectedBookUID.isEmpty {
                let all = (try? context.fetch(FetchDescriptor<Book>())) ?? []
                if let book = all.first(where: { $0.isDefault }) ?? all.first {
                    appState.selectedBookUID = book.uid.uuidString
                }
            }
        }
    }
}
