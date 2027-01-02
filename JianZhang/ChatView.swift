import SwiftUI
import SwiftData
import Foundation
import UIKit
import FoundationModels

// MARK: - 对话模型

struct AIChatTurn: Identifiable, Equatable {
    enum Role: Equatable { case user, assistant }

    let id: UUID
    let role: Role
    var text: String
    var thinking: String?
    var isPending: Bool
    var modelNote: String?

    init(
        id: UUID = UUID(),
        role: Role,
        text: String,
        thinking: String? = nil,
        isPending: Bool = false,
        modelNote: String? = nil
    ) {
        self.id = id
        self.role = role
        self.text = text
        self.thinking = thinking
        self.isPending = isPending
        self.modelNote = modelNote
    }
}

struct ChatSnapshot {
    let entries: [LedgerEntry]
    let budgets: [Budget]
    let goals: [Goal]
    let categories: [Category]
}

// MARK: - AI 后端（Apple 智能端侧大模型 + 本地规则回退）

enum ChatAI {
    struct ChatResult {
        let text: String
        let note: String
        var thinking: String? = nil
    }

    static let probeInstructions = "你是连通性测试助手，只回复「就绪」两个字，不要输出其他内容。"

    /// 当前可用的模型说明（显示在对话框标题下方）
    static var availabilityNote: String {
        if LLMStore.isConfigured {
            return "正在自检云端模型 · \(LLMStore.displayName)"
        }
        if #available(iOS 26.0, *) {
            let status = AppleChatModel.availability()
            if status.isAvailable { return "正在自检 Apple 智能模型…" }
        }
        return "本机不支持 Apple 智能，正在用本地规则 · 点这里接入免费云端模型"
    }

    static func shortError(_ error: Error) -> String {
        let text = String(describing: error).replacingOccurrences(of: "\n", with: " ")
        return text.count > 90 ? String(text.prefix(90)) + "…" : text
    }

    /// 打开对话框时自检一次：优先系统模型，其次已配置的云端模型
    @MainActor
    static func probe() async -> String {
        if #available(iOS 26.0, *) {
            let status = AppleChatModel.availability()
            if status.isAvailable {
                do {
                    let reply = try await AppleChatModel.respond(
                        instructions: probeInstructions,
                        prompt: "请回复：就绪"
                    )
                    let trimmed = reply.trimmingCharacters(in: .whitespacesAndNewlines)
                    return trimmed.isEmpty ? "系统模型返回空内容，改用本地规则分析" : "✓ 已接通 Apple 智能端侧模型"
                } catch {
                    // 系统模型失败时继续尝试云端模型
                }
            }
        }
        if LLMStore.isConfigured {
            do {
                let reply = try await CloudAI.chat(instructions: probeInstructions, prompt: "请回复：就绪")
                let trimmed = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty
                    ? "云端模型返回空内容，改用本地规则分析"
                    : "✓ 已接通云端模型 · \(LLMStore.displayName)"
            } catch {
                return "云端模型调用失败：\(shortError(error))，改用本地规则分析"
            }
        }
        if #available(iOS 26.0, *) {
            let status = AppleChatModel.availability()
            if !status.isAvailable {
                return (status.reason ?? "Apple 智能暂不可用，使用本地规则分析") + " · 点此接入免费云端模型"
            }
        }
        return "未配置云端模型 · 使用本地规则分析"
    }

    @MainActor
    static func answer(question: String, instructions: String, prompt: String, snapshot: ChatSnapshot) async -> ChatResult {
        var failure: String?
        if #available(iOS 26.0, *) {
            let status = AppleChatModel.availability()
            if status.isAvailable {
                let started = Date()
                do {
                    let text = try await AppleChatModel.respond(instructions: instructions, prompt: prompt)
                    let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !trimmed.isEmpty {
                        let ms = Int(Date().timeIntervalSince(started) * 1000)
                        return ChatResult(text: trimmed, note: "✓ Apple 智能端侧模型生成 · 本机 · \(ms)ms")
                    }
                    failure = "模型返回空内容"
                } catch {
                    failure = shortError(error)
                }
            } else {
                failure = status.reason ?? "系统模型不可用"
            }
        } else {
            failure = "系统低于 iOS 26"
        }

        if LLMStore.isConfigured {
            let started = Date()
            do {
                let reply = try await CloudAI.chat(instructions: instructions, prompt: prompt)
                let trimmed = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let ms = Int(Date().timeIntervalSince(started) * 1000)
                    let reasoning = reply.thinking?.trimmingCharacters(in: .whitespacesAndNewlines)
                    return ChatResult(
                        text: trimmed,
                        note: "✓ 云端模型 \(LLMStore.displayName) 生成 · \(ms)ms",
                        thinking: (reasoning?.isEmpty == false) ? reasoning : nil
                    )
                }
                failure = "云端模型返回空内容"
            } catch {
                failure = "云端：" + shortError(error)
            }
        }

        let fallback = LocalAssistant.answer(
            question: question,
            entries: snapshot.entries,
            budgets: snapshot.budgets,
            goals: snapshot.goals,
            categories: snapshot.categories
        )
        return ChatResult(text: fallback, note: "本地规则分析（未调用大模型：\(failure ?? "未配置模型")）")
    }
}

