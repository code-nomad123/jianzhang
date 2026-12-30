import SwiftUI

/// AI 模型设置：接入免费/低价云端大模型（OpenAI 兼容接口）
struct ModelSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    var isSheet = false

    @State private var provider: LLMProvider = .zhipu
    @State private var baseURL = ""
    @State private var model = ""
    @State private var apiKey = ""
    @State private var showKey = false
    @State private var isTesting = false
    @State private var testResult: String?

    var body: some View {
        Form {
            Section {
                Picker("服务商", selection: $provider) {
                    ForEach(LLMProvider.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                Text(provider.hint)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            } header: {
                Text("云端大模型（不花钱方案：智谱 GLM-4-Flash / 硅基流动免费模型）")
            }

            Section("连接参数") {
                TextField("Base URL", text: $baseURL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("模型名", text: $model)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                HStack {
                    if showKey {
                        TextField("API Key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("API Key", text: $apiKey)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }
                    Button {
                        showKey.toggle()
                    } label: {
                        Image(systemName: showKey ? "eye.slash" : "eye")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.borderless)
                }
            }

            Section {
                Button {
                    saveAndTest()
                } label: {
                    HStack {
                        Text(isTesting ? "正在测试…" : "保存并测试连接")
                        if isTesting {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(isTesting)
                if let testResult {
                    Text(testResult)
                        .font(.footnote)
                        .foregroundStyle(testResult.hasPrefix("✓") ? Color.green : Color.orange)
                }
            } footer: {
                Text("本机 Apple 智能不可用时会走这里配置的云端模型；没有配置则用内置本地规则回答。只发送汇总统计（月度收支、分类合计、预算、近3月支出等）和你的问题，不发送单条流水与备注。")
            }

            Section {
                Button("清除云端配置", role: .destructive) {
                    LLMStore.apiKey = ""
                    apiKey = ""
                    testResult = "已清除 API Key；未配置云端模型时使用本地规则分析"
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground().ignoresSafeArea())
        .navigationTitle("AI 模型设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .onAppear {
            provider = LLMStore.provider
            baseURL = LLMStore.baseURL.isEmpty ? provider.baseURL : LLMStore.baseURL
            model = LLMStore.model.isEmpty ? provider.model : LLMStore.model
            apiKey = LLMStore.apiKey
        }
        .onChange(of: provider) { _, newValue in
            baseURL = newValue.baseURL
            model = newValue.model
            testResult = nil
        }
    }

    private func saveAndTest() {
        LLMStore.provider = provider
        LLMStore.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        LLMStore.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        LLMStore.apiKey = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        isTesting = true
        testResult = nil
        Task { @MainActor in
            do {
                let reply = try await CloudAI.chat(
                    instructions: ChatAI.probeInstructions,
                    prompt: "请回复：就绪"
                )
                let text = reply.content.trimmingCharacters(in: .whitespacesAndNewlines)
                testResult = text.isEmpty ? "模型返回空内容，请检查模型名" : "✓ 连接成功，模型回复：\(text.prefix(24))"
            } catch {
                testResult = "调用失败：\(ChatAI.shortError(error))"
            }
            isTesting = false
        }
    }
}
