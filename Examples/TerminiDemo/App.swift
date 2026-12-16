import SwiftUI
import Termini

@main
struct TerminiDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 560, minHeight: 360)
                .onAppear {
                    // SPM executables start as `.prohibited`, which blocks
                    // keyboard focus. Termini leaves this to the app.
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
        // No title bar: the terminal theme colors the whole window.
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1000, height: 660)
    }
}