@available(iOS 26.0, *)
enum AppleChatModel {
    struct Status {
        let isAvailable: Bool
        let reason: String?
    }

    static func availability() -> Status {
        switch SystemLanguageModel.default.availability {
        case .available:
            return Status(isAvailable: true, reason: nil)
        case .unavailable(.deviceNotEligible):
            return Status(isAvailable: false, reason: "此设备不支持 Apple 智能，已使用本地分析")
        case .unavailable(.appleIntelligenceNotEnabled):
            return Status(isAvailable: false, reason: "开启 设置 → Apple 智能与 Siri 后可用大模型，当前为本地分析")
        case .unavailable(.modelNotReady):
            return Status(isAvailable: false, reason: "本地模型准备中，当前为本地分析")
        case .unavailable:
            return Status(isAvailable: false, reason: "Apple 智能暂不可用，当前为本地分析")
        }
    }

    static func respond(instructions: String, prompt: String) async throws -> String {
        let session = LanguageModelSession(instructions: instructions)
        let response = try await session.respond(to: prompt)
        return response.content
    }
}

// MARK: - 正在思考的跳动小点

private struct ThinkingDots: View {
    @State private var phase = 0.0

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<3, id: \.self) { index in
                Circle()
                    .fill(KTheme.purple)
                    .frame(width: 5, height: 5)
                    .opacity(0.35 + 0.65 * abs(sin(phase + Double(index) * 0.9)))
            }
        }
        .onAppear {
            withAnimation(.linear(duration: 1.1).repeatForever(autoreverses: false)) {
                phase = .pi * 2
            }
        }
    }
}

// MARK: - 对话浮层（虚化背景 + 跟随键盘上移）

