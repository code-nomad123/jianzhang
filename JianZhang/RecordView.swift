import SwiftUI
import SwiftData
import UIKit

struct RecordView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Account.createdAt) private var accounts: [Account]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    let ctx: RecordContext

    @State private var kind: RecordKind
    @State private var amountText: String
    @State private var selectedCategory: Category?
    @State private var selectedAccount: Account?
    @State private var toAccount: Account?
    @State private var date: Date
    @State private var note: String
    @State private var showNoteField: Bool
    @State private var showDateSheet = false
    @State private var showDeleteConfirm = false
    @State private var didPrepare = false

    init(context ctx: RecordContext) {
        self.ctx = ctx
        let entry = ctx.entry
        let initialKind = ctx.kind ?? entry?.kind ?? .expense
        _kind = State(initialValue: initialKind)
        _amountText = State(initialValue: ctx.amountText ?? entry.map { RecordView.cleanAmount($0.amount) } ?? "0")
        _selectedCategory = State(initialValue: ctx.category ?? entry?.category)
        _selectedAccount = State(initialValue: ctx.account ?? entry?.account)
        _toAccount = State(initialValue: nil)
        _date = State(initialValue: entry?.date ?? ctx.date ?? .now)
        _note = State(initialValue: ctx.note ?? entry?.note ?? "")
        _showNoteField = State(initialValue: !(ctx.note ?? entry?.note ?? "").isEmpty)
    }

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var isEditing: Bool {
        ctx.entry != nil
    }

    private var availableCategories: [Category] {
        let type: TransactionType = kind == .income ? .income : .expense
        let active = categories.filter { $0.type == type && !$0.isArchived }
        if active.isEmpty {
            return categories.filter { $0.type == type }
        }
        return active
    }

    private var amount: Double {
        var text = amountText
        if text.hasSuffix(".") { text.removeLast() }
        return max(0, Double(text) ?? 0)
    }

    private var canSave: Bool {
        if amount <= 0 { return false }
        if kind == .transfer {
            guard let from = selectedAccount, let to = toAccount else { return false }
            return from.persistentModelID != to.persistentModelID
        }
        return selectedCategory != nil
    }

    private var defaultToAccount: Account? {
        accounts.first(where: { $0.persistentModelID != selectedAccount?.persistentModelID }) ?? accounts.first
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 10) {
                topBar
                KPillSegmented(items: RecordKind.allCases, title: { $0.rawValue }, selection: $kind)
                    .padding(.horizontal, 16)

                ScrollView {
                    VStack(spacing: 14) {
                        if kind == .transfer {
                            transferAccountsCard
                        } else {
                            categoryGrid
                        }
                        amountArea
                        chipsRow
                        if showNoteField {
                            noteField
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 10)
                    .padding(.bottom, 10)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.immediately)

                KKeypad(
                    saveEnabled: canSave,
                    onDigit: pressDigit,
                    onDot: pressDot,
                    onDelete: pressDelete,
                    onSave: save
                )
                .padding(.horizontal, 16)
                .padding(.bottom, 6)
            }
        }
        .onAppear {
            seedIfNeeded(context: modelContext)
            if !didPrepare {
                didPrepare = true
                prepare()
            }
        }
        .onChange(of: kind) { _, newKind in
            if newKind == .transfer {
                if toAccount == nil {
                    toAccount = defaultToAccount
                }
            } else {
                if selectedCategory == nil || selectedCategory?.type != (newKind == .income ? .income : .expense) {
                    selectedCategory = availableCategories.first
                }
            }
        }
        .sheet(isPresented: $showDateSheet) {
            dateSheet
        }
        .alert("删除这笔记录？", isPresented: $showDeleteConfirm) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { deleteCurrent() }
        } message: {
            Text("删除后无法恢复")
        }
    }

    // MARK: - 准备数据

    private func prepare() {
        if ctx.entry?.kind == .transfer {
            setupTransferEdit()
        }
        if selectedAccount == nil {
            selectedAccount = accounts.first
        }
        if selectedCategory == nil, kind != .transfer {
            selectedCategory = availableCategories.first
        }
        if kind == .transfer, toAccount == nil {
            toAccount = accounts.first(where: { $0.persistentModelID != selectedAccount?.persistentModelID }) ?? accounts.first
        }
        if amountText == "0", ctx.amountText == nil, let entry = ctx.entry {
            amountText = RecordView.cleanAmount(entry.amount)
        }
    }

    private func setupTransferEdit() {
        guard let entry = ctx.entry, let groupID = entry.transferGroupID else { return }
        let all = (try? modelContext.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        guard let peer = all.first(where: { $0.transferGroupID == groupID && $0.persistentModelID != entry.persistentModelID }) else { return }
        if entry.transferFlow < 0 {
            selectedAccount = entry.account
            toAccount = peer.account
        } else {
            selectedAccount = peer.account
            toAccount = entry.account
        }
        amountText = RecordView.cleanAmount(entry.amount)
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack {
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .frame(width: 36, height: 36)
                    .background(Color.white.opacity(0.75), in: Circle())
            }
            .buttonStyle(.plain)

            Spacer()
            Text(isEditing ? "编辑记录" : "记一笔")
                .font(.k(17, .bold))
                .foregroundStyle(KTheme.textPrimary)
            Spacer()

            if isEditing {
                Button {
                    showDeleteConfirm = true
                } label: {
                    Text("删除")
                        .font(.k(14, .semibold))
                        .foregroundStyle(KTheme.red)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.white.opacity(0.75), in: Capsule())
                }
                .buttonStyle(.plain)
            } else {
                HStack(spacing: 4) {
                    Text(currentBook?.icon ?? "🍀")
                    Text(currentBook?.name ?? "总账本")
                }
                .font(.k(13, .semibold))
                .foregroundStyle(KTheme.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color.white.opacity(0.75), in: Capsule())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }

    // MARK: - 分类网格

    private var categoryGrid: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 5), spacing: 12) {
            ForEach(availableCategories) { category in
                let selected = selectedCategory?.persistentModelID == category.persistentModelID
                Button {
                    selectedCategory = category
                } label: {
                    VStack(spacing: 5) {
                        Text(category.icon)
                            .font(.system(size: 23))
                            .frame(width: 46, height: 46)
                            .background(Color(hex: category.colorHex).opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(selected ? KTheme.primary : Color.clear, lineWidth: 2)
                            )
                        Text(category.name)
                            .font(.k(11, selected ? .bold : .regular))
                            .foregroundStyle(selected ? KTheme.primary : KTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: - 转账账户

    private var transferAccountsCard: some View {
        VStack(spacing: 0) {
            accountMenuRow(title: "从", account: selectedAccount) { picked in
                selectedAccount = picked
            }
            Divider().background(KTheme.separator).padding(.vertical, 4)
            accountMenuRow(title: "到", account: toAccount ?? defaultToAccount) { picked in
                toAccount = picked
            }
        }
        .kCard(padding: 14, radius: 20)
    }

    private func accountMenuRow(title: String, account: Account?, onPick: @escaping (Account) -> Void) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.k(13, .semibold))
                .foregroundStyle(KTheme.textSecondary)
                .frame(width: 22)
            Menu {
                ForEach(accounts) { item in
                    Button {
                        onPick(item)
                    } label: {
                        Text(item.name)
                    }
                }
            } label: {
                HStack {
                    Text(account?.name ?? "请选择账户")
                        .font(.k(16, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                }
            }
        }
        .padding(.vertical, 6)
    }

    // MARK: - 金额

    private var amountArea: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("¥")
                .font(.k(24, .heavy))
                .foregroundStyle(KTheme.textPrimary)
            Spacer()
            Text(amountText)
                .font(.k(44, .heavy))
                .foregroundStyle(amount > 0 ? KTheme.textPrimary : KTheme.textSecondary.opacity(0.6))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 8)
    }

    // MARK: - 日期 / 账户 / 备注 chips

    private var chipsRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button {
                    showDateSheet = true
                } label: {
                    KChip(text: dateChipText, icon: "📅")
                }
                .buttonStyle(.plain)

                if kind != .transfer {
                    Menu {
                        ForEach(accounts) { item in
                            Button {
                                selectedAccount = item
                            } label: {
                                Label(item.name, systemImage: selectedAccount?.persistentModelID == item.persistentModelID ? "checkmark.circle.fill" : "circle")
                            }
                        }
                    } label: {
                        KChip(text: selectedAccount?.name ?? "账户", icon: "💳")
                    }
                }

                Button {
                    showNoteField.toggle()
                } label: {
                    KChip(text: note.isEmpty ? "加备注" : note, icon: "🏷", selected: showNoteField)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private var dateChipText: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "今天" }
        if calendar.isDateInYesterday(date) { return "昨天" }
        return date.formatted(.dateTime.month().day())
    }

    private var noteField: some View {
        TextField("备注（可选）", text: $note)
            .font(.k(15))
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(Color.white, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var dateSheet: some View {
        NavigationStack {
            VStack {
                DatePicker("日期", selection: $date, displayedComponents: [.date, .hourAndMinute])
                    .datePickerStyle(.wheel)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                Spacer()
            }
            .padding(.top, 10)
            .navigationTitle("选择时间")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { showDateSheet = false }
                }
            }
        }
        .presentationDetents([.height(340)])
    }

    // MARK: - 键盘处理

    private func pressDigit(_ digit: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if digit == "00" {
            if amountText == "0" { return }
            appendDigit("0")
            appendDigit("0")
            return
        }
        appendDigit(digit)
    }

    private func appendDigit(_ digit: String) {
        if amountText == "0" {
            amountText = digit
            return
        }
        let parts = amountText.split(separator: ".", omittingEmptySubsequences: false)
        if parts.count == 2 {
            if parts[1].count >= 2 { return }
            amountText += digit
        } else {
            if amountText.count >= 8 { return }
            amountText += digit
        }
    }

    private func pressDot() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if amountText.contains(".") { return }
        amountText += "."
    }

    private func pressDelete() {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if amountText.count <= 1 {
            amountText = "0"
        } else {
            amountText.removeLast()
        }
    }

    // MARK: - 保存 / 删除

    private func save() {
        guard canSave else { return }
        let book = currentBook
        let trimmedNote = note.trimmingCharacters(in: .whitespacesAndNewlines)

        if let old = ctx.entry {
            removeEntry(old)
        }

        if kind == .transfer {
            let groupID = UUID()
            guard let from = selectedAccount, let to = toAccount else { return }
            let outEntry = LedgerEntry(
                amount: amount,
                date: date,
                note: trimmedNote.isEmpty ? "转账至 \(to.name)" : trimmedNote,
                category: nil,
                account: from,
                book: book,
                excludeFromStats: true,
                transferGroupID: groupID,
                transferFlow: -1,
                rawKind: .transfer
            )
            let inEntry = LedgerEntry(
                amount: amount,
                date: date,
                note: trimmedNote.isEmpty ? "来自 \(from.name)" : trimmedNote,
                category: nil,
                account: to,
                book: book,
                excludeFromStats: true,
                transferGroupID: groupID,
                transferFlow: 1,
                rawKind: .transfer
            )
            modelContext.insert(outEntry)
            modelContext.insert(inEntry)
            try? modelContext.save()
            appState.showToast("已记录转账")
        } else {
            let type: TransactionType = kind == .income ? .income : .expense
            let newEntry = LedgerEntry(
                amount: amount,
                type: type,
                date: date,
                note: trimmedNote,
                category: selectedCategory,
                account: selectedAccount,
                book: book,
                excludeFromStats: false,
                transferGroupID: nil,
                transferFlow: 0,
                rawKind: kind
            )
            modelContext.insert(newEntry)
            try? modelContext.save()
            appState.showToast(ctx.entry == nil ? "已记账 " + amount.currencyText : "已更新")
        }
        dismiss()
    }

    private func removeEntry(_ entry: LedgerEntry) {
        if let groupID = entry.transferGroupID {
            deleteTransferGroup(groupID)
        } else {
            modelContext.delete(entry)
        }
    }

    private func deleteTransferGroup(_ groupID: UUID) {
        let all = (try? modelContext.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        for item in all where item.transferGroupID == groupID {
            modelContext.delete(item)
        }
    }

    private func deleteCurrent() {
        guard let entry = ctx.entry else { return }
        removeEntry(entry)
        try? modelContext.save()
        dismiss()
        appState.showToast("已删除")
    }

    // MARK: - 工具

    static func cleanAmount(_ value: Double) -> String {
        var text = String(format: "%.2f", value)
        while text.hasSuffix("0") { text.removeLast() }
        if text.hasSuffix(".") { text.removeLast() }
        return text.isEmpty ? "0" : text
    }
}
