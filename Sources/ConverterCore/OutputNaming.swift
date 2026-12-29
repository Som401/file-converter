import Foundation

public enum OutputNaming {
    /// Moves a finished file into place without ever replacing an existing one:
    /// "photo.png", then "photo 2.png", "photo 3.png" and so on.
    static func place(_ temporary: URL, as baseName: String, extension ext: String?, in folder: URL) throws -> URL {
        var number = 1
        while true {
            let name = number == 1 ? baseName : "\(baseName) \(number)"
            let destination = folder.appendingPathComponent(ext.map { "\(name).\($0)" } ?? name)
            if !FileManager.default.fileExists(atPath: destination.path) {
                do {
                    try FileManager.default.moveItem(at: temporary, to: destination)
                    return destination
                } catch CocoaError.fileWriteFileExists {
                    // Another process took the name first; try the next one.
                }
            }
            number += 1
        }
    }
}
