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
    /// Why the wheel did not open.
    @Published private(set) var message: String?
    var isHovered = false {
        didSet { if !isHovered { scheduleClose() } }
    }

    private var panel: NSPanel?
    private var closeTask: Task<Void, Never>?

    func perform(_ action: FileAction, on files: [URL]) {
        let store = ConversionStore()
        // Files from the wheel arrive in no particular order; merge them by name, as Finder lists them.
        store.add(files.sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending })
        store.action = action
        store.onFinish = { [weak self] in self?.scheduleClose() }
        closeTask?.cancel()
        message = nil
        jobs.append(Job(store: store))
        show()
        store.convert(quality: UserDefaults.standard.object(forKey: "quality") as? Double ?? 0.85)
    }

    func show(message: String) {
        self.message = message
        show()
        scheduleClose()
    }

    func close() {
        message = nil
        closeTask?.cancel()
        jobs.forEach { $0.store.cancel() }
        jobs = []
        panel?.orderOut(nil)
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
        AppDelegate.putAwayWindows()
        panel.orderFrontRegardless()
    }

    private func makePanel() -> NSPanel {
        let panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 340, height: 240),
            styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: true)
        panel.level = .floating
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        // Otherwise showing this while the app is hidden brings back the main window too.
        panel.canHide = false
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
                Text("Sanguine").font(.caption).foregroundStyle(.secondary)
                Spacer()
                Button { controller.close() } label: { Image(systemName: "xmark") }
                    .buttonStyle(.plain)
                    .foregroundStyle(.secondary)
                    .help("Close, and cancel anything still converting")
                    .accessibilityLabel("Close")
            }
            ViewThatFits(in: .vertical) {
                rows
                ScrollView { rows }
            }
        }
        .padding(12)
        .glassSurface(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .padding(20)
        .onHover { controller.isHovered = $0 }
        .frame(width: 340, height: 240, alignment: .bottom)
    }

    private var rows: some View {
        VStack(spacing: 4) {
            if let message = controller.message {
                Text(message)
                    .font(.callout)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
            }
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
