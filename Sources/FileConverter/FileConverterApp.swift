import SwiftUI

@main
struct FileConverterApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
    @State private var showsShortcuts = false
    @State private var showsImporter = false

    var body: some Scene {
        Window("File Converter", id: "main") {
            ContentView(store: appDelegate.store, showsImporter: $showsImporter, showsShortcuts: $showsShortcuts)
                .modifier(WindowOpener(appDelegate: appDelegate))
        }
        .defaultSize(width: 620, height: 540)
        .windowStyle(.hiddenTitleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {
                FileCommands(store: appDelegate.store, showsImporter: $showsImporter)
            }
            CommandGroup(replacing: .help) {
                Button("Keyboard Shortcuts") { showsShortcuts = true }
                    .keyboardShortcut("/")
            }
        }

        Settings { SettingsView() }

        MenuBarExtra("File Converter", systemImage: "arrow.triangle.2.circlepath") { MenuBarMenu() }
    }
}

private struct MenuBarMenu: View {
    @Environment(\.openWindow) private var openWindow
    @AppStorage("wheelEnabled") private var wheelEnabled = true

    var body: some View {
        Button("Open File Converter") {
            openWindow(id: "main")
            NSApp.activate(ignoringOtherApps: true)
        }
        Toggle("Shift Wheel in Finder", isOn: $wheelEnabled)
        Divider()
        Button("Quit File Converter") { NSApp.terminate(nil) }
            .keyboardShortcut("q")
    }
}

/// Lets the app delegate open the main window again after it was closed.
private struct WindowOpener: ViewModifier {
    let appDelegate: AppDelegate
    @Environment(\.openWindow) private var openWindow

    func body(content: Content) -> some View {
        content.onAppear { appDelegate.showMainWindow = { openWindow(id: "main") } }
    }
}

/// The File menu's commands, which follow the list of files.
private struct FileCommands: View {
    @ObservedObject var store: ConversionStore
    @Binding var showsImporter: Bool

    var body: some View {
        Button("Add Files…") { showsImporter = true }
            .keyboardShortcut("o")
            .disabled(store.isConverting)
        Button("Clear List") { store.clear() }
            .keyboardShortcut(.delete)
            .disabled(store.items.isEmpty || store.isConverting)
    }
}

struct SettingsView: View {
    @AppStorage("quality") private var quality = 0.85
    @AppStorage("wheelEnabled") private var wheelEnabled = true

    var body: some View {
        Form {
            Slider(value: $quality, in: 0.3...1, step: 0.05) {
                Text("Quality")
            } minimumValueLabel: {
                Text("Smaller")
            } maximumValueLabel: {
                Text("Better")
            }
            Text("Used for formats that trade size for quality, such as JPG, MP4 and MP3. Now \(Int((quality * 100).rounded()))%.")
                .font(.callout)
                .foregroundStyle(.secondary)
            Toggle("Show the format wheel when holding Shift during a drag", isOn: $wheelEnabled)
                .padding(.top, 8)
        }
        .padding(20)
        .frame(width: 400)
    }
}
