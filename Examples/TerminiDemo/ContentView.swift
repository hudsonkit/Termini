#if os(macOS)
import SwiftUI
import Termini

struct ContentView: View {
    @AppStorage("demoStyle") private var style: DemoStyle = .paper
    @State private var workspace = TerminiLocalPTYWorkspace()
    @State private var didStart = false

    var body: some View {
        TerminiTerminalView(
            controller: workspace.controller,
            appearance: style.appearance
        )
        // The view's background can extend into the title-bar safe area.
        // Clip it so the strip under the traffic lights stays the window's.
        .clipped()
        .padding(.top, 28)
        // The theme background fills the window, title bar included, so the
        // window reads as one terminal. Ghostty pads the grid inside it.
        .background(Color(style.theme.background))
        .ignoresSafeArea(.container, edges: .top)
        .overlay(alignment: .bottom) {
            if !workspace.isRunning {
                exitNotice
            }
        }
        .preferredColorScheme(style.theme.colorScheme == .dark ? .dark : .light)
        .task {
            guard !didStart else { return }
            didStart = true
            workspace.start()
        }
        .onDisappear {
            workspace.stop()
        }
    }

    /// Shown only when the shell is not running: what happened, and a way
    /// to start it again.
    private var exitNotice: some View {
        HStack(spacing: 12) {
            Text(exitLabel)
                .foregroundStyle(Color(style.theme.foreground).opacity(0.7))
                .help(workspace.lastErrorMessage ?? workspace.statusMessage)

            Button("Start") {
                workspace.start()
            }
            .buttonStyle(PillButtonStyle(tint: Color(style.accent)))
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.leading, 14)
        .padding(.trailing, 6)
        .padding(.vertical, 6)
        .background(Color(style.theme.background), in: Capsule())
        .overlay(Capsule().strokeBorder(Color(style.theme.foreground).opacity(0.14)))
        .padding(.bottom, 18)
    }

    private var exitLabel: String {
        let shell = workspace.processSpec.executableURL.lastPathComponent
        if case .failed = workspace.status {
            return "\(shell) failed"
        }
        return workspace.lastExitCode.map { "\(shell) exited \($0)" } ?? "\(shell) stopped"
    }
}

/// A small control in the theme accent, instead of a system-blue button.
private struct PillButtonStyle: ButtonStyle {
    let tint: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 11, weight: .semibold, design: .monospaced))
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 3)
            .background(tint.opacity(configuration.isPressed ? 0.28 : 0.14), in: Capsule())
            .contentShape(Capsule())
    }
}

extension Color {
    init(_ color: TerminiTerminalColor) {
        self.init(
            .sRGB,
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
        )
    }
}
#endif
