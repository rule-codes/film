import Foundation
import Testing

/// A directory of a test case's own under the system's temporary directory, made for the case and removed when
/// it ends, pass or fail. A suite marked `.scratch` gives one to every case in it, its nested suites' too.
struct Scratch: SuiteTrait, TestTrait, TestScoping {
    /// The directory of the case running now; nil outside a suite marked `.scratch`.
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

    /// A path in the case's directory that nothing names yet, ending in `suffix`; nothing is made there.
    static func url(_ suffix: String = "") -> URL {
        guard let root else { preconditionFailure("a test that writes files runs in a suite marked .scratch") }
        return root.appending(path: UUID().uuidString + suffix)
    }

    /// ``url(_:)`` as a path.
    static func path(_ suffix: String = "") -> String {
        url(suffix).path(percentEncoded: false)
    }
}

extension Trait where Self == Scratch {
    /// A directory of its own for every case, removed when the case ends.
    static var scratch: Self { Scratch() }
}
