import SwiftUI
import SwiftData

struct CopilotView: View {
    let paper: Paper
    let onJumpToPage: (Int) -> Void
    let onClose: () -> Void
    @Binding var pendingQuery: String?
    @Binding var pendingHighlightID: UUID?

    @Environment(\.modelContext) private var modelContext

    @Query private var allTurns: [ChatTurn]
    private var turns: [ChatTurn] {
        allTurns
            .filter { $0.paperID == paper.id }
            .sorted { $0.createdAt < $1.createdAt }
    }

    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingContent = ""
    @State private var errorMessage: String? = nil
    @State private var showAPIKeySheet = false
    @State private var paperText: String = ""
    /// The highlight ID that will be tagged onto the next user+assistant turn pair.
    @State private var activeHighlightID: UUID? = nil

    private let client = AnthropicClient()

    init(paper: Paper,
         onJumpToPage: @escaping (Int) -> Void,
         onClose: @escaping () -> Void,
         pendingQuery: Binding<String?> = .constant(nil),
         pendingHighlightID: Binding<UUID?> = .constant(nil)) {
        self.paper = paper
        self.onJumpToPage = onJumpToPage
        self.onClose = onClose
        self._pendingQuery = pendingQuery
        self._pendingHighlightID = pendingHighlightID
        _allTurns = Query(sort: \ChatTurn.createdAt)
    }

    var body: some View {
        VStack(spacing: 0) {
            // Panel header
            HStack {
                Text("DocBro")
                    .font(.headline)
                Spacer()
                Button { showAPIKeySheet = true } label: {
                    Image(systemName: "key")
                }
                Button { onClose() } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)

            Divider()

            // Message list
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 12) {
                        if turns.isEmpty && !isStreaming {
                            suggestedPrompts
                        }

                        ForEach(turns) { turn in
                            MessageBubble(
                                turn: turn,
                                onJumpToPage: onJumpToPage
                            )
                            .id(turn.id)
                        }

                        if isStreaming {
                            StreamingBubble(content: streamingContent)
                                .id("streaming")
                        }

                        if let err = errorMessage {
                            Text(err)
                                .font(.caption)
                                .foregroundStyle(.red)
                                .padding(.horizontal)
                        }
                    }
                    .padding()
                }
                .onChange(of: streamingContent) { _, _ in
                    withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                }
                .onChange(of: turns.count) { _, _ in
                    if let last = turns.last {
                        withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                    }
                }
            }

            Divider()
            inputBar
        }
        .sheet(isPresented: $showAPIKeySheet) {
            APIKeySheet()
        }
        .task {
            loadPaperText()
        }
        .onAppear {
            processPendingQuery()
        }
        .onChange(of: pendingQuery) { _, _ in
            processPendingQuery()
        }
    }

    // MARK: - Input bar

    private var inputBar: some View {
        HStack(spacing: 8) {
            TextField("Ask about this paper…", text: $inputText, axis: .vertical)
                .lineLimit(1...4)
                .textFieldStyle(.plain)
                .padding(10)
                .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                .disabled(isStreaming)
                .onSubmit {
                    activeHighlightID = nil
                    sendMessage()
                }

            Button {
                activeHighlightID = nil   // manual messages have no linked highlight
                sendMessage()
            } label: {
                Image(systemName: isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                    .font(.title2)
                    .foregroundStyle(canSend ? .blue : .secondary)
            }
            .disabled(!canSend && !isStreaming)
        }
        .padding(.horizontal)
        .padding(.vertical, 10)
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreaming
    }

    // MARK: - Suggested prompts

    private var suggestedPrompts: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Ask anything about **\(paper.title.isEmpty ? "this paper" : paper.title)**")
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .padding(.bottom, 4)

            ForEach(suggestions, id: \.self) { suggestion in
                Button {
                    activeHighlightID = nil
                    inputText = suggestion
                    sendMessage()
                } label: {
                    Text(suggestion)
                        .font(.subheadline)
                        .multilineTextAlignment(.leading)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.bottom, 8)
    }

    private let suggestions = [
        "Summarize the key contributions of this paper.",
        "What methods does this paper use?",
        "What are the main results and findings?",
        "What are the limitations of this work?",
    ]

    // MARK: - Actions

    private func processPendingQuery() {
        guard let query = pendingQuery else { return }
        pendingQuery = nil
        activeHighlightID = pendingHighlightID
        pendingHighlightID = nil
        inputText = query
        sendMessage()
    }

    private func loadPaperText() {
        guard let url = paper.localPDFURL else { return }
        Task.detached(priority: .utility) {
            let text = PDFTextExtractor.extractText(from: url)
            await MainActor.run { self.paperText = text }
        }
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }
        inputText = ""
        errorMessage = nil

        let highlightID = activeHighlightID   // snapshot for async closure
        let snapshot = turns                  // capture history BEFORE inserting new turn

        let userTurn = ChatTurn(paperID: paper.id, role: "user", content: text, highlightID: highlightID)
        modelContext.insert(userTurn)

        isStreaming = true
        streamingContent = ""
        Task {
            var accumulated = ""
            do {
                let stream = client.streamChat(
                    turns: snapshot,
                    userMessage: text,
                    paperText: paperText
                )
                for try await chunk in stream {
                    accumulated += chunk
                    streamingContent = accumulated
                }
                let assistantTurn = ChatTurn(
                    paperID: paper.id,
                    role: "assistant",
                    content: accumulated,
                    highlightID: highlightID   // tag assistant response with same highlight
                )
                modelContext.insert(assistantTurn)
            } catch {
                errorMessage = error.localizedDescription
            }
            isStreaming = false
            streamingContent = ""
        }
    }
}

