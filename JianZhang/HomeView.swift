import SwiftUI
import SwiftData

struct DayGroup: Identifiable {
    let day: Date
    let entries: [LedgerEntry]

    var id: Date { day }

    var expenseTotal: Double {
        entries.filter { $0.kind == .expense && $0.counted }.reduce(0) { $0 + $1.amount }
    }

    var incomeTotal: Double {
        entries.filter { $0.kind == .income && $0.counted }.reduce(0) { $0 + $1.amount }
    }
}

struct HomeView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var budgets: [Budget]
    @Query(sort: \Account.createdAt) private var accounts: [Account]

    @State private var searchText = ""
    @State private var showSearch = false
    @State private var showQuickInput = false
    @State private var showVoice = false
    @State private var showOCR = false
    @State private var showJournal = false
    @State private var quickInputSeed = ""
    @State private var pendingVoiceText: String? = nil
    @State private var pendingOCR: RecordContext? = nil
    @State private var chatText = ""
    @FocusState private var chatFocused: Bool

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookEntries: [LedgerEntry] {
        let book = currentBook
        return entries.filter { bookMatches($0.book, book) }
    }

    private var monthEntries: [LedgerEntry] {
        let calendar = Calendar.current
        return bookEntries.filter { $0.counted && calendar.isDate($0.date, equalTo: Date.now, toGranularity: .month) }
    }

    private var monthExpense: Double {
        monthEntries.filter { $0.kind == .expense }.reduce(0) { $0 + $1.amount }
    }

    private var monthIncome: Double {
        monthEntries.filter { $0.kind == .income }.reduce(0) { $0 + $1.amount }
    }

    private var todayExpense: Double {
        let calendar = Calendar.current
        return bookEntries.filter { $0.counted && $0.kind == .expense && calendar.isDateInToday($0.date) }.reduce(0) { $0 + $1.amount }
    }

    private var dailyAverage: Double {
        let day = Calendar.current.component(.day, from: Date.now)
        return day > 0 ? monthExpense / Double(day) : 0
    }

    private var totalBudget: Budget? {
        let key = Date.now.monthKey
        let book = currentBook
        return budgets.first { $0.monthKey == key && $0.category == nil && bookMatches($0.book, book) }
    }

    private var budgetLimit: Double {
        totalBudget?.limitAmount ?? 0
    }

    private var monthTitleText: String {
        let calendar = Calendar.current
        let year = calendar.component(.year, from: Date.now)
        let month = calendar.component(.month, from: Date.now)
        return "\(year)年\(month)月"
    }

    private var filteredEntries: [LedgerEntry] {
        let keyword = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !keyword.isEmpty else { return bookEntries }
        return bookEntries.filter { entry in
            entry.note.localizedCaseInsensitiveContains(keyword)
                || (entry.category?.name.localizedCaseInsensitiveContains(keyword) ?? false)
                || (entry.account?.name.localizedCaseInsensitiveContains(keyword) ?? false)
        }
    }

    private var dayGroups: [DayGroup] {
        let calendar = Calendar.current
        let grouped = Dictionary(grouping: filteredEntries) { calendar.startOfDay(for: $0.date) }
        return grouped.keys.sorted(by: >).map { day in
            let list = (grouped[day] ?? []).sorted { $0.date > $1.date }
            return DayGroup(day: day, entries: list)
        }
    }

    private var recentCategories: [Category] {
        var counts: [String: Int] = [:]
        for entry in bookEntries where entry.kind == .expense {
            if let name = entry.category?.name {
                counts[name, default: 0] += 1
            }
        }
        let expenseCategories = categories.filter { $0.type == .expense && !$0.isArchived }
        let sorted = expenseCategories.sorted { a, b in
            let ca = counts[a.name] ?? 0
            let cb = counts[b.name] ?? 0
            if ca != cb { return ca > cb }
            return a.sortOrder < b.sortOrder
        }
        if sorted.isEmpty {
            return Array(expenseCategories.prefix(7))
        }
        return Array(sorted.prefix(7))
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    header
                    summaryCard
                    categoryChips
                    if showSearch {
                        searchField
                    }
                }
                .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
            }

            if dayGroups.isEmpty {
                Section {
                    KEmptyState(
                        icon: "🧾",
                        text: searchText.isEmpty ? "还没有流水，在下面说一句记下第一笔" : "没有找到匹配的流水"
                    )
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                ForEach(dayGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            Button {
                                appState.openRecord(RecordContext(entry: entry))
                            } label: {
                                HomeEntryRow(entry: entry)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 12)
                                    .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                                    .kGlassSoft(RoundedRectangle(cornerRadius: 20, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    delete(entry)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        dayHeader(group)
                    }
                }
            }

            Section {
                journalCard
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            chatBar
                .padding(.horizontal, 16)
                .padding(.top, 6)
                .padding(.bottom, 6)
        }
        .sheet(isPresented: $showQuickInput, onDismiss: {
            quickInputSeed = ""
        }) {
            QuickInputSheet(initialText: quickInputSeed)
                .environmentObject(appState)
        }
        .sheet(isPresented: $showVoice, onDismiss: {
            if let voiceText = pendingVoiceText {
                pendingVoiceText = nil
                handleVoiceText(voiceText)
            }
        }) {
            VoiceRecordSheet { voiceText in
                pendingVoiceText = voiceText
            }
        }
        .sheet(isPresented: $showOCR, onDismiss: {
            if let found = pendingOCR {
                pendingOCR = nil
                appState.openRecord(found)
            }
        }) {
            OCRRecordSheet { found in
                pendingOCR = found
            }
        }
        .sheet(isPresented: $showJournal) {
            NavigationStack {
                ZStack {
                    AppBackground()
                    JournalView()
                }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { showJournal = false }
                    }
                }
            }
            .environmentObject(appState)
        }
    }

    // MARK: - 头部

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                BookSwitchMenu()
                Spacer()
                Button {
                    appState.openChat()
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .kGlass(Circle(), interactive: true)
                }
                .buttonStyle(.plain)
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        showSearch.toggle()
                        if !showSearch { searchText = "" }
                    }
                } label: {
                    Image(systemName: showSearch ? "xmark" : "magnifyingglass")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .frame(width: 36, height: 36)
                        .kGlass(Circle(), interactive: true)
                }
                .buttonStyle(.plain)
            }
            Text(monthTitleText)
                .font(.k(28, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .padding(.top, 4)
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(KTheme.textSecondary)
            TextField("搜索备注、分类或账户", text: $searchText)
                .font(.k(14))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .kGlass(Capsule())
    }

    // MARK: - 月度摘要

    private var summaryCard: some View {
        let ring = todayRing
        return VStack(alignment: .leading, spacing: 12) {
            Text("本月支出")
                .font(.k(13, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            Text(monthExpense.currencyText)
                .font(.k(32, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)

            if budgetLimit > 0 {
                let ratio = monthExpense / budgetLimit
                KProgressBar(progress: ratio, tint: ratio > 1 ? KTheme.red : (ratio > 0.8 ? KTheme.orange : KTheme.primary))
                HStack {
                    Text("预算剩余 \(max(budgetLimit - monthExpense, 0).currencyText)")
                    Spacer()
                    Text(String(format: "已用 %.0f%%", ratio * 100))
                }
                .font(.k(12, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            } else {
                Button {
                    appState.selectedTab = .plan
                } label: {
                    Text("还没有设置本月预算 · 去设预算 →")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.primary)
                }
                .buttonStyle(.plain)
            }

            Divider().background(KTheme.separator)

            // 今日剩余额度：圆环紧挨着「今天还剩」金额
            HStack(spacing: 14) {
                ZStack {
                    Circle()
                        .stroke(Color(hex: "#E9E7F8"), lineWidth: 8)
                    if ring.hasBudget && ring.progress > 0 {
                        Circle()
                            .trim(from: 0, to: ring.progress)
                            .stroke(ringGradient, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                            .animation(.easeOut(duration: 0.4), value: ring.progress)
                    }
                    VStack(spacing: 1) {
                        Text(ring.hasBudget ? (ring.remaining >= 0 ? "今日可用" : "今日超支") : "今日可用")
                            .font(.k(9, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(ring.hasBudget ? ringAmountText(abs(ring.remaining)) : "--")
                            .font(.k(16, .heavy))
                            .foregroundStyle(ring.hasBudget ? (ring.remaining >= 0 ? KTheme.textPrimary : KTheme.red) : KTheme.textSecondary)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .padding(.horizontal, 6)
                }
                .frame(width: 84, height: 84)

                VStack(alignment: .leading, spacing: 3) {
                    Text(ring.hasBudget ? (ring.remaining >= 0 ? "今天还剩" : "今天超支") : "今天剩余额度")
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    if ring.hasBudget {
                        Text(ring.remaining >= 0 ? ring.remaining.currencyText : (-ring.remaining).currencyText)
                            .font(.k(26, .heavy))
                            .foregroundStyle(ring.remaining >= 0 ? KTheme.textPrimary : KTheme.red)
                            .monospacedDigit()
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        Text("动态日预算 \(ring.allowance.currencyText) · 今日已花 \(todayExpense.currencyText)")
                            .font(.k(11, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    } else {
                        Text("还没设置本月预算")
                            .font(.k(16, .heavy))
                            .foregroundStyle(KTheme.textPrimary)
                        Text("点这里去设预算，开启每日额度 →")
                            .font(.k(11, .semibold))
                            .foregroundStyle(KTheme.primary)
                    }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
            .onTapGesture {
                if !ring.hasBudget {
                    appState.selectedTab = .plan
                }
            }

            Divider().background(KTheme.separator)

            HStack(alignment: .top, spacing: 8) {
                summaryItem("今日", todayExpense, tint: KTheme.textPrimary)
                summaryItem("日均", dailyAverage, tint: KTheme.textPrimary)
                summaryItem("结余", monthIncome - monthExpense, tint: monthIncome - monthExpense >= 0 ? KTheme.green : KTheme.red)
            }
        }
        .kCard()
    }

    private func summaryItem(_ title: String, _ value: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.k(11, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            Text(value.currencyText)
                .font(.k(15, .bold))
                .foregroundStyle(tint)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 今天剩余额度圆环

    private var todayRing: (allowance: Double, remaining: Double, progress: Double, color: Color, hasBudget: Bool) {
        let calendar = Calendar.current
        let now = Date.now
        let todayStart = calendar.startOfDay(for: now)
        guard let day = calendar.dateComponents([.day], from: now).day,
              let range = calendar.range(of: .day, in: .month, for: now) else {
            return (0, 0, 0, KTheme.primary, false)
        }
        let limit = budgetLimit
        guard limit > 0 else { return (0, 0, 0, KTheme.primary, false) }
        let daysLeft = max(range.count - day + 1, 1)
        let key = now.monthKey
        let spentBefore = bookEntries
            .filter { $0.counted && $0.kind == .expense && $0.date.monthKey == key && $0.date < todayStart }
            .reduce(0) { $0 + $1.amount }
        let allowance = max(0, (limit - spentBefore) / Double(daysLeft))
        let remaining = allowance - todayExpense
        let progress = allowance > 0 ? min(max(remaining / allowance, 0), 1) : 0
        let ratio = allowance > 0 ? todayExpense / allowance : (todayExpense > 0 ? 2 : 0)
        let color: Color = ratio > 1 ? KTheme.red : (ratio > 0.8 ? KTheme.orange : KTheme.primary)
        return (allowance, remaining, progress, color, true)
    }

    /// 今日可用圆环的多彩渐变（紫 → 蓝 → 黄 → 橙 → 蓝）
    private var ringGradient: AngularGradient {
        AngularGradient(
            gradient: Gradient(stops: [
                .init(color: Color(hex: "#C7B8FF"), location: 0.00),
                .init(color: Color(hex: "#8E7CFF"), location: 0.10),
                .init(color: Color(hex: "#2F7BFF"), location: 0.26),
                .init(color: Color(hex: "#3F8CFF"), location: 0.40),
                .init(color: Color(hex: "#FFC93D"), location: 0.60),
                .init(color: Color(hex: "#FF9F0A"), location: 0.78),
                .init(color: Color(hex: "#FFB23F"), location: 0.88),
                .init(color: Color(hex: "#3F76E8"), location: 1.00)
            ]),
            center: .center,
            startAngle: .degrees(-90),
            endAngle: .degrees(270)
        )
    }

    private func ringAmountText(_ value: Double) -> String {
        if value >= 100000 { return String(format: "%.0f万", value / 10000) }
        if value >= 1000 { return String(format: "%.0f", value) }
        return String(format: "%.2f", value)
    }

    // MARK: - 底部聊天式输入条

    private var chatBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            Menu {
                Button {
                    appState.openRecord()
                } label: {
                    Label("完整记一笔", systemImage: "square.and.pencil")
                }
                Button {
                    showOCR = true
                } label: {
                    Label("拍照 / 相册识别", systemImage: "text.viewfinder")
                }
                Button {
                    quickInputSeed = ""
                    showQuickInput = true
                } label: {
                    Label("一句话预览", systemImage: "sparkles")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
                    .kGlass(Circle(), interactive: true)
            }
            .buttonStyle(.plain)

            HStack(alignment: .bottom, spacing: 6) {
                TextField("说一句，比如「午饭 25」", text: $chatText)
                    .font(.k(15))
                    .focused($chatFocused)
                    .submitLabel(.send)
                    .onSubmit { submitChat() }
                    .padding(.leading, 16)
                    .padding(.vertical, 12)

                if chatText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Button {
                        chatFocused = false
                        showVoice = true
                    } label: {
                        Image(systemName: "mic.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(KTheme.textPrimary)
                            .frame(width: 36, height: 36)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 8)
                    .padding(.bottom, 6)
                } else {
                    Button {
                        submitChat()
                    } label: {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 16, weight: .heavy))
                            .foregroundStyle(Color.white)
                            .frame(width: 34, height: 34)
                            .background(
                                LinearGradient(colors: [KTheme.primary, KTheme.primaryDeep], startPoint: .topLeading, endPoint: .bottomTrailing),
                                in: Circle()
                            )
                    }
                    .buttonStyle(.plain)
                    .padding(.trailing, 8)
                    .padding(.bottom, 7)
                }
            }
            .kGlass(Capsule(), interactive: true)
        }
    }

    private func submitChat() {
        let trimmed = chatText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let records = LocalParser.parse(trimmed, categories: categories, accounts: accounts, defaultKind: .expense)
        guard !records.isEmpty else {
            appState.showToast("没识别到金额，试试「午饭 25 微信」")
            return
        }
        autoSave(records)
        chatText = ""
    }

    private func dayHeader(_ group: DayGroup) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(group.day.dayTitle)
                .font(.k(13, .bold))
                .foregroundStyle(KTheme.textPrimary)
            Spacer()
            if group.expenseTotal > 0 {
                Text("支出 " + group.expenseTotal.currencyText)
                    .font(.k(11, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
            }
            if group.incomeTotal > 0 {
                Text("收入 " + group.incomeTotal.currencyText)
                    .font(.k(11, .semibold))
                    .foregroundStyle(KTheme.primary)
            }
        }
        .textCase(nil)
        .padding(.horizontal, 8)
        .padding(.top, 4)
    }

    // MARK: - 常用分类

    private var categoryChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                ForEach(recentCategories) { category in
                    Button {
                        appState.openRecord(RecordContext(kind: .expense, category: category))
                    } label: {
                        KChip(text: category.name, icon: category.icon)
                    }
                    .buttonStyle(.plain)
                }
                Button {
                    appState.openRecord(RecordContext(kind: .expense))
                } label: {
                    KChip(text: "全部", icon: "⋯")
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: - 手账入口卡

    private var journalCard: some View {
        Button {
            showJournal = true
        } label: {
            HStack(spacing: 12) {
                Text("📝")
                    .font(.system(size: 22))
                    .frame(width: 42, height: 42)
                    .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("还可以记")
                        .font(.k(15, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                    Text("心情 · 待办 · 想法")
                        .font(.k(12))
                        .foregroundStyle(KTheme.textSecondary)
                }
                Spacer()
                Text("手账")
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.primary)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(KTheme.textSecondary)
            }
            .kCard(padding: 14, radius: 20)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 语音一句话：直接记下

    private func handleVoiceText(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let records = LocalParser.parse(trimmed, categories: categories, accounts: accounts, defaultKind: .expense)
        guard !records.isEmpty else {
            // 没听出金额，交给「一句话记账」让用户改一下
            quickInputSeed = trimmed
            showQuickInput = true
            return
        }
        autoSave(records)
    }

    private func autoSave(_ records: [ParsedRecord]) {
        if let error = AutoRecorder.save(
            records,
            categories: categories,
            accounts: accounts,
            books: books,
            selectedBookUID: appState.selectedBookUID,
            modelContext: modelContext
        ) {
            appState.showToast(error)
        } else {
            appState.showToast(AutoRecorder.toastText(for: records))
        }
    }

    // MARK: - 删除

    private func delete(_ entry: LedgerEntry) {
        if let groupID = entry.transferGroupID {
            for item in entries where item.transferGroupID == groupID {
                modelContext.delete(item)
            }
        } else {
            modelContext.delete(entry)
        }
        try? modelContext.save()
        appState.showToast("已删除")
    }
}

// MARK: - 流水行

struct HomeEntryRow: View {
    let entry: LedgerEntry

    var body: some View {
        HStack(spacing: 12) {
            if entry.kind == .transfer {
                Text("🔄")
                    .font(.system(size: 19))
                    .frame(width: 38, height: 38)
                    .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            } else {
                KCategoryIcon(icon: entry.category?.icon ?? "💰", colorHex: entry.category?.colorHex ?? "#8A90A0", size: 38)
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.kind == .transfer ? "转账" : (entry.category?.name ?? "未分类"))
                    .font(.k(15, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.k(12))
                        .foregroundStyle(KTheme.textSecondary)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 6)

            VStack(alignment: .trailing, spacing: 3) {
                Text(amountText)
                    .font(.k(16, .bold))
                    .monospacedDigit()
                    .foregroundStyle(amountColor)
                if let account = entry.account {
                    Text(account.name)
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }

    private var amountText: String {
        switch entry.kind {
        case .expense:
            return "-" + entry.amount.currencyText
        case .income:
            return "+" + entry.amount.currencyText
        case .transfer:
            return (entry.transferFlow < 0 ? "-" : "+") + entry.amount.currencyText
        }
    }

    private var amountColor: Color {
        switch entry.kind {
        case .expense:
            return KTheme.textPrimary
        case .income:
            return KTheme.primary
        case .transfer:
            return KTheme.textSecondary
        }
    }
}

// MARK: - 一句话记账

struct QuickInputSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @EnvironmentObject private var appState: AppState
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Account.createdAt) private var accounts: [Account]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    var initialText: String = ""

    @State private var text = ""
    @State private var message: String? = nil
    @State private var pending: [ParsedRecord] = []
    @State private var didAutoParse = false

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                Text("说一句话，比如「午饭 25 微信」「昨晚打车 28」或「发工资 8000 进招商卡」")
                    .font(.k(13))
                    .foregroundStyle(KTheme.textSecondary)

                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .foregroundStyle(KTheme.purple)
                    TextField("午饭 25 微信", text: $text)
                        .font(.k(16, .semibold))
                        .submitLabel(.done)
                        .onSubmit { parseAndGo() }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))

                if let message {
                    Text(message)
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.red)
                }

                if pending.isEmpty {
                    Button {
                        parseAndGo()
                    } label: {
                        Text("识别")
                            .font(.k(16, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(
                                text.trimmingCharacters(in: .whitespaces).isEmpty ? KTheme.textSecondary.opacity(0.4) : KTheme.primary,
                                in: RoundedRectangle(cornerRadius: 16, style: .continuous)
                            )
                    }
                    .buttonStyle(.plain)
                    .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)

                    Text("本地识别：一笔直接记入流水；多笔先列在这里，确认后一起记下。")
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(pending) { record in
                                pendingRow(record)
                            }
                        }
                    }
                    .frame(maxHeight: 230)

                    HStack(spacing: 10) {
                        Button {
                            pending = []
                        } label: {
                            Text("返回修改")
                                .font(.k(15, .semibold))
                                .foregroundStyle(KTheme.textSecondary)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)

                        Button {
                            saveAllPending()
                        } label: {
                            Text("全部记下 \(pending.count) 笔")
                                .font(.k(15, .bold))
                                .foregroundStyle(Color.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 13)
                                .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(18)
            .navigationTitle("一句话记账")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear {
            if !didAutoParse {
                didAutoParse = true
                if !initialText.isEmpty {
                    text = initialText
                    parseAndGo()
                }
            }
        }
    }

    private func pendingRow(_ record: ParsedRecord) -> some View {
        HStack(spacing: 10) {
            Text(record.kind == .income ? "💰" : "🧾")
                .font(.system(size: 18))
                .frame(width: 36, height: 36)
                .background(Color.white, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(record.note.isEmpty ? "未命名" : record.note)
                    .font(.k(13, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    if let categoryName = record.categoryName {
                        Text(categoryName)
                    }
                    if let accountName = record.accountName {
                        Text(accountName)
                    }
                }
                .font(.k(11))
                .foregroundStyle(KTheme.textSecondary)
            }
            Spacer(minLength: 4)
            Text((record.kind == .income ? "+¥" : "-¥") + cleanAmountText(record.amount))
                .font(.k(15, .bold))
                .foregroundStyle(record.kind == .income ? KTheme.primary : KTheme.textPrimary)
                .monospacedDigit()
        }
        .padding(10)
        .background(KTheme.chipBg.opacity(0.7), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func parseAndGo() {
        message = nil
        let source = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let records = LocalParser.parse(source, categories: categories, accounts: accounts, defaultKind: .expense)
        guard !records.isEmpty else {
            pending = []
            message = "没有识别到金额，试试「午饭 25 微信」或「打车 18，奶茶 12」"
            return
        }
        pending = records
        if records.count == 1 {
            savePending(records)
        }
    }

    private func savePending(_ records: [ParsedRecord]) {
        if let error = AutoRecorder.save(
            records,
            categories: categories,
            accounts: accounts,
            books: books,
            selectedBookUID: appState.selectedBookUID,
            modelContext: modelContext
        ) {
            message = error
            return
        }
        pending = []
        dismiss()
        appState.showToast(AutoRecorder.toastText(for: records))
    }

    private func saveAllPending() {
        savePending(pending)
    }
}

// MARK: - 本地自动记账（语音 / 输入一句话共用）

enum AutoRecorder {
    /// 把解析出的记录直接写入 SwiftData；返回错误信息，nil 表示成功
    static func save(
        _ records: [ParsedRecord],
        categories: [Category],
        accounts: [Account],
        books: [Book],
        selectedBookUID: String,
        modelContext: ModelContext
    ) -> String? {
        let book = resolveCurrentBook(books, selectedBookUID)
        var accountCache: [String: Account] = [:]
        func resolveAccount(named name: String?) -> Account? {
            if let name, !name.isEmpty {
                if let cached = accountCache[name] { return cached }
                if let existing = accounts.first(where: { $0.name == name }) {
                    accountCache[name] = existing
                    return existing
                }
                let type = LocalParser.suggestedAccountType(for: name)
                let maxSort = accounts.map(\.sortOrder).max() ?? 0
                let account = Account(
                    name: name,
                    initialBalance: 0,
                    type: type,
                    colorHex: type == .credit ? "#FF9F0A" : "#2F7BFF",
                    sortOrder: maxSort + 1
                )
                modelContext.insert(account)
                accountCache[name] = account
                return account
            }
            return accounts.sorted { $0.sortOrder < $1.sortOrder }.first
        }
        for record in records {
            let category = categories.first { $0.name == record.categoryName && $0.type == record.kind && !$0.isArchived }
                ?? categories.first { $0.name == record.categoryName && $0.type == record.kind }
                ?? categories.first { $0.name == (record.kind == .income ? "其他收入" : "其他") && $0.type == record.kind }
                ?? categories.first { $0.type == record.kind && !$0.isArchived }
                ?? categories.first { $0.type == record.kind }
            let account = resolveAccount(named: record.accountName)
            modelContext.insert(
                LedgerEntry(
                    amount: record.amount,
                    type: record.kind,
                    date: record.date,
                    note: record.note,
                    category: category,
                    account: account,
                    book: book
                )
            )
        }
        do {
            try modelContext.save()
        } catch {
            return "保存失败，请重试"
        }
        return nil
    }

    static func toastText(for records: [ParsedRecord]) -> String {
        if records.count == 1, let record = records.first {
            let categoryText = record.categoryName ?? (record.kind == .income ? "收入" : "支出")
            return "已记下：\(categoryText) ¥\(cleanAmountText(record.amount))"
        }
        return "已记下 \(records.count) 笔"
    }
}
