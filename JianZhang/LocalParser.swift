import Foundation

/// 一句话/OCR 解析出的单笔草稿
struct ParsedRecord: Identifiable, Equatable {
    let id = UUID()
    var amount: Double
    var kind: TransactionType
    var categoryName: String?
    var accountName: String?
    var note: String
    var date: Date = .now

    static func == (lhs: ParsedRecord, rhs: ParsedRecord) -> Bool {
        lhs.id == rhs.id
    }
}

/// 纯本地规则解析：不联网、不上传任何文本
enum LocalParser {

    static let incomeKeywords = ["工资", "奖金", "收入", "收到", "进账", "退款", "报销", "分红", "利息", "赚了", "赚", "收款"]

    static let categoryHints: [(keyword: String, name: String)] = [
        ("早餐", "餐饮"), ("早饭", "餐饮"), ("午餐", "餐饮"), ("午饭", "餐饮"), ("晚餐", "餐饮"), ("晚饭", "餐饮"),
        ("吃饭", "餐饮"), ("外卖", "餐饮"), ("奶茶", "餐饮"), ("咖啡", "餐饮"), ("零食", "餐饮"), ("水果", "餐饮"),
        ("买菜", "餐饮"), ("火锅", "餐饮"), ("烧烤", "餐饮"), ("饮料", "餐饮"), ("面包", "餐饮"), ("包子", "餐饮"),
        ("餐", "餐饮"), ("饭", "餐饮"), ("菜", "餐饮"),
        ("地铁", "交通"), ("公交", "交通"), ("打车", "交通"), ("滴滴", "交通"), ("出租车", "交通"), ("出租", "交通"),
        ("加油", "交通"), ("油费", "交通"), ("停车", "交通"), ("高速", "交通"), ("高铁", "交通"), ("火车", "交通"),
        ("机票", "交通"), ("单车", "交通"), ("骑行", "交通"),
        ("淘宝", "购物"), ("京东", "购物"), ("拼多多", "购物"), ("购物", "购物"), ("超市", "购物"), ("衣服", "购物"),
        ("鞋", "购物"), ("化妆品", "购物"), ("护肤", "购物"), ("数码", "购物"), ("买", "购物"),
        ("日用", "日用"), ("纸巾", "日用"), ("洗发水", "日用"), ("牙膏", "日用"), ("卫生纸", "日用"), ("洗衣液", "日用"),
        ("垃圾袋", "日用"), ("日用品", "日用"),
        ("房租", "住房"), ("水电", "住房"), ("燃气", "住房"), ("物业", "住房"), ("房贷", "住房"), ("取暖", "住房"),
        ("电费", "住房"), ("水费", "住房"),
        ("电影", "娱乐"), ("游戏", "娱乐"), ("KTV", "娱乐"), ("ktv", "娱乐"), ("门票", "娱乐"), ("演唱会", "娱乐"),
        ("健身", "娱乐"), ("运动", "娱乐"), ("旅游", "娱乐"), ("会员", "娱乐"),
        ("药", "医疗"), ("医院", "医疗"), ("挂号", "医疗"), ("体检", "医疗"), ("看病", "医疗"), ("牙医", "医疗"),
        ("门诊", "医疗"),
        ("课程", "学习"), ("学费", "学习"), ("培训", "学习"), ("考试", "学习"), ("文具", "学习"), ("教材", "学习"),
        ("书", "学习"),
        ("话费", "通讯"), ("流量", "通讯"), ("宽带", "通讯"), ("网费", "通讯"), ("充话费", "通讯"),
        ("工资", "工资"), ("奖金", "奖金"), ("理财", "理财"), ("分红", "理财"), ("利息", "理财"), ("退款", "其他收入"),
        ("报销", "其他收入"), ("红包", "其他收入")
    ]

    /// 把一句话拆成多笔（按标点，以及「和/还有/以及/加上/再」这类连接词）
    static func splitClauses(_ text: String) -> [String] {
        let separators = CharacterSet(charactersIn: "，,；;。\n、|")
        var primary: [String] = []
        for part in text.components(separatedBy: separators) {
            let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { primary.append(trimmed) }
        }

        let connectors = ["还有", "以及", "加上", "然后", "再", "和"]
        var result: [String] = []
        for piece in primary {
            var queue = [piece]
            var output: [String] = []
            while let current = queue.first {
                queue.removeFirst()
                if let split = findConnectorSplit(current, connectors: connectors) {
                    queue.insert(split.1, at: 0)
                    queue.insert(split.0, at: 0)
                } else {
                    output.append(current)
                }
            }
            result.append(contentsOf: output)
        }
        return result
    }

    private static func hasDigit(_ text: String) -> Bool {
        text.rangeOfCharacter(from: .decimalDigits) != nil
    }

