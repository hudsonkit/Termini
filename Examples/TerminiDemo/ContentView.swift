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

    var body: some View {
        VStack(spacing: 0) {
            header

            TerminiTerminalView(
                controller: workspace.controller,
                appearance: terminalAppearance
            )
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.black)
        .task {
            guard !didStart else { return }
            didStart = true
            workspace.start()
        }
        .onDisappear {
            workspace.stop()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Local PTY Demo")
                    .font(.headline)
                Text(workspace.statusMessage)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            if let size = workspace.terminalSize {
                Text("\(size.columns)x\(size.rows)")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button(workspace.isRunning ? "Stop" : "Start") {
                workspace.toggle()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(14)
        .background(.ultraThinMaterial)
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
