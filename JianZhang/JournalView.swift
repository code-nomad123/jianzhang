import SwiftUI
import SwiftData

let kMoodEmojis = ["😊", "🥰", "😌", "😐", "😔", "😤", "😭"]
let kMoodLabels = ["开心", "幸福", "平静", "一般", "低落", "生气", "难过"]

struct JournalView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \NoteItem.createdAt, order: .reverse) private var notes: [NoteItem]
    @Query(sort: \Book.sortOrder) private var books: [Book]

    @State private var filter: NoteKind? = nil
    @State private var showNew = false
    @State private var editingNote: NoteItem? = nil
    @State private var deletingNote: NoteItem? = nil

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    private var bookNotes: [NoteItem] {
        let book = currentBook
        return notes.filter { bookMatches($0.book, book) }
    }

    private var filteredNotes: [NoteItem] {
        guard let filter else { return bookNotes }
        return bookNotes.filter { $0.kind == filter }
    }

    private var pendingTodoCount: Int {
        bookNotes.filter { $0.kind == .todo && !$0.isDone }.count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                filterChips
                if filteredNotes.isEmpty {
                    KEmptyState(icon: "📝", text: filter == nil ? "还没有记录\n记下待办、想法、心情吧" : "这个分类下还没有记录")
                } else {
                    ForEach(filteredNotes) { note in
                        noteCard(note)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .background(AppBackground())
        .navigationTitle("还可以记")
        .navigationBarTitleDisplayMode(.inline)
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
            NoteEditorView(note: nil)
                .environmentObject(appState)
        }
        .sheet(item: $editingNote) { note in
            NoteEditorView(note: note)
                .environmentObject(appState)
        }
        .alert("删除这条记录？", isPresented: Binding(
            get: { deletingNote != nil },
            set: { if !$0 { deletingNote = nil } }
        )) {
            Button("取消", role: .cancel) { deletingNote = nil }
            Button("删除", role: .destructive) {
                if let note = deletingNote {
                    modelContext.delete(note)
                    try? modelContext.save()
                    appState.showToast("已删除")
                }
                deletingNote = nil
            }
        } message: {
            Text("删除后无法恢复")
        }
    }

    private var filterChips: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                Button {
                    filter = nil
                } label: {
                    KChip(text: "全部", selected: filter == nil)
                }
                .buttonStyle(.plain)

                ForEach(NoteKind.allCases, id: \.self) { kind in
                    Button {
                        filter = kind
                    } label: {
                        let suffix = kind == .todo && pendingTodoCount > 0 ? " \(pendingTodoCount)" : ""
                        KChip(text: kind.rawValue + suffix, icon: kind.icon, selected: filter == kind, tint: Color(hex: kind.colorHex))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func noteCard(_ note: NoteItem) -> some View {
        let tint = Color(hex: note.kind.colorHex)
        return HStack(alignment: .top, spacing: 10) {
            Text(note.kind == .mood ? moodEmoji(note.mood) : note.kind.icon)
                .font(.system(size: 22))
                .frame(width: 40, height: 40)
                .background(tint.opacity(0.14), in: RoundedRectangle(cornerRadius: 12, style: .continuous))

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(note.kind == .mood ? (note.mood >= 0 && note.mood < kMoodLabels.count ? kMoodLabels[note.mood] : "心情") : note.kind.rawValue)
                        .font(.k(11, .bold))
                        .foregroundStyle(tint)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(tint.opacity(0.12), in: Capsule())
                    Spacer()
                    Text(note.date.formatted(.dateTime.month().day().hour().minute()))
                        .font(.k(11))
                        .foregroundStyle(KTheme.textSecondary)
                }
                Text(note.text.isEmpty ? (note.kind == .mood ? "今天的心情" : "（空）") : note.text)
                    .font(.k(15, .semibold))
                    .foregroundStyle(note.isDone ? KTheme.textSecondary : KTheme.textPrimary)
                    .strikethrough(note.isDone)
                    .fixedSize(horizontal: false, vertical: true)
                    .multilineTextAlignment(.leading)
            }

            if note.kind == .todo {
                Button {
                    note.isDone.toggle()
                    try? modelContext.save()
                } label: {
                    Image(systemName: note.isDone ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22))
                        .foregroundStyle(note.isDone ? KTheme.green : KTheme.textSecondary.opacity(0.6))
                }
                .buttonStyle(.plain)
            }
        }
        .kCard(padding: 14, radius: 20)
        .contextMenu {
            Button("编辑") { editingNote = note }
            Button("删除", role: .destructive) { deletingNote = note }
        }
    }
}

func moodEmoji(_ mood: Int) -> String {
    if mood >= 0 && mood < kMoodEmojis.count {
        return kMoodEmojis[mood]
    }
    return "😊"
}

struct NoteEditorView: View {
    @EnvironmentObject private var appState: AppState
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Book.sortOrder) private var books: [Book]

    let note: NoteItem?

    @State private var kind: NoteKind = .todo
    @State private var text = ""
    @State private var mood = 0
    @State private var loaded = false

    private var currentBook: Book? {
        resolveCurrentBook(books, appState.selectedBookUID)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("记什么") {
                    KPillSegmented(items: NoteKind.allCases, title: { $0.rawValue }, selection: $kind)
                        .listRowInsets(EdgeInsets())
                        .listRowBackground(Color.clear)
                }
                if kind == .mood {
                    Section("今天的心情") {
                        HStack(spacing: 6) {
                            ForEach(0..<kMoodEmojis.count, id: \.self) { index in
                                Button {
                                    mood = index
                                } label: {
                                    Text(kMoodEmojis[index])
                                        .font(.system(size: 26))
                                        .frame(maxWidth: .infinity)
                                        .padding(.vertical, 6)
                                        .background(mood == index ? KTheme.primary.opacity(0.12) : Color.clear, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                .stroke(mood == index ? KTheme.primary : Color.clear, lineWidth: 1.5)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        if mood >= 0 && mood < kMoodLabels.count {
                            Text("心情：\(kMoodLabels[mood])")
                                .font(.k(12, .semibold))
                                .foregroundStyle(KTheme.textSecondary)
                        }
                    }
                }
                Section(kind == .todo ? "待办内容" : "内容") {
                    TextField(kind == .todo ? "比如：交电费、买牛奶" : "写下此刻的想法…", text: $text, axis: .vertical)
                        .lineLimit(3...8)
                }
            }
            .navigationTitle(note == nil ? "记一条" : "编辑记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(kind != .mood && text.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard !loaded else { return }
                loaded = true
                if let note {
                    kind = note.kind
                    text = note.text
                    mood = note.mood
                }
            }
        }
    }

    private func save() {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if let note {
            note.kindRaw = kind.rawValue
            note.text = trimmed.isEmpty && kind == .mood ? "" : trimmed
            if kind == .mood { note.mood = mood }
        } else {
            let item = NoteItem(kind: kind, text: trimmed, mood: kind == .mood ? mood : 0, book: currentBook)
            modelContext.insert(item)
        }
        try? modelContext.save()
        appState.showToast("已保存")
        dismiss()
    }
}
