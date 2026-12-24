import Foundation

enum SubscriptionError: LocalizedError {
    case invalidURL
    case httpError(Int)
    case emptyResponse

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "Некорректный URL подписки."
        case .httpError(let code):
            return "Сервер вернул ошибку HTTP \(code)."
        case .emptyResponse:
            return "В ответе подписки нет поддерживаемых серверов."
        }
    }
}

struct SubscriptionFetchResult {
    let nodes: [ServerNode]
    let skippedCount: Int
    let lastError: String?
}

enum SubscriptionService {
    static func fetch(urlString: String, subscriptionID: UUID, sendHWID: Bool) async throws -> SubscriptionFetchResult {
        guard let url = URL(string: urlString.trimmingCharacters(in: .whitespacesAndNewlines)),
              url.scheme == "http" || url.scheme == "https" else {
            throw SubscriptionError.invalidURL
        }

        var request = URLRequest(url: url, timeoutInterval: 15)
        request.setValue("Gudini-iOS/1.8.3", forHTTPHeaderField: "User-Agent")
        if sendHWID {
            request.setValue(SharedStore.shared.deviceHWID(), forHTTPHeaderField: "x-hwid")
        }

        let (data, response) = try await URLSession.shared.data(for: request)
        if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw SubscriptionError.httpError(http.statusCode)
        }

        guard let rawText = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !rawText.isEmpty else {
            throw SubscriptionError.emptyResponse
        }

        let decodedText = tryDecodeBase64Subscription(rawText) ?? rawText
        let result = parseLines(decodedText, subscriptionID: subscriptionID)
        if result.nodes.isEmpty {
            throw SubscriptionError.emptyResponse
        }
        return result
    }

    static func parseLines(_ text: String, subscriptionID: UUID? = nil) -> SubscriptionFetchResult {
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && $0.contains("://") }

        var nodes: [ServerNode] = []
        var skipped = 0
        var lastError: String?

        for line in lines {
            do {
                let node = try URIParser.parseNode(line, subscriptionID: subscriptionID)
                nodes.append(node)
            } catch {
                skipped += 1
                lastError = error.localizedDescription
            }
        }
        return SubscriptionFetchResult(nodes: nodes, skippedCount: skipped, lastError: lastError)
    }

    private static func tryDecodeBase64Subscription(_ text: String) -> String? {
        if text.contains("://") { return nil }
        var cleaned = text
            .filter { !$0.isWhitespace }
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = cleaned.count % 4
        if remainder != 0 {
            cleaned += String(repeating: "=", count: 4 - remainder)
        }
        guard let data = Data(base64Encoded: cleaned),
              let decoded = String(data: data, encoding: .utf8),
              decoded.contains("://") else {
            return nil
        }
        return decoded
    }
}
