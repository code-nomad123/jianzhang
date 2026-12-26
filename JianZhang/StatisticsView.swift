import SwiftUI
import SwiftData
import Charts

struct CategorySlice: Identifiable {
    let name: String
    let colorHex: String
    let total: Double
    var id: String { name }
}

struct MonthlyTotal: Identifiable {
    let month: Date
    let total: Double
    var id: Date { month }
}

struct StatisticsView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @State private var monthOffset = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    monthSwitcher
                    categorySection
                    trendSection
                }
                .padding()
            }
            .navigationTitle("统计")
        }
    }

    // MARK: - 月份切换

    private var monthSwitcher: some View {
        HStack {
            Button {
                monthOffset -= 1
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            Spacer()
            Text(selectedMonthStart.formatted(.dateTime.year().month()))
                .font(.headline)
            Spacer()
            Button {
                monthOffset += 1
            } label: {
                Image(systemName: "chevron.right")
                    .font(.headline)
                    .frame(width: 44, height: 44)
            }
            .disabled(monthOffset >= 0)
        }
    }

    private var selectedMonthStart: Date {
        let calendar = Calendar.current
        let base = Date.now.monthStart
        return calendar.date(byAdding: .month, value: monthOffset, to: base) ?? base
    }

    private var monthEntries: [LedgerEntry] {
        let calendar = Calendar.current
        return entries.filter {
            calendar.isDate($0.date, equalTo: selectedMonthStart, toGranularity: .month)
        }
    }

    private var monthExpenseTotal: Double {
        monthEntries.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    // MARK: - 分类占比

    private var expenseSlices: [CategorySlice] {
        var sums: [String: (total: Double, hex: String)] = [:]
        for entry in monthEntries where entry.type == .expense {
            let name = entry.category?.name ?? "未分类"
            let hex = entry.category?.colorHex ?? "#8E8E93"
            var current = sums[name] ?? (total: 0, hex: hex)
            current.total += entry.amount
            sums[name] = current
        }
        return sums
            .map { item in
                CategorySlice(name: item.key, colorHex: item.value.hex, total: item.value.total)
            }
            .sorted { $0.total > $1.total }
    }

    private var categorySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("支出构成")
                .font(.headline)

            if expenseSlices.isEmpty {
                Text("本月暂无支出记录")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 120)
            } else {
                Chart(expenseSlices) { slice in
                    SectorMark(
                        angle: .value("金额", slice.total),
                        innerRadius: .ratio(0.6),
                        angularInset: 1.5
                    )
                    .cornerRadius(4)
                    .foregroundStyle(by: .value("分类", slice.name))
                }
                .chartForegroundStyleScale(
                    domain: expenseSlices.map(\.name),
                    range: expenseSlices.map { Color(hex: $0.colorHex) }
                )
                .frame(height: 220)

                VStack(spacing: 10) {
                    ForEach(expenseSlices) { slice in
                        HStack(spacing: 8) {
                            Circle()
                                .fill(Color(hex: slice.colorHex))
                                .frame(width: 10, height: 10)
                            Text(slice.name)
                            Spacer()
                            Text(slice.total.currencyText)
                                .monospacedDigit()
                                .foregroundStyle(.secondary)
                            Text(shareText(slice.total))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .frame(width: 52, alignment: .trailing)
                        }
                    }
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func shareText(_ total: Double) -> String {
        guard monthExpenseTotal > 0 else { return "" }
        return String(format: "%.1f%%", total / monthExpenseTotal * 100)
    }

    // MARK: - 近 12 个月趋势

    private var monthlyTrend: [MonthlyTotal] {
        let calendar = Calendar.current
        let base = Date.now.monthStart
        return (-11...0).compactMap { offset -> MonthlyTotal? in
            guard let month = calendar.date(byAdding: .month, value: offset, to: base) else {
                return nil
            }
            let total = entries
                .filter { $0.type == .expense && calendar.isDate($0.date, equalTo: month, toGranularity: .month) }
                .reduce(0) { $0 + $1.amount }
            return MonthlyTotal(month: month, total: total)
        }
    }

    private var trendSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("近 12 个月支出")
                .font(.headline)

            Chart(monthlyTrend) { item in
                BarMark(
                    x: .value("月份", item.month, unit: .month),
                    y: .value("支出", item.total)
                )
                .foregroundStyle(Color.accentColor)
                .cornerRadius(4)
            }
            .chartXAxis {
                AxisMarks(values: .stride(by: .month)) { _ in
                    AxisGridLine()
                    AxisTick()
                    AxisValueLabel(format: .dateTime.month(.defaultDigits))
                }
            }
            .frame(height: 200)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }
}
