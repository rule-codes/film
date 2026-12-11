import Foundation
import Testing

struct Scratch: SuiteTrait, TestTrait, TestScoping {
    @TaskLocal static var root: URL?

    var isRecursive: Bool { true }

    func scopeProvider(for test: Test, testCase: Test.Case?) -> Scratch? {
        testCase == nil ? nil : self
    }

    func provideScope(
        for test: Test,
        testCase: Test.Case?,
        performing function: @concurrent @Sendable () async throws -> Void
    ) async throws {
        let root = FileManager.default.temporaryDirectory.appending(path: "motion-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: false)
        defer { try? FileManager.default.removeItem(at: root) }
        try await Self.$root.withValue(root) { try await function() }
    }

    static func url(_ suffix: String = "") -> URL {
        guard let root else { preconditionFailure("a test that writes files runs in a suite marked .scratch") }
        return root.appending(path: UUID().uuidString + suffix)
    }

    static func path(_ suffix: String = "") -> String {
        url(suffix).path(percentEncoded: false)
    }
}

extension Trait where Self == Scratch {
    static var scratch: Self { Scratch() }
}
