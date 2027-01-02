import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import Foundation

struct ImportPreviewRow: Identifiable {
    let id = UUID()
    let date: Date
    let kind: TransactionType
    let amount: Double
    let note: String
    let categoryName: String?
    let accountName: String?
    let duplicate: Bool
}

struct ImportView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    @State private var showPicker = false
    @State private var rows: [ImportPreviewRow] = []
    @State private var fileName = ""
    @State private var infoMessage: String? = nil
    @State private var errorMessage: String? = nil

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var importableRows: [ImportPreviewRow] {
        rows.filter { !$0.duplicate }
    }

    private var duplicateCount: Int {
        rows.filter { $0.duplicate }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                instructionsCard

                Button {
                    showPicker = true
                } label: {
                    Label("选择微信 / 支付宝导出的 CSV 文件", systemImage: "doc.badge.plus")
                        .font(.k(15, .bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                if let errorMessage {
                    Text(errorMessage)
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.red)
                        .padding(.horizontal, 4)
                }

                if let infoMessage {
                    Text(infoMessage)
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                        .padding(.horizontal, 4)
                }

                if !rows.isEmpty {
                    previewCard
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("账单导入")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(
            isPresented: $showPicker,
            allowedContentTypes: [.commaSeparatedText, .plainText],
            allowsMultipleSelection: false
        ) { result in
            handlePick(result)
        }
    }

    private var instructionsCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("支持导入微信、支付宝和猪猪简账的账单")
                .font(.k(15, .bold))
                .foregroundStyle(KTheme.textPrimary)
            Text("1. 微信：我 → 服务 → 钱包 → 账单 → 常见问题 → 下载账单 → 用于个人对账，导出 CSV 文件后传到手机。")
                .font(.k(12))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("2. 支付宝：我的 → 账单 → 右上角 ··· → 开具交易流水证明 → 用于个人对账 → 导出 CSV 文件。")
                .font(.k(12))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("3. 猪猪简账：直接选择从右上角「导入导出账单 → 导出账单」得到的 CSV 文件即可（日期/类型/分类/账户/金额/备注）。")
                .font(.k(12))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("只导入“支出 / 收入”的流水，自动猜测分类与账户；全部只在本机解析。导入的流水会归入当前账本：\(currentBook?.name ?? "总账本")。")
                .font(.k(11))
                .foregroundStyle(KTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .kCard(padding: 16, radius: 22)
    }

    private var previewCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(fileName.isEmpty ? "预览" : fileName)
                    .font(.k(14, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .lineLimit(1)
                Spacer()
                Text("识别到 \(rows.count) 笔")
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
            }
            if duplicateCount > 0 {
                Text("其中 \(duplicateCount) 笔与已有流水时间/金额相同，标记为疑似重复，不会导入。")
                    .font(.k(11, .semibold))
                    .foregroundStyle(KTheme.orange)
            }
            VStack(spacing: 0) {
                ForEach(Array(rows.prefix(80).enumerated()), id: \.element.id) { pair in
                    previewRow(pair.element)
                    if pair.offset < min(rows.count, 80) - 1 {
                        Divider().background(KTheme.separator).padding(.vertical, 7)
                    }
                }
            }
            .kCard(padding: 12, radius: 18)
            if rows.count > 80 {
                Text("这里只预览前 80 笔，导入时会处理全部。")
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
            }
            Button {
                importRows()
            } label: {
                Text("导入 \(importableRows.count) 笔到「\(currentBook?.name ?? "总账本")」")
                    .font(.k(15, .bold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(importableRows.isEmpty ? KTheme.textSecondary.opacity(0.4) : KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
            .buttonStyle(.plain)
            .disabled(importableRows.isEmpty)
        }
        .kCard(padding: 16, radius: 22)
    }

    private func previewRow(_ row: ImportPreviewRow) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(row.note.isEmpty ? (row.kind == .expense ? "支出" : "收入") : row.note)
                    .font(.k(14, .semibold))
                    .foregroundStyle(row.duplicate ? KTheme.textSecondary : KTheme.textPrimary)
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(row.date.formatted(.dateTime.year().month().day().hour().minute()))
                    if let categoryName = row.categoryName {
                        Text(categoryName)
                    }
                    if let accountName = row.accountName {
                        Text(accountName)
                    }
                }
                .font(.k(11))
                .foregroundStyle(KTheme.textSecondary)
                .lineLimit(1)
            }
            Spacer(minLength: 4)
            VStack(alignment: .trailing, spacing: 2) {
                Text((row.kind == .expense ? "-" : "+") + row.amount.currencyText)
                    .font(.k(14, .bold))
                    .foregroundStyle(row.kind == .expense ? KTheme.textPrimary : KTheme.primary)
                    .monospacedDigit()
                if row.duplicate {
                    Text("疑似重复")
                        .font(.k(10, .semibold))
                        .foregroundStyle(KTheme.orange)
                }
            }
        }
    }

    // MARK: - 读取与解析

    private func handlePick(_ result: Result<[URL], Error>) {
        errorMessage = nil
        infoMessage = nil
        rows = []
        switch result {
        case .failure(let error):
            errorMessage = "读取文件失败：\(error.localizedDescription)"
        case .success(let urls):
            guard let url = urls.first else { return }
            let started = url.startAccessingSecurityScopedResource()
            defer { if started { url.stopAccessingSecurityScopedResource() } }
            do {
                let data = try Data(contentsOf: url)
                guard let text = ImportService.decodeCSV(data) else {
                    errorMessage = "无法识别文件编码（支持 UTF-8 / GB18030）"
                    return
                }
                fileName = url.lastPathComponent
                parse(text: text)
            } catch {
                errorMessage = "读取文件失败：\(error.localizedDescription)"
            }
        }
    }

    private func parse(text: String) {
        let table = ImportService.parseCSV(text)

        if let ownHeader = table.firstIndex(where: { row in
            let cells = row.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            return cells.first == "日期" && cells.contains("类型") && cells.contains("金额") && cells.contains("备注")
        }) {
            parseOwnExport(table: table, headerIndex: ownHeader)
            return
        }
        guard let headerIndex = table.firstIndex(where: { row in
            row.contains { $0.contains("交易时间") || $0.contains("交易创建时间") || $0.contains("付款时间") }
        }) else {
            errorMessage = "没有找到微信/支付宝账单表头（需要导出“用于个人对账”的 CSV 账单）"
            return
        }

        let header = table[headerIndex].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        let dataRows = table[(headerIndex + 1)...].filter { $0.count >= 3 }

        func colIndex(_ candidates: [String]) -> Int? {
            for candidate in candidates {
                if let idx = header.firstIndex(where: { $0 == candidate }) { return idx }
                if let idx = header.firstIndex(where: { $0.contains(candidate) }) { return idx }
            }
            return nil
        }

        let timeCol = colIndex(["交易时间", "交易创建时间", "付款时间"])
        let directionCol = colIndex(["收/支", "收支类型"])
        let amountCol = colIndex(["金额(元)", "金额（元）", "金额"])
        let partyCol = colIndex(["交易对方"])
        let goodsCol = colIndex(["商品名称", "商品说明", "商品"])
        let methodCol = colIndex(["支付方式", "收/付款方式"])
        let typeCol = colIndex(["交易类型", "类型"])
        let statusCol = colIndex(["当前状态", "交易状态"])
        let remarkCol = colIndex(["备注"])

        guard let timeCol, let directionCol, let amountCol else {
            errorMessage = "表头缺少必要列（交易时间 / 收支 / 金额）"
            return
        }

        let existingSignatures = Set(entries.map { ImportService.signature(date: $0.date, kind: $0.kind == .income ? .income : .expense, amount: $0.amount) })
        var batchSignatures = Set<String>()
        var parsed: [ImportPreviewRow] = []

        for (offset, row) in dataRows.enumerated() {
            guard row.count > max(timeCol, directionCol, amountCol) else { continue }
            let direction = row[directionCol].trimmingCharacters(in: .whitespacesAndNewlines)
            guard direction == "支出" || direction == "收入" else { continue }

            let status = statusCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if status.contains("退款成功") || status.contains("已退款") || status.contains("交易关闭") || status.contains("已取消") {
                continue
            }

            let timeText = row[timeCol].trimmingCharacters(in: .whitespacesAndNewlines)
            guard let date = ImportService.parseDate(timeText) else { continue }
            let amountText = row[amountCol]
                .replacingOccurrences(of: "¥", with: "")
                .replacingOccurrences(of: "￥", with: "")
                .replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "+", with: "")
            guard let amount = Double(amountText.replacingOccurrences(of: "-", with: "")), amount > 0 else { continue }

            let kind: TransactionType = direction == "收入" ? .income : .expense
            let party = partyCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let goods = goodsCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let typeText = typeCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let remark = remarkCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let method = methodCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            var parts: [String] = []
            for item in [party, goods, remark] where !item.isEmpty && item != "/" && item != "收入" && item != "支出" {
                if !parts.contains(item) { parts.append(item) }
            }
            let note = parts.joined(separator: " · ")

            let categorySource = [goods, party, typeText, remark].filter { !$0.isEmpty && $0 != "/" }.joined(separator: " ")
            let categoryName = LocalParser.guessCategoryName(categorySource, kind: kind, categories: categories)
            let accountName = ImportService.guessAccount(method: method, isAlipay: header.contains(where: { $0.contains("交易创建时间") || $0.contains("交易号") }), accountNames: accounts.map(\.name))

            let signature = ImportService.signature(date: date, kind: kind, amount: amount)
            let isDuplicate = existingSignatures.contains(signature) || batchSignatures.contains(signature)
            batchSignatures.insert(signature)

            parsed.append(
                ImportPreviewRow(
                    date: date,
                    kind: kind,
                    amount: amount,
                    note: note,
                    categoryName: categoryName,
                    accountName: accountName,
                    duplicate: isDuplicate
                )
            )
            if parsed.count >= 2000 { break }
            _ = offset
        }

        rows = parsed
        if parsed.isEmpty {
            errorMessage = "没有找到可导入的“支出 / 收入”流水。请确认导出的是“用于个人对账”的 CSV 账单。"
        } else {
            infoMessage = "解析完成，请检查预览后导入。"
        }
    }

    private func parseOwnExport(table: [[String]], headerIndex: Int) {
        let header = table[headerIndex].map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        func col(_ name: String) -> Int? { header.firstIndex(of: name) }
        guard let dateCol = col("日期"), let kindCol = col("类型"), let amountCol = col("金额") else {
            errorMessage = "表头缺少必要列（日期 / 类型 / 金额）"
            return
        }
        let categoryCol = col("分类")
        let accountCol = col("账户")
        let noteCol = col("备注")

        let existingSignatures = Set(entries.map { ImportService.signature(date: $0.date, kind: $0.kind == .income ? .income : .expense, amount: $0.amount) })
        var batchSignatures = Set<String>()
        var parsed: [ImportPreviewRow] = []

        for row in table[(headerIndex + 1)...] {
            guard row.count > max(dateCol, kindCol, amountCol) else { continue }
            let kindText = row[kindCol].trimmingCharacters(in: .whitespacesAndNewlines)
            guard kindText == "支出" || kindText == "收入" else { continue }
            let dateText = row[dateCol].trimmingCharacters(in: .whitespacesAndNewlines)
            guard let date = ImportService.parseDate(dateText) else { continue }
            let amountText = row[amountCol]
                .trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "¥", with: "")
                .replacingOccurrences(of: "￥", with: "")
                .replacingOccurrences(of: ",", with: "")
                .replacingOccurrences(of: " ", with: "")
                .replacingOccurrences(of: "+", with: "")
            guard let amount = Double(amountText.replacingOccurrences(of: "-", with: "")), amount > 0 else { continue }

            let kind: TransactionType = kindText == "收入" ? .income : .expense
            let rawCategory = categoryCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let categoryName: String? = (rawCategory.isEmpty || rawCategory == "未分类") ? nil : rawCategory
            let rawAccount = accountCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            let accountName: String? = rawAccount.isEmpty ? nil : rawAccount
            let note = noteCol.flatMap { $0 < row.count ? row[$0] : nil }?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

            let signature = ImportService.signature(date: date, kind: kind, amount: amount)
            let isDuplicate = existingSignatures.contains(signature) || batchSignatures.contains(signature)
            batchSignatures.insert(signature)
            parsed.append(
                ImportPreviewRow(
                    date: date,
                    kind: kind,
                    amount: amount,
                    note: note,
                    categoryName: categoryName,
                    accountName: accountName,
                    duplicate: isDuplicate
                )
            )
            if parsed.count >= 2000 { break }
        }

        rows = parsed
        if parsed.isEmpty {
            errorMessage = "没有找到可导入的“支出 / 收入”流水。"
        } else {
            infoMessage = "解析完成，请检查预览后导入。"
        }
    }

    private func importRows() {
        let book = currentBook
        let targets = importableRows
        guard !targets.isEmpty else { return }
        for row in targets {
            let type: TransactionType = row.kind == .income ? .income : .expense
            let category = row.categoryName.flatMap { name in
                categories.first { $0.name == name && $0.type == type && !$0.isArchived }
            }
            let account = row.accountName.flatMap { name in
                accounts.first { $0.name == name }
            }
            let entry = LedgerEntry(
                amount: row.amount,
                type: type,
                date: row.date,
                note: row.note,
                category: category,
                account: account,
                book: book,
                excludeFromStats: false,
                transferGroupID: nil,
                transferFlow: 0,
                rawKind: type == .income ? .income : .expense
            )
            modelContext.insert(entry)
        }
        try? modelContext.save()
        appState.showToast("已导入 \(targets.count) 笔")
        infoMessage = "已导入 \(targets.count) 笔到「\(book?.name ?? "总账本")」，跳过的疑似重复 \(duplicateCount) 笔。"
        rows = []
        fileName = ""
    }
}

