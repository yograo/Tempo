import Foundation

/// Blocking file access and JSON work run on a private queue, never the UI actor.
/// Work already submitted is allowed to finish even if its caller is cancelled.
final class BackgroundIO: Sendable {
    private let queue = DispatchQueue(label: "com.yograo.tempo.file-io", qos: .userInitiated)

    func run<Value: Sendable>(_ work: @escaping @Sendable () throws -> Value) async throws -> Value {
        try await withCheckedThrowingContinuation { continuation in
            queue.async { continuation.resume(with: Result { try work() }) }
        }
    }
}

/// Serializes complete read/modify/save transactions across suspension points.
/// An actor alone would allow a newer transaction to enter while a save awaits I/O.
@MainActor
final class PersistenceQueue {
    private var tail: Task<Void, Never>?
    private var revision = 0

    @discardableResult
    func enqueue<Value: Sendable>(_ operation: @escaping @MainActor @Sendable () async -> Value) -> Task<Value, Never> {
        let previous = tail
        revision += 1
        let task = Task { @MainActor in
            await previous?.value
            return await operation()
        }
        tail = Task { _ = await task.value }
        return task
    }

    func flush() async {
        var observed: Int
        repeat {
            observed = revision
            await tail?.value
        } while observed != revision
    }
}
