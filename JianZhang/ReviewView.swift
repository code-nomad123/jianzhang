import SwiftUI
import SwiftData
import Charts

enum PeriodKind: String, CaseIterable, Identifiable {
    case week = "周"
    case month = "月"
    case year = "年"

    var id: String { rawValue }
    var title: String { rawValue }
}

struct TrendPoint: Identifiable {
    let start: Date
    let label: String
    let value: Double

    var id: Date { start }
}

struct DaySpend: Identifiable {
    let date: Date
    let value: Double

    var id: Date { date }
}

struct ReviewSlice: Identifiable {
    let name: String
    let icon: String
    let colorHex: String
    let total: Double

    var id: String { name }
}

struct ReviewInsight: Identifiable {
    let id = UUID()
    let text: String
    let actionTitle: String
    let tab: RootTab
}

struct ReviewView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var budgets: [Budget]

    @State private var period: PeriodKind = .week
    @State private var anchorDate: Date = Date.now
    @State private var trendCategoryName: String = "餐饮"

    private var calendar: Calendar { Calendar.current }

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookEntries: [LedgerEntry] {
        let book = currentBook
        return entries.filter { bookMatches($0.book, book) }
    }

    private var counted: [LedgerEntry] {
        bookEntries.filter { $0.counted }
    }

    // MARK: - 时间区间

    private func interval(for kind: PeriodKind, anchor: Date) -> DateInterval {
        let cal = calendar
        switch kind {
        case .week:
            let dayStart = cal.startOfDay(for: anchor)
            let weekday = cal.component(.weekday, from: dayStart)
            let daysFromMonday = (weekday + 5) % 7
            let start = cal.date(byAdding: .day, value: -daysFromMonday, to: dayStart) ?? dayStart
            let end = cal.date(byAdding: .day, value: 7, to: start) ?? start
            return DateInterval(start: start, end: end)
        case .month:
            let comps = cal.dateComponents([.year, .month], from: anchor)
            let start = cal.date(from: comps) ?? cal.startOfDay(for: anchor)
            let end = cal.date(byAdding: .month, value: 1, to: start) ?? start
            return DateInterval(start: start, end: end)
        case .year:
            let comps = cal.dateComponents([.year], from: anchor)
            let start = cal.date(from: comps) ?? cal.startOfDay(for: anchor)
            let end = cal.date(byAdding: .year, value: 1, to: start) ?? start
            return DateInterval(start: start, end: end)
        }
    }

    private var currentInterval: DateInterval {
        interval(for: period, anchor: anchorDate)
    }

    private var previousInterval: DateInterval {
        let cur = currentInterval
        let prevAnchor = calendar.date(byAdding: .day, value: -1, to: cur.start) ?? cur.start.addingTimeInterval(-86400)
        return interval(for: period, anchor: prevAnchor)
    }

    private func inRange(_ date: Date, _ range: DateInterval) -> Bool {
        date >= range.start && date < range.end
    }

    private var periodTitle: String {
        let cur = currentInterval
        switch period {
        case .week:
            let a = cur.start
            let b = cur.end.addingTimeInterval(-1)
            return "\(a.formatted(.dateTime.month().day()))–\(b.formatted(.dateTime.month().day()))"
        case .month:
            return cur.start.formatted(.dateTime.year().month())
        case .year:
            return cur.start.formatted(.dateTime.year())
        }
    }

    private var inCurrent: [LedgerEntry] {
        let cur = currentInterval
        return counted.filter { inRange($0.date, cur) }
    }

    private var inPrevious: [LedgerEntry] {
        let prev = previousInterval
        return counted.filter { inRange($0.date, prev) }
    }

    private func sum(_ list: [LedgerEntry], kind: RecordKind) -> Double {
        list.filter { $0.kind == kind }.reduce(0) { $0 + $1.amount }
    }

    private var curExpense: Double { sum(inCurrent, kind: .expense) }
    private var curIncome: Double { sum(inCurrent, kind: .income) }

    private var currentMonthBudget: Budget? {
        let key = Date.now.monthKey
        let book = currentBook
        return budgets.first { $0.monthKey == key && $0.category == nil && bookMatches($0.book, book) }
    }

    private func countedExpenseSum(from a: Date, to b: Date) -> Double {
        counted
            .filter { $0.kind == .expense && $0.date >= a && $0.date < b }
            .reduce(0) { $0 + $1.amount }
    }

    // MARK: - 柱状图数据

    private var daySeries: [DaySpend] {
        let cal = calendar
        let cur = currentInterval
        switch period {
        case .week:
            return (0..<7).compactMap { offset in
                guard let day = cal.date(byAdding: .day, value: offset, to: cur.start) else { return nil }
                let next = cal.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
                return DaySpend(date: day, value: countedExpenseSum(from: day, to: next))
            }
        case .month:
            let days = cal.range(of: .day, in: .month, for: cur.start)?.count ?? 30
            return (0..<days).compactMap { offset in
                guard let day = cal.date(byAdding: .day, value: offset, to: cur.start) else { return nil }
                let next = cal.date(byAdding: .day, value: 1, to: day) ?? day.addingTimeInterval(86400)
                return DaySpend(date: day, value: countedExpenseSum(from: day, to: next))
            }
        case .year:
            return (0..<12).compactMap { offset in
                guard let month = cal.date(byAdding: .month, value: offset, to: cur.start) else { return nil }
                let next = cal.date(byAdding: .month, value: 1, to: month) ?? month
                return DaySpend(date: month, value: countedExpenseSum(from: month, to: next))
            }
        }
    }

    private var barTitle: String {
        switch period {
        case .week: return "本周每日消费"
        case .month: return "本月每日消费"
        case .year: return "本年每月消费"
        }
    }

    // MARK: - 趋势数据

    private var expenseCategories: [Category] {
        categories.filter { $0.type == .expense && !$0.isArchived }
    }

    private var trendCategory: Category? {
        if let matched = expenseCategories.first(where: { $0.name == trendCategoryName }) {
            return matched
        }
        return expenseCategories.first
    }

    private func bucketStart(_ i: Int) -> Date? {
        let start = currentInterval.start
        switch period {
        case .week: return calendar.date(byAdding: .day, value: -7 * i, to: start)
        case .month: return calendar.date(byAdding: .month, value: -i, to: start)
        case .year: return calendar.date(byAdding: .year, value: -i, to: start)
        }
    }

    private func bucketEnd(from start: Date) -> Date? {
        switch period {
        case .week: return calendar.date(byAdding: .day, value: 7, to: start)
        case .month: return calendar.date(byAdding: .month, value: 1, to: start)
        case .year: return calendar.date(byAdding: .year, value: 1, to: start)
        }
    }

    private func trendLabel(_ date: Date) -> String {
        switch period {
        case .week: return "\(calendar.component(.month, from: date)).\(calendar.component(.day, from: date))"
        case .month: return "\(calendar.component(.month, from: date))月"
        case .year: return "\(calendar.component(.year, from: date))"
        }
    }

    private var trendPoints: [TrendPoint] {
        var points: [TrendPoint] = []
        for i in (0..<4).reversed() {
            guard let start = bucketStart(i), let end = bucketEnd(from: start) else { continue }
            let total = counted
                .filter { entry in
                    entry.kind == .expense
                        && entry.date >= start
                        && entry.date < end
                        && (entry.category?.name ?? "") == (trendCategory?.name ?? "")
                }
                .reduce(0) { $0 + $1.amount }
            points.append(TrendPoint(start: start, label: trendLabel(start), value: total))
        }
        return points
    }

    // MARK: - 分布

    private var distributionSlices: [ReviewSlice] {
        var sums: [String: (total: Double, hex: String, icon: String)] = [:]
        for entry in inCurrent where entry.kind == .expense {
            let name = entry.category?.name ?? "未分类"
            let hex = entry.category?.colorHex ?? "#8A90A0"
            let icon = entry.category?.icon ?? "📦"
            var current = sums[name] ?? (total: 0, hex: hex, icon: icon)
            current.total += entry.amount
            sums[name] = current
        }
        return sums.map { item in
            ReviewSlice(name: item.key, icon: item.value.icon, colorHex: item.value.hex, total: item.value.total)
        }
        .sorted { $0.total > $1.total }
    }

    // MARK: - 本地洞察

    private var insights: [ReviewInsight] {
        var result: [ReviewInsight] = []
        let current = curExpense
        let periodWord: String = {
            switch period {
            case .week: return "本周"
            case .month: return "本月"
            case .year: return "本年"
            }
        }()

        var prevTotal = 0.0
        for i in 1...4 {
            let negative = -i
            guard let start = bucketStart(negative), let end = bucketEnd(from: start) else { continue }
            prevTotal += counted
                .filter { $0.kind == .expense && $0.date >= start && $0.date < end }
                .reduce(0) { $0 + $1.amount }
        }
        let average = prevTotal / 4
        if average > 0, abs((current - average) / average) >= 0.10 {
            let pct = Int(abs((current - average) / average) * 100)
            result.append(
                ReviewInsight(
                    text: "\(periodWord)总消费 \(current.currencyText)，比过去4\(period.title)平均\(current > average ? "多" : "少")约 \(pct)%。",
                    actionTitle: "查看账单",
                    tab: .home
                )
            )
        } else {
            result.append(
                ReviewInsight(
                    text: "\(periodWord)总消费 \(current.currencyText)，支出节奏和过去4\(period.title)基本持平。",
                    actionTitle: "查看账单",
                    tab: .home
                )
            )
        }

        if let top = distributionSlices.first, current > 0 {
            let share = top.total / current
            if share >= 0.3 {
                result.append(
                    ReviewInsight(
                        text: "\(top.name)占了支出的 \(Int(share * 100))%，要不要给它设个分类预算？",
                        actionTitle: "去设预算",
                        tab: .plan
                    )
                )
            }
        }
        return result
    }

    // MARK: - 视图

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                header
                BudgetHealthCard(entries: counted, budget: currentMonthBudget) {
                    appState.selectedTab = .plan
                }
                barChartCard
                trendCard
                netCard
                distributionCard
                insightCard
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button {
                    shift(-1)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(KTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.75), in: Circle())
                }
                .buttonStyle(.plain)

                Text(periodTitle)
                    .font(.k(19, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Button {
                    shift(1)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(canGoForward ? KTheme.textPrimary : KTheme.textSecondary.opacity(0.4))
                        .frame(width: 34, height: 34)
                        .background(Color.white.opacity(0.75), in: Circle())
                }
                .buttonStyle(.plain)
                .disabled(!canGoForward)

                Spacer(minLength: 4)
                BookSwitchMenu()
            }

            KPillSegmented(items: PeriodKind.allCases, title: { $0.rawValue }, selection: $period)
                .onChange(of: period) { _, _ in
                    anchorDate = Date.now
                }
        }
    }

    private var canGoForward: Bool {
        currentInterval.end <= Date.now
    }

    private func shift(_ delta: Int) {
        switch period {
        case .week:
            anchorDate = calendar.date(byAdding: .day, value: 7 * delta, to: anchorDate) ?? anchorDate
        case .month:
            anchorDate = calendar.date(byAdding: .month, value: delta, to: anchorDate) ?? anchorDate
        case .year:
            anchorDate = calendar.date(byAdding: .year, value: delta, to: anchorDate) ?? anchorDate
        }
    }

    // MARK: - 柱状图卡

    private var barChartCard: some View {
        let data = daySeries
        let hasAny = data.contains { $0.value > 0 }
        return VStack(alignment: .leading, spacing: 12) {
            Text(barTitle)
                .font(.k(17, .bold))
                .foregroundStyle(KTheme.textPrimary)
            if !hasAny {
                Text("这段时间还没有支出")
                    .font(.k(13))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 140)
            } else if period == .year {
                yearBarChart(data)
            } else if period == .month {
                monthBarChart(data)
            } else {
                weekBarChart(data)
            }
        }
        .kCard()
    }

    private func weekBarChart(_ data: [DaySpend]) -> some View {
        Chart(data) { item in
            BarMark(x: .value("日", item.date, unit: .day), y: .value("支出", item.value))
                .foregroundStyle(calendar.isDateInToday(item.date) ? KTheme.primary : KTheme.primary.opacity(0.38))
                .cornerRadius(4)
                .annotation(position: .top, spacing: 3) {
                    if item.value > 0 {
                        Text(shortNumber(item.value))
                            .font(.k(9, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                }
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 1)) { _ in
                AxisGridLine().foregroundStyle(KTheme.separator)
                AxisValueLabel(format: .dateTime.weekday(.narrow))
            }
        }
        .frame(height: 190)
    }

    private func monthBarChart(_ data: [DaySpend]) -> some View {
        Chart(data) { item in
            BarMark(x: .value("日", item.date, unit: .day), y: .value("支出", item.value))
                .foregroundStyle(calendar.isDateInToday(item.date) ? KTheme.primary : KTheme.primary.opacity(0.5))
                .cornerRadius(3)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .day, count: 5)) { _ in
                AxisGridLine().foregroundStyle(KTheme.separator)
                AxisValueLabel(format: .dateTime.day())
            }
        }
        .frame(height: 180)
    }

    private func yearBarChart(_ data: [DaySpend]) -> some View {
        Chart(data) { item in
            BarMark(x: .value("月", item.date, unit: .month), y: .value("支出", item.value))
                .foregroundStyle(KTheme.primary.opacity(0.8))
                .cornerRadius(4)
        }
        .chartXAxis {
            AxisMarks(values: .stride(by: .month, count: 1)) { _ in
                AxisGridLine().foregroundStyle(KTheme.separator)
                AxisValueLabel(format: .dateTime.month(.narrow))
            }
        }
        .frame(height: 180)
    }

    // MARK: - 趋势卡

    private var trendCard: some View {
        let points = trendPoints
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text("近4\(period.title)「\(trendCategory?.name ?? "分类")」趋势")
                    .font(.k(17, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer()
                Menu {
                    ForEach(expenseCategories) { category in
                        Button {
                            trendCategoryName = category.name
                        } label: {
                            Label(category.name, systemImage: category.name == trendCategory?.name ? "checkmark.circle.fill" : "circle")
                        }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("分类")
                        Image(systemName: "chevron.down")
                    }
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(KTheme.chipBg, in: Capsule())
                }
            }

            if points.allSatisfy({ $0.value == 0 }) {
                Text("近 4 \(period.title)没有该分类的支出")
                    .font(.k(13))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 130)
            } else {
                trendChart(points)
            }
        }
        .kCard()
    }

    private func trendChart(_ points: [TrendPoint]) -> some View {
        Chart {
            ForEach(Array(points.enumerated()), id: \.element.id) { pair in
                AreaMark(
                    x: .value("序号", pair.offset),
                    y: .value("支出", pair.element.value)
                )
                .foregroundStyle(
                    LinearGradient(
                        colors: [KTheme.purple.opacity(0.28), KTheme.purple.opacity(0.02)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                LineMark(
                    x: .value("序号", pair.offset),
                    y: .value("支出", pair.element.value)
                )
                .foregroundStyle(KTheme.purple)
                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
                PointMark(
                    x: .value("序号", pair.offset),
                    y: .value("支出", pair.element.value)
                )
                .foregroundStyle(KTheme.purple)
                .symbolSize(40)
            }
        }
        .chartXAxis {
            AxisMarks(values: Array(0..<points.count)) { value in
                AxisValueLabel {
                    if let index = value.as(Int.self), index >= 0, index < points.count {
                        Text(points[index].label)
                    }
                }
            }
        }
        .frame(height: 170)
    }

    // MARK: - 净流入 / 收支对比

    private var netCard: some View {
        let net = curIncome - curExpense
        let expCount = inCurrent.filter { $0.kind == .expense }.count
        let incCount = inCurrent.filter { $0.kind == .income }.count
        let prevExp = sum(inPrevious, kind: .expense)
        let prevInc = sum(inPrevious, kind: .income)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(net >= 0 ? "净流入" : "净流出")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textSecondary)
                Text(abs(net).currencyText)
                    .font(.k(24, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                    .monospacedDigit()
            }
            HStack(alignment: .top, spacing: 12) {
                netColumn(title: "支出", count: expCount, value: curExpense, prev: prevExp, countTint: KTheme.textSecondary)
                Divider().frame(height: 70).background(KTheme.separator)
                netColumn(title: "收入", count: incCount, value: curIncome, prev: prevInc, countTint: KTheme.primary)
            }
        }
        .kCard()
    }

    private func netColumn(title: String, count: Int, value: Double, prev: Double, countTint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Text(title)
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
                Text("\(count) 笔")
                    .font(.k(11, .semibold))
                    .foregroundStyle(countTint)
            }
            Text(value.currencyText)
                .font(.k(19, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(compareText(value, prev))
                .font(.k(11, .semibold))
                .foregroundStyle(compareColor(value, prev))
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(KTheme.chipBg, in: Capsule())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func compareText(_ current: Double, _ previous: Double) -> String {
        guard previous > 0 else { return "上期无数据" }
        let pct = (current - previous) / previous * 100
        if abs(pct) < 0.5 { return "与上期持平" }
        return "比上期 " + (pct > 0 ? "↑" : "↓") + String(format: "%.0f%%", abs(pct))
    }

    private func compareColor(_ current: Double, _ previous: Double) -> Color {
        guard previous > 0 else { return KTheme.textSecondary }
        return current > previous ? KTheme.orange : KTheme.green
    }

    // MARK: - 支出分布

    private var distributionCard: some View {
        let slices = distributionSlices
        let total = curExpense
        return VStack(alignment: .leading, spacing: 12) {
            Text("支出分布")
                .font(.k(17, .bold))
                .foregroundStyle(KTheme.textPrimary)
            if slices.isEmpty {
                Text("这段时间还没有支出")
                    .font(.k(13))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(maxWidth: .infinity, minHeight: 100)
            } else {
                Chart(slices) { slice in
                    SectorMark(angle: .value("金额", slice.total), innerRadius: .ratio(0.62), angularInset: 1.5)
                        .cornerRadius(4)
                        .foregroundStyle(by: .value("分类", slice.name))
                }
                .chartForegroundStyleScale(
                    domain: slices.map(\.name),
                    range: slices.map { Color(hex: $0.colorHex) }
                )
                .chartLegend(.hidden)
                .frame(height: 170)

                VStack(spacing: 10) {
                    ForEach(slices) { slice in
                        HStack(spacing: 8) {
                            Text(slice.icon).font(.k(14))
                            Text(slice.name)
                                .font(.k(13, .semibold))
                                .foregroundStyle(KTheme.textPrimary)
                                .frame(width: 66, alignment: .leading)
                            KProgressBar(progress: total > 0 ? slice.total / total : 0, tint: Color(hex: slice.colorHex), height: 6)
                                .frame(maxWidth: .infinity)
                            Text(slice.total.currencyText)
                                .font(.k(12, .semibold))
                                .foregroundStyle(KTheme.textPrimary)
                                .monospacedDigit()
                            Text(total > 0 ? String(format: "%.0f%%", slice.total / total * 100) : "")
                                .font(.k(11, .semibold))
                                .foregroundStyle(KTheme.textSecondary)
                                .frame(width: 32, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .kCard()
    }

    // MARK: - 洞察卡

    private var insightCard: some View {
        let list = insights
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(KTheme.purple)
                Text("智能复盘")
                    .font(.k(17, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Text("本地分析")
                    .font(.k(11, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(KTheme.chipBg, in: Capsule())
            }
            ForEach(Array(list.enumerated()), id: \.element.id) { pair in
                VStack(alignment: .leading, spacing: 8) {
                    Text(pair.element.text)
                        .font(.k(14))
                        .foregroundStyle(KTheme.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                        .lineSpacing(3)
                    Button {
                        appState.selectedTab = pair.element.tab
                    } label: {
                        HStack(spacing: 4) {
                            Text(pair.element.actionTitle)
                            Image(systemName: "arrow.right")
                        }
                        .font(.k(12, .bold))
                        .foregroundStyle(KTheme.primary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(KTheme.primary.opacity(0.08), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
                if pair.offset < list.count - 1 {
                    Divider().background(KTheme.separator)
                }
            }
        }
        .kCard()
    }
}

// MARK: - 今日预算预警卡

struct BudgetHealthCard: View {
    let entries: [LedgerEntry]
    let budget: Budget?
    let onSetBudget: () -> Void

    private struct Health {
        let remaining: Double
        let ratio: Double
        let allowance: Double
        let todaySpent: Double
    }

    private var health: Health? {
        guard let budget, budget.limitAmount > 0 else { return nil }
        let cal = Calendar.current
        let now = Date.now
        let monthStart = now.monthStart
        let monthEnd = cal.date(byAdding: .month, value: 1, to: monthStart) ?? now
        let days = cal.range(of: .day, in: .month, for: monthStart)?.count ?? 30
        let dayOfMonth = cal.component(.day, from: now)
        let daysLeft = max(days - dayOfMonth + 1, 1)
        let monthItems = entries.filter { $0.kind == .expense && $0.date >= monthStart && $0.date < monthEnd }
        let todayStart = cal.startOfDay(for: now)
        let spentBeforeToday = monthItems.filter { $0.date < todayStart }.reduce(0) { $0 + $1.amount }
        let todaySpent = monthItems.filter { cal.isDateInToday($0.date) }.reduce(0) { $0 + $1.amount }
        let allowance = max(0, (budget.limitAmount - spentBeforeToday) / Double(daysLeft))
        let ratio = allowance > 0 ? todaySpent / allowance : (todaySpent > 0 ? 2 : 0)
        return Health(remaining: allowance - todaySpent, ratio: ratio, allowance: allowance, todaySpent: todaySpent)
    }

    private func warningText(_ ratio: Double) -> String {
        if ratio >= 1 { return "今天已超支" }
        if ratio >= 0.8 { return "哎呀！接近警戒线" }
        return "今日节奏正常"
    }

    private func tint(_ ratio: Double) -> Color {
        if ratio >= 1 { return KTheme.red }
        if ratio >= 0.8 { return KTheme.orange }
        return KTheme.primary
    }

    var body: some View {
        if let health {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("今日预算剩余")
                            .font(.k(12, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                        Text(max(health.remaining, 0).currencyText)
                            .font(.k(24, .heavy))
                            .foregroundStyle(KTheme.textPrimary)
                            .monospacedDigit()
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 6) {
                        Text(warningText(health.ratio))
                            .font(.k(12, .semibold))
                            .foregroundStyle(tint(health.ratio))
                        Text(String(format: "%.0f%%", health.ratio * 100))
                            .font(.k(11, .bold))
                            .foregroundStyle(KTheme.textSecondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(KTheme.chipBg, in: Capsule())
                    }
                }
                KProgressBar(progress: min(health.ratio, 1), tint: tint(health.ratio), height: 9)
                Text("今日已花 \(health.todaySpent.currencyText) · 日预算 \(health.allowance.currencyText)")
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
            }
            .kCard()
        } else {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("今日预算")
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Text("还没有设置本月预算")
                        .font(.k(16, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                }
                Spacer()
                Button(action: onSetBudget) {
                    Text("去设置")
                        .font(.k(13, .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(KTheme.primary, in: Capsule())
                }
                .buttonStyle(.plain)
            }
            .kCard()
        }
    }
}
