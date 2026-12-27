import Foundation
import SwiftData

enum TransactionType: String, CaseIterable {
    case expense = "支出"
    case income = "收入"
}

enum RecordKind: String, CaseIterable {
    case expense = "支出"
    case income = "收入"
    case transfer = "转账"
}

@Model
final class Book {
    var uid: UUID = UUID()
    var name: String
    var icon: String
    var colorHex: String
    var sortOrder: Int
    var isDefault: Bool
    var createdAt: Date

    @Relationship(deleteRule: .nullify, inverse: \LedgerEntry.book)
    var entries: [LedgerEntry] = []

    init(
        name: String,
        icon: String = "🍀",
        colorHex: String = "#2F7BFF",
        sortOrder: Int = 0,
        isDefault: Bool = false,
        createdAt: Date = .now
    ) {
        self.uid = UUID()
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.isDefault = isDefault
        self.createdAt = createdAt
    }
}

@Model
final class Account {
    var name: String
    var initialBalance: Double
    var createdAt: Date

    init(name: String, initialBalance: Double = 0, createdAt: Date = .now) {
        self.name = name
        self.initialBalance = initialBalance
        self.createdAt = createdAt
    }
}

@Model
final class Category {
    var name: String
    var typeRaw: String
    var icon: String
    var colorHex: String
    var sortOrder: Int
    var isArchived: Bool = false

    var type: TransactionType {
        TransactionType(rawValue: typeRaw) ?? .expense
    }

    init(name: String, type: TransactionType, icon: String, colorHex: String, sortOrder: Int = 0, isArchived: Bool = false) {
        self.name = name
        self.typeRaw = type.rawValue
        self.icon = icon
        self.colorHex = colorHex
        self.sortOrder = sortOrder
        self.isArchived = isArchived
    }
}

@Model
final class LedgerEntry {
    var amount: Double
    var typeRaw: String
    var date: Date
    var note: String
    var category: Category?
    var account: Account?
    var createdAt: Date
    var book: Book?
    var excludeFromStats: Bool = false
    var transferGroupID: UUID?
    var transferFlow: Int = 0

    var type: TransactionType {
        TransactionType(rawValue: typeRaw) ?? .expense
    }

    var kind: RecordKind {
        if typeRaw == RecordKind.transfer.rawValue || transferGroupID != nil {
            return .transfer
        }
        return RecordKind(rawValue: typeRaw) ?? .expense
    }

    var counted: Bool {
        !excludeFromStats && (kind == .expense || kind == .income)
    }

    init(
        amount: Double,
        type: TransactionType = .expense,
        date: Date = .now,
        note: String = "",
        category: Category? = nil,
        account: Account? = nil,
        book: Book? = nil,
        excludeFromStats: Bool = false,
        transferGroupID: UUID? = nil,
        transferFlow: Int = 0,
        rawKind: RecordKind? = nil
    ) {
        self.amount = amount
        self.typeRaw = rawKind?.rawValue ?? type.rawValue
        self.date = date
        self.note = note
        self.category = category
        self.account = account
        self.createdAt = .now
        self.book = book
        self.excludeFromStats = excludeFromStats
        self.transferGroupID = transferGroupID
        self.transferFlow = transferFlow
    }
}

@Model
final class Budget {
    var monthKey: String
    var limitAmount: Double
    var category: Category?
    var book: Book?

    init(monthKey: String, limitAmount: Double, category: Category? = nil, book: Book? = nil) {
        self.monthKey = monthKey
        self.limitAmount = limitAmount
        self.category = category
        self.book = book
    }
}

@MainActor
func seedIfNeeded(context: ModelContext) {
    // 1. 默认账本
    var books = (try? context.fetch(FetchDescriptor<Book>())) ?? []
    if books.isEmpty {
        let book = Book(name: "总账本", icon: "🍀", colorHex: "#2F7BFF", sortOrder: 0, isDefault: true)
        context.insert(book)
        books = [book]
    }
    if books.filter({ $0.isDefault }).isEmpty, let first = books.first {
        first.isDefault = true
    }
    guard let defaultBook = books.first(where: { $0.isDefault }) ?? books.first else {
        try? context.save()
        return
    }

    // 2. 旧数据归入默认账本
    if let entries = try? context.fetch(FetchDescriptor<LedgerEntry>()) {
        var changed = false
        for entry in entries where entry.book == nil {
            entry.book = defaultBook
            changed = true
        }
        if changed { try? context.save() }
    }
    if let budgets = try? context.fetch(FetchDescriptor<Budget>()) {
        var changed = false
        for budget in budgets where budget.book == nil {
            budget.book = defaultBook
            changed = true
        }
        if changed { try? context.save() }
    }

    // 3. 默认账户
    if ((try? context.fetchCount(FetchDescriptor<Account>())) ?? 0) == 0 {
        for name in ["现金", "微信", "支付宝", "银行卡"] {
            context.insert(Account(name: name))
        }
    }

    // 4. 默认分类
    if ((try? context.fetchCount(FetchDescriptor<Category>())) ?? 0) == 0 {
        let expense: [(String, String, String)] = [
            ("餐饮", "🍜", "#FF9F0A"),
            ("交通", "🚌", "#2F7BFF"),
            ("购物", "🛍️", "#FF5C9A"),
            ("日用", "🧻", "#34C759"),
            ("住房", "🏠", "#8A90A0"),
            ("娱乐", "🎮", "#7C6BFF"),
            ("医疗", "💊", "#FF453A"),
            ("学习", "📚", "#5B5BD6"),
            ("通讯", "📱", "#5AC8FA"),
            ("其他", "📦", "#C7C7CC")
        ]
        for (index, item) in expense.enumerated() {
            context.insert(Category(name: item.0, type: .expense, icon: item.1, colorHex: item.2, sortOrder: index))
        }

        let income: [(String, String, String)] = [
            ("工资", "💰", "#34C759"),
            ("奖金", "🎁", "#FF9F0A"),
            ("理财", "📈", "#2F7BFF"),
            ("其他收入", "➕", "#8A90A0")
        ]
        for (index, item) in income.enumerated() {
            context.insert(Category(name: item.0, type: .income, icon: item.1, colorHex: item.2, sortOrder: 100 + index))
        }
    }

    try? context.save()
}
