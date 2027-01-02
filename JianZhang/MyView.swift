import SwiftUI
import SwiftData

struct MyView: View {
    @EnvironmentObject private var appState: AppState
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var recordedDays: Int {
        let calendar = Calendar.current
        return Set(entries.map { calendar.startOfDay(for: $0.date) }).count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 10) {
                        Button {
                            appState.showSidebar = true
                        } label: {
                            Image(systemName: "line.3.horizontal")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(KTheme.textPrimary)
                                .frame(width: 36, height: 36)
                                .contentShape(Circle())
                                .kGlass(Circle(), interactive: true)
                        }
                        .buttonStyle(.plain)
                        Text("我的")
                            .font(.k(28, .heavy))
                            .foregroundStyle(KTheme.textPrimary)
                    }
                    .padding(.top, 6)
                    statsCard
                    AssetSummaryCard()
                    booksCard
                    toolsCard
                    aboutCard
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
            .toolbar(.hidden, for: .navigationBar)
        }
    }

    private var statsCard: some View {
        HStack(spacing: 12) {
            statItem(title: "已记账", value: "\(recordedDays) 天")
            Divider().frame(height: 34).background(KTheme.separator)
            statItem(title: "总流水", value: "\(entries.count) 笔")
            Divider().frame(height: 34).background(KTheme.separator)
            statItem(title: "账本", value: "\(books.count) 个")
        }
        .kCard(padding: 16, radius: 22)
    }

    private func statItem(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.k(11, .semibold))
                .foregroundStyle(KTheme.textSecondary)
            Text(value)
                .font(.k(18, .heavy))
                .foregroundStyle(KTheme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var booksCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("账本")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                NavigationLink {
                    BooksManageView()
                } label: {
                    Text("管理")
                        .font(.k(13, .semibold))
                        .foregroundStyle(KTheme.primary)
                }
                .buttonStyle(.plain)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(books) { book in
                        bookChip(book)
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
        .kCard(padding: 16, radius: 22)
    }

    private func bookChip(_ book: Book) -> some View {
        let selected = book.uid == currentBook?.uid
        return Button {
            appState.selectedBookUID = book.uid.uuidString
        } label: {
            HStack(spacing: 6) {
                Text(book.icon).font(.k(15))
                VStack(alignment: .leading, spacing: 1) {
                    Text(book.name)
                        .font(.k(13, .bold))
                        .foregroundStyle(selected ? Color.white : KTheme.textPrimary)
                        .lineLimit(1)
                    Text(selected ? "当前账本" : "点击切换")
                        .font(.k(10, .semibold))
                        .foregroundStyle(selected ? Color.white.opacity(0.85) : KTheme.textSecondary)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                selected ? Color(hex: book.colorHex) : KTheme.chipBg,
                in: RoundedRectangle(cornerRadius: 14, style: .continuous)
            )
        }
        .buttonStyle(.plain)
    }

    private var toolsCard: some View {
        VStack(spacing: 0) {
            NavigationLink {
                AssetsView()
            } label: {
                toolRow(icon: "💰", title: "资产管理", subtitle: "账户余额、净资产与信用卡欠款")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                JournalView()
            } label: {
                toolRow(icon: "📝", title: "手账", subtitle: "记待办、日记、想法和心情")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                ImportView()
            } label: {
                toolRow(icon: "📥", title: "账单导入", subtitle: "导入微信 / 支付宝 CSV 账单")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            Button {
                appState.openChat()
            } label: {
                toolRow(icon: "🤖", title: "猪猪 AI 助手", subtitle: "系统模型 / 免费云端模型 / 本地规则回退")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                ModelSettingsView()
            } label: {
                toolRow(icon: "🧠", title: "AI 模型设置", subtitle: "接入免费云端大模型（智谱 / 硅基流动等）")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                CategoryListView()
            } label: {
                toolRow(icon: "🏷️", title: "分类管理", subtitle: "增删分类、图标颜色与归档")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                AccountListView()
            } label: {
                toolRow(icon: "💳", title: "账户管理", subtitle: "旧版账户入口（新记账请用资产管理）")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                ExportView()
            } label: {
                toolRow(icon: "📤", title: "导出数据", subtitle: "导出 CSV 流水")
            }
            .buttonStyle(.plain)

            Divider().background(KTheme.separator).padding(.vertical, 2)

            NavigationLink {
                BackupView()
            } label: {
                toolRow(icon: "🗂️", title: "备份与恢复", subtitle: "导出 / 导入完整数据 JSON")
            }
            .buttonStyle(.plain)
        }
        .kCard(padding: 14, radius: 22)
    }

    private func toolRow(icon: String, title: String, subtitle: String) -> some View {
        HStack(spacing: 12) {
            Text(icon)
                .font(.system(size: 18))
                .frame(width: 38, height: 38)
                .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 11, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.k(15, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                Text(subtitle)
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(KTheme.textSecondary.opacity(0.6))
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("关于猪猪简账")
                    .font(.k(15, .bold))
                    .foregroundStyle(KTheme.textPrimary)
                Spacer()
                Text("v1.17")
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.textSecondary)
            }
            Text("数据只保存在这台手机上，不联网、无账号。免费签名 7 天到期，到期前保持电脑端 Sideloadly 运行即可自动续签。")
                .font(.k(12))
                .foregroundStyle(KTheme.textSecondary)
                .lineSpacing(2)
        }
        .kCard(padding: 16, radius: 22)
    }
}

// MARK: - 账本管理

struct BooksManageView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var entries: [LedgerEntry]

    @State private var showNew = false

    var body: some View {
        List {
            Section {
                ForEach(books) { book in
                    NavigationLink {
                        BookEditorView(book: book)
                    } label: {
                        HStack(spacing: 10) {
                            Text(book.icon)
                                .font(.k(20))
                                .frame(width: 38, height: 38)
                                .background(Color(hex: book.colorHex).opacity(0.15), in: RoundedRectangle(cornerRadius: 11, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 6) {
                                    Text(book.name)
                                        .font(.k(15, .semibold))
                                    if book.isDefault {
                                        Text("默认")
                                            .font(.k(10, .bold))
                                            .foregroundStyle(KTheme.primary)
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(KTheme.primary.opacity(0.1), in: Capsule())
                                    }
                                }
                                Text("\(entryCount(book)) 笔流水")
                                    .font(.k(11))
                                    .foregroundStyle(KTheme.textSecondary)
                            }
                        }
                    }
                }
            } footer: {
                Text("进入账本可改名、换图标和删除；删除账本时其中的流水与预算会迁移到默认账本。")
            }
        }
        .navigationTitle("账本管理")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNew = true
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showNew) {
            BookEditorView(book: nil)
                .environmentObject(appState)
        }
    }

    private func entryCount(_ book: Book) -> Int {
        entries.filter { $0.book?.uid == book.uid }.count
    }
}

