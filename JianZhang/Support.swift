import Foundation
import SwiftUI

extension Date {
    var monthKey: String {
        let comps = Calendar.current.dateComponents([.year, .month], from: self)
        return String(format: "%04d-%02d", comps.year ?? 0, comps.month ?? 0)
    }

    var monthStart: Date {
        let calendar = Calendar.current
        let comps = calendar.dateComponents([.year, .month], from: self)
        return calendar.date(from: comps) ?? self
    }

    var dayTitle: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) { return "今天" }
        if calendar.isDateInYesterday(self) { return "昨天" }
        return formatted(.dateTime.month().day().weekday())
    }
}

private let kAmountFormatter: NumberFormatter = {
    let formatter = NumberFormatter()
    formatter.numberStyle = .decimal
    formatter.minimumFractionDigits = 2
    formatter.maximumFractionDigits = 2
    formatter.locale = Locale(identifier: "zh_CN")
    return formatter
}()

extension Double {
    var currencyText: String {
        formatted(.currency(code: "CNY").locale(Locale(identifier: "zh_CN")))
    }

    /// 两位小数、千分位、不带货币符号
    var groupedText: String {
        kAmountFormatter.string(from: NSNumber(value: self)) ?? String(format: "%.2f", self)
    }
}

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        if value.count == 6 { value = "FF" + value }
        var int: UInt64 = 0
        Scanner(string: value).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255.0
        let g = Double((int >> 8) & 0xFF) / 255.0
        let b = Double(int & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b)
    }
}

/// 某个对象的 book 是否属于当前账本（book 为 nil 的旧数据算作默认账本）
func bookMatches(_ candidate: Book?, _ current: Book?) -> Bool {
    guard let current else { return true }
    if let candidate { return candidate.uid == current.uid }
    return current.isDefault
}

/// 解析当前选中的账本；选中无效时回退到默认账本
func resolveCurrentBook(_ books: [Book], _ uidString: String) -> Book? {
    if let matched = books.first(where: { $0.uid.uuidString == uidString }) {
        return matched
    }
    return books.first(where: { $0.isDefault }) ?? books.first
}

func shortNumber(_ value: Double) -> String {
    if value >= 10000 {
        return String(format: "%.1f万", value / 10000)
    }
    if value == floor(value) {
        return String(format: "%.0f", value)
    }
    return String(format: "%.2f", value)
}
