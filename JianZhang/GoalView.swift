import SwiftUI
import SwiftData

struct GoalListView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Goal.sortOrder) private var goals: [Goal]

    @State private var showNew = false
    @State private var editingGoal: Goal? = nil
    @State private var depositGoal: Goal? = nil
    @State private var deletingGoal: Goal? = nil

    private var activeGoals: [Goal] {
        goals.filter { !$0.isCompleted }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var doneGoals: [Goal] {
        goals.filter { $0.isCompleted }.sorted { $0.sortOrder < $1.sortOrder }
    }

    private var totalTarget: Double {
        activeGoals.reduce(0) { $0 + $1.targetAmount }
    }

    private var totalSaved: Double {
        activeGoals.reduce(0) { $0 + $1.savedAmount }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            summaryCard
            HStack {
                Text("进行中 · \(activeGoals.count)")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                Button {
                    showNew = true
                } label: {
                    Label("新建目标", systemImage: "plus")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.primary)
                }
                .buttonStyle(.plain)
            }
            if activeGoals.isEmpty {
                KEmptyState(icon: "🎯", text: "还没有攒钱目标\n给想买的东西定个小目标吧")
                    .frame(maxWidth: .infinity)
                    .kCard(padding: 12, radius: 20)
            } else {
                ForEach(activeGoals) { goal in
                    goalCard(goal)
                }
            }
            if !doneGoals.isEmpty {
                Text("已完成 · \(doneGoals.count)")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .padding(.top, 4)
                ForEach(doneGoals) { goal in
                    doneCard(goal)
                }
            }
        }
        .sheet(isPresented: $showNew) {
            GoalEditorView(goal: nil)
                .environmentObject(appState)
        }
        .sheet(item: $editingGoal) { goal in
            GoalEditorView(goal: goal)
                .environmentObject(appState)
        }
        .sheet(item: $depositGoal) { goal in
            SavingsRecordSheet(goal: goal)
                .environmentObject(appState)
        }
        .alert("删除这个目标？", isPresented: Binding(
            get: { deletingGoal != nil },
            set: { if !$0 { deletingGoal = nil } }
        )) {
            Button("取消", role: .cancel) { deletingGoal = nil }
            Button("删除", role: .destructive) {
                if let goal = deletingGoal {
                    modelContext.delete(goal)
                    try? modelContext.save()
                    appState.showToast("目标已删除")
                }
                deletingGoal = nil
            }
        } message: {
            Text("目标的存入记录会一并删除，不影响流水和账户余额。")
        }
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("攒钱目标")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                Text("已完成 \(doneGoals.count) 个")
                    .font(.k(12))
                    .foregroundStyle(KTheme.textSecondary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text(totalSaved.currencyText)
                    .font(.k(26, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                Text("已存 / 目标 \(totalTarget.currencyText)")
                    .font(.k(12))
                    .foregroundStyle(KTheme.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            KProgressBar(progress: totalTarget > 0 ? totalSaved / totalTarget : 0, tint: KTheme.primary, height: 10)
        }
        .kCard(padding: 16, radius: 22)
    }

    private func goalCard(_ goal: Goal) -> some View {
        let tint = Color(hex: goal.colorHex)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Text(goal.icon)
                    .font(.system(size: 22))
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(goal.name)
                        .font(.k(16, .bold))
                        .foregroundStyle(KTheme.textPrimary)
                        .lineLimit(1)
                    if let deadline = goal.deadline {
                        Text("截止 \(deadline.formatted(.dateTime.year().month().day()))")
                            .font(.k(11))
                            .foregroundStyle(KTheme.textSecondary)
                    } else {
                        Text("没有截止日期")
                            .font(.k(11))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                }
                Spacer()
                Menu {
                    Button("编辑目标") { editingGoal = goal }
                    Button(goal.isCompleted ? "恢复进行中" : "标记完成") {
                        goal.isCompleted.toggle()
                        try? modelContext.save()
                    }
                    Button("删除目标", role: .destructive) { deletingGoal = goal }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                        .frame(width: 32, height: 32)
                        .background(KTheme.chipBg, in: Circle())
                }
            }
            KProgressBar(progress: goal.progress, tint: tint, height: 10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(goal.savedAmount.currencyText) / \(goal.targetAmount.currencyText)")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text("已存 \(Int(goal.progress * 100))%")
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                }
                Spacer()
                Button {
                    depositGoal = goal
                } label: {
                    Text("存入 / 取出")
                        .font(.k(13, .bold))
                        .foregroundStyle(Color.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(tint, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .kCard(padding: 16, radius: 22)
    }

    private func doneCard(_ goal: Goal) -> some View {
        Button {
            editingGoal = goal
        } label: {
            HStack(spacing: 10) {
                Text(goal.icon)
                    .font(.system(size: 18))
                VStack(alignment: .leading, spacing: 1) {
                    Text(goal.name)
                        .font(.k(15, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .lineLimit(1)
                    Text("已存 \(goal.savedAmount.currencyText)")
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                }
                Spacer()
                Text("已完成")
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.green)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(KTheme.textSecondary.opacity(0.6))
            }
            .padding(.horizontal, 4)
            .padding(.vertical, 12)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .kCard(padding: 6, radius: 18)
    }
}

struct GoalEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query private var goals: [Goal]

    let goal: Goal?

    @State private var name = ""
    @State private var amountText = ""
    @State private var hasDeadline = false
    @State private var deadline = Date().addingTimeInterval(60 * 60 * 24 * 90)
    @State private var icon = "🎯"
    @State private var colorHex = "#2F7BFF"
    @State private var loaded = false

    private let iconOptions = ["🎯", "✈️", "💻", "📱", "🚗", "🏠", "🎁", "🛋️", "👗", "🎸", "🏋️", "📚", "💍", "🐱", "🎮", "🌍"]
    private let colorOptions = ["#2F7BFF", "#7C6BFF", "#FF9F0A", "#34C759", "#FF5C9A", "#5AB8FF", "#8A90A0", "#FF7A3D"]

    private var amount: Double { Double(amountText) ?? 0 }
    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty && amount > 0
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("目标名称") {
                    TextField("比如：换手机基金", text: $name)
                }
                Section("目标金额") {
                    TextField("例如 5000", text: $amountText)
                        .keyboardType(.decimalPad)
                }
                Section("截止日期") {
                    Toggle("设置截止日期", isOn: $hasDeadline)
                    if hasDeadline {
                        DatePicker("截止到", selection: $deadline, displayedComponents: .date)
                    }
                }
                Section("图标") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
                        ForEach(iconOptions, id: \.self) { item in
                            Button {
                                icon = item
                            } label: {
                                Text(item)
                                    .font(.k(22))
                                    .frame(width: 38, height: 38)
                                    .background(icon == item ? Color(hex: colorHex).opacity(0.16) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(icon == item ? Color(hex: colorHex) : Color.clear, lineWidth: 2)
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section("颜色") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 8) {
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
            }
            .navigationTitle(goal == nil ? "新建目标" : "编辑目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let goal {
                    name = goal.name
                    amountText = cleanAmountText(goal.targetAmount)
                    icon = goal.icon
                    colorHex = goal.colorHex
                    if let date = goal.deadline {
                        hasDeadline = true
                        deadline = date
                    }
                }
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, amount > 0 else { return }
        let deadlineValue: Date? = hasDeadline ? deadline : nil
        if let goal {
            goal.name = trimmed
            goal.targetAmount = amount
            goal.deadline = deadlineValue
            goal.icon = icon
            goal.colorHex = colorHex
        } else {
            let order = (goals.map(\.sortOrder).max() ?? 0) + 1
            let newGoal = Goal(
                name: trimmed,
                icon: icon,
                colorHex: colorHex,
                targetAmount: amount,
                deadline: deadlineValue,
                sortOrder: order
            )
            modelContext.insert(newGoal)
        }
        try? modelContext.save()
        appState.showToast("目标已保存")
        dismiss()
    }
}

struct SavingsRecordSheet: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Account.sortOrder) private var accounts: [Account]

    let goal: Goal

    @State private var amountText = ""
    @State private var direction: SavingsDirection = .deposit
    @State private var selectedAccount: Account? = nil
    @State private var note = ""
    @State private var accountTouched = false

    private var amount: Double { Double(amountText) ?? 0 }
    private var remaining: Double { max(goal.targetAmount - goal.savedAmount, 0) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 10) {
                        Text(goal.icon).font(.k(24))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(goal.name).font(.k(16, .bold))
                            Text("已存 \(goal.savedAmount.currencyText) / \(goal.targetAmount.currencyText)")
                                .font(.k(12))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                Section {
                    Picker("方向", selection: $direction) {
                        ForEach(SavingsDirection.allCases, id: \.self) { item in
                            Text(item.rawValue).tag(item)
                        }
                    }
                    .pickerStyle(.segmented)
                    TextField("金额", text: $amountText)
                        .keyboardType(.decimalPad)
                    Menu {
                        Button("不关联账户") { selectedAccount = nil; accountTouched = true }
                        ForEach(accounts) { account in
                            Button("\(account.icon) \(account.name)") { selectedAccount = account; accountTouched = true }
                        }
                    } label: {
                        HStack {
                            Text("来源 / 去向账户")
                                .foregroundStyle(KTheme.textPrimary)
                            Spacer()
                            Text(selectedAccount.map { "\($0.icon) \($0.name)" } ?? "不关联账户")
                                .foregroundStyle(KTheme.textSecondary)
                        }
                    }
                    TextField("备注（可选）", text: $note)
                } footer: {
                    Text(direction == .deposit ? "存入目标会从所关联账户里扣减相同金额（不算支出）。" : "从目标取出会加回所关联账户（不算收入）。")
                }
            }
            .navigationTitle("存入 / 取出")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(amount <= 0)
                }
            }
            .onAppear {
                if !accountTouched && selectedAccount == nil {
                    selectedAccount = accounts.first
                }
            }
        }
    }

    private func save() {
        guard amount > 0 else { return }
        let record = SavingsRecord(
            amount: amount,
            direction: direction,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            goal: goal,
            account: selectedAccount
        )
        modelContext.insert(record)
        try? modelContext.save()
        appState.showToast(direction == .deposit ? "已存入 \(amount.currencyText)" : "已取出 \(amount.currencyText)")
        dismiss()
    }
}
