import Foundation

struct ChallengeCatalogClient {
    static let endpoint = URL(string: "https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/challenges")!
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let transport: Transport

    /// Shared with the routine catalog: ephemeral, uncached, no redirects.
    static let defaultTransport: Transport = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration, delegate: ChallengeNoRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return (data, response)
    }

    init(transport: @escaping Transport = ChallengeCatalogClient.defaultTransport) { self.transport = transport }

    func fetch() async throws -> ChallengeCatalog {
        var request = URLRequest(url: Self.endpoint)
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await transport(request)
        guard response.statusCode == 200, response.mimeType == "application/json", data.count <= 1_048_576 else {
            throw URLError(.badServerResponse)
        }
        let catalog = try JSONDecoder().decode(ChallengeCatalog.self, from: data)
        guard catalog.isValid else { throw CocoaError(.fileReadCorruptFile) }
        return catalog
    }
}

private final class ChallengeNoRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
