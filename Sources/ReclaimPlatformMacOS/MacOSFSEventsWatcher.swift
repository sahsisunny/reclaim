import CoreServices
import Foundation
import os
import PlatformAbstraction

/// Live filesystem watcher backed by macOS FSEvents.
public final class MacOSFSEventsWatcher: FileSystemWatcherProvider, @unchecked Sendable {
    public init() {}

    public func watchChanges(at rootPath: String) -> AsyncStream<FileChangeEvent> {
        let normalizedRoot = (rootPath as NSString).standardizingPath

        return AsyncStream { continuation in
            let state = StreamState(continuation: continuation)

            let contextPtr = Unmanaged.passRetained(state).toOpaque()
            var context = FSEventStreamContext(
                version: 0,
                info: contextPtr,
                retain: nil,
                release: { ptr in
                    guard let ptr else { return }
                    Unmanaged<StreamState>.fromOpaque(ptr).release()
                },
                copyDescription: nil
            )

            let pathsToWatch = [normalizedRoot] as CFArray
            let flags = FSEventStreamCreateFlags(
                kFSEventStreamCreateFlagFileEvents |
                kFSEventStreamCreateFlagNoDefer |
                kFSEventStreamCreateFlagUseCFTypes
            )

            guard let stream = FSEventStreamCreate(
                kCFAllocatorDefault,
                fsEventsCallback,
                &context,
                pathsToWatch,
                FSEventStreamEventId(kFSEventStreamEventIdSinceNow),
                0.15,
                flags
            ) else {
                Unmanaged<StreamState>.fromOpaque(contextPtr).release()
                continuation.finish()
                return
            }

            let queue = DispatchQueue(label: "com.sunnysahsi.reclaim.fsevents.\(UUID().uuidString)", qos: .utility)
            state.attach(stream: stream, queue: queue)

            FSEventStreamSetDispatchQueue(stream, queue)
            guard FSEventStreamStart(stream) else {
                state.teardown()
                continuation.finish()
                return
            }

            continuation.onTermination = { @Sendable _ in
                state.teardown()
            }
        }
    }
}

private struct SendableStreamRef: @unchecked Sendable {
    let rawValue: FSEventStreamRef
}

private final class StreamState: @unchecked Sendable {
    private struct MutableState: Sendable {
        var stream: SendableStreamRef?
        var queue: DispatchQueue?
        var isTerminated = false
    }

    private let continuation: AsyncStream<FileChangeEvent>.Continuation
    private let lock = OSAllocatedUnfairLock(initialState: MutableState())

    init(continuation: AsyncStream<FileChangeEvent>.Continuation) {
        self.continuation = continuation
    }

    func attach(stream: FSEventStreamRef, queue: DispatchQueue) {
        let wrapped = SendableStreamRef(rawValue: stream)
        lock.withLock { state in
            state.stream = wrapped
            state.queue = queue
        }
    }

    func yield(paths: [String]) {
        let terminated = lock.withLock { $0.isTerminated }
        guard !terminated, !paths.isEmpty else { return }
        continuation.yield(FileChangeEvent(paths: paths, timestamp: Date()))
    }

    func teardown() {
        let (stream, queue) = lock.withLock { state -> (SendableStreamRef?, DispatchQueue?) in
            state.isTerminated = true
            let s = state.stream
            let q = state.queue
            state.stream = nil
            state.queue = nil
            return (s, q)
        }

        guard let stream else { return }

        if let queue {
            queue.async {
                Self.dispose(stream.rawValue)
            }
        } else {
            Self.dispose(stream.rawValue)
        }
    }

    private static func dispose(_ stream: FSEventStreamRef) {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}

private let fsEventsCallback: FSEventStreamCallback = { _, clientCallBackInfo, _, eventPaths, _, _ in
    guard let clientCallBackInfo else { return }
    let state = Unmanaged<StreamState>.fromOpaque(clientCallBackInfo).takeUnretainedValue()
    let cfArray = Unmanaged<CFArray>.fromOpaque(eventPaths).takeUnretainedValue()
    guard let paths = cfArray as? [String], !paths.isEmpty else { return }
    state.yield(paths: paths)
}
