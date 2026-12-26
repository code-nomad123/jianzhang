import SwiftUI
import SwiftData

struct BudgetView: View {
    @Query private var budgets: [Budget]
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var showEditor = false

    private var monthKey: String { Date.now.monthKey }

    private var expenseCategories: [Category] {
        categories.filter { $0.type == .expense }
    }

    private var monthExpenses: [LedgerEntry] {
        let calendar = Calendar.current
        return entries.filter {
            $0.type == .expense && calendar.isDate($0.date, equalTo: Date.now, toGranularity: .month)
        }
    }

    private var spentTotal: Double {
        monthExpenses.reduce(0) { $0 + $1.amount }
    }

    private var totalBudget: Budget? {
        budgets.first { $0.monthKey == monthKey && $0.category == nil }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("本月预算") {
                    totalBudgetRow
                }
                Section("分类预算") {
                    ForEach(expenseCategories) { category in
                        Button {
                            showEditor = true
                        } label: {
                            categoryBudgetRow(category)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("预算")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { showEditor = true }
                }
            }
            .sheet(isPresented: $showEditor) {
                BudgetEditorView(monthKey: monthKey)
            }
        }
    }

    @ViewBuilder
    private var totalBudgetRow: some View {
        if let budget = totalBudget, budget.limitAmount > 0 {
            let limit = budget.limitAmount
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("总预算")
                    Spacer()
                    Text("已用 \(spentTotal.currencyText) / \(limit.currencyText)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                ProgressView(value: min(spentTotal / limit, 1))
                    .tint(spentTotal > limit ? Color.red : Color.accentColor)
                Text(spentTotal > limit
                     ? "已超支 \((spentTotal - limit).currencyText)"
                     : "剩余 \((limit - spentTotal).currencyText)")
                    .font(.footnote)
                    .foregroundStyle(spentTotal > limit ? Color.red : Color.secondary)
            }
            .padding(.vertical, 4)
        } else {
            Button {
                showEditor = true
            } label: {
                HStack {
                    Text("设置本月总预算")
                    Spacer()
                    Image(systemName: "chevron.right")
                        .foregroundStyle(.secondary)
                }
            }
            .buttonStyle(.plain)
            .foregroundStyle(.primary)
        }
    }

    private func budget(for category: Category) -> Budget? {
        budgets.first { $0.monthKey == monthKey && $0.category === category }
    }

    private func spentTotal(for category: Category) -> Double {
        monthExpenses
            .filter { $0.category === category }
            .reduce(0) { $0 + $1.amount }
    }

    private func categoryBudgetRow(_ category: Category) -> some View {
        let limit = budget(for: category)?.limitAmount ?? 0
        let spent = spentTotal(for: category)
        return HStack(spacing: 12) {
            Text(category.icon)
                .font(.title3)
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color(hex: category.colorHex).opacity(0.15)))

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text(category.name)
                    Spacer()
                    if limit > 0 {
                        Text("\(spent.currencyText) / \(limit.currencyText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else {
                        Text("未设预算")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                if limit > 0 {
                    ProgressView(value: min(spent / limit, 1))
                        .tint(spent > limit ? Color.red : Color(hex: category.colorHex))
                }
            }
        }
    }
}

struct BudgetEditorView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var budgets: [Budget]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    let monthKey: String

    @State private var totalText = ""
    @State private var categoryTexts: [PersistentIdentifier: String] = [:]
    @State private var loaded = false

    private var expenseCategories: [Category] {
        categories.filter { $0.type == .expense }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack {
                        Text("本月总预算")
                        TextField("留空表示不设", text: $totalText)
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                    }
                }
                Section("分类预算") {
                    ForEach(expenseCategories) { category in
                        HStack {
                            Text("\(category.icon) \(category.name)")
                            Spacer()
                            TextField("留空", text: binding(for: category))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 100)
                        }
                    }
                }
            }
            .navigationTitle("设置预算")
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
        let total = budgets.first { $0.monthKey == monthKey && $0.category == nil }?.limitAmount
        totalText = formatInput(total)
        for category in expenseCategories {
            let limit = budgets.first { $0.monthKey == monthKey && $0.category === category }?.limitAmount
            categoryTexts[category.persistentModelID] = formatInput(limit)
        }
    }

    private func formatInput(_ value: Double?) -> String {
        guard let value, value > 0 else { return "" }
        return String(format: "%.2f", value)
    }

    private func save() {
        upsert(category: nil, text: totalText)
        for category in expenseCategories {
            upsert(category: category, text: categoryTexts[category.persistentModelID] ?? "")
        }
        try? modelContext.save()
        dismiss()
    }

    private func upsert(category: Category?, text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespaces)
        let amount = Double(trimmed) ?? 0
        let existing = budgets.first { budget in
            budget.monthKey == monthKey
                && (category == nil ? budget.category == nil : budget.category === category)
        }
        if amount > 0 {
            if let existing {
                existing.limitAmount = amount
            } else {
                modelContext.insert(Budget(monthKey: monthKey, limitAmount: amount, category: category))
            }
        } else if let existing {
            modelContext.delete(existing)
        }
    }
}
