import Foundation
import AppIntents

enum IntentRecordType: String, AppEnum {
    case expense = "支出"
    case income = "收入"

    static var typeDisplayRepresentation: TypeDisplayRepresentation { "类型" }
    static var caseDisplayRepresentations: [IntentRecordType: DisplayRepresentation] {
        [
            .expense: DisplayRepresentation(title: "支出"),
            .income: DisplayRepresentation(title: "收入")
        ]
    }
}

/// 「快捷指令」里的“记一笔（猪猪简账）”：直接记下一笔，不再弹确认页
struct QuickRecordIntent: AppIntent {
    static var title: LocalizedStringResource = "记一笔"
    static var description = IntentDescription("直接记下一笔支出或收入，不用再确认")

    @Parameter(title: "金额", description: "例如 25")
    var amount: Double

    @Parameter(title: "类型", default: .expense)
    var kind: IntentRecordType

    @Parameter(title: "分类", description: "例如 餐饮（可选）")
    var categoryName: String?

    @Parameter(title: "备注")
    var note: String?

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        var payload: [String: Any] = [
            "amount": cleanAmountText(amount),
            "kind": kind == .expense ? "支出" : "收入"
        ]
        if let categoryName, !categoryName.isEmpty { payload["category"] = categoryName }
        if let note, !note.isEmpty { payload["note"] = note }
        if let data = try? JSONSerialization.data(withJSONObject: payload),
           let json = String(data: data, encoding: .utf8) {
            UserDefaults.standard.set(json, forKey: "pendingRecordJSON")
        }
        return .result(dialog: "已记下\(kind == .expense ? "支出" : "收入") \(cleanAmountText(amount)) 元")
    }
}

/// 「快捷指令」里的“打开猪猪简账记一笔”
struct OpenRecordIntent: AppIntent {
    static var title: LocalizedStringResource = "打开猪猪简账记一笔"
    static var description = IntentDescription("打开猪猪简账并进入记账页")
    static var openAppWhenRun: Bool = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set("1", forKey: "pendingOpenRecord")
        return .result()
    }
}

struct JianZhangShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: OpenRecordIntent(),
            phrases: [
                "用\(.applicationName)记一笔",
                "在\(.applicationName)记账"
            ],
            shortTitle: "记一笔",
            systemImageName: "plus.circle.fill"
        )
    }
}