// MARK: - CSV 解析工具

enum ImportService {
    static func decodeCSV(_ data: Data) -> String? {
        if let utf8 = String(data: data, encoding: .utf8) {
            return utf8
        }
        let gbEncoding = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let gb = String(data: data, encoding: String.Encoding(rawValue: gbEncoding)) {
            return gb
        }
        return nil
    }

    static func parseCSV(_ text: String) -> [[String]] {
        var rows: [[String]] = []
        var row: [String] = []
        var field = ""
        var inQuotes = false
        let chars = Array(text)
        var index = 0
        while index < chars.count {
            let c = chars[index]
            if inQuotes {
                if c == "\"" {
                    if index + 1 < chars.count && chars[index + 1] == "\"" {
                        field.append("\"")
                        index += 1
                    } else {
                        inQuotes = false
                    }
                } else {
                    field.append(c)
                }
            } else if c == "\"" {
                inQuotes = true
            } else if c == "," {
                row.append(field)
                field = ""
            } else if c == "\r" {
                // 忽略
            } else if c == "\n" {
                row.append(field)
                field = ""
                rows.append(row)
                row = []
            } else {
                field.append(c)
            }
            index += 1
        }
        if !field.isEmpty || !row.isEmpty {
            row.append(field)
            rows.append(row)
        }
        return rows.filter { !$0.allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }
    }

