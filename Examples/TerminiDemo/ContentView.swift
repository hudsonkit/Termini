#if os(macOS)
import SwiftUI
import Termini

struct ContentView: View {
    @State private var workspace = TerminiLocalPTYWorkspace()
    @State private var didStart = false
    @State private var terminalAppearance = TerminiTerminalAppearance(
        theme: .demo,
        fontSize: 13
    )

    private let theme = TerminiTerminalTheme.demo

    var body: some View {
        VStack(spacing: 0) {
            statusBar

            TerminiTerminalView(
                controller: workspace.controller,
                appearance: terminalAppearance
            )
            // The view's background can extend into the title-bar safe
            // area and cover the status bar. Clip it to the terminal.
            .clipped()
            .padding([.horizontal, .bottom], 12)
        }
        // The theme background runs under the traffic lights and around the
        // terminal, so the window reads as one terminal.
        .background(Color(theme.background))
        .ignoresSafeArea(.container, edges: .top)
        .preferredColorScheme(theme.colorScheme == .dark ? .dark : .light)
        .task {
            guard !didStart else { return }
            didStart = true
            workspace.start()
        }
        .onDisappear {
            workspace.stop()
        }
    }

    /// One row in the title bar, right of the traffic lights.
    private var statusBar: some View {
        HStack(spacing: 8) {
            Circle()
                .fill(stateColor)
                .frame(width: 7, height: 7)

            Text(workspace.processSpec.executableURL.lastPathComponent)
                .foregroundStyle(Color(theme.foreground).opacity(0.85))

            Text(stateLabel)
                .foregroundStyle(Color(theme.foreground).opacity(0.45))
                .help(workspace.lastErrorMessage ?? workspace.statusMessage)

            Spacer()

            if let size = workspace.terminalSize {
                Text("\(size.columns)×\(size.rows)")
                    .foregroundStyle(Color(theme.foreground).opacity(0.45))
            }

            Button(workspace.isRunning ? "Stop" : "Start") {
                workspace.toggle()
            }
            .buttonStyle(PillButtonStyle(tint: Color(theme.cursor)))
        }
        .font(.system(size: 11, design: .monospaced))
        .padding(.leading, 80)
        .padding(.trailing, 12)
        .frame(height: 28)
    }

    private var stateLabel: String {
        switch workspace.status {
        case .running:
            "running"
        case .failed:
            "failed"
        case .disconnected:
            workspace.lastExitCode.map { "exited \($0)" } ?? "stopped"
        }
    }

    private var stateColor: Color {
        switch workspace.status {
        case .running:
            Color(theme.ansiPalette[2])
        case .failed:
            Color(theme.ansiPalette[1])
        case .disconnected:
            Color(theme.foreground).opacity(0.3)
        }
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
            .overlay(Capsule().strokeBorder(tint.opacity(0.35)))
            .contentShape(Capsule())
    }
}

private extension Color {
    init(_ color: TerminiTerminalColor) {
        self.init(
            .sRGB,
            red: Double(color.red) / 255,
            green: Double(color.green) / 255,
            blue: Double(color.blue) / 255
        )
    }
}

/// Termini applies themes; it ships none. This one is sample data.
private extension TerminiTerminalTheme {
    static let demo = TerminiTerminalTheme(
        id: "midnight-bloom",
        name: "Midnight Bloom",
        colorScheme: .dark,
        background: .init(hex: 0x0D1321),
        foreground: .init(hex: 0xE6EDF7),
        cursor: .init(hex: 0xFF8A5B),
        selectionBackground: .init(hex: 0x243B53),
        selectionForeground: .init(hex: 0xF8FBFF),
        ansiPalette: [
            .init(hex: 0x172033), .init(hex: 0xFF6B6B), .init(hex: 0x8ED081), .init(hex: 0xFFD166),
            .init(hex: 0x65AFFF), .init(hex: 0xC792EA), .init(hex: 0x63D2FF), .init(hex: 0xD8E1F0),
            .init(hex: 0x41516E), .init(hex: 0xFF9C8F), .init(hex: 0xB5E48C), .init(hex: 0xFFE29A),
            .init(hex: 0x90C2FF), .init(hex: 0xE0AAFF), .init(hex: 0x9BE7FF), .init(hex: 0xFFFFFF)
        ]
    )
}
#endif
