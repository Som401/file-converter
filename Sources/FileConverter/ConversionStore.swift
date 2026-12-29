import ConverterCore
import Foundation
import SwiftUI

struct ConversionItem: Identifiable {
    enum State {
        case ready, converting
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
    @Published var format: OutputFormat = .jpg {
        didSet { if format != oldValue { resetResults() } }
    }
    @Published var notice: String?

    var onFinish: (() -> Void)?
    private var task: Task<Void, Never>?

    var options: [OutputFormat] { OutputFormat.options(for: items.map(\.url)) }
    var canConvert: Bool {
        !isConverting && format.isAvailable && options.contains(format) && items.contains { $0.output == nil }
    }
    var hasFailures: Bool {
        items.contains { if case .failed = $0.state { return true } else { return false } }
    }
    var outputs: [URL] { items.compactMap(\.output) }

    func add(_ urls: [URL]) {
        guard !isConverting else { return }
        let known = Set(items.map(\.url))
        let new = urls.filter { !known.contains($0) }
        let readable = new.filter(ImageConverter.canRead)
        items += readable.map { ConversionItem(url: $0) }
        let skipped = new.count - readable.count
        notice = skipped == 0 ? nil
            : "\(skipped) \(skipped == 1 ? "file was" : "files were") skipped. This version converts images only."
        if !options.contains(format), let first = options.first { format = first }
    }

    func remove(_ id: ConversionItem.ID) {
        guard !isConverting else { return }
        items.removeAll { $0.id == id }
        if !options.contains(format), let first = options.first { format = first }
    }

    func clear() {
        guard !isConverting else { return }
        items = []
        notice = nil
    }

    func convert(quality: Double) {
        guard canConvert else { return }
        isConverting = true
        notice = nil
        let format = format
        task = Task {
            for item in items where item.output == nil {
                if Task.isCancelled { break }
                setState(.converting, for: item.id)
                let result = await Task.detached(priority: .userInitiated) {
                    Result { try ImageConverter.convert(item.url, to: format, quality: quality) }
                }.value
                switch result {
                case .success(let url): setState(.done(url), for: item.id)
                case .failure(let error): setState(.failed(error.localizedDescription), for: item.id)
                }
            }
            isConverting = false
            onFinish?()
        }
    }

    /// Stops after the file being converted now.
    func cancel() { task?.cancel() }

    private func resetResults() {
        for index in items.indices { items[index].state = .ready }
    }

    private func setState(_ state: ConversionItem.State, for id: ConversionItem.ID) {
        guard let index = items.firstIndex(where: { $0.id == id }) else { return }
        withAnimation(.easeOut(duration: 0.25)) { items[index].state = state }
    }
}