    static func parseDate(_ text: String) -> Date? {
        let formats = ["yyyy-MM-dd HH:mm:ss", "yyyy/MM/dd HH:mm:ss", "yyyy-MM-dd HH:mm", "yyyy/MM/dd HH:mm", "yyyy-M-d HH:mm:ss"]
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeZone = TimeZone.current
        for format in formats {
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    static func signature(date: Date, kind: TransactionType, amount: Double) -> String {
        let minute = Int(date.timeIntervalSince1970 / 60)
        return "\(minute)|\(kind.rawValue)|\(String(format: "%.2f", amount))"
    }

    static func guessAccount(method: String, isAlipay: Bool, accountNames: [String]) -> String? {
        let text = method
        if text.contains("零钱") || text.contains("微信") {
            if accountNames.contains("微信") { return "微信" }
        }
        if text.contains("花呗") || text.contains("余额宝") || text.contains("支付宝") || text.contains("余额") {
            if accountNames.contains("支付宝") { return "支付宝" }
        }
        if text.contains("银行") || text.contains("信用卡") || text.contains("储蓄卡") {
            if accountNames.contains("银行卡") { return "银行卡" }
        }
        if isAlipay, accountNames.contains("支付宝") { return "支付宝" }
        if accountNames.contains("微信") { return "微信" }
        return accountNames.first
    }
}