// MARK: - Message Bubble

struct MessageBubble: View {
    let turn: ChatTurn
    let onJumpToPage: (Int) -> Void

    var isUser: Bool { turn.role == "user" }

    var body: some View {
        HStack {
            if isUser { Spacer(minLength: 32) }
            VStack(alignment: isUser ? .trailing : .leading, spacing: 6) {
                Text(turn.content)
                    .font(.body)
                    .foregroundStyle(isUser ? .white : .primary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(
                        isUser ? Color.blue : Color.secondary.opacity(0.12),
                        in: RoundedRectangle(cornerRadius: 16)
                    )

                if !turn.citedPages.isEmpty {
                    citationChips
                }
            }
            if !isUser { Spacer(minLength: 32) }
        }
    }

    private var citationChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(turn.citedPages, id: \.self) { page in
                    Button {
                        onJumpToPage(page)
                    } label: {
                        Text("Page \(page + 1)")
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.12), in: Capsule())
                            .foregroundStyle(.blue)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}

// MARK: - Streaming bubble

private struct StreamingBubble: View {
    let content: String

    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                if content.isEmpty {
                    ProgressView()
                        .scaleEffect(0.8)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                } else {
                    Text(content)
                        .font(.body)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(Color.secondary.opacity(0.12), in: RoundedRectangle(cornerRadius: 16))
                }
            }
            Spacer(minLength: 32)
        }
    }
}

// MARK: - Highlight Conversation Sheet

