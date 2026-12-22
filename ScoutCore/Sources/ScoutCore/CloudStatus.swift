import Foundation

/// Where a cloud file's contents are, and whether they're in sync.
public enum CloudState: Sendable, Hashable {
    /// Only in the cloud (downloads when opened).
    case online
    case downloading
    /// Changed on this Mac, and the upload hasn't started yet.
    case waiting
    case uploading
    /// On this Mac and in the cloud.
    case downloaded

    /// Still on its way somewhere, so worth checking again soon.
    public var isSyncing: Bool { self == .downloading || self == .waiting || self == .uploading }
}

/// What macOS knows about one iCloud or cloud-storage (OneDrive, Dropbox…) file.
public struct CloudStatus: Sendable, Hashable {
    public var state: CloudState
    /// Why the last upload or download failed.
    public var error: String?
    /// Shared with other people.
    public var isShared: Bool

    public init(state: CloudState, error: String? = nil, isShared: Bool = false) {
        self.state = state
        self.error = error
        self.isShared = isShared
    }

    static let keys: [URLResourceKey] = [
        .isUbiquitousItemKey, .ubiquitousItemDownloadingStatusKey, .ubiquitousItemIsDownloadingKey,
        .ubiquitousItemIsUploadingKey, .ubiquitousItemIsUploadedKey, .ubiquitousItemIsExcludedFromSyncKey,
        .ubiquitousItemUploadingErrorKey, .ubiquitousItemDownloadingErrorKey, .ubiquitousItemIsSharedKey,
        .contentModificationDateKey, .addedToDirectoryDateKey,
    ]

    /// Nil for files that don't sync, including ones the service was told to leave out:
    /// their only copy is the one on this Mac.
    init?(_ v: URLResourceValues) {
        guard v.isUbiquitousItem == true, v.ubiquitousItemIsExcludedFromSync != true,
              let status = v.ubiquitousItemDownloadingStatus else { return nil }
        state = Self.state(isOnline: status == .notDownloaded, isDownloading: v.ubiquitousItemIsDownloading == true,
                           isUploading: v.ubiquitousItemIsUploading == true, isUploaded: v.ubiquitousItemIsUploaded)
        let changed = max(v.contentModificationDate ?? .distantPast, v.addedToDirectoryDate ?? .distantPast)
        error = Self.settledError((v.ubiquitousItemUploadingError ?? v.ubiquitousItemDownloadingError)?.localizedDescription,
                                  state: state, changed: changed)
        isShared = v.ubiquitousItemIsShared == true
    }

    static func state(isOnline: Bool, isDownloading: Bool, isUploading: Bool, isUploaded: Bool?) -> CloudState {
        if isDownloading { return .downloading }
        if isOnline { return .online }
        if isUploading { return .uploading }
        return isUploaded == false ? .waiting : .downloaded
    }

    /// iCloud reports "couldn't access your account" for the first seconds of every normal
    /// upload, so an error only counts once nothing is moving and the file has had a minute.
    static func settledError(_ error: String?, state: CloudState, changed: Date, now: Date = Date()) -> String? {
        switch state {
        case .uploading, .downloading: nil
        case .waiting: now.timeIntervalSince(changed) < 60 ? nil : error
        case .online, .downloaded: error
        }
    }

    /// Reads the current status (a fresh URL each time, because URLs remember old answers).
    public static func read(_ path: String) -> CloudStatus? {
        (try? URL(filePath: path).resourceValues(forKeys: Set(keys))).flatMap(CloudStatus.init)
    }

    /// Safe to take off this Mac: the cloud has everything.
    public var canFree: Bool { state == .downloaded && error == nil }

    /// "Shared by Sam Lee", "Shared by you", or nil when it isn't shared.
    public static func sharedBy(_ path: String) -> String? {
        let keys: Set<URLResourceKey> = [.ubiquitousItemIsSharedKey, .ubiquitousSharedItemCurrentUserRoleKey,
                                         .ubiquitousSharedItemOwnerNameComponentsKey]
        guard let v = try? URL(filePath: path).resourceValues(forKeys: keys), v.ubiquitousItemIsShared == true else { return nil }
        if v.ubiquitousSharedItemCurrentUserRole == .owner { return "You" }
        let name = v.ubiquitousSharedItemOwnerNameComponents?.formatted() ?? ""
        return name.isEmpty ? "Someone else" : name
    }
}

