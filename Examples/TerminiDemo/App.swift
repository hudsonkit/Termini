import SwiftUI
import Termini

@main
struct TerminiDemoApp: App {
    var body: some Scene {
        WindowGroup {
            ContentView()
                .frame(minWidth: 900, minHeight: 700)
                .onAppear {
                    // SPM executables start as `.prohibited`, which blocks
                    // keyboard focus. Termini leaves this to the app.
                    NSApp.setActivationPolicy(.regular)
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
    }
}