struct HighlightConversationSheet: View {
    let highlightID: UUID
    let paper: Paper
    let onJumpToPage: (Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Query private var allTurns: [ChatTurn]

    @State private var inputText = ""
    @State private var isStreaming = false
    @State private var streamingContent = ""
    @State private var errorMessage: String? = nil
    @State private var paperText = ""

    private let client = AnthropicClient()

    private var turns: [ChatTurn] {
        allTurns
            .filter { $0.paperID == paper.id && $0.highlightID == highlightID }
            .sorted { $0.createdAt < $1.createdAt }
    }

    private var canSend: Bool {
        !inputText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !isStreaming
    }

    init(highlightID: UUID, paper: Paper, onJumpToPage: @escaping (Int) -> Void) {
        self.highlightID = highlightID
        self.paper = paper
        self.onJumpToPage = onJumpToPage
        _allTurns = Query(sort: \ChatTurn.createdAt)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            ForEach(turns) { turn in
                                turnView(turn)
                                    .id(turn.id)
                                if turn.id != turns.last?.id {
                                    Divider().padding(.horizontal)
                                }
                            }

                            if isStreaming {
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("AI")
                                        .font(.caption.bold())
                                        .foregroundStyle(Color.purple)
                                    if streamingContent.isEmpty {
                                        ProgressView().scaleEffect(0.8)
                                    } else {
                                        Text(streamingContent)
                                            .font(.body)
                                            .fixedSize(horizontal: false, vertical: true)
                                    }
                                }
                                .padding(.horizontal)
                                .id("streaming")
                            }

                            if let err = errorMessage {
                                Text(err).font(.caption).foregroundStyle(.red).padding(.horizontal)
                            }
                        }
                        .padding(.vertical)
                    }
                    .onChange(of: streamingContent) { _, _ in
                        withAnimation { proxy.scrollTo("streaming", anchor: .bottom) }
                    }
                    .onChange(of: turns.count) { _, _ in
                        if let last = turns.last {
                            withAnimation { proxy.scrollTo(last.id, anchor: .bottom) }
                        }
                    }
                }

                Divider()

                // Input bar
                HStack(spacing: 8) {
                    TextField("Ask a follow-up…", text: $inputText, axis: .vertical)
                        .lineLimit(1...4)
                        .textFieldStyle(.plain)
                        .padding(10)
                        .background(Color.secondary.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))
                        .disabled(isStreaming)
                        .onSubmit { sendMessage() }

                    Button { sendMessage() } label: {
                        Image(systemName: isStreaming ? "stop.circle.fill" : "arrow.up.circle.fill")
                            .font(.title2)
                            .foregroundStyle(canSend ? .blue : .secondary)
                    }
                    .disabled(!canSend && !isStreaming)
                }
                .padding(.horizontal)
                .padding(.vertical, 10)
            }
            .navigationTitle("Highlight Chat")
            .inlineTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .task {
            if let url = paper.localPDFURL {
                Task.detached(priority: .utility) {
                    let text = PDFTextExtractor.extractText(from: url)
                    await MainActor.run { paperText = text }
                }
            }
        }
    }

    @ViewBuilder
    private func turnView(_ turn: ChatTurn) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(turn.role == "user" ? "You" : "AI")
                .font(.caption.bold())
                .foregroundStyle(turn.role == "user" ? Color.blue : Color.purple)
            Text(turn.content)
                .font(.body)
                .fixedSize(horizontal: false, vertical: true)
            if !turn.citedPages.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(turn.citedPages, id: \.self) { page in
                            Button("Page \(page + 1)") {
                                dismiss()
                                onJumpToPage(page)
                            }
                            .font(.caption2.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.blue.opacity(0.12), in: Capsule())
                            .foregroundStyle(.blue)
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal)
    }

    private func sendMessage() {
        let text = inputText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !isStreaming else { return }
        inputText = ""
        errorMessage = nil

        let snapshot = turns   // capture history BEFORE inserting new turn

        let userTurn = ChatTurn(paperID: paper.id, role: "user", content: text, highlightID: highlightID)
        modelContext.insert(userTurn)

        isStreaming = true
        streamingContent = ""

        Task {
            var accumulated = ""
            do {
                let stream = client.streamChat(turns: snapshot, userMessage: text, paperText: paperText)
                for try await chunk in stream {
                    accumulated += chunk
                    streamingContent = accumulated
                }
                let assistantTurn = ChatTurn(paperID: paper.id, role: "assistant", content: accumulated, highlightID: highlightID)
                modelContext.insert(assistantTurn)
            } catch {
                errorMessage = error.localizedDescription
            }
            isStreaming = false
            streamingContent = ""
        }
    }
}

// MARK: - API Key Sheet

struct APIKeySheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var keyText: String = UserDefaults.standard.string(forKey: AnthropicClient.apiKeyDefaultsKey) ?? ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    SecureField("sk-ant-…", text: $keyText)
                        .autocorrectionDisabled()
                } header: {
                    Text("Anthropic API Key")
                } footer: {
                    Text("Your key is stored in UserDefaults on this device and never sent anywhere except api.anthropic.com.")
                        .font(.caption)
                }
            }
            .navigationTitle("API Key")
            .inlineTitleDisplayMode()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        UserDefaults.standard.set(keyText, forKey: AnthropicClient.apiKeyDefaultsKey)
                        dismiss()
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
            }
        }
    }
}
