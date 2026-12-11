import Foundation
import Path
import Path_Foundation_Integration

extension URL {
    var file: Path {
        // swift-linter:disable:next do throws for typed catch
        // REASON: a test's own file URL that is no path is a broken test, which stops here.
        do {
            return try Path(self)
        } catch {
            preconditionFailure("\(self) is no path: \(error)")
        }
    }
}
