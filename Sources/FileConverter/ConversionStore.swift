import ConverterCore
import Foundation
import SwiftUI

struct ConversionItem: Identifiable {
    enum State {
        case ready
        /// 0 to 1, or nil when the engine does not report progress.
        case converting(Double?)
        case done(URL)
        case failed(String)
    }

    let id = UUID()
    let url: URL
    var state: State = .ready

    var output: URL? {
        if case .done(let url) = state { return url }
        return nil
    }
}

@MainActor
final class ConversionStore: ObservableObject {
    @Published private(set) var items: [ConversionItem] = []
    @Published private(set) var isConverting = false
    @Published var action: FileAction = .convert(.jpg) {
        didSet { if action != oldValue { resetResults() } }
    }
    /// Which pages to split off, such as "1-3, 5"; every page when empty.
    @Published var pages = "" {
        didSet { if pages != oldValue { resetResults() } }
    }
    @Published var notice: String?

    var onFinish: (() -> Void)?
    private var task: Task<Void, Never>?
    private var control: ConversionControl?

    var options: [FileAction] { FileAction.options(for: items.map(\.url)) }
    var missingTool: ExternalTool? { action.missingTool(for: items.map(\.url)) }
    var canConvert: Bool {
        !isConverting && missingTool == nil && options.contains(action) && items.contains { $0.output == nil }
    }
    var hasFailures: Bool {
        items.contains { if case .failed = $0.state { return true } else { return false } }
    }
    var outputs: [URL] { items.compactMap(\.output) }

    func add(_ urls: [URL]) {
        guard !isConverting else { return }
        let known = Set(items.map(\.url))
        let new = urls.filter { !known.contains($0) }
        let readable = new.filter { FileKind($0) != nil }
        items += readable.map { ConversionItem(url: $0) }
        let skipped = new.count - readable.count
        notice = skipped == 0 ? nil
            : "\(skipped) \(skipped == 1 ? "file was" : "files were") skipped. That type is not supported yet."
        if !options.contains(action), let first = options.first { action = first }
    }

    func remove(_ id: ConversionItem.ID) {
        guard !isConverting else { return }
        items.removeAll { $0.id == id }
        if !options.contains(action), let first = options.first { action = first }
    }

    /// Moves a file up or down, which sets the order for merging.
    func move(_ id: ConversionItem.ID, by offset: Int) {
        guard !isConverting, let from = items.firstIndex(where: { $0.id == id }),
              items.indices.contains(from + offset) else { return }
        items.swapAt(from, from + offset)
    }

    func clear() {
        guard !isConverting else { return }
        items = []
        notice = nil
    }

    func convert(quality: Double) {
        guard !isConverting, options.contains(action) else { return }
        isConverting = true
        notice = nil
        let action = action
        let pages = pages
        task = Task {
            if action == .merge {
                await merge()
            } else {
                for item in items where item.output == nil {
                    if Task.isCancelled { break }
                    await run(on: item) { control in
                        switch action {
                        case .convert(let format):
                            return try Converter.convert(item.url, to: format, quality: quality, control: control)
                        case .split, .merge:
                            return try Converter.split(item.url, pages: pages, control: control)
                        }
                    }
                }
            }
            isConverting = false
            onFinish?()
        }
    }

    /// All files become one, so the list then shows only the result.
    private func merge() async {
        guard let first = items.first else { return }
        let files = items.map(\.url)
        await run(on: first) { try Converter.merge(files, control: $0) }
        if let merged = items.first, merged.output != nil {
            withAnimation(.easeOut(duration: 0.25)) { items = [merged] }
        }
    }

    private func run(
        on item: ConversionItem, work: @escaping @Sendable (ConversionControl) throws -> URL
    ) async {
        setState(.converting(nil), for: item.id)
        let control = ConversionControl { [weak self] progress in
            Task { @MainActor in self?.setProgress(progress, for: item.id) }
        }
        self.control = control
        let result = await Task.detached(priority: .userInitiated) { Result { try work(control) } }.value
        self.control = nil
        switch result {
        case .success(let url): setState(.done(url), for: item.id)
        case .failure(ConversionError.cancelled): setState(.ready, for: item.id)
        case .failure(let error): setState(.failed(error.localizedDescription), for: item.id)
        }
    }

    func cancel() {
        task?.cancel()
        control?.cancel()
    }

    private func setProgress(_ progress: Double, for id: ConversionItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }),
              case .converting = items[index].state else { return }
        items[index].state = .converting(progress)
    }

    private func resetResults() {
        for index in items.indices { items[index].state = .ready }
    }

    private func setState(_ state: ConversionItem.State, for id: ConversionItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.easeOut(duration: 0.25)) { items[index].state = state }
    }
}
