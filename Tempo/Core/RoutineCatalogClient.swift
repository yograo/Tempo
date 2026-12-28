import Foundation

struct RoutineCatalogClient {
    static let endpoint = URL(string: "https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/routines")!
    typealias Transport = ChallengeCatalogClient.Transport
    private let transport: Transport

    init(transport: @escaping Transport = ChallengeCatalogClient.defaultTransport) { self.transport = transport }

    func fetch() async throws -> RoutineCatalog {
        var request = URLRequest(url: Self.endpoint)
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        let (data, response) = try await transport(request)
        guard response.statusCode == 200, response.mimeType == "application/json", data.count <= 1_048_576 else {
            throw URLError(.badServerResponse)
        }
        let catalog = try JSONDecoder().decode(RoutineCatalog.self, from: data)
        guard catalog.isValid else { throw CocoaError(.fileReadCorruptFile) }
        return catalog
    }
}
