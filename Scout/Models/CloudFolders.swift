import Foundation
import ScoutCore

/// Download Folder and Remove Downloads: whole folders and cloud drives at once.
extension BrowserModel {
    /// Looks through the folders, then asks (`cloudPlan`) before anything changes.
    func planCloud(_ kind: CloudPlan.Kind, _ urls: [URL], name: String) {
        let transfer = Transfer(title: "Looking through “\(name)”", totalBytes: 0, symbol: "icloud")
        services.begin(transfer)
        Task {
            let plan = await Self.makePlan(kind, urls, name: name, transfer: transfer)
            services.end(transfer)
            guard let plan else { return }
            guard plan.files.isEmpty else {
                cloudPlan = plan
                return
            }
            var message = kind == .download ? "Everything in “\(name)” is already on this Mac."
                : plan.unsynced > 0 ? "Nothing in “\(name)” can be removed yet." : "Nothing in “\(name)” is taking up space on this Mac."
            if plan.unsynced > 0 { message += " " + Self.unsyncedNote(plan.unsynced) }
            if plan.unreadable > 0 {
                message = "Scout couldn’t look inside \(plan.unreadable) folder\(plan.unreadable == 1 ? "" : "s") in “\(name)”, and found nothing to do in the rest."
            }
            alertMessage = message
        }
    }

    static func unsyncedNote(_ count: Int) -> String {
        "\(count) file\(count == 1 ? " hasn’t" : "s haven’t") finished uploading, so \(count == 1 ? "it stays" : "they stay") on this Mac."
    }

    /// The confirmation's text: how much, and what won't be touched.
    static func explain(_ plan: CloudPlan) -> String {
        let files = "\(plan.files.count) file\(plan.files.count == 1 ? "" : "s")"
        var lines: [String] = []
        switch plan.kind {
        case .download:
            lines.append("\(files), \(Format.bytes(plan.bytes)).")
            if let free = freeSpace(for: plan) {
                lines.append(plan.bytes < free ? "This Mac has \(Format.bytes(free)) free."
                    : "This Mac only has \(Format.bytes(free)) free, so not everything will fit.")
            }
        case .free:
            lines.append("Frees \(Format.bytes(plan.bytes)). \(files) stay\(plan.files.count == 1 ? "s" : "") in the cloud and download\(plan.files.count == 1 ? "s" : "") again when opened.")
            if plan.unsynced > 0 { lines.append(unsyncedNote(plan.unsynced)) }
        }
        if plan.unreadable > 0 {
            lines.append("\(plan.unreadable) folder\(plan.unreadable == 1 ? "" : "s") couldn’t be read and will be skipped.")
        }
        return lines.joined(separator: "\n")
    }

    static func freeSpace(for plan: CloudPlan) -> Int64? {
        guard let path = plan.files.first?.path else { return nil }
        return try? URL(filePath: path).deletingLastPathComponent()
            .resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]).volumeAvailableCapacityForImportantUsage
    }

    func runCloud(_ plan: CloudPlan) {
        let transfer = Transfer(title: plan.kind == .download ? "Downloading “\(plan.name)”" : "Removing downloads in “\(plan.name)”",
                                totalBytes: plan.bytes, symbol: plan.kind == .download ? "icloud.and.arrow.down" : "icloud")
        services.begin(transfer)
        Task {
            let errors = plan.kind == .download ? await Self.download(plan.files, transfer) : await Self.free(plan.files, transfer)
            services.end(transfer)
            if !errors.isEmpty {
                let more = errors.count > 5 ? "\n…and \(errors.count - 5) more." : ""
                alertMessage = "Some files couldn’t be \(plan.kind == .download ? "downloaded" : "removed"):\n"
                    + errors.prefix(5).joined(separator: "\n") + more
            }
            await reload()
        }
    }

    // MARK: - Off the main thread

    @concurrent nonisolated private static func makePlan(_ kind: CloudPlan.Kind, _ urls: [URL], name: String,
                                                         transfer: Transfer) async -> CloudPlan? {
        CloudPlan.make(kind, name: name, roots: urls, isCancelled: { transfer.isCancelled },
                       onProgress: { transfer.set(current: "\($0) files checked") })
    }

    /// Keeps a few downloads going at a time, so Cancel stops the rest from starting.
    @concurrent nonisolated static func download(_ files: [CloudPlan.File], _ transfer: Transfer) async -> [String] {
        var queue = files[...]
        var active: [(file: CloudPlan.File, since: ContinuousClock.Instant)] = []
        var errors: [String] = []
        var done: Int64 = 0
        func fail(_ file: CloudPlan.File, _ reason: String) {
            errors.append("\((file.path as NSString).lastPathComponent): \(reason)")
        }
        while !transfer.isCancelled, !(queue.isEmpty && active.isEmpty) {
            while active.count < 8, let file = queue.popFirst() {
                do {
                    try FileManager.default.startDownloadingUbiquitousItem(at: URL(filePath: file.path))
                    active.append((file, .now))
                } catch { fail(file, error.localizedDescription) }
            }
            if let file = active.first?.file { transfer.set(current: (file.path as NSString).lastPathComponent) }
            try? await Task.sleep(for: .milliseconds(250))
            var still: [(file: CloudPlan.File, since: ContinuousClock.Instant)] = []
            for entry in active {
                guard let status = CloudStatus.read(entry.file.path) else {
                    fail(entry.file, "It’s no longer there.")
                    continue
                }
                switch status.state {
                case .downloading:
                    still.append((entry.file, .now))
                case .online:
                    if let error = status.error {
                        fail(entry.file, error)
                    } else if ContinuousClock.now - entry.since > .seconds(120) {
                        fail(entry.file, "The download didn’t start.")
                    } else {
                        still.append(entry)
                    }
                default:
                    done += entry.file.bytes
                }
            }
            active = still
            transfer.set(done: done)
        }
        return errors
    }

    @concurrent nonisolated static func free(_ files: [CloudPlan.File], _ transfer: Transfer) async -> [String] {
        var errors: [String] = []
        var done: Int64 = 0
        for file in files where !transfer.isCancelled {
            let name = (file.path as NSString).lastPathComponent
            transfer.set(current: name)
            // Checked again right before: it may have been edited since the plan was made.
            guard let status = CloudStatus.read(file.path), status.canFree else { continue }
            do { try FileManager.default.evictUbiquitousItem(at: URL(filePath: file.path)) } catch {
                errors.append("\(name): \(error.localizedDescription)")
            }
            done += file.bytes
            transfer.set(done: done)
        }
        return errors
    }
}