    private static func findConnectorSplit(_ text: String, connectors: [String]) -> (String, String)? {
        var best: (range: Range<String.Index>, keyword: String)? = nil
        for keyword in connectors {
            var searchStart = text.startIndex
            while let range = text.range(of: keyword, range: searchStart..<text.endIndex) {
                let left = String(text[text.startIndex..<range.lowerBound])
                let right = String(text[range.upperBound..<text.endIndex])
                if hasDigit(left) && hasDigit(right) {
                    if best == nil || range.lowerBound < best!.range.lowerBound {
                        best = (range, keyword)
                    }
                    break
                }
                searchStart = range.upperBound
            }
        }
        guard let best else { return nil }
        let left = String(text[text.startIndex..<best.range.lowerBound]).trimmingCharacters(in: .whitespaces)
        let right = String(text[best.range.upperBound..<text.endIndex]).trimmingCharacters(in: .whitespaces)
        if left.isEmpty || right.isEmpty { return nil }
        return (left, right)
    }

    static func extractAmount(from text: String) -> Double? {
        let pattern = #"\d+(?:\.\d+)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        return Double(text[range])
    }

    static func guessKind(_ clause: String) -> TransactionType {
        for keyword in incomeKeywords where clause.contains(keyword) {
            return .income
        }
        return .expense
    }

    static func guessCategoryName(_ clause: String, kind: TransactionType, categories: [Category]) -> String? {
        let pool = categories.filter { $0.type == kind }
        guard !pool.isEmpty else { return nil }
        // 1. 分类名直接出现
        for category in pool where clause.contains(category.name) {
            return category.name
        }
        // 2. 关键词映射
        for hint in categoryHints where clause.contains(hint.keyword) {
            if let matched = pool.first(where: { $0.name == hint.name && !$0.isArchived }) {
                return matched.name
            }
        }
        // 3. 兜底
        let fallbackName = kind == .expense ? "其他" : "其他收入"
        if let fallback = pool.first(where: { $0.name == fallbackName }) {
            return fallback.name
        }
        return pool.first(where: { !$0.isArchived })?.name ?? pool.first?.name
    }

    static func guessAccountName(_ clause: String, accounts: [Account]) -> String? {
        if let matched = accounts
            .filter({ !$0.name.isEmpty && clause.localizedCaseInsensitiveContains($0.name) })
            .sorted(by: { $0.name.count > $1.name.count })
            .first {
            return matched.name
        }
        return detectAccountName(in: clause)
    }

    /// 从一句话里识别账户名（已有账户没匹配上时，用来自动新建，如「招商卡」「花呗」）
    static func detectAccountName(in text: String) -> String? {
        let bankAliases: [(alias: String, canonical: String)] = [
            ("招商", "招商"), ("招行", "招商"), ("工商", "工商"), ("工行", "工商"),
            ("建设", "建设"), ("建行", "建设"), ("农业", "农业"), ("农行", "农业"),
            ("中国", "中国"), ("中行", "中国"), ("交通", "交通"), ("交行", "交通"),
            ("邮储", "邮储"), ("邮政", "邮政"), ("民生", "民生"), ("中信", "中信"),
            ("光大", "光大"), ("兴业", "兴业"), ("浦发", "浦发"), ("平安", "平安"),
            ("广发", "广发"), ("华夏", "华夏")
        ]
        for item in bankAliases {
            for suffix in ["银行", "信用卡", "储蓄卡", "卡"] {
                if text.contains(item.alias + suffix) {
                    return item.canonical + suffix
                }
            }
        }
        for name in ["信用卡", "储蓄卡", "借记卡", "花呗", "白条", "云闪付", "微信", "支付宝", "现金"] where text.contains(name) {
            return name
        }
        return nil
    }

    /// 根据账户名猜账户类型（自动新建账户时用）
    static func suggestedAccountType(for name: String) -> AccountType {
        if name.contains("信用") || name.contains("花呗") || name.contains("白条") { return .credit }
        if name.contains("微信") || name.contains("支付宝") || name.contains("云闪付") { return .digital }
        if name.contains("银行") || name.contains("卡") || name.contains("储蓄") || name.contains("借记") { return .debit }
        if name.contains("现金") { return .cash }
        if name.contains("股") || name.contains("基金") || name.contains("理财") || name.contains("证券") { return .investment }
        return .other
    }

    /// 从一句话里识别日期（今天/昨晚/前天/上周五/周三等），没有就说 nil
    static func guessDate(_ clause: String, now: Date = .now) -> Date? {
        let calendar = Calendar.current
        func shifted(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: now) ?? now
        }
        if clause.contains("大前天") { return shifted(-3) }
        if clause.contains("前天") { return shifted(-2) }
        if clause.contains("昨天") || clause.contains("昨日") || clause.contains("昨晚") || clause.contains("昨夜") || clause.contains("昨儿") {
            return shifted(-1)
        }
        if clause.contains("今天") || clause.contains("今日") || clause.contains("今晚") || clause.contains("今早") || clause.contains("今儿") || clause.contains("刚才") || clause.contains("刚刚") {
            return now
        }

