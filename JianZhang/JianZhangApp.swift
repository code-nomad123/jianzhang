import SwiftUI
import SwiftData
import UIKit

@main
struct JianZhangApp: App {
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Account.self,
            Category.self,
            LedgerEntry.self,
            Budget.self,
            Book.self,
            Goal.self,
            SavingsRecord.self,
            RecurringRule.self,
            NoteItem.self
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
    var date: Date? = nil

    init(
        entry: LedgerEntry? = nil,
        kind: RecordKind? = nil,
        category: Category? = nil,
        amountText: String? = nil,
        account: Account? = nil,
        note: String? = nil,
        date: Date? = nil
    ) {
        self.entry = entry
        self.kind = kind
        self.category = category
        self.amountText = amountText
        self.account = account
        self.note = note
        self.date = date
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var selectedTab: RootTab = .home
    @Published var selectedBookUID: String = ""
    @Published var recordContext: RecordContext? = nil
    @Published var toast: ToastMessage? = nil
    @Published var showChat = false
    @Published var chatQuestion: String? = nil
    @Published var showSidebar = false

    func openRecord(_ context: RecordContext = RecordContext()) {
        recordContext = context
    }

    func openChat(question: String? = nil) {
        recordContext = nil
        chatQuestion = question
        showChat = true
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
    @State private var keyboardVisible = false
    @Query(sort: \Book.sortOrder) private var books: [Book]

    var body: some View {
        ZStack(alignment: .bottom) {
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
                // 只给内容预留底栏高度，底栏放在 ZStack 覆盖层里，不再随子页面的安全区变化而移位
                Color.clear.frame(height: keyboardVisible ? 0 : 64)
            }

            KTabBar(selected: $appState.selectedTab)
                .ignoresSafeArea(.keyboard, edges: .bottom)
        }
        .blur(radius: appState.showChat ? 12 : 0)
        .environmentObject(appState)
        .overlay(alignment: .bottom) {
            if let message = appState.toast {
                KToastView(text: message.text)
                    .padding(.bottom, appState.selectedTab == .home ? 168 : 104)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .allowsHitTesting(false)
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: appState.toast)
        .overlay(alignment: .leading) {
            if appState.showSidebar {
                ZStack(alignment: .leading) {
                    Color.black.opacity(0.22)
                        .ignoresSafeArea()
                        .contentShape(Rectangle())
                        .onTapGesture { appState.showSidebar = false }
                    SidebarView()
                        .environmentObject(appState)
                        .transition(.move(edge: .leading))
                }
                .transition(.opacity)
            }
        }
        .animation(.spring(response: 0.32, dampingFraction: 0.86), value: appState.showSidebar)
        .overlay {
            if appState.showChat {
                ChatOverlayView()
                    .environmentObject(appState)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: appState.showChat)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
        .fullScreenCover(item: $appState.recordContext) { record in
            RecordView(context: record)
                .environmentObject(appState)
        }
        .onAppear {
            NotificationManager.shared.configure()
            seedIfNeeded(context: context)
            if appState.selectedBookUID.isEmpty {
                let all = (try? context.fetch(FetchDescriptor<Book>())) ?? []
                if let book = all.first(where: { $0.isDefault }) ?? all.first {
                    appState.selectedBookUID = book.uid.uuidString
                }
            }
            handlePendingIntents()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
            handlePendingIntents()
        }
        .onReceive(NotificationCenter.default.publisher(for: .recurringRuleTapped)) { note in
            handleRecurringTap(note.object as? String)
        }
    }

    // MARK: - 快捷指令 / 通知入口

    private func handlePendingIntents() {
        let defaults = UserDefaults.standard
        if let json = defaults.string(forKey: "pendingRecordJSON") {
            defaults.removeObject(forKey: "pendingRecordJSON")
            if let data = json.data(using: .utf8),
               let payload = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any] {
                let amountText = payload["amount"] as? String ?? ""
                let kindText = payload["kind"] as? String ?? "支出"
                let kind: RecordKind = kindText == "收入" ? .income : .expense
                let categoryName = payload["category"] as? String
                let note = payload["note"] as? String
                let allCategories = (try? context.fetch(FetchDescriptor<Category>())) ?? []
                let type: TransactionType = kind == .income ? .income : .expense
                let matched = allCategories.first { $0.name == categoryName && $0.type == type && !$0.isArchived }
                    ?? allCategories.first { $0.name == categoryName && $0.type == type }
                if let amount = Double(amountText), amount > 0 {
                    let category = matched
                        ?? allCategories.first { $0.name == (type == .income ? "其他收入" : "其他") && $0.type == type }
                        ?? allCategories.first { $0.type == type && !$0.isArchived }
                        ?? allCategories.first { $0.type == type }
                    let allAccounts = (try? context.fetch(FetchDescriptor<Account>())) ?? []
                    let account = allAccounts.sorted { $0.sortOrder < $1.sortOrder }.first
                    let allBooks = (try? context.fetch(FetchDescriptor<Book>())) ?? []
                    let book = resolveCurrentBook(allBooks, appState.selectedBookUID)
                    let entry = LedgerEntry(
                        amount: amount,
                        type: type,
                        date: .now,
                        note: note ?? "",
                        category: category,
                        account: account,
                        book: book
                    )
                    context.insert(entry)
                    try? context.save()
                    let categoryText = category?.name ?? (type == .income ? "收入" : "支出")
                    appState.showToast("已记下：\(categoryText) ¥\(cleanAmountText(amount))")
                }
            }
        }
        if defaults.string(forKey: "pendingOpenRecord") != nil {
            defaults.removeObject(forKey: "pendingOpenRecord")
            appState.openRecord()
        }
    }

    private func handleRecurringTap(_ uid: String?) {
        guard let uid else { return }
        let rules = (try? context.fetch(FetchDescriptor<RecurringRule>())) ?? []
        guard let rule = rules.first(where: { $0.uid.uuidString == uid }) else { return }
        appState.openRecord(
            RecordContext(
                kind: rule.type == .income ? .income : .expense,
                category: rule.category,
                amountText: cleanAmountText(rule.amount),
                account: rule.account,
                note: rule.name
            )
        )
    }
}
