import Foundation
import Testing
@testable import ScoutCore

struct CloudStatusTests {
    private func state(online: Bool = false, down: Bool = false, up: Bool = false, uploaded: Bool? = true) -> CloudState {
        CloudStatus.state(isOnline: online, isDownloading: down, isUploading: up, isUploaded: uploaded)
    }

    @Test func statesFromWhatMacOSReports() {
        #expect(state() == .downloaded)
        #expect(state(uploaded: nil) == .downloaded)
        #expect(state(online: true) == .online)
        #expect(state(online: true, down: true) == .downloading)
        #expect(state(up: true, uploaded: false) == .uploading)
        #expect(state(uploaded: false) == .waiting)
        // Nothing local to upload.
        #expect(state(online: true, uploaded: false) == .online)
    }

    @Test func onlyFullySyncedFilesCanBeFreed() {
        #expect(CloudStatus(state: .downloaded).canFree)
        #expect(!CloudStatus(state: .downloaded, error: "Out of space").canFree)
        for state in [CloudState.waiting, .uploading, .downloading, .online] {
            #expect(!CloudStatus(state: state).canFree)
        }
    }

    @Test func passingErrorsAreNotShown() {
        let now = Date()
        func shown(_ state: CloudState, ago: TimeInterval) -> String? {
            CloudStatus.settledError("No account", state: state, changed: now.addingTimeInterval(-ago), now: now)
        }
        #expect(shown(.waiting, ago: 5) == nil)
        #expect(shown(.uploading, ago: 500) == nil)
        #expect(shown(.waiting, ago: 61) == "No account")
        #expect(shown(.online, ago: 5) == "No account")
    }

    private let found: [(CloudPlan.File, CloudStatus)] = [
        (.init(path: "/a", bytes: 10), .init(state: .downloaded)),
        (.init(path: "/b", bytes: 20), .init(state: .waiting)),
        (.init(path: "/c", bytes: 40), .init(state: .online)),
        (.init(path: "/d", bytes: 80), .init(state: .downloaded, error: "Failed")),
    ]

    @Test func freeingLeavesUnsyncedFiles() {
        var plan = CloudPlan(kind: .free, name: "x")
        plan.add(found)
        #expect(plan.files.map(\.path) == ["/a"])
        #expect(plan.unsynced == 2 && plan.bytes == 10)
    }

    @Test func downloadingTakesOnlyOnlineFiles() {
        var plan = CloudPlan(kind: .download, name: "x")
        plan.add(found)
        #expect(plan.files.map(\.path) == ["/c"])
        #expect(plan.unsynced == 0)
    }

    @Test func localFilesAreNeverPlanned() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "scout-cloud-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        try Data("hi".utf8).write(to: folder.appending(path: "a.txt"))
        #expect(CloudStatus.read(folder.appending(path: "a.txt").filePath) == nil)
        #expect(CloudPlan.make(.free, name: "x", roots: [folder])?.files.isEmpty == true)
        #expect(CloudPlan.make(.free, name: "x", roots: [folder], isCancelled: { true }) == nil)
    }
}
