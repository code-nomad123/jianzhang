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

extension Double {
    var currencyText: String {
        formatted(.currency(code: "CNY").locale(Locale(identifier: "zh_CN")))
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