        let weekdayMap: [(suffix: String, value: Int)] = [
            ("一", 2), ("二", 3), ("三", 4), ("四", 5), ("五", 6), ("六", 7), ("日", 1), ("天", 1)
        ]
        // 顺序很重要：「上周五」要先于「周五」匹配到
        let prefixes = ["上周", "上星期", "上个星期", "上礼拜", "这周", "本周", "这星期", "这礼拜", "下星期", "下周", "下礼拜", "周", "星期", "礼拜"]
        for prefix in prefixes {
            for item in weekdayMap {
                if clause.contains(prefix + item.suffix) {
                    let current = calendar.component(.weekday, from: now)
                    var diff = current - item.value
                    if diff < 0 { diff += 7 }
                    if prefix.hasPrefix("上") { return shifted(-diff - 7) }
                    if prefix.hasPrefix("下") { return shifted(7 - diff) }
                    return shifted(-diff)
                }
            }
        }
        return nil
    }

    /// 主入口：解析一句话为 0~N 笔草稿
    static func parse(
        _ text: String,
        categories: [Category],
        accounts: [Account],
        defaultKind: TransactionType = .expense
    ) -> [ParsedRecord] {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var records: [ParsedRecord] = []
        var carriedDate: Date? = nil
        for clause in splitClauses(trimmed) {
            guard let amount = extractAmount(from: clause), amount > 0 else { continue }
            let kind = guessKind(clause)
            let categoryName = guessCategoryName(clause, kind: kind, categories: categories)
            let accountName = guessAccountName(clause, accounts: accounts)
            let explicitDate = guessDate(clause)
            if let explicitDate { carriedDate = explicitDate }
            records.append(
                ParsedRecord(
                    amount: amount,
                    kind: kind,
                    categoryName: categoryName,
                    accountName: accountName,
                    note: clause,
                    date: explicitDate ?? carriedDate ?? Date()
                )
            )
        }
        if records.isEmpty {
            // 没有金额时也允许按默认类型尝试匹配分类/账户，交给记账页确认
            return []
        }
        _ = defaultKind
        return records
    }

    // MARK: - 截图 OCR 文本解析

    struct OCRResult {
        var amount: Double
        var kind: TransactionType
        var note: String
        var categoryName: String?
        var accountName: String?
        var rawText: String
    }

    /// 解析微信/支付宝/银行账单截图里的文字
    static func parseOCR(
        _ text: String,
        categories: [Category],
        accounts: [Account]
    ) -> OCRResult? {
        let lines = text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        let amountKeys = ["付款金额", "实付金额", "实付", "合计", "交易金额", "订单金额", "金额", "应付", "收款金额"]
        var amount: Double? = nil

        for key in amountKeys {
            if let line = lines.first(where: { $0.contains(key) }) {
                // 同一行里的数字优先，其次看下一行
                if let sameLine = line.range(of: key) {
                    let tail = String(line[sameLine.upperBound...])
                    if let value = firstMoneyNumber(in: tail) { amount = value; break }
                }
                if let index = lines.firstIndex(of: line), index + 1 < lines.count {
                    if let value = firstMoneyNumber(in: lines[index + 1]) { amount = value; break }
                }
            }
        }

        if amount == nil {
            for line in lines where line.rangeOfCharacter(from: CharacterSet(charactersIn: "¥￥")) != nil || line.contains(".") {
                if let value = firstMoneyNumber(in: line), value > 0 { amount = value; break }
            }
        }
        guard let finalAmount = amount, finalAmount > 0 else { return nil }

        let incomeHints = ["已收款", "收款到账", "收入", "退款", "到账", "收款成功", "收钱码"]
        let kind: TransactionType = incomeHints.contains(where: { text.contains($0) }) ? .income : .expense

        var note = "截图识别"
        let noteKeys = ["商户全称", "商户名称", "收款方", "交易对方", "商品说明", "商品名称", "商户", "商品"]
        for key in noteKeys {
            if let line = lines.first(where: { $0.contains(key) }) {
                if let range = line.range(of: key) {
                    let tail = line[range.upperBound...]
                        .trimmingCharacters(in: CharacterSet(charactersIn: " ：:"))
                    if !tail.isEmpty {
                        note = tail
                        break
                    }
                }
                if let index = lines.firstIndex(of: line), index + 1 < lines.count {
                    note = lines[index + 1]
                    break
                }
            }
        }

        let categoryName = guessCategoryName(note + " " + text, kind: kind, categories: categories)
        let accountName = guessAccountName(text, accounts: accounts)

        return OCRResult(
            amount: finalAmount,
            kind: kind,
            note: note,
            categoryName: categoryName,
            accountName: accountName,
            rawText: text
        )
    }

    private static func firstMoneyNumber(in text: String) -> Double? {
        let pattern = #"\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range, in: text) else { return nil }
        let cleaned = text[range].replacingOccurrences(of: ",", with: "")
        return Double(cleaned)
    }
}
