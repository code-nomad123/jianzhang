import SwiftUI
import SwiftData

/// 首页右上角的账单导入 / 导出入口
struct TransferView: View {
    @Query(sort: \LedgerEntry.date, order: .reverse) private var entries: [LedgerEntry]

    var body: some View {
        List {
            Section {
                NavigationLink {
                    ExportView()
                } label: {
                    Label("导出账单（CSV 文件）", systemImage: "square.and.arrow.up")
                }
                NavigationLink {
                    ImportView()
                } label: {
                    Label("导入账单（CSV 文件）", systemImage: "square.and.arrow.down")
                }
            } header: {
                Text("导入导出账单")
            } footer: {
                Text("共 \(entries.count) 笔流水。导出文件可存到“文件”App 或用表格软件打开；导入支持微信 / 支付宝导出的账单，也支持猪猪简账自己导出的 CSV（自动跳过疑似重复）。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(AppBackground())
        .navigationTitle("导入导出账单")
        .navigationBarTitleDisplayMode(.inline)
    }
}
