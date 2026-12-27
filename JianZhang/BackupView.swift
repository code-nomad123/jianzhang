import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Foundation

// MARK: - 备份数据结构

struct BackupFile: Codable {
    var version: Int
    var exportedAt: Date
    var books: [BookDTO]
    var accounts: [AccountDTO]
    var categories: [CategoryDTO]
    var entries: [EntryDTO]
    var budgets: [BudgetDTO]
    var goals: [GoalDTO]
    var savings: [SavingsDTO]
    var rules: [RuleDTO]
    var notes: [NoteDTO]
}

struct BookDTO: Codable {
    var name: String
    var icon: String
    var colorHex: String
    var sortOrder: Int
    var isDefault: Bool
}

struct AccountDTO: Codable {
    var name: String
    var initialBalance: Double
    var typeRaw: String
    var icon: String
    var colorHex: String
    var sortOrder: Int
}

struct CategoryDTO: Codable {
    var name: String
    var typeRaw: String
    var icon: String
    var colorHex: String
    var sortOrder: Int
    var isArchived: Bool
}

struct EntryDTO: Codable {
    var amount: Double
    var typeRaw: String
    var date: Date
    var note: String
    var categoryName: String?
    var accountName: String?
    var bookName: String?
    var excludeFromStats: Bool
    var transferGroupID: String?
    var transferFlow: Int
}

struct BudgetDTO: Codable {
    var monthKey: String
    var limitAmount: Double
    var categoryName: String?
    var bookName: String?
}

struct GoalDTO: Codable {
    var name: String
    var icon: String
    var colorHex: String
    var targetAmount: Double
    var deadline: Date?
    var isCompleted: Bool
    var sortOrder: Int
}

struct SavingsDTO: Codable {
    var amount: Double
    var directionRaw: String
    var date: Date
    var note: String
    var goalName: String?
    var accountName: String?
}

struct RuleDTO: Codable {
    var name: String
    var amount: Double
    var typeRaw: String
    var categoryName: String?
    var accountName: String?
    var bookName: String?
    var frequencyRaw: String
    var startDate: Date
    var endDate: Date?
    var isEnabled: Bool
    var note: String
}

struct NoteDTO: Codable {
    var kindRaw: String
    var text: String
    var mood: Int
    var isDone: Bool
    var date: Date
    var bookName: String?
}

struct BackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        if let regular = configuration.file.regularFileContents {
            data = regular
        } else {
            data = Data()
        }
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

// MARK: - 备份服务

