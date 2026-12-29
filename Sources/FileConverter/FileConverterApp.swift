import SwiftUI

@main
struct FileConverterApp: App {
    @StateObject private var store = ConversionStore()
    @State private var showsShortcuts = false
    @State private var showsImporter = false

    var body: some Scene {
        Window("File Converter", id: "main") {
            ContentView(store: store, showsImporter: $showsImporter, showsShortcuts: $showsShortcuts)
        }
        .defaultSize(width: 560, height: 440)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                Button("Add Files…") { showsImporter = true }
                    .keyboardShortcut("o")
                    .disabled(store.isConverting)
                Button("Clear List") { store.clear() }
                    .keyboardShortcut(.delete)
                    .disabled(store.items.isEmpty || store.isConverting)
            }
            CommandGroup(replacing: .help) {
                Button("Keyboard Shortcuts") { showsShortcuts = true }
                    .keyboardShortcut("/")
            }
        }

        Settings { SettingsView() }
    }
}

struct SettingsView: View {
    @AppStorage("quality") private var quality = 0.85

    var body: some View {
        Form {
            Slider(value: $quality, in: 0.3...1, step: 0.05) {
                Text("Quality")
            } minimumValueLabel: {
                Text("Smaller")
            } maximumValueLabel: {
                Text("Better")
            }
            Text("Used for JPG, HEIC and WebP. Now \(Int((quality * 100).rounded()))%.")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .frame(width: 400)
    }
}
