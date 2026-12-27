import SwiftUI
import SwiftData
import PhotosUI
import UIKit
import Vision

// MARK: - 文字识别

enum OCRService {
    /// 同步识别图片中的文字（在后台线程调用）
    static func recognizeText(in image: UIImage) -> String {
        guard let cgImage = image.cgImage else { return "" }
        let request = VNRecognizeTextRequest { _, _ in }
        request.recognitionLevel = .accurate
        request.recognitionLanguages = ["zh-Hans", "en-US"]
        request.usesLanguageCorrection = true
        let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
        do {
            try handler.perform([request])
        } catch {
            return ""
        }
        let observations = request.results ?? []
        return observations.compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
    }
}

// MARK: - 相机

struct CameraPicker: UIViewControllerRepresentable {
    let onImage: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onImage(image)
            }
            picker.dismiss(animated: true)
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            picker.dismiss(animated: true)
        }
    }
}

// MARK: - 截图识别记账页

struct OCRRecordSheet: View {
    let onFound: (RecordContext) -> Void

    @Environment(\.dismiss) private var dismiss
    @Query private var categories: [Category]
    @Query private var accounts: [Account]

    @State private var pickerItem: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var recognizedText = ""
    @State private var parsed: LocalParser.OCRResult?
    @State private var isWorking = false
    @State private var errorText: String?
    @State private var showCamera = false

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(spacing: 14) {
                    if let image {
                        previewCard(image)
                    }
                    if isWorking {
                        workingCard
                    } else if let result = parsed {
                        resultCard(result)
                    } else if let errorText {
                        errorCard(errorText)
                    } else if image == nil {
                        introCard
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
        }
        .background(AppBackground())
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task {
                if let data = try? await newItem.loadTransferable(type: Data.self), let loaded = UIImage(data: data) {
                    process(loaded)
                } else {
                    errorText = "读取照片失败，请重试。"
                }
            }
        }
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { captured in
                showCamera = false
                process(captured)
            }
            .ignoresSafeArea()
        }
    }

    private var header: some View {
        HStack {
            Text("截图识别")
                .font(.k(20, .bold))
                .foregroundStyle(KTheme.textPrimary)
            Spacer()
            Button {
                dismiss()
            } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(KTheme.textSecondary)
                    .frame(width: 34, height: 34)
                    .background(KTheme.chipBg, in: Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
        .padding(.bottom, 6)
    }

    private func previewCard(_ image: UIImage) -> some View {
        Image(uiImage: image)
            .resizable()
            .scaledToFit()
            .frame(maxHeight: 240)
            .frame(maxWidth: .infinity)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .kCard(padding: 8)
    }

    private var workingCard: some View {
        VStack(spacing: 12) {
            ProgressView()
                .tint(KTheme.primary)
            Text("正在识别图片里的文字…")
                .font(.k(14, .semibold))
                .foregroundStyle(KTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .kCard()
    }

    private var introCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("用账单截图记账")
                .font(.k(17, .bold))
                .foregroundStyle(KTheme.textPrimary)
            VStack(alignment: .leading, spacing: 8) {
                ruleLine("1", "在微信 / 支付宝 / 银行 App 里打开账单详情页并截屏")
                ruleLine("2", "点下方按钮选择这张截图")
                ruleLine("3", "识别金额、分类和账户，确认后点「去记账」")
            }
            Text("图片只在本机识别，不会上传。")
                .font(.k(12, .medium))
                .foregroundStyle(KTheme.textSecondary)
            photoButtons
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard()
    }

    private func ruleLine(_ index: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Text(index)
                .font(.k(12, .bold))
                .foregroundStyle(Color.white)
                .frame(width: 20, height: 20)
                .background(KTheme.primary, in: Circle())
            Text(text)
                .font(.k(13, .medium))
                .foregroundStyle(KTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var photoButtons: some View {
        VStack(spacing: 10) {
            PhotosPicker(selection: $pickerItem, matching: .images, photoLibrary: .shared()) {
                Text("从相册选截图")
                    .font(.k(15, .bold))
                    .foregroundStyle(Color.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)

            if UIImagePickerController.isSourceTypeAvailable(.camera) {
                Button {
                    showCamera = true
                } label: {
                    Text("直接拍一张")
                        .font(.k(15, .semibold))
                        .foregroundStyle(KTheme.primary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(KTheme.chipBg, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func resultCard(_ result: LocalParser.OCRResult) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("识别结果")
                .font(.k(17, .bold))
                .foregroundStyle(KTheme.textPrimary)

            VStack(spacing: 8) {
                resultRow("金额", "¥" + cleanAmountText(result.amount), highlight: true)
                resultRow("类型", result.kind == .income ? "收入" : "支出")
                resultRow("分类", result.categoryName ?? "未识别，去记账页选")
                resultRow("账户", result.accountName ?? "未识别，去记账页选")
                resultRow("备注", result.note.isEmpty ? "—" : result.note)
            }

            VStack(spacing: 10) {
                Button {
                    onFound(makeContext(result))
                    dismiss()
                } label: {
                    Text("去记账")
                        .font(.k(15, .bold))
                        .foregroundStyle(Color.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 13)
                        .background(KTheme.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                photoButtons
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard()
    }

    private func resultRow(_ title: String, _ value: String, highlight: Bool = false) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.k(13, .semibold))
                .foregroundStyle(KTheme.textSecondary)
                .frame(width: 40, alignment: .leading)
            Text(value)
                .font(.k(highlight ? 20 : 14, .bold))
                .foregroundStyle(highlight ? KTheme.red : KTheme.textPrimary)
                .lineLimit(2)
            Spacer(minLength: 0)
        }
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(KTheme.orange)
                Text(message)
                    .font(.k(14, .semibold))
                    .foregroundStyle(KTheme.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !recognizedText.isEmpty {
                DisclosureGroup("查看识别到的文字") {
                    Text(recognizedText)
                        .font(.k(12, .medium))
                        .foregroundStyle(KTheme.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
                .font(.k(12, .semibold))
                .foregroundStyle(KTheme.primary)
                .tint(KTheme.primary)
            }
            photoButtons
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .kCard()
    }

    private func process(_ loaded: UIImage) {
        image = loaded
        parsed = nil
        errorText = nil
        recognizedText = ""
        isWorking = true
        Task {
            let text = await Task.detached(priority: .userInitiated) {
                OCRService.recognizeText(in: loaded)
            }.value
            recognizedText = text
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                errorText = "照片里没有识别到文字，换一张账单截图试试。"
            } else if let result = LocalParser.parseOCR(text, categories: categories, accounts: accounts) {
                parsed = result
            } else {
                errorText = "识别到文字，但没找到账单金额。请用包含「付款金额 / 合计 / ¥」的账单详情页截图。"
            }
            isWorking = false
        }
    }

    private func makeContext(_ result: LocalParser.OCRResult) -> RecordContext {
        let kind: RecordKind = result.kind == .income ? .income : .expense
        let category = categories.first { $0.name == result.categoryName && $0.type == result.kind }
        let account = accounts.first { $0.name == result.accountName }
        return RecordContext(
            kind: kind,
            category: category,
            amountText: cleanAmountText(result.amount),
            account: account,
            note: result.note
        )
    }
}
