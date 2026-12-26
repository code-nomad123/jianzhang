import Foundation
import SwiftData

enum TransactionType: String, CaseIterable {
    case expense = "支出"
    case income = "收入"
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

    var type: TransactionType {
        TransactionType(rawValue: typeRaw) ?? .expense
    }

    init(name: String, type: TransactionType, icon: String, colorHex: String, sortOrder: Int = 0) {
        self.name = name
        self.typeRaw = type.rawValue
        self.icon = icon
        self.colorHex = colorHex
        self.sortOrder = sortOrder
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

    var type: TransactionType {
        TransactionType(rawValue: typeRaw) ?? .expense
    }

    init(
        amount: Double,
        type: TransactionType,
        date: Date = .now,
        note: String = "",
        category: Category? = nil,
        account: Account? = nil
    ) {
        self.amount = amount
        self.typeRaw = type.rawValue
        self.date = date
        self.note = note
        self.category = category
        self.account = account
        self.createdAt = .now
    }
}

@Model
final class Budget {
    var monthKey: String
    var limitAmount: Double
    var category: Category?

    init(monthKey: String, limitAmount: Double, category: Category? = nil) {
        self.monthKey = monthKey
        self.limitAmount = limitAmount
        self.category = category
    }
}

@MainActor
func seedIfNeeded(context: ModelContext) {
    if ((try? context.fetchCount(FetchDescriptor<Account>())) ?? 0) == 0 {
        for name in ["现金", "微信", "支付宝", "银行卡"] {
            context.insert(Account(name: name))
        }
    }

    if ((try? context.fetchCount(FetchDescriptor<Category>())) ?? 0) == 0 {
        let expense: [(String, String, String)] = [
            ("餐饮", "🍚", "#FF9500"),
            ("交通", "🚌", "#007AFF"),
            ("购物", "🛍️", "#FF2D55"),
            ("日用", "🧻", "#34C759"),
            ("住房", "🏠", "#8E8E93"),
            ("娱乐", "🎮", "#AF52DE"),
            ("医疗", "💊", "#FF3B30"),
            ("学习", "📚", "#5856D6"),
            ("通讯", "📱", "#5AC8FA"),
            ("其他", "📦", "#C7C7CC")
        ]
        for (index, item) in expense.enumerated() {
            context.insert(Category(name: item.0, type: .expense, icon: item.1, colorHex: item.2, sortOrder: index))
        }

        let income: [(String, String, String)] = [
            ("工资", "💰", "#34C759"),
            ("奖金", "🎁", "#FF9500"),
            ("理财", "📈", "#007AFF"),
            ("其他收入", "➕", "#8E8E93")
        ]
        for (index, item) in income.enumerated() {
            context.insert(Category(name: item.0, type: .income, icon: item.1, colorHex: item.2, sortOrder: 100 + index))
        }
    }

    try? context.save()
}
