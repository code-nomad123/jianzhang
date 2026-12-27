import SwiftUI
import Speech
import AVFoundation

final class SpeechRecognizer: ObservableObject {
    @Published var transcript = ""
    @Published var isRecording = false
    @Published var status = ""
    @Published var errorMessage: String? = nil

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var tapInstalled = false
    private var finishing = false

    func reset() {
        transcript = ""
        status = ""
        errorMessage = nil
    }

    func start() {
        errorMessage = nil
        transcript = ""
        status = "正在准备…"
        SFSpeechRecognizer.requestAuthorization { [weak self] authStatus in
            DispatchQueue.main.async {
                guard let self else { return }
                guard authStatus == .authorized else {
                    self.status = ""
                    self.errorMessage = "没有语音识别权限。请到 设置 → 隐私与安全性 → 语音识别 打开「猪猪简账」。"
                    return
                }
                AVAudioApplication.requestRecordPermission { granted in
                    DispatchQueue.main.async {
                        guard granted else {
                            self.status = ""
                            self.errorMessage = "没有麦克风权限。请到 设置 → 隐私与安全性 → 麦克风 打开「猪猪简账」。"
                            return
                        }
                        self.beginRecording()
                    }
                }
            }
        }
    }

    private func beginRecording() {
        guard let recognizer, recognizer.isAvailable else {
            status = ""
            errorMessage = "语音识别暂时不可用，请稍后再试。"
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let newRequest = SFSpeechAudioBufferRecognitionRequest()
            newRequest.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition {
                newRequest.requiresOnDeviceRecognition = true
            }
            request = newRequest

            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            if tapInstalled {
                inputNode.removeTap(onBus: 0)
                tapInstalled = false
            }
            inputNode.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
                newRequest.append(buffer)
            }
            tapInstalled = true
            engine.prepare()
            try engine.start()
            isRecording = true
            status = "正在听，请说…"

            task = recognizer.recognitionTask(with: newRequest) { [weak self] result, error in
                DispatchQueue.main.async {
                    guard let self else { return }
                    if let result {
                        self.transcript = result.bestTranscription.formattedString
                        if result.isFinal {
                            self.finish()
                        }
                    }
                    if error != nil, self.isRecording {
                        self.finish()
                    }
                }
            }
        } catch {
            errorMessage = "启动录音失败：\(error.localizedDescription)"
            finish()
        }
    }

    func stop() {
        finish()
    }

    private func finish() {
        guard !finishing else { return }
        finishing = true
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        request?.endAudio()
        request = nil
        task?.cancel()
        task = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        isRecording = false
        finishing = false
        if transcript.isEmpty {
            status = "没听清，再试一次吧"
        } else {
            status = "识别完成"
        }
    }
}

struct VoiceRecordSheet: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var speech = SpeechRecognizer()

    let onText: (String) -> Void

    var body: some View {
        VStack(spacing: 16) {
            Spacer(minLength: 8)
            Text("语音记账")
                .font(.k(20, .bold))
                .foregroundStyle(KTheme.textPrimary)

            Text(speech.isRecording ? "正在听，请说，比如「午饭 25 微信」" : (speech.status.isEmpty ? "点下方按钮开始说话" : speech.status))
                .font(.k(13, .semibold))
                .foregroundStyle(KTheme.textSecondary)

            ZStack {
                Circle()
                    .fill(KTheme.primary.opacity(speech.isRecording ? 0.16 : 0.08))
                    .frame(width: 116, height: 116)
                Image(systemName: speech.isRecording ? "waveform" : "mic.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(KTheme.primary)
            }
            .padding(.vertical, 6)

            Text(speech.transcript.isEmpty ? "支持一句话多笔：「午饭 25，地铁 4 块」" : speech.transcript)
                .font(.k(speech.transcript.isEmpty ? 13 : 17, .semibold))
                .foregroundStyle(speech.transcript.isEmpty ? KTheme.textSecondary : KTheme.textPrimary)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
                .padding(.horizontal, 24)
                .frame(maxWidth: .infinity, minHeight: 66, alignment: .top)

            if let error = speech.errorMessage {
                Text(error)
                    .font(.k(12, .semibold))
                    .foregroundStyle(KTheme.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }

            Spacer(minLength: 8)

            HStack(spacing: 10) {
                Button {
                    speech.stop()
                    dismiss()
                } label: {
                    Text("取消")
                        .font(.k(15, .semibold))
                        .foregroundStyle(KTheme.textSecondary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
                .buttonStyle(.plain)

                if speech.isRecording {
                    Button {
                        speech.stop()
                    } label: {
                        Text("说完了")
                            .font(.k(15, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else if speech.transcript.isEmpty {
                    Button {
                        speech.start()
                    } label: {
                        Text("开始说话")
                            .font(.k(15, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                } else {
                    Button {
                        speech.reset()
                        speech.start()
                    } label: {
                        Text("重说")
                            .font(.k(15, .semibold))
                            .foregroundStyle(KTheme.textSecondary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    Button {
                        let text = speech.transcript
                        speech.stop()
                        onText(text)
                        dismiss()
                    } label: {
                        Text("用这句话记账")
                            .font(.k(15, .bold))
                            .foregroundStyle(Color.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 20)
        }
        .presentationDetents([.height(520)])
        .onAppear {
            speech.start()
        }
        .onDisappear {
            speech.stop()
        }
    }
}
