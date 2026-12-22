import CoreServices
import Foundation

/// Reports the paths that change anywhere inside a folder, including edits to a file's
/// contents, which `DirectoryWatcher` doesn't see.
final class FileEventWatcher {
    let path: String
    nonisolated(unsafe) private let stream: FSEventStreamRef

    private final class Handler {
        let onChange: @MainActor ([String]) -> Void
        init(_ onChange: @escaping @MainActor ([String]) -> Void) { self.onChange = onChange }
    }

    init?(path: String, onChange: @escaping @MainActor ([String]) -> Void) {
        // The stream keeps its own reference to the handler, released with the stream.
        let handler = Handler(onChange)
        var context = FSEventStreamContext(
            version: 0, info: Unmanaged.passUnretained(handler).toOpaque(),
            retain: { info in
                guard let info else { return nil }
                return UnsafeRawPointer(Unmanaged<Handler>.fromOpaque(info).retain().toOpaque())
            },
            release: { info in
                if let info { Unmanaged<Handler>.fromOpaque(info).release() }
            },
            copyDescription: nil)
        let callback: FSEventStreamCallback = { _, info, _, paths, _, _ in
            guard let info, let changed = unsafeBitCast(paths, to: CFArray.self) as? [String] else { return }
            let handler = Unmanaged<Handler>.fromOpaque(info).takeUnretainedValue()
            MainActor.assumeIsolated { handler.onChange(changed) }
        }
        let flags = kFSEventStreamCreateFlagFileEvents | kFSEventStreamCreateFlagUseCFTypes
        guard let stream = FSEventStreamCreate(nil, callback, &context, [path] as CFArray,
                                               FSEventStreamEventId(kFSEventStreamEventIdSinceNow), 0.5,
                                               FSEventStreamCreateFlags(flags)) else { return nil }
        self.path = path
        self.stream = stream
        FSEventStreamSetDispatchQueue(stream, .main)
        FSEventStreamStart(stream)
    }

    deinit {
        FSEventStreamStop(stream)
        FSEventStreamInvalidate(stream)
        FSEventStreamRelease(stream)
    }
}