struct ChatOverlayView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(sort: \Book.sortOrder) private var books: [Book]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var budgets: [Budget]
    @Query(sort: \Goal.sortOrder) private var goals: [Goal]

    @State private var turns: [AIChatTurn] = []
    @State private var input = ""
    @State private var isResponding = false
    @State private var keyboardHeight: CGFloat = 0
    @State private var expandedThinking: Set<UUID> = []
    @State private var modelStatus: String = ChatAI.availabilityNote
    @State private var showModelSettings = false
    @FocusState private var inputFocused: Bool
    @StateObject private var speech = SpeechRecognizer()

    private let suggestions = ["记一笔 奶茶 20", "这个月花了多少？", "该怎么省？", "本月预算还剩多少？", "分析今年总账单", "哪些方面可以省钱"]

    private struct PromptBundle {
        let instructions: String
        let prompt: String
        let thinking: String
    }

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookEntries: [LedgerEntry] {
        let book = currentBook
        return entries.filter { bookMatches($0.book, book) }
    }

    private var bookBudgets: [Budget] {
        let book = currentBook
        return budgets.filter { bookMatches($0.book, book) }
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isResponding
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            Rectangle()
                .fill(.ultraThinMaterial)
                .overlay(Color(hex: "#0B1020").opacity(0.10))
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture {
                    inputFocused = false
                }

            VStack(spacing: 10) {
                if turns.isEmpty {
                    suggestionStack
                }
                panel
            }
            .padding(.horizontal, 12)
            .padding(.bottom, keyboardHeight > 0 ? keyboardHeight + 8 : 28)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue ?? .zero
            let screenHeight = UIScreen.main.bounds.height
            let height = max(0, screenHeight - frame.minY)
            withAnimation(.easeOut(duration: 0.25)) {
                keyboardHeight = height
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            withAnimation(.easeOut(duration: 0.25)) {
                keyboardHeight = 0
            }
        }
        .onAppear {
            speech.onFinish = { text in
                input = text
                send(text)
            }
            Task {
                let status = await ChatAI.probe()
                modelStatus = status
            }
            if let pending = appState.chatQuestion {
                appState.chatQuestion = nil
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    send(pending)
                }
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                if appState.showChat {
                    inputFocused = true
                }
            }
        }
        .onDisappear {
            speech.cancel()
        }
        .sheet(isPresented: $showModelSettings, onDismiss: {
            modelStatus = "正在自检模型…"
            Task { modelStatus = await ChatAI.probe() }
        }) {
            NavigationStack {
                ModelSettingsView(isSheet: true)
            }
        }
    }

    // MARK: - 推荐问题

    private var suggestionStack: some View {
        VStack(alignment: .leading, spacing: 10) {
            ForEach(suggestions, id: \.self) { item in
                Button {
                    send(item)
                } label: {
                    Text(item)
                        .font(.k(14, .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .kGlassSoft(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 8)
    }

    // MARK: - 对话框

    private var panel: some View {
        VStack(spacing: 0) {
            headerRow

            if !turns.isEmpty {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 12) {
                            ForEach(turns) { turn in
                                turnView(turn)
                                    .id(turn.id)
                            }
                        }
                        .padding(.horizontal, 4)
                        .padding(.top, 8)
                        .padding(.bottom, 8)
                    }
                    .scrollIndicators(.hidden)
                    .scrollDismissesKeyboard(.interactively)
                    .frame(maxHeight: 300)
                    .onChange(of: turns) { _, _ in
                        if let last = turns.last {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo(last.id, anchor: .bottom)
                            }
                        }
                    }
                }
            }

            inputArea
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .background(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .fill(.ultraThinMaterial)
                .overlay(
                    RoundedRectangle(cornerRadius: 30, style: .continuous)
                        .fill(Color.white.opacity(0.72))
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 30, style: .continuous)
                .stroke(
                    LinearGradient(
                        colors: [Color.white.opacity(0.95), Color.white.opacity(0.35)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    ),
                    lineWidth: 1
                )
        )
        .shadow(color: Color.black.opacity(0.12), radius: 24, x: 0, y: 10)
        .overlay(alignment: .topTrailing) {
            Text("🐷")
                .font(.system(size: 30))
                .padding(.trailing, 26)
                .offset(y: -30)
                .rotationEffect(.degrees(-6))
                .allowsHitTesting(false)
        }
    }

    private var headerRow: some View {
        HStack(spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text(turns.isEmpty ? "有什么要问我的？" : "猪猪助手")
                    .font(.k(20, .heavy))
                    .foregroundStyle(KTheme.textPrimary)
                Button {
                    showModelSettings = true
                } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(modelStatus)
                            .font(.k(10, .semibold))
                            .foregroundStyle(modelStatus.hasPrefix("✓") ? KTheme.green : (modelStatus.hasPrefix("正在") ? KTheme.textSecondary : KTheme.orange))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .minimumScaleFactor(0.8)
                        Image(systemName: "gearshape")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 4)

            Button {
                close()
                appState.openRecord()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "arrow.left.arrow.right")
                        .font(.system(size: 11, weight: .bold))
                    Text("手动记账")
                        .font(.k(12, .semibold))
                }
                .foregroundStyle(KTheme.textPrimary)
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .kGlassSoft(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                close()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(KTheme.textPrimary)
                    .frame(width: 32, height: 32)
                    .kGlassSoft(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 10)
    }

    // MARK: - 消息气泡

    @ViewBuilder
    private func turnView(_ turn: AIChatTurn) -> some View {
        if turn.role == .user {
            HStack {
                Spacer(minLength: 44)
                Text(turn.text)
                    .font(.k(14, .semibold))
                    .foregroundStyle(Color.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(
                        LinearGradient(
                            colors: [KTheme.primary, KTheme.primaryDeep],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                    )
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                if let thinking = turn.thinking, !thinking.isEmpty {
                    thinkingCard(thinking: thinking, turn: turn)
                }
                if turn.isPending {
                    HStack(spacing: 8) {
                        ThinkingDots()
                        Text("正在思考…")
                            .font(.k(13, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                    .padding(.vertical, 4)
                } else if !turn.text.isEmpty {
                    Text(turn.text)
                        .font(.k(14))
                        .foregroundStyle(KTheme.textPrimary)
                        .lineSpacing(4)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 11)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            Color.white.opacity(0.85),
                            in: RoundedRectangle(cornerRadius: 18, style: .continuous)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .stroke(Color.white.opacity(0.8), lineWidth: 1)
                        )
                }
                if let note = turn.modelNote, !note.isEmpty {
                    Text(note)
                        .font(.k(10, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                        .padding(.leading, 4)
                }
            }
        }
    }

    private func thinkingCard(thinking: String, turn: AIChatTurn) -> some View {
        let expanded = expandedThinking.contains(turn.id) || turn.isPending
        return VStack(alignment: .leading, spacing: 6) {
            Button {
                if turn.isPending { return }
                if expandedThinking.contains(turn.id) {
                    expandedThinking.remove(turn.id)
                } else {
                    expandedThinking.insert(turn.id)
                }
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: turn.isPending ? "sparkles" : "lightbulb.max.fill")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(KTheme.purple)
                    Text(turn.isPending ? "AI 思考中" : "AI 思考过程")
                        .font(.k(11, .bold))
                        .foregroundStyle(KTheme.textSecondary)
                    if !turn.isPending {
                        Image(systemName: expanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(KTheme.textSecondary)
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            if expanded {
                Text(thinking)
                    .font(.k(11))
                    .foregroundStyle(KTheme.textSecondary)
                    .lineSpacing(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            Color(hex: "#F4F1FF").opacity(0.92),
            in: RoundedRectangle(cornerRadius: 14, style: .continuous)
        )
    }

    // MARK: - 输入区

    private var inputArea: some View {
        VStack(alignment: .leading, spacing: 6) {
            ZStack(alignment: .topLeading) {
                if input.isEmpty {
                    Text(speech.isRecording ? "正在听，说完自动发送…" : "发消息记账或提问，如「记一笔 奶茶 20」")
                        .font(.k(15))
                        .foregroundStyle(KTheme.textSecondary.opacity(0.85))
                        .padding(.top, 10)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                }
                TextField("", text: $input, axis: .vertical)
                    .font(.k(15))
                    .lineLimit(1...4)
                    .focused($inputFocused)
                    .submitLabel(.send)
                    .onSubmit { send(input) }
                    .padding(.top, 8)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 4)

            HStack(spacing: 8) {
                if let error = speech.errorMessage {
                    Text(error)
                        .font(.k(10, .semibold))
                        .foregroundStyle(KTheme.red)
                        .lineLimit(2)
                        .padding(.leading, 4)
                }
                Spacer(minLength: 0)

                Button {
                    toggleVoice()
                } label: {
                    Image(systemName: speech.isRecording ? "stop.fill" : "mic.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(speech.isRecording ? KTheme.red : KTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .kGlassSoft(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    close()
                    appState.openRecord()
                } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(KTheme.textPrimary)
                        .frame(width: 34, height: 34)
                        .kGlassSoft(Circle())
                }
                .buttonStyle(.plain)

                Button {
                    send(input)
                } label: {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 15, weight: .heavy))
                        .foregroundStyle(Color.white)
                        .frame(width: 36, height: 36)
                        .background(
                            LinearGradient(
                                colors: canSend
                                    ? [KTheme.primary, KTheme.primaryDeep]
                                    : [KTheme.textSecondary.opacity(0.35), KTheme.textSecondary.opacity(0.35)],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            ),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .disabled(!canSend)
            }
        }
        .padding(.horizontal, 12)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(Color.white.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .stroke(Color.white.opacity(0.85), lineWidth: 1)
                )
        )
    }

    // MARK: - 动作

    private func close() {
        inputFocused = false
        speech.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            appState.showChat = false
        }
    }

    private func toggleVoice() {
        if speech.isRecording {
            speech.stop()
        } else {
            inputFocused = false
            speech.reset()
            speech.start()
        }
    }

    private func send(_ raw: String) {
        let question = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, !isResponding else { return }
        input = ""
        if recordFromChat(question) { return }
        let bundle = buildPrompt(question: question)
        let pendingID = UUID()
        let userTurn = AIChatTurn(role: .user, text: question)
        let placeholder = AIChatTurn(id: pendingID, role: .assistant, text: "", thinking: bundle.thinking, isPending: true)
        withAnimation(.easeInOut(duration: 0.2)) {
            turns.append(userTurn)
            turns.append(placeholder)
            expandedThinking.insert(pendingID)
        }
        isResponding = true

        let snapshot = ChatSnapshot(entries: bookEntries, budgets: bookBudgets, goals: goals, categories: categories)
        Task { @MainActor in
            let result = await ChatAI.answer(
                question: question,
                instructions: bundle.instructions,
                prompt: bundle.prompt,
                snapshot: snapshot
            )
            if let index = turns.firstIndex(where: { $0.id == pendingID }) {
                turns[index].text = result.text
                turns[index].isPending = false
                turns[index].modelNote = result.note
                if let extra = result.thinking, !extra.isEmpty {
                    let prefix = turns[index].thinking ?? ""
                    turns[index].thinking = prefix + (prefix.isEmpty ? "" : "\n") + "— 模型推理 —\n" + extra
                }
            }
            isResponding = false
        }
    }

    // MARK: - 对话式记账

    /// 识别「记一笔 奶茶 20」这类记账句子：直接用本地规则解析并写入流水，当场回复结果
    @discardableResult
    private func recordFromChat(_ question: String) -> Bool {
        guard ChatRecorder.looksLikeRecord(question) else { return false }
        let records = LocalParser.parse(ChatRecorder.clean(question), categories: categories, accounts: accounts)
        let userTurn = AIChatTurn(role: .user, text: question)

        guard !records.isEmpty else {
            let reply = AIChatTurn(
                role: .assistant,
                text: "要记的是哪一笔？带上金额和用途试试，比如「记一笔 奶茶 20」或「打车 28 微信」。",
                modelNote: "本地记账 · 没识别到金额"
            )
            withAnimation(.easeInOut(duration: 0.2)) {
                turns.append(userTurn)
                turns.append(reply)
            }
            return true
        }

        let bookName = currentBook?.name ?? "总账本"
        let detail = ChatRecorder.detailLines(records, accounts: accounts)
        let thinking = "识别为记账指令：\n" + detail.map { "· " + $0 }.joined(separator: "\n") + "\n写入账本「\(bookName)」。"
        let error = AutoRecorder.save(
            records,
            categories: categories,
            accounts: accounts,
            books: books,
            selectedBookUID: appState.selectedBookUID,
            modelContext: modelContext
        )

        let reply: AIChatTurn
        if let error {
            reply = AIChatTurn(
                role: .assistant,
                text: "没记上：\(error)。检查一下再试一次吧。",
                thinking: thinking,
                modelNote: "本地记账 · 保存失败"
            )
        } else {
            reply = AIChatTurn(
                role: .assistant,
                text: ChatRecorder.confirmText(records: records, bookName: bookName, detail: detail),
                thinking: thinking,
                modelNote: "✓ 已写入流水 · 本地解析记账（未调用大模型）"
            )
        }
        withAnimation(.easeInOut(duration: 0.2)) {
            turns.append(userTurn)
            turns.append(reply)
        }
        if error == nil {
            appState.showToast(AutoRecorder.toastText(for: records))
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: 550_000_000)
                appState.selectedTab = .home
                close()
            }
        }
        return true
    }

    // MARK: - 组装给模型的上下文

    private func buildPrompt(question: String) -> PromptBundle {
        let calendar = Calendar.current
        let now = Date.now
        let monthEntries = bookEntries.filter {
            $0.counted && calendar.isDate($0.date, equalTo: now, toGranularity: .month)
        }
        let expenses = monthEntries.filter { $0.kind == .expense }
        let incomes = monthEntries.filter { $0.kind == .income }
        let monthExpense = expenses.reduce(0) { $0 + $1.amount }
        let monthIncome = incomes.reduce(0) { $0 + $1.amount }
        let day = calendar.component(.day, from: now)
        let daysInMonth = calendar.range(of: .day, in: .month, for: now)?.count ?? 30
        let daysLeft = max(daysInMonth - day + 1, 1)

        var sums: [String: Double] = [:]
        for entry in expenses {
            sums[entry.category?.name ?? "未分类", default: 0] += entry.amount
        }
        let categorySums = sums.sorted { $0.value > $1.value }
        let categoryLines = categorySums.prefix(8).map { item in
            let share = monthExpense > 0 ? Int(item.value / monthExpense * 100) : 0
            return "\(item.key) \(item.value.currencyText)（\(share)%）"
        }.joined(separator: "、")

        let totalBudget = bookBudgets.first { $0.monthKey == now.monthKey && $0.category == nil && $0.limitAmount > 0 }
        var budgetLine = "本月未设置预算"
        var thinkingBudget: String
        if let totalBudget {
            let limit = totalBudget.limitAmount
            let remaining = limit - monthExpense
            let ratio = monthExpense / limit
            let todayStart = calendar.startOfDay(for: now)
            let spentBefore = expenses.filter { $0.date < todayStart }.reduce(0) { $0 + $1.amount }
            let allowance = max(0, (limit - spentBefore) / Double(daysLeft))
            let todayExpense = expenses.filter { calendar.isDateInToday($0.date) }.reduce(0) { $0 + $1.amount }
            budgetLine = "月预算 \(limit.currencyText)，已用 \(monthExpense.currencyText)（\(Int(min(ratio, 9.99) * 100))%），剩余 \(remaining.currencyText)；按剩余 \(daysLeft) 天（含今天）动态日预算 \(allowance.currencyText)，今日已花 \(todayExpense.currencyText)"
            thinkingBudget = "预算：已用 \(Int(min(ratio, 9.99) * 100))%，剩余 \(max(remaining, 0).currencyText)；今天可用约 \(max(allowance - todayExpense, 0).currencyText)。"
        } else {
            thinkingBudget = "预算：还没有设置本月预算。"
        }

        var monthly: [String] = []
        for offset in -2...0 {
            if let start = calendar.date(byAdding: .month, value: offset, to: now.monthStart),
               let end = calendar.date(byAdding: .month, value: 1, to: start) {
                let total = bookEntries.filter {
                    $0.counted && $0.kind == .expense && $0.date >= start && $0.date < end
                }.reduce(0) { $0 + $1.amount }
                monthly.append("\(start.monthKey) \(total.currencyText)")
            }
        }

        let yearStart = calendar.date(from: calendar.dateComponents([.year], from: now)) ?? now
        let yearExpense = bookEntries.filter {
            $0.counted && $0.kind == .expense && $0.date >= yearStart
        }.reduce(0) { $0 + $1.amount }
        let lastYearStart = calendar.date(byAdding: .year, value: -1, to: yearStart) ?? yearStart
        let lastYearExpense = bookEntries.filter {
            $0.counted && $0.kind == .expense && $0.date >= lastYearStart && $0.date < yearStart
        }.reduce(0) { $0 + $1.amount }

        let goalLines = goals.filter { !$0.isCompleted }.prefix(3).map { goal in
            "\(goal.name) 已存 \(goal.savedAmount.currencyText) / 目标 \(goal.targetAmount.currencyText)"
        }.joined(separator: "；")

        let dataText = """
        当前账本：\(currentBook?.name ?? "总账本")；今天：\(now.formatted(.dateTime.year().month().day().weekday()))。
        本月（\(now.monthKey)）支出 \(monthExpense.currencyText)（\(expenses.count) 笔），收入 \(monthIncome.currencyText)（\(incomes.count) 笔），结余 \((monthIncome - monthExpense).currencyText)，本月还剩 \(daysLeft) 天（含今天）。
        分类支出：\(categoryLines.isEmpty ? "暂无" : categoryLines)。
        预算：\(budgetLine)。
        近三个月支出：\(monthly.joined(separator: "、"))。
        今年累计支出：\(yearExpense.currencyText)；去年全年支出：\(lastYearExpense.currencyText)。
        进行中的攒钱目标：\(goalLines.isEmpty ? "无" : goalLines)。
        """

        let instructions = """
        你是记账 App《猪猪简账》内置的财务助手「猪猪」。用简体中文回答，语气亲切、简洁、务实。
        只能依据用户提供的账单数据回答，不要编造数据里没有的数字、分类或日期；没有记录的信息就直接说明没有记录。
        先给结论，再给 2-4 条具体可执行的建议；用户问金额时先写出准确金额。
        不要使用表格或复杂格式，用短句和「·」列点，总长度控制在 200 字以内。
        """

        let prompt = """
        【账单数据】
        \(dataText)

        【用户的问题】
        \(question)
        """

        var thinking = "已读取「\(currentBook?.name ?? "总账本")」本月 \(monthEntries.count) 笔计入统计的流水：支出 \(monthExpense.currencyText)、收入 \(monthIncome.currencyText)、结余 \((monthIncome - monthExpense).currencyText)。\n"
        if let top = categorySums.first {
            let share = monthExpense > 0 ? Int(top.value / monthExpense * 100) : 0
            var rest: [String] = []
            for item in categorySums.dropFirst().prefix(2) {
                rest.append("\(item.key) \(item.value.currencyText)")
            }
            thinking += "支出最高的是「\(top.key)」\(top.value.currencyText)，占 \(share)%" + (rest.isEmpty ? "。" : "；其次：" + rest.joined(separator: "、") + "。") + "\n"
        }
        thinking += thinkingBudget

        return PromptBundle(instructions: instructions, prompt: prompt, thinking: thinking)
    }
}

// MARK: - 聊天记账指令识别

enum ChatRecorder {
    private static let cleanPrefixes = [
        "帮我记一笔", "帮我记一下", "帮我记个", "帮我记", "记一笔", "记一下", "记一个",
        "记个", "记下", "记一记", "新增一笔", "添加一笔", "加一笔", "记录一下", "记好", "记账", "记帐"
    ]

    private static let questionWords = [
        "多少", "几笔", "几个", "几块", "怎么", "为什么", "为啥", "哪", "什么", "吗", "呢", "嘛",
        "？", "?", "分析", "建议", "能不能", "可不可以", "是不是", "要不要", "值不值",
        "还剩", "剩", "余额", "预算", "计划", "目标", "复盘", "统计", "账单", "流水", "趋势"
    ]

    private static let extraTriggers = [
        "花了", "花销", "消费", "买了", "入账", "发工资", "收到", "进账"
    ]

    /// 去掉「记一笔 / 帮我记一下」等前缀和结尾语气词，让备注更像正常流水
    static func clean(_ text: String) -> String {
        var result = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var changed = true
        while changed {
            changed = false
            for prefix in cleanPrefixes.sorted(by: { $0.count > $1.count }) where result.hasPrefix(prefix) {
                result = String(result.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
                changed = true
                break
            }
        }
        for suffix in ["吧", "呀", "哦", "。", "！", "!", "，", ","] where result.hasSuffix(suffix) {
            result = String(result.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return result
    }

    /// 判断一句话是不是记账指令：有金额、没有在提问，并且提到记账动作/分类/账户
    static func looksLikeRecord(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 60 else { return false }
        guard LocalParser.extractAmount(from: trimmed) != nil else { return false }
        for word in questionWords where trimmed.contains(word) { return false }
        if extraTriggers.contains(where: { trimmed.contains($0) }) { return true }
        if cleanPrefixes.contains(where: { trimmed.contains($0) }) { return true }
        if LocalParser.incomeKeywords.contains(where: { trimmed.contains($0) }) { return true }
        if LocalParser.categoryHints.contains(where: { trimmed.contains($0.keyword) }) { return true }
        if LocalParser.detectAccountName(in: trimmed) != nil { return true }
        return false
    }

    /// 每一笔的可读明细：支出 · 餐饮 · ¥20 · 现金 · 今天
    static func detailLines(_ records: [ParsedRecord], accounts: [Account]) -> [String] {
        let calendar = Calendar.current
        return records.map { record in
            let kindText = record.kind == .income ? "收入" : "支出"
            let categoryText = record.categoryName ?? (record.kind == .income ? "其他收入" : "其他")
            let accountText = record.accountName ?? "未指定"
            let dateText = calendar.isDateInToday(record.date) ? "今天" : record.date.formatted(.dateTime.month().day())
            return "\(kindText) · \(categoryText) · ¥\(cleanAmountText(record.amount)) · \(accountText) · \(dateText)"
        }
    }

    static func confirmText(records: [ParsedRecord], bookName: String, detail: [String]) -> String {
        if records.count == 1, let line = detail.first {
            return "已记下 ✅ \(line)\n已写入账本「\(bookName)」，会立刻计入本月统计。"
        }
        return "已记下 \(records.count) 笔 ✅ 已写入账本「\(bookName)」：\n" + detail.map { "· " + $0 }.joined(separator: "\n")
    }
}