enum BackupService {
    static let encoder: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        return encoder
    }()

    static let decoder: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()

    static func makeBackup(context: ModelContext) -> BackupFile {
        let books = (try? context.fetch(FetchDescriptor<Book>())) ?? []
        let accounts = (try? context.fetch(FetchDescriptor<Account>())) ?? []
        let categories = (try? context.fetch(FetchDescriptor<Category>())) ?? []
        let entries = (try? context.fetch(FetchDescriptor<LedgerEntry>(sortBy: [SortDescriptor(\.date)]))) ?? []
        let budgets = (try? context.fetch(FetchDescriptor<Budget>())) ?? []
        let goals = (try? context.fetch(FetchDescriptor<Goal>())) ?? []
        let savings = (try? context.fetch(FetchDescriptor<SavingsRecord>())) ?? []
        let rules = (try? context.fetch(FetchDescriptor<RecurringRule>())) ?? []
        let notes = (try? context.fetch(FetchDescriptor<NoteItem>())) ?? []

        return BackupFile(
            version: 2,
            exportedAt: Date(),
            books: books.map { BookDTO(name: $0.name, icon: $0.icon, colorHex: $0.colorHex, sortOrder: $0.sortOrder, isDefault: $0.isDefault) },
            accounts: accounts.map { AccountDTO(name: $0.name, initialBalance: $0.initialBalance, typeRaw: $0.typeRaw, icon: $0.icon, colorHex: $0.colorHex, sortOrder: $0.sortOrder) },
            categories: categories.map { CategoryDTO(name: $0.name, typeRaw: $0.typeRaw, icon: $0.icon, colorHex: $0.colorHex, sortOrder: $0.sortOrder, isArchived: $0.isArchived) },
            entries: entries.map {
                EntryDTO(
                    amount: $0.amount,
                    typeRaw: $0.typeRaw,
                    date: $0.date,
                    note: $0.note,
                    categoryName: $0.category?.name,
                    accountName: $0.account?.name,
                    bookName: $0.book?.name,
                    excludeFromStats: $0.excludeFromStats,
                    transferGroupID: $0.transferGroupID?.uuidString,
                    transferFlow: $0.transferFlow
                )
            },
            budgets: budgets.map { BudgetDTO(monthKey: $0.monthKey, limitAmount: $0.limitAmount, categoryName: $0.category?.name, bookName: $0.book?.name) },
            goals: goals.map { GoalDTO(name: $0.name, icon: $0.icon, colorHex: $0.colorHex, targetAmount: $0.targetAmount, deadline: $0.deadline, isCompleted: $0.isCompleted, sortOrder: $0.sortOrder) },
            savings: savings.map { SavingsDTO(amount: $0.amount, directionRaw: $0.directionRaw, date: $0.date, note: $0.note, goalName: $0.goal?.name, accountName: $0.account?.name) },
            rules: rules.map {
                RuleDTO(
                    name: $0.name,
                    amount: $0.amount,
                    typeRaw: $0.typeRaw,
                    categoryName: $0.category?.name,
                    accountName: $0.account?.name,
                    bookName: $0.book?.name,
                    frequencyRaw: $0.frequencyRaw,
                    startDate: $0.startDate,
                    endDate: $0.endDate,
                    isEnabled: $0.isEnabled,
                    note: $0.note
                )
            },
            notes: notes.map { NoteDTO(kindRaw: $0.kindRaw, text: $0.text, mood: $0.mood, isDone: $0.isDone, date: $0.date, bookName: $0.book?.name) }
        )
    }

    static func encode(_ backup: BackupFile) throws -> Data {
        try encoder.encode(backup)
    }

    static func decode(_ data: Data) throws -> BackupFile {
        try decoder.decode(BackupFile.self, from: data)
    }

    /// 合并导入：同名账本/账户/分类复用，流水/记录追加；预算同月同分类则更新
    @MainActor
    static func apply(_ backup: BackupFile, context: ModelContext) -> String {
        var bookMap: [String: Book] = [:]
        var existingBooks = (try? context.fetch(FetchDescriptor<Book>())) ?? []
        for book in existingBooks { bookMap[book.name] = book }
        for dto in backup.books {
            if bookMap[dto.name] == nil {
                let book = Book(name: dto.name, icon: dto.icon, colorHex: dto.colorHex, sortOrder: dto.sortOrder, isDefault: dto.isDefault)
                context.insert(book)
                bookMap[dto.name] = book
            } else if dto.isDefault, let book = bookMap[dto.name] {
                book.isDefault = true
            }
        }
        if bookMap.values.filter({ $0.isDefault }).isEmpty {
            let fallback = bookMap.values.sorted { $0.sortOrder < $1.sortOrder }.first
            fallback?.isDefault = true
        }
        let defaultBook = bookMap.values.first(where: { $0.isDefault }) ?? bookMap.values.first

        var accountMap: [String: Account] = [:]
        for account in (try? context.fetch(FetchDescriptor<Account>())) ?? [] { accountMap[account.name] = account }
        for dto in backup.accounts where accountMap[dto.name] == nil {
            let account = Account(
                name: dto.name,
                initialBalance: dto.initialBalance,
                type: AccountType(rawValue: dto.typeRaw) ?? .other,
                icon: dto.icon,
                colorHex: dto.colorHex,
                sortOrder: dto.sortOrder
            )
            context.insert(account)
            accountMap[dto.name] = account
        }

        var categoryMap: [String: Category] = [:]
        for category in (try? context.fetch(FetchDescriptor<Category>())) ?? [] {
            categoryMap["\(category.typeRaw)|\(category.name)"] = category
        }
        for dto in backup.categories {
            let key = "\(dto.typeRaw)|\(dto.name)"
            if categoryMap[key] == nil {
                let category = Category(
                    name: dto.name,
                    type: TransactionType(rawValue: dto.typeRaw) ?? .expense,
                    icon: dto.icon,
                    colorHex: dto.colorHex,
                    sortOrder: dto.sortOrder,
                    isArchived: dto.isArchived
                )
                context.insert(category)
                categoryMap[key] = category
            }
        }

        var entryCount = 0
        for dto in backup.entries {
            let entry = LedgerEntry(
                amount: dto.amount,
                date: dto.date,
                note: dto.note,
                category: dto.categoryName.flatMap { name in
                    let isIncome = dto.typeRaw == TransactionType.income.rawValue
                    return categoryMap["\(isIncome ? TransactionType.income.rawValue : TransactionType.expense.rawValue)|\(name)"]
                },
                account: dto.accountName.flatMap { accountMap[$0] },
                book: dto.bookName.flatMap { bookMap[$0] } ?? defaultBook,
                excludeFromStats: dto.excludeFromStats,
                transferGroupID: dto.transferGroupID.flatMap { UUID(uuidString: $0) },
                transferFlow: dto.transferFlow,
                rawKind: RecordKind(rawValue: dto.typeRaw)
            )
            context.insert(entry)
            entryCount += 1
        }

        let existingBudgets = (try? context.fetch(FetchDescriptor<Budget>())) ?? []
        for dto in backup.budgets {
            let book = dto.bookName.flatMap { bookMap[$0] } ?? defaultBook
            let category = dto.categoryName.flatMap { name in
                categoryMap["\(TransactionType.expense.rawValue)|\(name)"]
            }
            let matched = existingBudgets.first { budget in
                guard budget.monthKey == dto.monthKey else { return false }
                let sameBook = budget.book?.persistentModelID == book?.persistentModelID
                let sameCategory = budget.category?.persistentModelID == category?.persistentModelID
                return sameBook && sameCategory
            }
            if let matched {
                matched.limitAmount = dto.limitAmount
            } else {
                context.insert(Budget(monthKey: dto.monthKey, limitAmount: dto.limitAmount, category: category, book: book))
            }
        }

        var goalMap: [String: Goal] = [:]
        for goal in (try? context.fetch(FetchDescriptor<Goal>())) ?? [] { goalMap[goal.name] = goal }
        for dto in backup.goals where goalMap[dto.name] == nil {
            let goal = Goal(
                name: dto.name,
                icon: dto.icon,
                colorHex: dto.colorHex,
                targetAmount: dto.targetAmount,
                deadline: dto.deadline,
                sortOrder: dto.sortOrder
            )
            goal.isCompleted = dto.isCompleted
            context.insert(goal)
            goalMap[dto.name] = goal
        }
        for dto in backup.savings {
            let record = SavingsRecord(
                amount: dto.amount,
                direction: SavingsDirection(rawValue: dto.directionRaw) ?? .deposit,
                date: dto.date,
                note: dto.note,
                goal: dto.goalName.flatMap { goalMap[$0] },
                account: dto.accountName.flatMap { accountMap[$0] }
            )
            context.insert(record)
        }

        for dto in backup.rules {
            let rule = RecurringRule(
                name: dto.name,
                amount: dto.amount,
                type: TransactionType(rawValue: dto.typeRaw) ?? .expense,
                category: dto.categoryName.flatMap { name in
                    let isIncome = dto.typeRaw == TransactionType.income.rawValue
                    return categoryMap["\(isIncome ? TransactionType.income.rawValue : TransactionType.expense.rawValue)|\(name)"]
                },
                account: dto.accountName.flatMap { accountMap[$0] },
                book: dto.bookName.flatMap { bookMap[$0] } ?? defaultBook,
                frequency: RecurringFrequency(rawValue: dto.frequencyRaw) ?? .monthly,
                startDate: dto.startDate,
                endDate: dto.endDate,
                isEnabled: dto.isEnabled,
                note: dto.note
            )
            context.insert(rule)
        }

        for dto in backup.notes {
            let note = NoteItem(
                kind: NoteKind(rawValue: dto.kindRaw) ?? .diary,
                text: dto.text,
                mood: dto.mood,
                date: dto.date,
                book: dto.bookName.flatMap { bookMap[$0] } ?? defaultBook
            )
            note.isDone = dto.isDone
            context.insert(note)
        }

        try? context.save()
        _ = existingBooks
        return "已导入 \(entryCount) 笔流水、\(backup.goals.count) 个目标、\(backup.rules.count) 条固定收支、\(backup.notes.count) 条手账"
    }
}

