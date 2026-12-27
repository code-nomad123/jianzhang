import SwiftUI
import SwiftData

struct RecurringListView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \RecurringRule.createdAt) private var rules: [RecurringRule]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    @State private var showNew = false
    @State private var editingRule: RecurringRule? = nil
    @State private var deletingRule: RecurringRule? = nil

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookRules: [RecurringRule] {
        let book = currentBook
        return rules.filter { bookMatches($0.book, book) }
    }

    private var monthlyExpense: Double {
        bookRules.filter { $0.isEnabled && $0.type == .expense }
            .reduce(0) { $0 + $1.amount * $1.frequency.monthlyFactor }
    }

    private var monthlyIncome: Double {
        bookRules.filter { $0.isEnabled && $0.type == .income }
            .reduce(0) { $0 + $1.amount * $1.frequency.monthlyFactor }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            summaryCard
            HStack {
                Text("我的固定收支 · \(bookRules.count)")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                Button {
                    showNew = true
                } label: {
                    Label("新建", systemImage: "plus")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.primary)
                }
                .buttonStyle(.plain)
            }
            if bookRules.isEmpty {
                KEmptyState(icon: "📅", text: "还没有固定支出或收入\n比如房租、会员费、工资，设好后到点提醒你")
                    .frame(maxWidth: .infinity)
                    .kCard(padding: 12, radius: 20)
            } else {
                ForEach(bookRules) { rule in
                    ruleCard(rule)
                }
            }
            Text("到日子会在 9:00 发本地通知，点通知可直接打开记账页预填这一笔。")
                .font(.k(11))
                .foregroundStyle(KTheme.textSecondary)
        }
        .onAppear {
            NotificationManager.shared.configure()
            NotificationManager.shared.requestAuthorization()
            NotificationManager.shared.reschedule(rules: rules)
        }
        .sheet(isPresented: $showNew) {
            RecurringEditorView(rule: nil)
                .environmentObject(appState)
        }
        .sheet(item: $editingRule) { rule in
            RecurringEditorView(rule: rule)
                .environmentObject(appState)
        }
        .alert("删除这个固定收支？", isPresented: Binding(
            get: { deletingRule != nil },
            set: { if !$0 { deletingRule = nil } }
        )) {
            Button("取消", role: .cancel) { deletingRule = nil }
            Button("删除", role: .destructive) {
                if let rule = deletingRule {
                    modelContext.delete(rule)
                    try? modelContext.save()
                    NotificationManager.shared.reschedule(rules: rules.filter { $0.uid != rule.uid })
                    appState.showToast("已删除")
                }
                deletingRule = nil
            }
        } message: {
            Text("已经记下的流水不会受影响")
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("固定收支 · 每月估算")
                .font(.k(15, .bold))
                .foregroundStyle(KTheme.textPrimary)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("每月固定支出")
                        .font(.k(11, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Text(monthlyExpense.currencyText)
                        .font(.k(19, .heavy))
                        .foregroundStyle(KTheme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider().frame(height: 34).background(KTheme.separator)
                VStack(alignment: .leading, spacing: 3) {
                    Text("每月固定收入")
                        .font(.k(11, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Text(monthlyIncome.currencyText)
                        .font(.k(19, .heavy))
                        .foregroundStyle(KTheme.green)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .kCard(padding: 16, radius: 22)
    }

    private func ruleCard(_ rule: RecurringRule) -> some View {
        let next = nextRecurringDate(start: rule.startDate, frequency: rule.frequency)
        let emoji = rule.category?.icon ?? (rule.type == .expense ? "📅" : "💰")
        let tint = rule.type == .expense ? KTheme.red : KTheme.green
        return HStack(spacing: 12) {
            Button {
                editingRule = rule
            } label: {
                HStack(spacing: 12) {
                    Text(emoji)
                        .font(.system(size: 20))
                        .frame(width: 42, height: 42)
                        .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text(rule.name)
                            .font(.k(15, .bold))
                            .foregroundStyle(KTheme.textPrimary)
                            .lineLimit(1)
                        Text("\(rule.frequency.rawValue) · 下次 \(next.formatted(.dateTime.month().day()))")
                            .font(.k(11))
                            .foregroundStyle(KTheme.textSecondary)
                            .lineLimit(1)
                        Text("\(rule.category?.name ?? (rule.type == .expense ? "未分类" : "收入")) · \(rule.account?.name ?? "不关联账户")")
                            .font(.k(11))
                            .foregroundStyle(KTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 6) {
                Text((rule.type == .expense ? "-" : "+") + rule.amount.currencyText)
                    .font(.k(15, .heavy))
                    .foregroundStyle(tint)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Toggle("", isOn: Binding(
                    get: { rule.isEnabled },
                    set: { newValue in
                        rule.isEnabled = newValue
                        try? modelContext.save()
                        NotificationManager.shared.reschedule(rules: rules)
                    }
                ))
                .labelsHidden()
                .scaleEffect(0.8)
            }
        }
        .kCard(padding: 12, radius: 20)
        .contextMenu {
            Button("编辑") { editingRule = rule }
            Button("删除", role: .destructive) { deletingRule = rule }
        }
    }
}

struct RecurringEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var rules: [RecurringRule]

    let rule: RecurringRule?

    @State private var name = ""
    @State private var amountText = ""
    @State private var type: TransactionType = .expense
    @State private var selectedCategory: Category? = nil
    @State private var selectedAccount: Account? = nil
    @State private var frequency: RecurringFrequency = .monthly
    @State private var startDate = Date()
    @State private var hasEndDate = false
    @State private var endDate = Date().addingTimeInterval(60 * 60 * 24 * 365)
    @State private var note = ""
    @State private var isEnabled = true
    @State private var loaded = false

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var availableCategories: [Category] {
        categories.filter { $0.type == type && !$0.isArchived }
    }

    private var amount: Double { Double(amountText) ?? 0 }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && amount > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("比如：房租 / 视频会员 / 工资", text: $name)
                }
                Section("金额与类型") {
                    Picker("类型", selection: $type) {
                        ForEach(TransactionType.allCases, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("金额", text: $amountText)
                        .keyboardType(.decimalPad)
                }
                Section("分类与账户") {
                    Menu {
                        Button("不分类") { selectedCategory = nil }
                        ForEach(availableCategories) { category in
                            Button("\(category.icon) \(category.name)") { selectedCategory = category }
                        }
                    } label: {
                        HStack {
                            Text("分类")
                            Spacer()
                            Text(selectedCategory.map { "\($0.icon) \($0.name)" } ?? "不分类")
                                .foregroundStyle(.secondary)
                        }
                    }
                    Menu {
                        Button("不关联账户") { selectedAccount = nil }
                        ForEach(accounts) { account in
                            Button("\(account.icon) \(account.name)") { selectedAccount = account }
                        }
                    } label: {
                        HStack {
                            Text("账户")
                            Spacer()
                            Text(selectedAccount.map { "\($0.icon) \($0.name)" } ?? "不关联账户")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section("周期") {
                    Picker("频率", selection: $frequency) {
                        ForEach(RecurringFrequency.allCases, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                    Toggle("设置结束日期", isOn: $hasEndDate)
                    if hasEndDate {
                        DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
                    }
                    Toggle("启用提醒", isOn: $isEnabled)
                }
                Section("备注") {
                    TextField("备注（可选）", text: $note)
                }
            }
            .navigationTitle(rule == nil ? "新建固定收支" : "编辑固定收支")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let rule {
                    name = rule.name
                    amountText = cleanAmountText(rule.amount)
                    type = rule.type
                    selectedCategory = rule.category
                    selectedAccount = rule.account
                    frequency = rule.frequency
                    startDate = rule.startDate
                    if let end = rule.endDate {
                        hasEndDate = true
                        endDate = end
                    }
                    note = rule.note
                    isEnabled = rule.isEnabled
                } else {
                    selectedCategory = availableCategories.first
                    selectedAccount = accounts.first
                }
            }
            .onChange(of: type) { _, newType in
                if let category = selectedCategory, category.type != newType {
                    selectedCategory = availableCategories.first
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, amount > 0 else { return }
        let endValue: Date? = hasEndDate ? endDate : nil
        if let rule {
            rule.name = trimmed
            rule.amount = amount
            rule.typeRaw = type.rawValue
            rule.category = selectedCategory
            rule.account = selectedAccount
            rule.frequencyRaw = frequency.rawValue
            rule.startDate = startDate
            rule.endDate = endValue
            rule.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
            rule.isEnabled = isEnabled
        } else {
            let newRule = RecurringRule(
                name: trimmed,
                amount: amount,
                type: type,
                category: selectedCategory,
                account: selectedAccount,
                book: currentBook,
                frequency: frequency,
                startDate: startDate,
                endDate: endValue,
                isEnabled: isEnabled,
                note: note.trimmingCharacters(in: .whitespacesAndNewlines)
            )
            modelContext.insert(newRule)
        }
        try? modelContext.save()
        let all = (try? modelContext.fetch(FetchDescriptor<RecurringRule>())) ?? []
        NotificationManager.shared.requestAuthorization()
        NotificationManager.shared.reschedule(rules: all)
        appState.showToast("固定收支已保存")
        dismiss()
    }
}
