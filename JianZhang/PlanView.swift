import SwiftUI
import SwiftData

struct PlanView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var budgets: [Budget]

    @State private var tab: PlanTab = .budget
    @State private var monthOffset = 0
    @State private var showEditor = false
    @State private var showAllDays = false
    @State private var message: String? = nil
    @AppStorage("hideAmounts") private var hideAmounts = false

    enum PlanTab: String, CaseIterable {
        case budget = "预算"
        case goal = "目标"
        case recurring = "固定支出"
    }

    private var calendar: Calendar { Calendar.current }

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var monthStart: Date {
        let base = Date.now.monthStart
        return calendar.date(byAdding: .month, value: monthOffset, to: base) ?? base
    }

    private var monthKey: String { monthStart.monthKey }

    private var monthTitle: String {
        monthStart.formatted(.dateTime.year().month())
    }

    private var canGoNext: Bool { monthOffset < 0 }

    private var bookEntries: [LedgerEntry] {
        let book = currentBook
        return entries.filter { bookMatches($0.book, book) }
    }

    private var monthEntries: [LedgerEntry] {
        let start = monthStart
        let end = calendar.date(byAdding: .month, value: 1, to: start) ?? start
        return bookEntries.filter { $0.counted && $0.kind == .expense && $0.date >= start && $0.date < end }
    }

    private var monthBudgetList: [Budget] {
        let book = currentBook
        return budgets.filter { $0.monthKey == monthKey && bookMatches($0.book, book) }
    }

    private var totalBudget: Budget? {
        monthBudgetList.first { $0.category == nil }
    }

    private var categoryBudgets: [Budget] {
        monthBudgetList
            .filter { $0.category != nil }
            .sorted { ($0.category?.sortOrder ?? 0) < ($1.category?.sortOrder ?? 0) }
    }

    private var totalLimit: Double { totalBudget?.limitAmount ?? 0 }
    private var categoryLimitSum: Double { categoryBudgets.reduce(0) { $0 + $1.limitAmount } }
    private var spentTotal: Double { monthEntries.reduce(0) { $0 + $1.amount } }

    private func spent(for category: Category) -> Double {
        monthEntries.filter { $0.category?.persistentModelID == category.persistentModelID }.reduce(0) { $0 + $1.amount }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                KPillSegmented(items: PlanTab.allCases, title: { $0.rawValue }, selection: $tab)
                switch tab {
                case .budget:
                    budgetSummaryCard
                    categoryBudgetSection
                    dailyBudgetSection
                    averageButton
                case .goal:
                    GoalListView()
                case .recurring:
                    RecurringListView()
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .sheet(isPresented: $showEditor) {
            BudgetEditorSheet(monthKey: monthKey, bookUID: currentBook?.uid.uuidString ?? "")
                .environmentObject(appState)
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    monthOffset -= 1
                    showAllDays = false
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(KTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.75), in: Circle())
                }
                .buttonStyle(.plain)

                Text(monthTitle)
                    .font(.k(19, .heavy))
                    .foregroundStyle(KTheme.textPrimary)

                Button {
                    monthOffset += 1
                    showAllDays = false
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(canGoNext ? KTheme.textPrimary : KTheme.textSecondary.opacity(0.35))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.75), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canGoNext)

                Spacer(minLength: 4)
                BookSwitchMenu()
            }
            Text("计划")
                .font(.k(26, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .padding(.top, 2)
        }
    }

    // MARK: - 月预算卡

    private var budgetSummaryCard: some View {
        let limit = totalLimit
        let spent = spentTotal
        let remaining = limit - spent
        let ratio = limit > 0 ? spent / limit : 0
        let segments: [KSegment] = categoryBudgets.map { budget in
            KSegment(value: budget.limitAmount, color: Color(hex: budget.category?.colorHex ?? "#8A90A0"))
        }
        let segmentTotal = max(limit, categoryLimitSum)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("月预算剩余")
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
                Spacer()
                Button {
                    hideAmounts.toggle()
                } label: {
                    Image(systemName: hideAmounts ? "eye.slash" : "eye")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                }
                .buttonStyle(.plain)
            }

            if limit > 0 {
                Text(hideAmounts ? "¥ ••••" : max(remaining, 0).currencyText)
                    .font(.k(32, .heavy))
                    .foregroundStyle(remaining < 0 ? KTheme.red : KTheme.textPrimary)
                    .monospacedDigit()

                KSegmentedBar(segments: segments, total: segmentTotal, height: 12)

                HStack {
                    Text(hideAmounts ? "已用 ¥ ••••" : "已用 \(spent.currencyText)")
                    Spacer()
                    Text(hideAmounts ? "总预算 ¥ ••••" : "总预算 \(limit.currencyText)")
                }
                .font(.k(12, .semibold))
                .foregroundStyle(KTheme.textSecondary)

                HStack(spacing: 8) {
                    KProgressBar(
                        progress: ratio,
                        tint: ratio > 1 ? KTheme.red : (ratio > 0.8 ? KTheme.orange : KTheme.primary),
                        height: 6
                    )
                    Text(String(format: "%.0f%%", min(ratio, 9.99) * 100))
                        .font(.k(11, .bold))
                        .foregroundStyle(ratio > 0.8 ? KTheme.orange : KTheme.primary)
                }

                if remaining < 0 {
                    Text("已超支 \(abs(remaining).currencyText)")
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.red)
                }
            } else {
                Button {
                    showEditor = true
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("还没有设置本月预算")
                                .font(.k(16, .bold))
                                .foregroundStyle(KTheme.textPrimary)
                            Text("点这里设置月预算，解锁动态日预算")
                                .font(.k(12))
                                .foregroundStyle(KTheme.textSecondary)
                        }
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .kCard()
    }

    // MARK: - 分类预算

    private var categoryBudgetSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                if categoryBudgets.isEmpty {
                    Text("尚无分类预算")
                        .font(.k(13, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                } else {
                    Text(hideAmounts ? "已分类预算 ¥ ••••" : "已分类预算 \(categoryLimitSum.currencyText)")
                        .font(.k(13, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                }
                Spacer()
                Button {
                    showEditor = true
                } label: {
                    Text("＋ 分类预算")
                        .font(.k(13, .bold))
                        .foregroundStyle(KTheme.primary)
                }
                .buttonStyle(.plain)
            }

            if categoryBudgets.isEmpty {
                Text("给餐饮、购物等分类单独设限额，超支一眼看出。")
                    .font(.k(12))
                    .foregroundStyle(KTheme.textSecondary)
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(categoryBudgets.enumerated()), id: \.element.id) { pair in
                        categoryBudgetRow(pair.element)
                        if pair.offset < categoryBudgets.count - 1 {
                            Divider().background(KTheme.separator).padding(.vertical, 8)
                        }
                    }
                }
                .kCard(padding: 14, radius: 20)
            }
        }
    }

    private func categoryBudgetRow(_ budget: Budget) -> some View {
        let category = budget.category
        let used = category.map { spent(for: $0) } ?? 0
        let limit = budget.limitAmount
        let ratio = limit > 0 ? used / limit : 0
        let color = Color(hex: category?.colorHex ?? "#8A90A0")
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                KCategoryIcon(icon: category?.icon ?? "📦", colorHex: category?.colorHex ?? "#8A90A0", size: 34)
                Text(category?.name ?? "分类")
                    .font(.k(14, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                Text(hideAmounts ? "已用 ¥ •••• | \(String(format: "%.0f", limit))" : "已用 \(used.currencyText) | \(limit.currencyText)")
                    .font(.k(12, .semibold))
                    .foregroundStyle(ratio > 1 ? KTheme.red : KTheme.textSecondary)
            }
            KProgressBar(progress: ratio, tint: ratio > 1 ? KTheme.red : color, height: 6)
        }
    }

    // MARK: - 动态日预算

    private var dailyBudgetSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("动态日预算")
                    .font(.k(17, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Text("每天 0:00 刷新剩余每日预算")
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
                Spacer(minLength: 0)
            }
            dailyGrid
        }
        .kCard()
    }

    private var dailyGrid: some View {
        let daysInMonth = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let firstWeekday = calendar.component(.weekday, from: monthStart)
        let leading = (firstWeekday + 5) % 7
        let totalCells = leading + daysInMonth
        let rowCount = (totalCells + 6) / 7
        let todayRow: Int? = {
            guard calendar.isDate(monthStart, equalTo: Date.now, toGranularity: .month) else { return nil }
            let todayIndex = leading + calendar.component(.day, from: Date.now) - 1
            return todayIndex / 7
        }()
        let visibleRowCount: Int = {
            if showAllDays { return rowCount }
            if let todayRow { return min(rowCount, todayRow + 1) }
            return min(rowCount, 2)
        }()
        let cellCount = visibleRowCount * 7

        return VStack(spacing: 8) {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 6) {
                ForEach(0..<7, id: \.self) { index in
                    Text(["一", "二", "三", "四", "五", "六", "日"][index])
                        .font(.k(11, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                }
                ForEach(0..<cellCount, id: \.self) { index in
                    if index < leading || index >= leading + daysInMonth {
                        Color.clear.frame(height: 56)
                    } else {
                        dayCell(day: index - leading + 1, daysInMonth: daysInMonth)
                    }
                }
            }

            if visibleRowCount < rowCount || showAllDays {
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showAllDays.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(showAllDays ? "收起" : "展开全部")
                        Image(systemName: showAllDays ? "chevron.up" : "chevron.down")
                    }
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func dayCell(day: Int, daysInMonth: Int) -> some View {
        let date = calendar.date(byAdding: .day, value: day - 1, to: monthStart) ?? monthStart
        let daySpent = monthEntries.filter { calendar.isDate($0.date, inSameDayAs: date) }.reduce(0) { $0 + $1.amount }
        let dayStart = calendar.startOfDay(for: date)
        let spentBefore = monthEntries.filter { $0.date < dayStart }.reduce(0) { $0 + $1.amount }
        let daysLeft = max(daysInMonth - day + 1, 1)
        let daily = totalLimit > 0 ? max(0, totalLimit - spentBefore) / Double(daysLeft) : 0
        let over = daily > 0 && daySpent > daily
        let isToday = calendar.isDateInToday(date)
        let isFuture = date > Date.now
        return VStack(spacing: 3) {
            Text(isToday ? "今" : "\(day)")
                .font(.k(11, .bold))
                .foregroundStyle(isToday ? KTheme.primary : KTheme.textPrimary)
            Text(daySpent > 0 ? "-" + shortNumber(daySpent) : "0")
                .font(.k(10, .semibold))
                .foregroundStyle(over ? KTheme.red : KTheme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(daily > 0 ? shortNumber(daily) : "—")
                .font(.k(9, .semibold))
                .foregroundStyle(KTheme.textSecondary.opacity(0.9))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .background(cellBackground(over: over, isToday: isToday), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(isToday ? KTheme.primary.opacity(0.6) : Color.clear, lineWidth: 1.5)
        )
        .opacity(isFuture ? 0.55 : 1)
    }

    private func cellBackground(over: Bool, isToday: Bool) -> Color {
        if over { return KTheme.red.opacity(0.07) }
        if isToday { return KTheme.primary.opacity(0.10) }
        return KTheme.chipBg.opacity(0.75)
    }

    // MARK: - 按近 3 月均值生成

    private var averageButton: some View {
        VStack(alignment: .leading, spacing: 8) {
            Button {
                applyAverage()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "wand.and.stars")
                    Text("按近 3 个月均值生成预算")
                }
                .font(.k(14, .bold))
                .foregroundStyle(KTheme.primary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(KTheme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)

            if let message {
                Text(message)
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
            }
        }
    }

    private func applyAverage() {
        let cal = calendar
        var total = 0.0
        for i in 1...3 {
            guard let start = cal.date(byAdding: .month, value: -i, to: monthStart),
                  let end = cal.date(byAdding: .month, value: 1, to: start) else { continue }
            total += bookEntries
                .filter { $0.counted && $0.kind == .expense && $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.amount }
        }
        let average = total / 3
        if average <= 0 {
            message = "近 3 个月还没有支出记录，先记几笔再来生成"
            return
        }
        let rounded = max(100, (average / 100).rounded() * 100)
        if let existing = totalBudget {
            existing.limitAmount = rounded
        } else {
            modelContext.insert(Budget(monthKey: monthKey, limitAmount: rounded, category: nil, book: currentBook))
        }
        try? modelContext.save()
        message = "已按近 3 个月均值设置月预算 \(rounded.currencyText)（可继续手动调整）"
        appState.showToast("预算已生成")
    }
}

// MARK: - 预算编辑弹窗

struct BudgetEditorSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var budgets: [Budget]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    let monthKey: String
    let bookUID: String

    @State private var totalText = ""
    @State private var categoryTexts: [PersistentIdentifier: String] = [:]
    @State private var loaded = false

    private var expenseCategories: [Category] {
        categories.filter { $0.type == .expense && !$0.isArchived }
    }

    private var targetBook: Book? {
        resolveCurrentBook(books, bookUID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("月总预算")
                        Spacer()
                        TextField("0", text: $totalText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 140)
                    }
                } header: {
                    Text("总预算")
                } footer: {
                    Text("留空或填 0 表示不设总预算")
                }

                Section {
                    ForEach(expenseCategories) { category in
                        HStack(spacing: 10) {
                            KCategoryIcon(icon: category.icon, colorHex: category.colorHex, size: 30)
                            Text(category.name)
                            Spacer()
                            TextField("不设", text: binding(for: category))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 120)
                        }
                    }
                } header: {
                    Text("分类预算")
                } footer: {
                    Text("给重点分类单独设限额，留空表示不设")
                }
            }
            .navigationTitle("编辑预算")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                }
            }
            .onAppear { loadIfNeeded() }
        }
    }

    private func binding(for category: Category) -> Binding<String> {
        Binding(
            get: { categoryTexts[category.persistentModelID] ?? "" },
            set: { categoryTexts[category.persistentModelID] = $0 }
        )
    }

    private func loadIfNeeded() {
        guard !loaded else { return }
        loaded = true
        let book = targetBook
        let monthBudgets = budgets.filter { $0.monthKey == monthKey && bookMatches($0.book, book) }
        if let total = monthBudgets.first(where: { $0.category == nil }), total.limitAmount > 0 {
            totalText = BudgetEditorSheet.clean(total.limitAmount)
        }
        for category in expenseCategories {
            if let budget = monthBudgets.first(where: { $0.category?.persistentModelID == category.persistentModelID }), budget.limitAmount > 0 {
                categoryTexts[category.persistentModelID] = BudgetEditorSheet.clean(budget.limitAmount)
            }
        }
    }

    private func save() {
        let book = targetBook
        upsert(category: nil, text: totalText, book: book)
        for category in expenseCategories {
            upsert(category: category, text: categoryTexts[category.persistentModelID] ?? "", book: book)
        }
        try? modelContext.save()
        appState.showToast("预算已保存")
        dismiss()
    }

    private func upsert(category: Category?, text: String, book: Book?) {
        let amount = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        let existing = budgets.first { budget in
            guard budget.monthKey == monthKey && bookMatches(budget.book, book) else { return false }
            if let category {
                return budget.category?.persistentModelID == category.persistentModelID
            }
            return budget.category == nil
        }
        if amount > 0 {
            if let existing {
                existing.limitAmount = amount
            } else {
                modelContext.insert(Budget(monthKey: monthKey, limitAmount: amount, category: category, book: book))
            }
        } else if let existing {
            modelContext.delete(existing)
        }
    }

    private static func clean(_ value: Double) -> String {
        if value == floor(value) {
            return String(format: "%.0f", value)
        }
        return String(format: "%.2f", value)
    }
}
