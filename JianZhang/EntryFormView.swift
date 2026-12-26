import SwiftUI
import SwiftData

struct EntryFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Account.createdAt) private var accounts: [Account]

    private let entry: LedgerEntry?

    @State private var type: TransactionType
    @State private var amountText: String
    @State private var selectedCategory: Category?
    @State private var selectedAccount: Account?
    @State private var date: Date
    @State private var note: String

    init(entry: LedgerEntry? = nil) {
        self.entry = entry
        _type = State(initialValue: entry?.type ?? .expense)
        _amountText = State(initialValue: entry.map { String(format: "%.2f", $0.amount) } ?? "")
        _selectedCategory = State(initialValue: entry?.category)
        _selectedAccount = State(initialValue: entry?.account)
        _date = State(initialValue: entry?.date ?? Date.now)
        _note = State(initialValue: entry?.note ?? "")
    }

    private var isEditing: Bool { entry != nil }

    private var amount: Double { Double(amountText) ?? 0 }

    private var typeCategories: [Category] {
        categories.filter { $0.type == type }
    }

    var body: some View {
        Form {
            Section {
                Picker("类型", selection: $type) {
                    ForEach(TransactionType.allCases, id: \.self) { item in
                        Text(item.rawValue).tag(item)
                    }
                }
                .pickerStyle(.segmented)

                TextField("金额", text: $amountText)
                    .keyboardType(.decimalPad)
                    .font(.title2)
            }

            Section {
                Picker("分类", selection: $selectedCategory) {
                    ForEach(typeCategories) { category in
                        Text("\(category.icon) \(category.name)").tag(Optional(category))
                    }
                }
                Picker("账户", selection: $selectedAccount) {
                    ForEach(accounts) { account in
                        Text(account.name).tag(Optional(account))
                    }
                }
                DatePicker("日期", selection: $date, displayedComponents: .date)
                TextField("备注（可选）", text: $note)
            }
        }
        .navigationTitle(isEditing ? "编辑流水" : "记一笔")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if !isEditing {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(amount <= 0 || selectedCategory == nil)
            }
        }
        .onAppear {
            seedIfNeeded(context: modelContext)
            prepareDefaults()
        }
        .onChange(of: type) { _, _ in
            selectedCategory = typeCategories.first
        }
    }

    private func prepareDefaults() {
        if selectedCategory == nil || selectedCategory?.type != type {
            selectedCategory = typeCategories.first
        }
        if selectedAccount == nil {
            selectedAccount = accounts.first
        }
    }

    private func save() {
        guard amount > 0, let category = selectedCategory else { return }
        let cleanNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let entry {
            entry.typeRaw = type.rawValue
            entry.amount = amount
            entry.date = date
            entry.note = cleanNote
            entry.category = category
            entry.account = selectedAccount
        } else {
            modelContext.insert(
                LedgerEntry(
                    amount: amount,
                    type: type,
                    date: date,
                    note: cleanNote,
                    category: category,
                    account: selectedAccount
                )
            )
        }

        try? modelContext.save()
        dismiss()
    }
}
