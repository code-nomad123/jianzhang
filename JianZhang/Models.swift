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

enum AccountType: String, CaseIterable {
    case cash = "现金"
    case digital = "电子钱包"
    case debit = "储蓄卡"
    case credit = "信用卡"
    case investment = "投资"
    case other = "其他"

    var defaultIcon: String {
        switch self {
        case .cash: return "💵"
        case .digital: return "📱"
        case .debit: return "💳"
        case .credit: return "💳"
        case .investment: return "📈"
        case .other: return "📦"
        }
    }

    var iconOptions: [String] {
        switch self {
        case .cash: return ["💵", "💰", "🪙"]
        case .digital: return ["📱", "💬", "🔵", "🟢"]
        case .debit: return ["💳", "🏦", "🏧"]
        case .credit: return ["💳", "🏦", "🧾"]
        case .investment: return ["📈", "📊", "🪙", "📉"]
        case .other: return ["📦", "🎁", "🔖"]
        }
    }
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
    var typeRaw: String = AccountType.cash.rawValue
    var icon: String = "💵"
    var colorHex: String = "#2F7BFF"
    var sortOrder: Int = 0

    var type: AccountType {
        AccountType(rawValue: typeRaw) ?? .other
    }

    init(
        name: String,
        initialBalance: Double = 0,
        createdAt: Date = .now,
        type: AccountType = .cash,
        icon: String? = nil,
        colorHex: String = "#2F7BFF",
        sortOrder: Int = 0
    ) {
        self.name = name
        self.initialBalance = initialBalance
        self.createdAt = createdAt
        self.typeRaw = type.rawValue
        self.icon = icon ?? type.defaultIcon
        self.colorHex = colorHex
        self.sortOrder = sortOrder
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

// MARK: - 攒钱目标

@Model
final class Goal {
    var uid: UUID = UUID()
    var name: String
    var icon: String
    var colorHex: String
    var targetAmount: Double
    var deadline: Date?
    var isCompleted: Bool = false
    var sortOrder: Int = 0
    var createdAt: Date

    @Relationship(deleteRule: .cascade, inverse: \SavingsRecord.goal)
    var records: [SavingsRecord] = []

    init(
        name: String,
        icon: String = "🎯",
        colorHex: String = "#2F7BFF",
        targetAmount: Double,
        deadline: Date? = nil,
        sortOrder: Int = 0,
        createdAt: Date = .now
    ) {
        self.uid = UUID()
        self.name = name
        self.icon = icon
        self.colorHex = colorHex
        self.targetAmount = targetAmount
        self.deadline = deadline
        self.sortOrder = sortOrder
        self.createdAt = createdAt
    }

    var savedAmount: Double {
        records.reduce(0) { $0 + ($1.direction == .deposit ? $1.amount : -$1.amount) }
    }

    var progress: Double {
        targetAmount > 0 ? min(max(savedAmount / targetAmount, 0), 1) : 0
    }
}

enum SavingsDirection: String, CaseIterable {
    case deposit = "存入"
    case withdraw = "取出"
}

@Model
final class SavingsRecord {
    var amount: Double
    var directionRaw: String
    var date: Date
    var note: String
    var goal: Goal?
    var account: Account?
    var createdAt: Date

    var direction: SavingsDirection {
        SavingsDirection(rawValue: directionRaw) ?? .deposit
    }

    init(
        amount: Double,
        direction: SavingsDirection = .deposit,
        date: Date = .now,
        note: String = "",
        goal: Goal? = nil,
        account: Account? = nil
    ) {
        self.amount = amount
        self.directionRaw = direction.rawValue
        self.date = date
        self.note = note
        self.goal = goal
        self.account = account
        self.createdAt = .now
    }
}

// MARK: - 固定支出

enum RecurringFrequency: String, CaseIterable {
    case daily = "每天"
    case weekly = "每周"
    case monthly = "每月"
    case yearly = "每年"

    var calendarComponent: Calendar.Component {
        switch self {
        case .daily: return .day
        case .weekly: return .weekOfYear
        case .monthly: return .month
        case .yearly: return .year
        }
    }

    /// 每月折算次数，用于估算月度合计
    var monthlyFactor: Double {
        switch self {
        case .daily: return 30
        case .weekly: return 4.33
        case .monthly: return 1
        case .yearly: return 1.0 / 12.0
        }
    }
}

@Model
final class RecurringRule {
    var uid: UUID = UUID()
    var name: String
    var amount: Double
    var typeRaw: String
    var category: Category?
    var account: Account?
    var book: Book?
    var frequencyRaw: String
    var startDate: Date
    var endDate: Date?
    var isEnabled: Bool = true
    var note: String
    var lastConfirmedDate: Date?
    var createdAt: Date

    var type: TransactionType {
        TransactionType(rawValue: typeRaw) ?? .expense
    }

    var frequency: RecurringFrequency {
        RecurringFrequency(rawValue: frequencyRaw) ?? .monthly
    }

    init(
        name: String,
        amount: Double,
        type: TransactionType = .expense,
        category: Category? = nil,
        account: Account? = nil,
        book: Book? = nil,
        frequency: RecurringFrequency = .monthly,
        startDate: Date = .now,
        endDate: Date? = nil,
        isEnabled: Bool = true,
        note: String = ""
    ) {
        self.uid = UUID()
        self.name = name
        self.amount = amount
        self.typeRaw = type.rawValue
        self.category = category
        self.account = account
        self.book = book
        self.frequencyRaw = frequency.rawValue
        self.startDate = startDate
        self.endDate = endDate
        self.isEnabled = isEnabled
        self.note = note
        self.createdAt = .now
    }
}

// MARK: - 还可以记（手账）

enum NoteKind: String, CaseIterable {
    case todo = "待办"
    case diary = "日记"
    case thought = "想法"
    case mood = "心情"

    var icon: String {
        switch self {
        case .todo: return "✅"
        case .diary: return "📖"
        case .thought: return "💡"
        case .mood: return "😊"
        }
    }

    var colorHex: String {
        switch self {
        case .todo: return "#2F7BFF"
        case .diary: return "#FF7A45"
        case .thought: return "#7C6BFF"
        case .mood: return "#34C759"
        }
    }
}

@Model
final class NoteItem {
    var uid: UUID = UUID()
    var kindRaw: String
    var text: String
    var mood: Int = 0
    var isDone: Bool = false
    var date: Date
    var createdAt: Date
    var book: Book?

    var kind: NoteKind {
        NoteKind(rawValue: kindRaw) ?? .diary
    }

    init(
        kind: NoteKind,
        text: String,
        mood: Int = 0,
        date: Date = .now,
        book: Book? = nil
    ) {
        self.uid = UUID()
        self.kindRaw = kind.rawValue
        self.text = text
        self.mood = mood
        self.date = date
        self.createdAt = .now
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
        context.insert(Account(name: "现金", type: .cash, icon: "💵", colorHex: "#34C759", sortOrder: 0))
        context.insert(Account(name: "微信", type: .digital, icon: "💬", colorHex: "#07C160", sortOrder: 1))
        context.insert(Account(name: "支付宝", type: .digital, icon: "🔵", colorHex: "#1677FF", sortOrder: 2))
        context.insert(Account(name: "银行卡", type: .debit, icon: "💳", colorHex: "#2F7BFF", sortOrder: 3))
    } else if let accounts = try? context.fetch(FetchDescriptor<Account>()) {
        // v1.1 之前创建的默认账户补齐类型与图标
        let known: [String: (AccountType, String, String)] = [
            "现金": (.cash, "💵", "#34C759"),
            "微信": (.digital, "💬", "#07C160"),
            "支付宝": (.digital, "🔵", "#1677FF"),
            "银行卡": (.debit, "💳", "#2F7BFF")
        ]
        var changed = false
        for account in accounts where account.icon == "💵" && account.typeRaw == AccountType.cash.rawValue {
            if let item = known[account.name] {
                account.typeRaw = item.0.rawValue
                account.icon = item.1
                account.colorHex = item.2
                changed = true
            }
        }
        if changed { try? context.save() }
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
