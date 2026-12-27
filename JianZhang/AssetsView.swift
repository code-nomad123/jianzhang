import SwiftUI
import SwiftData

/// “我的”页里的资产摘要卡（点进资产管理）
struct AssetSummaryCard: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var entries: [LedgerEntry]
    @Query private var savings: [SavingsRecord]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    private var balances: [(Account, Double)] {
        accounts.map { ($0, accountBalance($0, entries: entries, savings: savings)) }
    }

    private var netWorth: Double {
        balances.reduce(0) { $0 + $1.1 }
    }

    var body: some View {
        NavigationLink {
            AssetsView()
        } label: {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("净资产")
                        .font(.k(12, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Spacer()
                    Text("资产管理")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.primary)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KTheme.primary)
                }
                Text(netWorth.currencyText)
                    .font(.k(28, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(accounts) { account in
                            let balance = accountBalance(account, entries: entries, savings: savings)
                            HStack(spacing: 6) {
                                Text(account.icon)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(account.name)
                                        .font(.k(11, .semibold))
                                        .foregroundStyle(KTheme.textPrimary)
                                        .lineLimit(1)
                                    Text(balance.currencyText)
                                        .font(.k(12, .bold))
                                        .foregroundStyle(balance < 0 ? KTheme.red : KTheme.textPrimary)
                                        .monospacedDigit()
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 7)
                            .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            .padding(16)
            .background(Color.white)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .shadow(color: Color.black.opacity(0.05), radius: 16, x: 0, y: 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AssetsView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var entries: [LedgerEntry]
    @Query private var savings: [SavingsRecord]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    @State private var showNew = false
    @State private var editingAccount: Account? = nil

    private var sortedAccounts: [(Account, Double)] {
        accounts
            .map { ($0, accountBalance($0, entries: entries, savings: savings)) }
            .sorted { ($0.0.sortOrder, $0.0.createdAt) < ($1.0.sortOrder, $1.0.createdAt) }
    }

    private var totalAssets: Double {
        sortedAccounts.filter { $0.1 > 0 }.reduce(0) { $0 + $1.1 }
    }

    private var totalDebt: Double {
        sortedAccounts.filter { $0.1 < 0 }.reduce(0) { $0 + abs($1.1) }
    }

    private var netWorth: Double {
        sortedAccounts.reduce(0) { $0 + $1.1 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                summaryCard

                HStack(spacing: 10) {
                    Button {
                        appState.openRecord(RecordContext(kind: .expense))
                    } label: {
                        Label("记一笔", systemImage: "plus")
                            .font(.k(14, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        appState.openRecord(RecordContext(kind: .transfer))
                    } label: {
                        Label("转账", systemImage: "arrow.left.arrow.right")
                            .font(.k(14, .bold))
                            .foregroundStyle(KTheme.primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(KTheme.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }

                HStack {
                    Text("账户")
                        .font(.k(15, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                    Spacer()
                    Button {
                        showNew = true
                    } label: {
                        Label("新建账户", systemImage: "plus")
                            .font(.k(13, .semibold))
                            .foregroundStyle(KTheme.primary)
                    }
                    .buttonStyle(.plain)
                }

                if sortedAccounts.isEmpty {
                    KEmptyState(icon: "💳", text: "还没有账户，点「新建账户」添加")
                        .kCard(padding: 12, radius: 20)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(sortedAccounts.enumerated()), id: \.element.0.persistentModelID) { pair in
                            accountRow(pair.element.0, balance: pair.element.1)
                            if pair.offset < sortedAccounts.count - 1 {
                                Divider().background(KTheme.separator).padding(.vertical, 8)
                            }
                        }
                    }
                    .kCard(padding: 14, radius: 20)
                }

                Text("余额 = 初始余额 + 收入 − 支出 ± 转账 ± 攒钱目标存取；账户余额不受当前账本切换影响。")
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("资产管理")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showNew) {
            AccountEditorView(account: nil)
                .environmentObject(appState)
        }
        .sheet(item: $editingAccount) { account in
            AccountEditorView(account: account)
                .environmentObject(appState)
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("净资产")
                .font(.k(12, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            Text(netWorth.currencyText)
                .font(.k(32, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("总资产")
                        .font(.k(11, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Text(totalAssets.currencyText)
                        .font(.k(15, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Divider().frame(height: 30).background(KTheme.separator)
                VStack(alignment: .leading, spacing: 2) {
                    Text("负债")
                        .font(.k(11, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                    Text(totalDebt.currencyText)
                        .font(.k(15, .bold))
                        .foregroundStyle(KTheme.red)
                        .monospacedDigit()
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .kCard(padding: 18, radius: 24)
    }

    private func accountRow(_ account: Account, balance: Double) -> some View {
        Button {
            editingAccount = account
        } label: {
            HStack(spacing: 12) {
                Text(account.icon)
                    .font(.system(size: 20))
                    .frame(width: 40, height: 40)
                    .background(Color(hex: account.colorHex).opacity(0.15), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(account.name)
                        .font(.k(15, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .lineLimit(1)
                    Text(account.type.rawValue)
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                }
                Spacer()
                Text(balance.currencyText)
                    .font(.k(15, .bold))
                    .foregroundStyle(balance < 0 ? KTheme.red : KTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KTheme.textSecondary.opacity(0.6))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

struct AccountEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var accounts: [Account]
    @Query private var entries: [LedgerEntry]
    @Query private var rules: [RecurringRule]

    let account: Account?

    @State private var name = ""
    @State private var type: AccountType = .cash
    @State private var icon = "💵"
    @State private var colorHex = "#2F7BFF"
    @State private var balanceText = ""
    @State private var loaded = false
    @State private var showDeleteAlert = false

    private let colorOptions = ["#2F7BFF", "#7C6BFF", "#FF9F0A", "#34C759", "#FF5C9A", "#5AB8FF", "#8A90A0", "#FF7A3D"]

    var body: some View {
        NavigationStack {
            Form {
                Section("账户名称") {
                    TextField("例如：微信", text: $name)
                }
                Section("账户类型") {
                    Picker("类型", selection: $type) {
                        ForEach(AccountType.allCases, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                        ForEach(type.iconOptions, id: \.self) { item in
                            Button {
                                icon = item
                            } label: {
                                Text(item)
                                    .font(.k(24))
                                    .frame(width: 46, height: 46)
                                    .background(icon == item ? Color(hex: colorHex).opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(icon == item ? Color(hex: colorHex) : Color.clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section("颜色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                        ForEach(colorOptions, id: \.self) { hex in
                            Button {
                                colorHex = hex
                            } label: {
                                Circle()
                                    .fill(Color(hex: hex))
                                    .frame(width: 26, height: 26)
                                    .overlay(Circle().stroke(colorHex == hex ? KTheme.textPrimary : Color.clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section {
                    TextField("初始余额（可为负）", text: $balanceText)
                        .keyboardType(.numbersAndPunctuation)
                } header: {
                    Text("初始余额")
                } footer: {
                    Text("只算一次作为起点；之后余额由流水、转账和攒钱目标自动计算。")
                }
                if account != nil {
                    Section {
                        Button(role: .destructive) {
                            showDeleteAlert = true
                        } label: {
                            Text("删除账户")
                        }
                    } footer: {
                        Text(deleteHint)
                    }
                }
            }
            .navigationTitle(account == nil ? "新建账户" : "编辑账户")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let account {
                    name = account.name
                    type = account.type
                    icon = account.icon
                    colorHex = account.colorHex
                    balanceText = cleanAmountText(account.initialBalance)
                } else {
                    icon = type.defaultIcon
                }
            }
            .onChange(of: type) { _, newType in
                if !newType.iconOptions.contains(icon) {
                    icon = newType.defaultIcon
                }
            }
            .alert("删除这个账户？", isPresented: $showDeleteAlert) {
                Button("取消", role: .cancel) {}
                Button("删除", role: .destructive) { deleteAccount() }
            } message: {
                Text("相关的流水、固定收支和攒钱记录会保留，只是不再关联这个账户。")
            }
        }
    }

    private var deleteHint: String {
        let entryCount = entries.filter { $0.account?.persistentModelID == account?.persistentModelID }.count
        let ruleCount = rules.filter { $0.account?.persistentModelID == account?.persistentModelID }.count
        if entryCount == 0 && ruleCount == 0 {
            return "删除后不可恢复。"
        }
        return "有 \(entryCount) 笔流水、\(ruleCount) 条固定收支关联此账户，删除后它们会保留但不再显示账户名。"
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let balance = Double(balanceText) ?? 0
        if let account {
            account.name = trimmed
            account.typeRaw = type.rawValue
            account.icon = icon
            account.colorHex = colorHex
            account.initialBalance = balance
        } else {
            let order = (accounts.map(\.sortOrder).max() ?? 0) + 1
            modelContext.insert(
                Account(
                    name: trimmed,
                    initialBalance: balance,
                    type: type,
                    icon: icon,
                    colorHex: colorHex,
                    sortOrder: order
                )
            )
        }
        try? modelContext.save()
        appState.showToast("账户已保存")
        dismiss()
    }

    private func deleteAccount() {
        guard let account else { return }
        for entry in entries where entry.account?.persistentModelID == account.persistentModelID {
            entry.account = nil
        }
        for rule in rules where rule.account?.persistentModelID == account.persistentModelID {
            rule.account = nil
        }
        modelContext.delete(account)
        try? modelContext.save()
        appState.showToast("账户已删除")
        dismiss()
    }
}
