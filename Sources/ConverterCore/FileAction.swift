import Foundation

/// Something the wheel or the window can do with files.
public enum FileAction: Hashable, Identifiable, Sendable {
    case convert(OutputFormat)
    case merge
    case split

    public var id: Self { self }

    public var displayName: String {
        switch self {
        case .convert(let format): return format.displayName
        case .merge: return "MERGE"
        case .split: return "SPLIT"
        }
    }

    /// Such as "Convert to PNG".
    public var caption: String {
        switch self {
        case .convert(let format): return "Convert to \(format.displayName)"
        case .merge: return "Merge into one PDF"
        case .split: return "Split into pages"
        }
    }

    /// What can be done with every one of the given files.
    public static func options(for files: [URL]) -> [FileAction] {
        let kinds = files.map { FileKind($0) }
        guard let first = kinds.first, let first else { return [] }
        var actions = first.formats.filter { format in
            kinds.allSatisfy { $0?.formats.contains(format) == true } && !files.allSatisfy(format.matches)
        }.map(FileAction.convert)
        if kinds.allSatisfy({ $0 == .pdf }) {
            if files.count > 1 { actions.insert(.merge, at: 0) }
            actions.append(.split)
        }
        return actions
    }

    /// The first extra tool that this needs and the Mac does not have.
    public func missingTool(for files: [URL]) -> ExternalTool? {
        guard case .convert(let format) = self else { return nil }
        return files.lazy.compactMap { FileKind($0)?.tool(for: format) }.first { $0.url == nil }
    }
}
