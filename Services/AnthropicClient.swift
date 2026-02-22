import Foundation

/// Streams chat completions from the Anthropic Messages API.
/// API key is read from UserDefaults under "anthropic_api_key".
struct AnthropicClient {

    static let apiKeyDefaultsKey = "anthropic_api_key"

    var apiKey: String {
        UserDefaults.standard.string(forKey: Self.apiKeyDefaultsKey) ?? ""
    }

    // MARK: - Public

    /// Sends a multi-turn conversation grounded in `paperText` and streams
    /// back only the assistant text tokens (thinking blocks are filtered out).
    ///
    /// - Parameters:
    ///   - turns: Previous chat turns to include as conversation history.
    ///   - userMessage: The new user message being sent.
    ///   - paperText: Full extracted text of the paper (prompt-cached).
    /// - Returns: An async stream of text delta strings.
    func streamChat(
        turns: [ChatTurn],
        userMessage: String,
        paperText: String
    ) -> AsyncThrowingStream<String, Error> {
        AsyncThrowingStream { continuation in
            Task {
                do {
                    let stream = try await startStream(
                        turns: turns,
                        userMessage: userMessage,
                        paperText: paperText
                    )
                    for try await chunk in stream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: - Private

    private func startStream(
        turns: [ChatTurn],
        userMessage: String,
        paperText: String
    ) async throws -> AsyncThrowingStream<String, Error> {
        guard !apiKey.isEmpty else {
            throw AnthropicError.missingAPIKey
        }

        let url = URL(string: "https://api.anthropic.com/v1/messages")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")

        let body = buildRequestBody(
            turns: turns,
            userMessage: userMessage,
            paperText: paperText
        )
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (byteStream, response) = try await URLSession.shared.bytes(for: request)

        guard let httpResponse = response as? HTTPURLResponse else {
            throw AnthropicError.invalidResponse
        }
        guard httpResponse.statusCode == 200 else {
            // Read the error body synchronously via a temp task
            var errorData = Data()
            for try await byte in byteStream {
                errorData.append(byte)
            }
            let msg = String(data: errorData, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
            throw AnthropicError.apiError(httpResponse.statusCode, msg)
        }

        return AsyncThrowingStream { continuation in
            Task {
                do {
                    for try await line in byteStream.lines {
                        guard line.hasPrefix("data: ") else { continue }
                        let json = String(line.dropFirst(6))
                        guard json != "[DONE]" else { break }

                        if let chunk = textDelta(from: json) {
                            continuation.yield(chunk)
                        }
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    // MARK: - SSE parsing

    /// Extracts a `text_delta` string from a raw JSON SSE data payload.
    /// Ignores `thinking_delta` and all other event types.
    private func textDelta(from json: String) -> String? {
        guard
            let data = json.data(using: .utf8),
            let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let type_ = obj["type"] as? String,
            type_ == "content_block_delta",
            let delta = obj["delta"] as? [String: Any],
            let deltaType = delta["type"] as? String,
            deltaType == "text_delta",
            let text = delta["text"] as? String
        else { return nil }
        return text
    }

    // MARK: - Request body

    private func buildRequestBody(
        turns: [ChatTurn],
        userMessage: String,
        paperText: String
    ) -> [String: Any] {

        // System prompt with the paper text — prompt-cached so repeated
        // questions about the same paper are cheap.
        var systemContent: [[String: Any]] = [
            [
                "type": "text",
                "text": """
                You are DocBro, an expert research assistant. \
                The user is reading the academic paper below. \
                Answer questions about it clearly and concisely. \
                When you cite specific content, reference the page number like [Page N] \
                so the reader can jump directly to it in the PDF.
                """,
            ],
        ]
        // Only include the paper text block if it has content — the API
        // rejects empty-string content blocks with a 400 error.
        if !paperText.isEmpty {
            systemContent.append([
                "type": "text",
                "text": paperText,
                "cache_control": ["type": "ephemeral"],
            ])
        }

        // Build message history
        var messages: [[String: Any]] = turns.map { turn in
            ["role": turn.role, "content": turn.content]
        }
        messages.append(["role": "user", "content": userMessage])

        return [
            "model": "claude-opus-4-6",
            "max_tokens": 4096,
            "thinking": ["type": "adaptive"],
            "stream": true,
            "system": systemContent,
            "messages": messages,
        ]
    }
}

// MARK: - Errors

enum AnthropicError: LocalizedError {
    case missingAPIKey
    case invalidResponse
    case apiError(Int, String)

    var errorDescription: String? {
        switch self {
        case .missingAPIKey:
            return "No API key set. Tap the key icon to add your Anthropic API key."
        case .invalidResponse:
            return "Received an unexpected response from the server."
        case .apiError(let code, let msg):
            return "API error \(code): \(msg)"
        }
    }
}
