import Foundation
import Path
import Path_Foundation_Integration

extension URL {
    var file: Path {
        do throws(Path.Error) {
            return try Path(self)
        } catch {
            preconditionFailure("\(self) is no path: \(error)")
        }
    }
}
