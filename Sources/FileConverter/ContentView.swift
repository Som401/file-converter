import AppKit
import ConverterCore
import SwiftUI
import UniformTypeIdentifiers

struct ContentView: View {
    @ObservedObject var store: ConversionStore
    @Binding var showsImporter: Bool
    @Binding var showsShortcuts: Bool
    @State private var isTargeted = false
    @AppStorage("quality") private var quality = 0.85

    var body: some View {
        Group {
            if store.items.isEmpty { emptyState } else { fileList }
        }
        .frame(minWidth: 460, minHeight: 320)
        .overlay { dropHighlight }
        .dropDestination(for: URL.self) { urls, _ in
            guard !store.isConverting else { return false }
            withAnimation(.easeOut(duration: 0.25)) { store.add(urls) }
            return true
        } isTargeted: { targeted in
            withAnimation(.easeOut(duration: 0.15)) { isTargeted = targeted }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !store.items.isEmpty || store.notice != nil { bottomBar }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { showsImporter = true } label: { Label("Add Files", systemImage: "plus") }
                    .help("Add files (⌘O)")
                    .disabled(store.isConverting)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings (⌘,)")
            }
        }
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: [.image], allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { store.add(urls) }
        }
        .onOpenURL { store.add([$0]) }
        .sheet(isPresented: $showsShortcuts) { ShortcutsView() }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
            Text("Drop images to convert")
                .font(.title2)
            Button("Add Files…") { showsImporter = true }
                .controlSize(.large)
            Text("⌘O")
                .font(.caption)
                .foregroundStyle(.tertiary)
            Text("Or hold Shift while dragging a file in Finder")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.top, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var fileList: some View {
        List(store.items) { item in
            ItemRow(item: item, isLocked: store.isConverting) {
                withAnimation(.easeOut(duration: 0.25)) { store.remove(item.id) }
            }
        }
        .listStyle(.inset)
    }

    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: 8)
            .strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 2, dash: [8, 5]))
            .background(Color.accentColor.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
            .padding(8)
            .opacity(isTargeted ? 1 : 0)
            .allowsHitTesting(false)
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let message = store.notice ?? missingToolMessage {
                Label(message, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if !store.items.isEmpty {
                HStack(spacing: 8) {
                    Picker("Convert to", selection: $store.format) {
                        ForEach(store.options) { Text($0.displayName).tag($0) }
                    }
                    .fixedSize()
                    .disabled(store.isConverting)
                    Spacer()
                    if !store.outputs.isEmpty && !store.isConverting {
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(store.outputs)
                        }
                    }
                    if store.isConverting {
                        Button("Cancel") { store.cancel() }
                            .keyboardShortcut(.cancelAction)
                    } else {
                        Button("Convert  ⏎") { store.convert(quality: quality) }
                            .keyboardShortcut(.defaultAction)
                            .disabled(!store.canConvert)
                    }
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.bar)
        .overlay(alignment: .top) { Divider() }
    }

    private var missingToolMessage: String? {
        guard !store.items.isEmpty, !store.format.isAvailable else { return nil }
        return "WebP needs one extra tool. In Terminal, run: \(ExternalTool.cwebp.installCommand)"
    }
}

struct ItemRow: View {
    let item: ConversionItem
    let isLocked: Bool
    let remove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: (item.output ?? item.url).path))
                .resizable()
                .frame(width: 28, height: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text((item.output ?? item.url).lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                detail
            }
            Spacer()
            status
        }
        .frame(minHeight: 40)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .modifier(DragOut(url: item.output))
    }

    @ViewBuilder private var detail: some View {
        switch item.state {
        case .ready: EmptyView()
        case .converting: Text("Converting…").font(.caption).foregroundStyle(.secondary)
        case .done: Text("Drag this file anywhere").font(.caption).foregroundStyle(.secondary)
        case .failed(let message): Text(message).font(.caption).foregroundStyle(.red).textSelection(.enabled)
        }
    }

    @ViewBuilder private var status: some View {
        if case .converting = item.state {
            ProgressView().controlSize(.small)
        } else if isHovered && !isLocked {
            Button(action: remove) { Image(systemName: "xmark.circle.fill") }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .help("Remove from list")
                .accessibilityLabel("Remove from list")
        } else if case .done = item.state {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                .accessibilityLabel("Converted")
        } else if case .failed = item.state {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                .accessibilityLabel("Failed")
        }
    }
}

/// Lets a finished file be dragged into Finder or another app.
private struct DragOut: ViewModifier {
    let url: URL?

    @ViewBuilder func body(content: Content) -> some View {
        if let url {
            content.onDrag { NSItemProvider(contentsOf: url) ?? NSItemProvider() }
        } else {
            content
        }
    }
}

private struct ShortcutsView: View {
    @Environment(\.dismiss) private var dismiss
    private let shortcuts = [
        ("Add files", "⌘O"), ("Convert", "⏎"), ("Cancel", "esc"),
        ("Clear list", "⌘⌫"), ("Settings", "⌘,"), ("This list", "⌘/"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Keyboard Shortcuts").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 8) {
                ForEach(shortcuts, id: \.0) { name, keys in
                    GridRow {
                        Text(name)
                        Text(keys)
                            .font(.callout)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 280)
    }
}
