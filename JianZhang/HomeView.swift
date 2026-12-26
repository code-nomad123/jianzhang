import SwiftUI
import SwiftData

struct DayGroup: Identifiable {
    let day: Date
    let entries: [LedgerEntry]
    var id: Date { day }

    var expenseTotal: Double {
        entries.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }
}

struct HomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @State private var searchText = ""
    @State private var showAddSheet = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    monthSummaryCard
                        .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }

                if groupedDays.isEmpty {
                    Section {
                        Text("还没有流水，点右上角 + 记第一笔")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 24)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                }

                ForEach(groupedDays) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            NavigationLink {
                                EntryFormView(entry: entry)
                            } label: {
                                EntryRow(entry: entry)
                            }
                        }
                        .onDelete { offsets in
                            for index in offsets {
                                modelContext.delete(group.entries[index])
                            }
                            try? modelContext.save()
                        }
                    } header: {
                        HStack {
                            Text(group.day.dayTitle)
                            Spacer()
                            if group.expenseTotal > 0 {
                                Text("支出 \(group.expenseTotal.currencyText)")
                            }
                        }
                    }
                }
            }
            .navigationTitle("简账")
            .searchable(text: $searchText, prompt: "搜索备注或分类")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showAddSheet) {
                NavigationStack {
                    EntryFormView()
                }
            }
            .onAppear {
                seedIfNeeded(context: modelContext)
            }
        }
    }

    // MARK: - 本月概览

    private var monthSummaryCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(Date.now.formatted(.dateTime.year().month()))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            HStack(alignment: .top) {
                summaryItem(title: "支出", value: monthExpense)
                Spacer(minLength: 8)
                summaryItem(title: "收入", value: monthIncome)
                Spacer(minLength: 8)
                summaryItem(title: "结余", value: monthIncome - monthExpense)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))
    }

    private func summaryItem(title: String, value: Double) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(.secondary)
            Text(value.currencyText)
                .font(.headline)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }

    private var monthEntries: [LedgerEntry] {
        let calendar = Calendar.current
        let nowComps = calendar.dateComponents([.year, .month], from: Date.now)
        return entries.filter {
            calendar.dateComponents([.year, .month], from: $0.date) == nowComps
        }
    }

    private var monthExpense: Double {
        monthEntries.filter { $0.type == .expense }.reduce(0) { $0 + $1.amount }
    }

    private var monthIncome: Double {
        monthEntries.filter { $0.type == .income }.reduce(0) { $0 + $1.amount }
    }

    // MARK: - 分组与搜索

    private var filteredEntries: [LedgerEntry] {
        let keyword = searchText.trimmingCharacters(in: .whitespaces)
        guard !keyword.isEmpty else { return entries }
        return entries.filter { entry in
            entry.note.localizedCaseInsensitiveContains(keyword)
                || (entry.category?.name.localizedCaseInsensitiveContains(keyword) ?? false)
        }
    }

    private var groupedDays: [DayGroup] {
        let calendar = Calendar.current
        let groups = Dictionary(grouping: filteredEntries) { calendar.startOfDay(for: $0.date) }
        return groups.keys.sorted(by: >).map { day in
            DayGroup(day: day, entries: (groups[day] ?? []).sorted { $0.date > $1.date })
        }
    }
}

struct EntryRow: View {
    let entry: LedgerEntry

    var body: some View {
        HStack(spacing: 12) {
            Text(entry.category?.icon ?? "💰")
                .font(.title3)
                .frame(width: 36, height: 36)
                .background(
                    Circle().fill(Color(hex: entry.category?.colorHex ?? "#8E8E93").opacity(0.15))
                )

            VStack(alignment: .leading, spacing: 2) {
                Text(entry.category?.name ?? "未分类")
                if !entry.note.isEmpty {
                    Text(entry.note)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text((entry.type == .expense ? "-" : "+") + entry.amount.currencyText)
                    .monospacedDigit()
                    .foregroundStyle(entry.type == .expense ? Color.primary : Color.green)
                if let account = entry.account {
                    Text(account.name)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