// MARK: - 备份页面

struct BackupView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query private var entries: [LedgerEntry]
    @Query private var goals: [Goal]
    @Query private var rules: [RecurringRule]
    @Query private var notes: [NoteItem]

    @State private var showExporter = false
    @State private var showImporter = false
    @State private var message: String? = nil
    @State private var errorMessage: String? = nil
    @State private var document = BackupDocument()
    @State private var exportDate = Date()

    private var exportName: String {
        "猪猪简账备份-" + exportDate.formatted(.dateTime.year().month().day().hour().minute())
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                infoCard

                Button {
                    prepareExport()
                } label: {
                    Label("导出 JSON 备份文件", systemImage: "square.and.arrow.up")
                        .font(.k(15, .bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    errorMessage = nil
                    showImporter = true
                } label: {
                    Label("从 JSON 备份恢复 / 合并", systemImage: "square.and.arrow.down")
                        .font(.k(15, .bold))
                        .foregroundStyle(KTheme.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KTheme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                if let message {
                    Text(message)
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.green)
                }
                if let errorMessage {
                    Text(errorMessage)
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.red)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("备份与恢复")
        .navigationBarTitleDisplayMode(.inline)
        .fileExporter(
            isPresented: $showExporter,
            document: document,
            contentType: .json,
            defaultFilename: exportName
        ) { result in
            switch result {
            case .success:
                appState.showToast("备份已导出")
            case .failure(let error):
                errorMessage = "导出失败：\(error.localizedDescription)"
            }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleImport(result)
        }
    }

    private var infoCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("JSON 备份包含全部数据")
                .font(.k(15, .bold))
                .foregroundStyle(KTheme.textPrimary)
            Text("账本、账户、分类、流水、预算、攒钱目标与记录、固定收支、还可以记都会写进一个 JSON 文件，存到“文件”App 或网盘，换机、覆盖安装前建议先导出一份。")
                .font(.k(12))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("当前数据：\(entries.count) 笔流水 · \(goals.count) 个目标 · \(rules.count) 条固定收支 · \(notes.count) 条手账")
                .font(.k(11, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            Text("恢复为合并导入：同名账本/账户/分类会复用，其余数据追加，不会清空现有数据（重复导入同一份备份会产生重复流水）。")
                .font(.k(11))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .kCard(padding: 16, radius: 22)
    }

    private func prepareExport() {
        errorMessage = nil
        do {
            let backup = BackupService.makeBackup(context: modelContext)
            let data = try BackupService.encode(backup)
            exportDate = Date()
            document = BackupDocument(data: data)
            showExporter = true
        } catch {
            errorMessage = "生成备份失败：\(error.localizedDescription)"
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        message = nil
        errorMessage = nil
        switch result {
        case .failure(let error):
            errorMessage = "读取失败：\(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                let backup = try BackupService.decode(data)
                let summary = BackupService.apply(backup, context: modelContext)
                message = summary
                appState.showToast("备份已导入")
            } catch {
                errorMessage = "备份文件解析失败：\(error.localizedDescription)"
            }
        }
    }
}
