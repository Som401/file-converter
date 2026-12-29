import Foundation

/// Follows one conversion from outside: reports progress and can stop it.
public final class ConversionControl: @unchecked Sendable {
    private let lock = NSLock()
    private var process: Process?
    private var cancelled = false
    private let onProgress: @Sendable (Double) -> Void

    /// - Parameter onProgress: called with 0 to 1, on a background thread.
    public init(onProgress: @escaping @Sendable (Double) -> Void = { _ in }) {
        self.onProgress = onProgress
    }

    public var isCancelled: Bool { lock.withLock { cancelled } }

    public func cancel() {
        lock.withLock {
            cancelled = true
            if let process, process.isRunning { process.terminate() }
        }
    }

    func start(_ process: Process) throws {
        try lock.withLock {
            guard !cancelled else { throw ConversionError.cancelled }
            try process.run()
            self.process = process
        }
    }

    func finish() { lock.withLock { process = nil } }

    func report(_ progress: Double) { onProgress(min(max(progress, 0), 1)) }
}
