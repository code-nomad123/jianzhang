import SwiftUI
import SwiftData

struct ChatMessage: Identifiable {
    let id = UUID()
    let isUser: Bool
    let text: String
}

struct AssistantView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var budgets: [Budget]
    @Query(sort: \Goal.sortOrder) private var goals: [Goal]

    @State private var input = ""
    @State private var messages: [ChatMessage] = [
        ChatMessage(
            isUser: false,
            text: "你好，我是简账助手 👋 我会在本机根据你的流水回答消费问题，比如「这个月花了多少」「本月预算还剩多少」「餐饮花了多少」。不联网，也不上传数据。"
        )
    ]

    private let suggestions = ["这个月花了多少？", "本月预算还剩多少？", "哪个分类花得最多？", "今天花了多少？", "我存了多少钱？", "给我一点消费建议"]

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookEntries: [LedgerEntry] {
        let book = currentBook
        return entries.filter { bookMatches($0.book, book) }
    }

    private var bookBudgets: [Budget] {
        let book = currentBook
        return budgets.filter { bookMatches($0.book, book) }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        ForEach(messages) { message in
                            messageBubble(message)
                                .id(message.id)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
                .onChange(of: messages.count) { _, _ in
                    if let last = messages.last {
                        withAnimation(.easeOut(duration: 0.25)) {
                            proxy.scrollTo(last.id, anchor: .bottom)
                        }
                    }
                }
            }

            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(suggestions, id: \.self) { item in
                        Button {
                            ask(item)
                        } label: {
                            KChip(text: item)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }
            .scrollIndicators(.hidden)

            HStack(spacing: 8) {
                TextField("问问简账…", text: $input, axis: .vertical)
                    .font(.k(15))
                    .lineLimit(1...3)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color.white, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                Button {
                    ask(input)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.white)
                        .frame(width: 38, height: 38)
                        .background(input.trimmingCharacters(in: .whitespaces).isEmpty ? KTheme.textSecondary.opacity(0.4) : KTheme.primary, in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(input.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.horizontal, 16)
            .padding(.top, 4)
            .padding(.bottom, 10)
            .background(AppBackground().ignoresSafeArea())
        }
        .background(AppBackground())
        .navigationTitle("简账助手")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func messageBubble(_ message: ChatMessage) -> some View {
        HStack {
            if message.isUser { Spacer(minLength: 40) }
            Text(message.text)
                .font(.k(14))
                .foregroundStyle(message.isUser ? Color.white : KTheme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(
                    message.isUser ? KTheme.primary : Color.white,
                    in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                )
                .shadow(color: Color.black.opacity(message.isUser ? 0 : 0.05), radius: 10, x: 0, y: 4)
                .fixedSize(horizontal: false, vertical: true)
            if !message.isUser { Spacer(minLength: 40) }
        }
    }

    private func ask(_ raw: String) {
        let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty else { return }
        withAnimation {
            messages.append(ChatMessage(isUser: true, text: question))
            input = ""
        }
        let answer = LocalAssistant.answer(
            question: question,
            entries: bookEntries,
            budgets: bookBudgets,
            goals: goals,
            categories: categories
        )
        withAnimation {
            messages.append(ChatMessage(isUser: false, text: answer))
        }
    }
}

// MARK: - 本地问答规则

enum LocalAssistant {
    static func answer(
        question: String,
        entries: [LedgerEntry],
        budgets: [Budget],
        goals: [Goal],
        categories: [Category]
    ) -> String {
        let q = question.replacingOccurrences(of: " ", with: "")
        let calendar = Calendar.current
        let now = Date.now
        let monthStart = now.monthStart
        let monthEnd = calendar.date(byAdding: .month, value: 1, to: monthStart) ?? now
        let counted = entries.filter { $0.counted }
        let monthExpenses = counted.filter { $0.kind == .expense && $0.date >= monthStart && $0.date < monthEnd }
        let monthIncomes = counted.filter { $0.kind == .income && $0.date >= monthStart && $0.date < monthEnd }
        let monthExpense = monthExpenses.reduce(0) { $0 + $1.amount }
        let monthIncome = monthIncomes.reduce(0) { $0 + $1.amount }
        let todayStart = calendar.startOfDay(for: now)
        let todayExpenses = counted.filter { $0.kind == .expense && $0.date >= todayStart }
        let todayExpense = todayExpenses.reduce(0) { $0 + $1.amount }
        let yesterdayStart = calendar.date(byAdding: .day, value: -1, to: todayStart) ?? todayStart
        let yesterdayExpenses = counted.filter { $0.kind == .expense && $0.date >= yesterdayStart && $0.date < todayStart }
        let yesterdayExpense = yesterdayExpenses.reduce(0) { $0 + $1.amount }

        // 预算相关
        if q.contains("预算") {
            guard let total = budgets.first(where: { $0.monthKey == now.monthKey && $0.category == nil }), total.limitAmount > 0 else {
                return "本月还没有设置预算。可以去底部「预算」页，给本月设一个总额或分类限额。"
            }
            let limit = total.limitAmount
            let remaining = limit - monthExpense
            let days = calendar.range(of: .day, in: .month, for: monthStart)?.count ?? 30
            let dayOfMonth = calendar.component(.day, from: now)
            let daysLeft = max(days - dayOfMonth + 1, 1)
            let spentBeforeToday = monthExpenses.filter { $0.date < todayStart }.reduce(0) { $0 + $1.amount }
            let allowance = max(0, (limit - spentBeforeToday) / Double(daysLeft))
            if q.contains("分类") {
                let catLimits = budgets.filter { $0.monthKey == now.monthKey && $0.category != nil }
                if catLimits.isEmpty { return "本月没有设置分类预算。" }
                let lines = catLimits.prefix(5).map { budget -> String in
                    let name = budget.category?.name ?? "未分类"
                    let used = monthExpenses.filter { $0.category?.persistentModelID == budget.category?.persistentModelID }.reduce(0) { $0 + $1.amount }
                    return "· \(name)：已用 \(used.currencyText) / 限额 \(budget.limitAmount.currencyText)"
                }
                return "本月分类预算：\n" + lines.joined(separator: "\n")
            }
            var text = "本月预算 \(limit.currencyText)，已花 \(monthExpense.currencyText)（\(Int(min(monthExpense / limit, 9.99) * 100))%），"
            text += remaining >= 0 ? "还剩 \(remaining.currencyText)。" : "已超支 \(abs(remaining).currencyText)。"
            text += "按剩余 \(daysLeft) 天均摊，今天大约还能花 \(allowance.currencyText)，今天已花 \(todayExpense.currencyText)。"
            return text
        }

        // 具体分类
        if let category = categories.first(where: { !$0.name.isEmpty && q.contains($0.name) && $0.name != "其他" && $0.name != "其他收入" }) {
            let list = counted.filter { $0.category?.persistentModelID == category.persistentModelID && $0.date >= monthStart && $0.date < monthEnd }
            let total = list.reduce(0) { $0 + $1.amount }
            let base = category.type == .expense ? monthExpense : monthIncome
            let share = base > 0 ? Int(total / base * 100) : 0
            let unit = category.type == .expense ? "支出" : "收入"
            if list.isEmpty {
                return "本月还没有「\(category.name)」的\(unit)记录。"
            }
            return "本月「\(category.name)」共 \(list.count) 笔，合计 \(total.currencyText)，占本月\(unit)的 \(share)%。"
        }

        // 攒钱目标
        if q.contains("存") || q.contains("目标") {
            if let goal = goals.first(where: { q.contains($0.name) }) {
                let remain = max(goal.targetAmount - goal.savedAmount, 0)
                return "「\(goal.name)」已存 \(goal.savedAmount.currencyText) / 目标 \(goal.targetAmount.currencyText)（\(Int(goal.progress * 100))%），还差 \(remain.currencyText)\(goal.isCompleted ? "，已标记完成。" : "。")"
            }
            let active = goals.filter { !$0.isCompleted }
            if active.isEmpty {
                return "现在还没有进行中的攒钱目标。可以在「预算」页切到「目标」新建一个。"
            }
            let saved = active.reduce(0) { $0 + $1.savedAmount }
            let target = active.reduce(0) { $0 + $1.targetAmount }
            return "你有 \(active.count) 个进行中的攒钱目标，已存 \(saved.currencyText)，目标合计 \(target.currencyText)。"
        }

        // 最大的一笔 / 哪天花得最多 / 哪个分类花得最多
        if q.contains("最大的一笔") || q.contains("最贵") {
            guard let top = monthExpenses.max(by: { $0.amount < $1.amount }) else { return "本月还没有支出记录。" }
            return "本月最大的一笔是 \(top.amount.currencyText)，\(top.category?.name ?? "未分类")\(top.note.isEmpty ? "" : "（\(top.note)）")，发生在 \(top.date.formatted(.dateTime.month().day().hour().minute()))。"
        }
        if q.contains("哪天花得最多") || (q.contains("最多") && q.contains("天")) {
            var daily: [Date: Double] = [:]
            for entry in monthExpenses {
                let day = calendar.startOfDay(for: entry.date)
                daily[day, default: 0] += entry.amount
            }
            guard let top = daily.max(by: { $0.value < $1.value }) else { return "本月还没有支出记录。" }
            return "本月花得最多的一天是 \(top.key.formatted(.dateTime.month().day()))，共花了 \(top.value.currencyText)。"
        }
        if q.contains("最多") || q.contains("占比") || q.contains("分布") {
            var sums: [String: Double] = [:]
            for entry in monthExpenses {
                let name = entry.category?.name ?? "未分类"
                sums[name, default: 0] += entry.amount
            }
            guard let top = sums.max(by: { $0.value < $1.value }), monthExpense > 0 else { return "本月还没有支出记录。" }
            let share = Int(top.value / monthExpense * 100)
            return "本月花得最多的是「\(top.key)」，\(top.value.currencyText)，占本月支出的 \(share)%（共支出 \(monthExpense.currencyText)）。"
        }

        // 今天 / 昨天
        if q.contains("今天") {
            if todayExpenses.isEmpty { return "今天还没有支出记录。" }
            return "今天已花 \(todayExpense.currencyText)，共 \(todayExpenses.count) 笔。"
        }
        if q.contains("昨天") {
            if yesterdayExpenses.isEmpty { return "昨天没有支出记录。" }
            return "昨天花了 \(yesterdayExpense.currencyText)，共 \(yesterdayExpenses.count) 笔。"
        }
        if q.contains("平均") {
            let day = calendar.component(.day, from: now)
            let avg = day > 0 ? monthExpense / Double(day) : 0
            return "本月截至今天日均支出 \(avg.currencyText)（本月支出 \(monthExpense.currencyText) ÷ \(day) 天）。"
        }

        // 收入
        if q.contains("收入") || q.contains("赚了") || q.contains("工资") {
            if monthIncomes.isEmpty { return "本月还没有收入记录。" }
            return "本月收入 \(monthIncome.currencyText)，共 \(monthIncomes.count) 笔；支出 \(monthExpense.currencyText)，结余 \((monthIncome - monthExpense).currencyText)。"
        }

        // 建议
        if q.contains("建议") || q.contains("分析") || q.contains("怎么省") {
            var lines: [String] = []
            if monthExpense <= 0 {
                lines.append("本月还没有支出记录，先记几笔我再帮你分析。")
            } else {
                var sums: [String: Double] = [:]
                for entry in monthExpenses {
                    sums[entry.category?.name ?? "未分类", default: 0] += entry.amount
                }
                if let top = sums.max(by: { $0.value < $1.value }) {
                    lines.append("· 本月花得最多的是「\(top.key)」\(top.value.currencyText)，占 \(Int(top.value / monthExpense * 100))%，是省钱的重点。")
                }
                let prevStart = calendar.date(byAdding: .month, value: -1, to: monthStart) ?? monthStart
                let prevEnd = monthStart
                let prevExpense = counted.filter { $0.kind == .expense && $0.date >= prevStart && $0.date < prevEnd }.reduce(0) { $0 + $1.amount }
                if prevExpense > 0 {
                    let pct = Int((monthExpense - prevExpense) / prevExpense * 100)
                    lines.append("· 整月环比的参考：上月支出 \(prevExpense.currencyText)，本月截至现在 \(monthExpense.currencyText)" + (pct == 0 ? "，基本持平。" : (pct > 0 ? "（已多 \(pct)%）。" : "（少 \(abs(pct))%）。")))
                }
                if let total = budgets.first(where: { $0.monthKey == now.monthKey && $0.category == nil }), total.limitAmount > 0 {
                    let ratio = monthExpense / total.limitAmount
                    if ratio >= 0.8 {
                        lines.append("· 本月预算已用 \(Int(min(ratio, 9.99) * 100))%，后半程注意控制支出。")
                    } else {
                        lines.append("· 本月预算用了 \(Int(min(ratio, 9.99) * 100))%，节奏正常。")
                    }
                } else {
                    lines.append("· 本月还没设预算，去「预算」页设一个能帮你控住节奏。")
                }
                if todayExpense > (monthExpense / Double(max(calendar.component(.day, from: now), 1))) * 1.5 && todayExpense > 50 {
                    lines.append("· 今天的支出 \(todayExpense.currencyText) 高于日均，注意一下。")
                }
            }
            return lines.joined(separator: "\n")
        }

        // 默认：月度概览
        if monthExpenses.isEmpty && monthIncomes.isEmpty {
            return "本月还没有流水记录。可以告诉我「今天花了多少」「预算还剩多少」，记几笔之后我会回答得更准确。"
        }
        var summary = "本月已支出 \(monthExpense.currencyText)（\(monthExpenses.count) 笔），收入 \(monthIncome.currencyText)，结余 \((monthIncome - monthExpense).currencyText)。"
        if let top = Dictionary(grouping: monthExpenses, by: { $0.category?.name ?? "未分类" })
            .mapValues({ $0.reduce(0) { $0 + $1.amount } })
            .max(by: { $0.value < $1.value }), monthExpense > 0 {
            summary += "花得最多的是「\(top.key)」\(top.value.currencyText)。"
        }
        return summary + "\n可以问我：本月预算还剩多少？哪个分类花得最多？餐饮花了多少？"
    }
}
