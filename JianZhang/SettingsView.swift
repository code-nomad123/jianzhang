import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    var isSheet = false

    var body: some View {
        NavigationStack {
            List {
                Section("数据") {
                    NavigationLink {
                        CategoryListView()
                    } label: {
                        Label("分类管理", systemImage: "tag")
                    }
                    NavigationLink {
                        AccountListView()
                    } label: {
                        Label("账户管理", systemImage: "creditcard")
                    }
                    NavigationLink {
                        ExportView()
                    } label: {
                        Label("导出数据", systemImage: "square.and.arrow.up")
                    }
                }
                Section("关于") {
                    LabeledContent("版本", value: "1.0")
                    Text("所有数据只保存在本机，不联网。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .navigationTitle("设置")
            .toolbar {
                if isSheet {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("关闭") { dismiss() }
                    }
                }
            }
        }
    }
}

// MARK: - 导出 CSV

struct CSVDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.commaSeparatedText] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        text = ""
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}

struct ExportView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @State private var showExporter = false

    private var csvText: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        var lines = ["日期,类型,分类,账户,金额,备注"]
        for entry in entries {
            let fields = [
                formatter.string(from: entry.date),
                entry.kind.rawValue,
                entry.category?.name ?? "未分类",
                entry.account?.name ?? "",
                String(format: "%.2f", entry.amount),
                entry.note
            ]
            let escaped = fields.map { field in
                "\"\(field.replacingOccurrences(of: "\"", with: "\"\""))\""
            }
            lines.append(escaped.joined(separator: ","))
        }
        return "\u{FEFF}" + lines.joined(separator: "\n")
    }

    var body: some View {
        List {
            Section {
                Text("共 \(entries.count) 笔流水")
                    .foregroundStyle(.secondary)
            }
            Section {
                Button {
                    showExporter = true
                } label: {
                    Label("导出 CSV 文件", systemImage: "square.and.arrow.up")
                }
            } footer: {
                Text("导出文件可存入“文件”App，方便备份与在表格软件中打开。")
            }
        }
        .navigationTitle("导出数据")
        .fileExporter(
            isPresented: $showExporter,
            document: CSVDocument(text: csvText),
            contentType: .commaSeparatedText,
            defaultFilename: "猪猪简账流水"
        ) { _ in }
    }
}

// MARK: - 分类管理

struct CategoryListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var showAdd = false

    private var expenseCategories: [Category] {
        categories.filter { $0.type == .expense }
    }

    private var incomeCategories: [Category] {
        categories.filter { $0.type == .income }
    }

    var body: some View {
        List {
            Section("支出") {
                ForEach(expenseCategories) { category in
                    row(category)
                }
                .onDelete { offsets in
                    delete(expenseCategories, at: offsets)
                }
            }
            Section("收入") {
                ForEach(incomeCategories) { category in
                    row(category)
                }
                .onDelete { offsets in
                    delete(incomeCategories, at: offsets)
                }
            }
        }
        .navigationTitle("分类管理")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddCategoryView()
        }
    }

    private func row(_ category: Category) -> some View {
        HStack {
            Text(category.icon)
            Text(category.name)
                .foregroundStyle(category.isArchived ? KTheme.textSecondary : KTheme.textPrimary)
            if category.isArchived {
                Text("已归档")
                    .font(.k(10, .bold))
                    .foregroundStyle(KTheme.textSecondary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(KTheme.chipBg, in: Capsule())
            }
            Spacer()
            Circle()
                .fill(Color(hex: category.colorHex))
                .frame(width: 12, height: 12)
            Button {
                category.isArchived.toggle()
                try? modelContext.save()
            } label: {
                Image(systemName: category.isArchived ? "arrow.uturn.backward.circle" : "archivebox")
                    .foregroundStyle(KTheme.textSecondary)
            }
            .buttonStyle(.plain)
        }
    }

    private func delete(_ list: [Category], at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(list[index])
        }
        try? modelContext.save()
    }
}

struct AddCategoryView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var categories: [Category]

    @State private var name = ""
    @State private var type: TransactionType = .expense
    @State private var icon = "🍚"
    @State private var colorHex = "#FF9500"

    private let icons = ["🍚", "☕️", "🚌", "🚗", "🛒", "🧻", "🏠", "🎮", "💊", "📚", "📱", "👕", "🎁", "💰", "💳", "📈", "✈️", "🐱", "🎬", "📦"]
    private let colors = ["#FF9500", "#FF3B30", "#34C759", "#007AFF", "#5856D6", "#AF52DE", "#FF2D55", "#FFCC00", "#8E8E93", "#5AC8FA"]
    private let columns = Array(repeating: GridItem(.flexible()), count: 6)

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("名称", text: $name)
                    Picker("类型", selection: $type) {
                        ForEach(TransactionType.allCases, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                }
                Section("图标") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(icons, id: \.self) { item in
                            Button {
                                icon = item
                            } label: {
                                Text(item)
                                    .font(.title2)
                                    .frame(width: 40, height: 40)
                                    .background(
                                        Circle().fill(icon == item ? Color.accentColor.opacity(0.2) : Color.clear)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Section("颜色") {
                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(colors, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 30, height: 30)
                                    .overlay(
                                        Circle().stroke(Color.primary, lineWidth: colorHex == hex ? 2 : 0)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .navigationTitle("新建分类")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let order = (categories.map(\.sortOrder).max() ?? 0) + 1
        modelContext.insert(Category(name: trimmed, type: type, icon: icon, colorHex: colorHex, sortOrder: order))
        try? modelContext.save()
        dismiss()
    }
}

// MARK: - 账户管理

struct AccountListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Account.createdAt) private var accounts: [Account]
    @State private var showAdd = false

    var body: some View {
        List {
            ForEach(accounts) { account in
                HStack {
                    Text(account.name)
                    Spacer()
                    Text(account.initialBalance.currencyText)
                        .foregroundStyle(.secondary)
                }
            }
            .onDelete { offsets in
                for index in offsets {
                    modelContext.delete(accounts[index])
                }
                try? modelContext.save()
            }
        }
        .navigationTitle("账户管理")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showAdd = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAdd) {
            AddAccountView()
        }
    }
}

struct AddAccountView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var balanceText = ""

    private var balance: Double { Double(balanceText) ?? 0 }

    var body: some View {
        NavigationStack {
            Form {
                TextField("名称", text: $name)
                TextField("初始余额（可选）", text: $balanceText)
                    .keyboardType(.decimalPad)
            }
            .navigationTitle("新建账户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmed.isEmpty else { return }
                        modelContext.insert(Account(name: trimmed, initialBalance: balance))
                        try? modelContext.save()
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
