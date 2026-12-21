import AppKit
import SwiftUI

@main
struct KubeKiddyApp: App {
    @State private var store = ClusterStore()

    init() {
        // Lets `swift run` show a normal Dock app with a focusable window.
        NSApplication.shared.setActivationPolicy(.regular)
        NSApplication.shared.activate()
    }

    var body: some Scene {
        WindowGroup("KubeKiddy") {
            ContentView(store: store)
                .frame(minWidth: 900, minHeight: 520)
        }
        .commands {
            // HIG: every toolbar command must also live in the menu bar.
            CommandGroup(after: .toolbar) {
                Button("Refresh") {
                    Task { await store.refresh() }
                }
                .keyboardShortcut("r")
                .disabled(store.isLoading)
            }
        }
    }
}