/// Everything a Download Folder or Remove Downloads will touch, worked out before it starts.
public struct CloudPlan: Sendable, Identifiable {
    public enum Kind: Sendable { case download, free }
    public struct File: Sendable, Hashable {
        public let path: String
        public let bytes: Int64
        public init(path: String, bytes: Int64) {
            self.path = path
            self.bytes = bytes
        }
    }

    public let id = UUID()
    public let kind: Kind
    /// What was picked: a folder's name, or "3 items".
    public let name: String
    public var files: [File] = []
    /// Files left alone when freeing space, because the cloud doesn't have their latest version.
    public var unsynced = 0
    /// Folders that couldn't be read (offline, no permission).
    public var unreadable = 0

    public var bytes: Int64 { files.reduce(0) { $0 + $1.bytes } }

    public init(kind: Kind, name: String) {
        self.kind = kind
        self.name = name
    }

    /// Walks `roots`. Slow (about 1 ms a file, more when folders have to be fetched), so call
    /// it off the main thread. Nil when cancelled.
    public static func make(_ kind: Kind, name: String, roots: [URL], isCancelled: () -> Bool = { false },
                            onProgress: (Int) -> Void = { _ in }) -> CloudPlan? {
        var plan = CloudPlan(kind: kind, name: name)
        var batch: [URL] = []
        var seen = 0
        func flush() {
            plan.add(readInParallel(batch))
            seen += batch.count
            batch.removeAll(keepingCapacity: true)
            onProgress(seen)
        }
        // A link you picked stands for the folder it leads to; links found inside aren't followed.
        for root in roots.map({ $0.resolvingSymlinksInPath() }) {
            let v = try? root.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
            guard v?.isDirectory == true, !isUnit(root, isPackage: v?.isPackage == true) else {
                batch.append(root)
                continue
            }
            var unreadable = 0
            let walker = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.isDirectoryKey, .isPackageKey],
                                                        errorHandler: { _, _ in unreadable += 1; return true })
            while let url = walker?.nextObject() as? URL {
                if isCancelled() { return nil }
                let v = try? url.resourceValues(forKeys: [.isDirectoryKey, .isPackageKey])
                if v?.isDirectory == true {
                    guard isUnit(url, isPackage: v?.isPackage == true) else { continue }
                    walker?.skipDescendants()
                }
                batch.append(url)
                if batch.count >= 256 { flush() }
            }
            plan.unreadable += unreadable
        }
        flush()
        return isCancelled() ? nil : plan
    }

    /// iCloud syncs a package (a Pages document, say) as one item; other services sync the files inside.
    private static func isUnit(_ url: URL, isPackage: Bool) -> Bool {
        isPackage && url.filePath.contains("/Library/Mobile Documents/")
    }

    mutating func add(_ found: [(File, CloudStatus)]) {
        for (file, status) in found {
            switch kind {
            case .download:
                if status.state == .online { files.append(file) }
            case .free:
                if status.canFree {
                    files.append(file)
                } else if status.state != .online {
                    unsynced += 1
                }
            }
        }
    }

    private static func readInParallel(_ urls: [URL]) -> [(File, CloudStatus)] {
        guard !urls.isEmpty else { return [] }
        let workers = min(4, urls.count)
        let results = Collected()
        DispatchQueue.concurrentPerform(iterations: workers) { worker in
            var part: [(File, CloudStatus)] = []
            for index in stride(from: worker, to: urls.count, by: workers) {
                let path = urls[index].filePath
                guard let status = CloudStatus.read(path) else { continue }
                let v = try? URL(filePath: path).resourceValues(forKeys: [.fileSizeKey, .totalFileAllocatedSizeKey, .isDirectoryKey])
                let bytes = v?.isDirectory == true ? FolderStats.size(of: urls[index]).bytes
                    : Int64((status.state == .online ? v?.fileSize : v?.totalFileAllocatedSize) ?? 0)
                part.append((File(path: path, bytes: bytes), status))
            }
            results.add(part)
        }
        return results.all.sorted { $0.0.path < $1.0.path }
    }
}

private final class Collected: @unchecked Sendable {
    private var items: [(CloudPlan.File, CloudStatus)] = []
    private let lock = NSLock()
    func add(_ more: [(CloudPlan.File, CloudStatus)]) { lock.withLock { items += more } }
    var all: [(CloudPlan.File, CloudStatus)] { lock.withLock { items } }
}
