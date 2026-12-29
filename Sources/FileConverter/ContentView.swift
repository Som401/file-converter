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
        .frame(minWidth: 540, minHeight: 440)
        .background { BlurView(material: .underWindowBackground).ignoresSafeArea() }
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
            ToolbarItem { Spacer() }
            ToolbarItemGroup(placement: .primaryAction) {
                Button { showsImporter = true } label: { Label("Add Files", systemImage: "plus") }
                    .help("Add files (⌘O)")
                    .disabled(store.isConverting)
                SettingsLink { Label("Settings", systemImage: "gearshape") }
                    .help("Settings (⌘,)")
            }
        }
        .tint(.brand)
        .fileImporter(isPresented: $showsImporter, allowedContentTypes: FileKind.readableTypes, allowsMultipleSelection: true) {
            if case .success(let urls) = $0 { store.add(urls) }
        }
        .onOpenURL { store.add([$0]) }
        .sheet(isPresented: $showsShortcuts) { ShortcutsView() }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(nsImage: NSApp.applicationIconImage)
                .resizable()
                .frame(width: 112, height: 112)
                .accessibilityHidden(true)
            Text("Drop files to convert")
                .font(.system(size: 24, weight: .bold, design: .rounded))
                .tracking(-0.4)
            Text("Images, video, audio, PDF and Office. Your files stay on this Mac.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Button("Add Files…  ⌘O") { showsImporter = true }
                .controlSize(.large)
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .padding(.vertical, 6)
            VStack(alignment: .leading, spacing: 8) {
                TipRow(keys: "⇧", text: "Hold while dragging a file in Finder")
                TipRow(keys: HotKey.label, text: "Press while pointing at a file in Finder")
            }
            .padding(14)
            .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var fileList: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(store.items) { item in
                    ItemRow(
                        item: item, isLocked: store.isConverting,
                        move: store.action == .merge && store.items.count > 1 ? { offset in
                            withAnimation(.spring(response: 0.3, dampingFraction: 1)) { store.move(item.id, by: offset) }
                        } : nil
                    ) {
                        withAnimation(.easeOut(duration: 0.25)) { store.remove(item.id) }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(.primary.opacity(0.05), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .transition(.scale(scale: 0.95).combined(with: .opacity))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
        }
    }

    private var dropHighlight: some View {
        RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(Color.brand, lineWidth: 3)
            .background(Color.brand.opacity(0.1), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .padding(8)
            .opacity(isTargeted ? 1 : 0)
            .allowsHitTesting(false)
    }

    private var bottomBar: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let message = store.notice ?? missingToolMessage {
                Label(message, systemImage: "info.circle")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            if !store.items.isEmpty {
                HStack(spacing: 8) {
                    ForEach(Array(store.options.enumerated()), id: \.element) { index, action in
                        FormatButton(choice: action, isSelected: store.action == action) { store.action = action }
                            .keyboardShortcut(KeyEquivalent(Character(String(index + 1))))
                            .help("⌘\(index + 1)")
                    }
                }
                .disabled(store.isConverting)
                if store.action == .split {
                    TextField("Pages, such as 1-3, 5. Leave empty for one PDF per page.", text: $store.pages)
                        .textFieldStyle(.roundedBorder)
                        .disabled(store.isConverting)
                }
                HStack(spacing: 8) {
                    Text(store.items.count == 1 ? "1 file" : "\(store.items.count) files")
                        .foregroundStyle(.secondary)
                    Spacer()
                    if !store.outputs.isEmpty && !store.isConverting {
                        Button("Show in Finder") {
                            NSWorkspace.shared.activateFileViewerSelecting(store.outputs)
                        }
                        .controlSize(.large)
                        .buttonBorderShape(.capsule)
                    }
                    if store.isConverting {
                        Button("Cancel") { store.cancel() }
                            .keyboardShortcut(.cancelAction)
                            .controlSize(.large)
                            .buttonBorderShape(.capsule)
                    } else {
                        Button("\(store.action.caption)  ⏎") { store.convert(quality: quality) }
                            .keyboardShortcut(.defaultAction)
                            .buttonStyle(.borderedProminent)
                            .controlSize(.large)
                            .buttonBorderShape(.capsule)
                            .disabled(!store.canConvert)
                    }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassSurface(in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .padding(12)
    }

    private var missingToolMessage: String? {
        guard !store.items.isEmpty, let tool = store.missingTool else { return nil }
        return "This needs \(tool.name). In Terminal, run: \(tool.installCommand)"
    }
}

struct ItemRow: View {
    let item: ConversionItem
    let isLocked: Bool
    /// Set while merging, when the order of the files matters.
    var move: ((Int) -> Void)?
    let remove: () -> Void
    @State private var isHovered = false

    var body: some View {
        HStack(spacing: 10) {
            Thumbnail(url: item.output ?? item.url)
            VStack(alignment: .leading, spacing: 2) {
                Text((item.output ?? item.url).lastPathComponent)
                    .lineLimit(1)
                    .truncationMode(.middle)
                detail
            }
            Spacer()
            status
        }
        .frame(minHeight: 48)
        .contentShape(Rectangle())
        .onHover { isHovered = $0 }
        .modifier(DragOut(url: item.output))
    }

    @ViewBuilder private var detail: some View {
        switch item.state {
        case .ready: Text(description(of: item.url)).font(.caption).foregroundStyle(.secondary)
        case .converting(let progress): Text(progress.map { "Converting… \(Int($0 * 100))%" } ?? "Converting…").monospacedDigit().font(.caption).foregroundStyle(.secondary)
        case .done(let url): Text("\(description(of: url)) · drag it anywhere").font(.caption).foregroundStyle(.secondary)
        case .failed(let message): Text(message).font(.caption).foregroundStyle(.red).textSelection(.enabled)
        }
    }

    /// Such as "PNG · 2.4 MB".
    private func description(of url: URL) -> String {
        if (try? url.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true {
            let count = (try? FileManager.default.contentsOfDirectory(atPath: url.path))?.count ?? 0
            return count == 1 ? "Folder · 1 file" : "Folder · \(count) files"
        }
        let bytes = (try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        return "\(url.pathExtension.uppercased()) · \(Int64(bytes).formatted(.byteCount(style: .file)))"
    }

    @ViewBuilder private var status: some View {
        if case .converting(let progress) = item.state {
            if let progress {
                ProgressView(value: progress).progressViewStyle(.circular).controlSize(.small)
            } else {
                ProgressView().controlSize(.small)
            }
        } else if !isLocked, move != nil || isHovered {
            HStack(spacing: 10) {
                if let move {
                    RowButton(symbol: "chevron.up", label: "Move up") { move(-1) }
                    RowButton(symbol: "chevron.down", label: "Move down") { move(1) }
                }
                RowButton(symbol: "xmark.circle.fill", label: "Remove from list", action: remove)
            }
        } else if case .done = item.state {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                .accessibilityLabel("Converted")
        } else if case .failed = item.state {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
                .accessibilityLabel("Failed")
        }
    }
}

private struct RowButton: View {
    let symbol: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) { Image(systemName: symbol).frame(width: 20, height: 20).contentShape(Rectangle()) }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help(label)
            .accessibilityLabel(label)
    }
}

private struct TipRow: View {
    let keys: String
    let text: String

    var body: some View {
        HStack(spacing: 8) {
            KeyCap(keys: keys).frame(width: 48, alignment: .trailing)
            Text(text).font(.callout).foregroundStyle(.secondary)
        }
    }
}

private struct KeyCap: View {
    let keys: String

    var body: some View {
        Text(keys)
            .font(.callout)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(.quaternary, in: RoundedRectangle(cornerRadius: 4))
    }
}

/// Shrinks slightly the moment the mouse goes down.
private struct PressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.easeOut(duration: 0.1), value: configuration.isPressed)
    }
}

private struct FormatButton: View {
    let choice: FileAction
    let isSelected: Bool
    let action: () -> Void
    @State private var isHovered = false

    var body: some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: choice.symbol)
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(isSelected ? Color.white : Color.secondary)
                    .frame(height: 22)
                Text(choice.displayName)
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(isSelected ? Color.white : Color.primary)
            }
            .frame(maxWidth: .infinity)
            .frame(height: 60)
            .background {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(isSelected
                          ? AnyShapeStyle(Color.brand)
                          : AnyShapeStyle(Color.primary.opacity(isHovered ? 0.1 : 0.05)))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .onHover { isHovered = $0 }
        .animation(.easeOut(duration: 0.15), value: isHovered)
        .animation(.spring(response: 0.3, dampingFraction: 1), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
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
        ("Wheel in Finder, on a file", HotKey.label), ("Wheel in Finder, dragging", "⇧"),
        ("Add files", "⌘O"), ("Choose a format", "⌘1 to ⌘8"), ("Convert", "⏎"), ("Cancel", "esc"),
        ("Clear list", "⌘⌫"), ("Settings", "⌘,"), ("This list", "⌘/"),
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Keyboard Shortcuts").font(.headline)
            Grid(alignment: .leading, horizontalSpacing: 40, verticalSpacing: 8) {
                ForEach(shortcuts, id: \.0) { name, keys in
                    GridRow {
                        Text(name)
                        KeyCap(keys: keys)
                    }
                }
            }
            HStack {
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 340)
    }
}