// MARK: - 账本编辑

struct BookEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query private var entries: [LedgerEntry]
    @Query private var budgets: [Budget]

    let book: Book?

    @State private var name = ""
    @State private var icon = "🍀"
    @State private var colorHex = "#2F7BFF"
    @State private var isDefault = false
    @State private var loaded = false
    @State private var showDeleteAlert = false

    private let iconOptions = ["🍀", "💼", "🏠", "✈️", "🐱", "💰", "📚", "🎮", "🍜", "❤️"]
    private let colorOptions = ["#2F7BFF", "#7C6BFF", "#FF9F0A", "#34C759", "#FF5C9A", "#5AB8FF", "#8A90A0", "#FF7A3D"]

    var body: some View {
        Form {
            Section("名称") {
                TextField("账本名称", text: $name)
            }
            Section("图标") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 5), spacing: 10) {
                    ForEach(iconOptions, id: \.self) { item in
                        Button {
                            icon = item
                        } label: {
                            Text(item)
                                .font(.k(24))
                                .frame(width: 48, height: 48)
                                .background(icon == item ? KTheme.primary.opacity(0.14) : Color.clear, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .stroke(icon == item ? KTheme.primary : Color.clear, lineWidth: 2)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("颜色") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 8), spacing: 10) {
                    ForEach(colorOptions, id: \.self) { hex in
                        Button {
                            colorHex = hex
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 28, height: 28)
                                .overlay(Circle().stroke(colorHex == hex ? KTheme.textPrimary : Color.clear, lineWidth: 2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            Section {
                Toggle("设为默认账本", isOn: $isDefault)
                if book != nil {
                    Button(role: .destructive) {
                        showDeleteAlert = true
                    } label: {
                        Text("删除账本")
                    }
                    .disabled(books.count <= 1)
                }
            } footer: {
                if books.count <= 1 {
                    Text("至少保留一个账本")
                }
            }
        }
        .navigationTitle(book == nil ? "新建账本" : "编辑账本")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            if let book {
                name = book.name
                icon = book.icon
                colorHex = book.colorHex
                isDefault = book.isDefault
            }
        }
        .alert("删除这个账本？", isPresented: $showDeleteAlert) {
            Button("取消", role: .cancel) {}
            Button("删除", role: .destructive) { deleteBook() }
        } message: {
            Text("账本里的流水和预算会迁移到默认账本，不会丢数据。")
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let book {
            book.name = trimmed
            book.icon = icon
            book.colorHex = colorHex
            if isDefault {
                setAsDefault(book)
            } else {
                book.isDefault = false
                if !books.contains(where: { $0.isDefault && $0.uid != book.uid }) {
                    book.isDefault = true
                }
            }
        } else {
            let order = (books.map(\.sortOrder).max() ?? 0) + 1
            let newBook = Book(name: trimmed, icon: icon, colorHex: colorHex, sortOrder: order, isDefault: false)
            modelContext.insert(newBook)
            if isDefault || books.isEmpty {
                setAsDefault(newBook, include: books + [newBook])
            }
            if isDefault || appState.selectedBookUID.isEmpty {
                appState.selectedBookUID = newBook.uid.uuidString
            }
        }
        try? modelContext.save()
        appState.showToast("账本已保存")
        dismiss()
    }

    private func setAsDefault(_ target: Book, include: [Book]? = nil) {
        let all = include ?? books
        for item in all {
            item.isDefault = item.uid == target.uid
        }
        target.isDefault = true
    }

    private func deleteBook() {
        guard let book, books.count > 1 else { return }
        guard let fallback = books.first(where: { $0.uid != book.uid && $0.isDefault }) ?? books.first(where: { $0.uid != book.uid }) else { return }
        for entry in entries where entry.book?.uid == book.uid {
            entry.book = fallback
        }
        for budget in budgets where budget.book?.uid == book.uid {
            budget.book = fallback
        }
        if book.isDefault {
            fallback.isDefault = true
        }
        if appState.selectedBookUID == book.uid.uuidString {
            appState.selectedBookUID = fallback.uid.uuidString
        }
        modelContext.delete(book)
        try? modelContext.save()
        appState.showToast("账本已删除，数据已迁移")
        dismiss()
    }
}
