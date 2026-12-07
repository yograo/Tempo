import Foundation

/// A small, immutable reporting payload. No name, email, device ID, timezone, or workout history.
struct ChallengeActivityEvent: Codable, Equatable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable { case joined, milestone }
    let enrollmentId: String
    let challengeId: String
    let challengeRevision: Int
    let kind: Kind
    let occurredAt: String
    let challengeDays: Int?
    let milestoneDays: [Int]?
    let day: Int?

    var id: String { "\(enrollmentId):\(kind.rawValue)" + (day.map { ":\($0)" } ?? "") }

    init(enrollment: ChallengeEnrollment, completion: ChallengeCompletion? = nil) {
        enrollmentId = enrollment.id.uuidString.lowercased()
        challengeId = enrollment.challenge.id
        challengeRevision = enrollment.challenge.revision
        kind = completion == nil ? .joined : .milestone
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        occurredAt = formatter.string(from: completion?.completedAt ?? enrollment.joinedAt)
        challengeDays = completion == nil ? enrollment.challenge.days : nil
        milestoneDays = completion == nil ? enrollment.challenge.badgeDays.sorted() : nil
        day = completion?.day
    }

    var isValid: Bool {
        guard enrollmentId.range(of: "^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$", options: .regularExpression) != nil,
              challengeId.range(of: "^[a-z0-9-]{1,80}$", options: .regularExpression) != nil,
              (1...2_147_483_647).contains(challengeRevision),
              occurredAt.range(of: "^20[0-9]{2}-[0-9]{2}-[0-9]{2}T[0-9]{2}:[0-9]{2}:[0-9]{2}\\.[0-9]{3}Z$", options: .regularExpression) != nil else { return false }
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        guard formatter.date(from: occurredAt) != nil else { return false }
        switch kind {
        case .joined:
            guard day == nil, let days = challengeDays, (1...366).contains(days), let milestones = milestoneDays else { return false }
            return Set(milestones).count == milestones.count && milestones.allSatisfy { (1...days).contains($0) }
        case .milestone:
            return challengeDays == nil && milestoneDays == nil && day.map { (1...366).contains($0) } == true
        }
    }
}

protocol ChallengeActivitySending: Sendable {
    func send(_ event: ChallengeActivityEvent) async throws
}

enum ChallengeActivityError: Error { case unconfirmed, retryLater, rejected }

struct ChallengeActivityClient: ChallengeActivitySending {
    static let endpoint = URL(string: "https://b9rd3v0sc5.execute-api.us-east-2.amazonaws.com/v1/challenge-events")!
    typealias Transport = @Sendable (URLRequest) async throws -> (Data, HTTPURLResponse)
    private let transport: Transport

    init(transport: @escaping Transport = { request in
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.httpCookieStorage = nil
        configuration.timeoutIntervalForResource = 30
        let session = URLSession(configuration: configuration, delegate: NoChallengeActivityRedirects(), delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse else { throw ChallengeActivityError.unconfirmed }
        return (data, response)
    }) { self.transport = transport }

    func send(_ event: ChallengeActivityEvent) async throws {
        guard event.isValid else { throw ChallengeActivityError.rejected }
        var request = URLRequest(url: Self.endpoint)
        request.httpMethod = "POST"
        request.timeoutInterval = 20
        request.cachePolicy = .reloadIgnoringLocalCacheData
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONEncoder().encode(event)
        let (data, response) = try await transport(request)
        if response.statusCode == 202 {
            struct Receipt: Decodable { let eventId: String; let status: String }
            guard let receipt = try? JSONDecoder().decode(Receipt.self, from: data), receipt.eventId == event.id, receipt.status == "received" else {
                throw ChallengeActivityError.unconfirmed
            }
        } else if [400, 409, 413, 415].contains(response.statusCode) { throw ChallengeActivityError.rejected }
        else { throw ChallengeActivityError.retryLater }
    }
}

private final class NoChallengeActivityRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) { completionHandler(nil) }
}

/// Main-actor serialization keeps acknowledgments from replacing newer workout state.
/// The caller must durably save in `next` before returning an event, and in `acknowledge`.
@MainActor
final class ChallengeActivitySync {
    private let sender: any ChallengeActivitySending
    private var task: Task<Void, Never>?
    private var generation = 0
    private var drainRequested = false

    init(sender: any ChallengeActivitySending) { self.sender = sender }

    func start(next: @escaping @MainActor () async throws -> ChallengeActivityEvent?,
               acknowledge: @escaping @MainActor (String) async throws -> Void) {
        guard task == nil else { drainRequested = true; return }
        let version = generation
        task = Task {
            defer { if generation == version { task = nil } }
            var delay: UInt64 = 2
            while !Task.isCancelled && generation == version {
                do {
                    drainRequested = false
                    let nextEvent = try await next()
                    guard !Task.isCancelled && generation == version else { return }
                    guard let event = nextEvent else {
                        if drainRequested { continue }
                        return
                    }
                    try await sender.send(event)
                    guard !Task.isCancelled && generation == version else { return }
                    try await acknowledge(event.id)
                    delay = 2
                } catch is CancellationError { return }
                catch ChallengeActivityError.rejected { return } // Keep the payload for a later app/server fix.
                catch {
                    do { try await Task.sleep(nanoseconds: delay * 1_000_000_000) } catch { return }
                    delay = min(delay * 2, 60)
                }
            }
        }
    }

    func stop() { generation += 1; task?.cancel(); task = nil }
}
