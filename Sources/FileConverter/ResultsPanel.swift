import AppKit
import ConverterCore
import SwiftUI

/// The small panel in the corner that follows conversions started from the wheel.
@MainActor
final class ResultsController: ObservableObject {
    struct Job: Identifiable {
        let id = UUID()
        let store: ConversionStore
    }

    @Published private(set) var jobs: [Job] = []
    var isHovered = false {
        didSet { if !isHovered { scheduleClose() } }
    }

    private var panel: NSPanel?
    private var closeTask: Task<Void, Never>?

    func convert(_ files: [URL], to format: OutputFormat) {
        let store = ConversionStore()
        store.add(files)
        store.format = format
        store.onFinish = { [weak self] in self?.scheduleClose() }
        closeTask?.cancel()
        jobs.append(Job(store: store))
        show()
        store.convert(quality: UserDefaults.standard.object(forKey: "quality") as? Double ?? 0.85)
    }

    func close() {
        closeTask?.cancel()
        jobs.removeAll { !$0.store.isConverting }
        if jobs.isEmpty { panel?.orderOut(nil) }
    }

    /// Finished results leave by themselves; failures stay until dismissed.
    private func scheduleClose() {
        closeTask?.cancel()
        closeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(6))
            guard !Task.isCancelled, let self, !self.isHovered,
                  self.jobs.allSatisfy({ !$0.store.isConverting && !$0.store.hasFailures }) else { return }
            self.close()
        }
    }

    private func show() {
        let panel = self.panel ?? makePanel()
        self.panel = panel
        if let screen = NSScreen.main?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x: screen.maxX - panel.frame.width - 16, y: screen.minY + 16))
        }
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 220),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: ResultsView(controller: self))
        return panel
    }
}

private struct ResultsView: View {
    @ObservedObject var controller: ResultsController

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("File Converter").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { controller.close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Close")
                    .accessibilityLabel("Close")
            }
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
            }
        }
        .padding(12)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        .overlay { RoundedRectangle(cornerRadius: 12).stroke(.primary.opacity(0.12), lineWidth: 0.5) }
        .shadow(color: .black.opacity(0.2), radius: 8, y: 3)
        .padding(12)
        .onHover { controller.isHovered = $0 }
        .frame(width: 320, height: 220, alignment: .bottom)
    }

    private var rows: some View {
        VStack(spacing: 4) {
            ForEach(controller.jobs) { JobRows(store: $0.store) }
        }
    }
}

private struct JobRows: View {
    @ObservedObject var store: ConversionStore

    var body: some View {
        ForEach(store.items) { item in
            ItemRow(item: item, isLocked: true) {}
        }
    }
}
