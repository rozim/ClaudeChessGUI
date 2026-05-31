import SwiftUI
import AppKit

/// The engine configuration dialog: pick the engine binary, connect, and (once
/// the UCI handshake completes) view the engine identity and edit its options.
struct EngineConfigView: View {
    @ObservedObject var session: EngineSession
    /// Persisted so the path is remembered between launches.
    @AppStorage("enginePath") private var enginePath: String = ""
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Chess Engine").font(.title2).bold()

            pathRow
            statusRow

            Divider()

            if !session.options.isEmpty {
                Text("Engine Options").font(.headline)
                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(session.options, id: \.name) { option in
                            OptionRow(option: option) { value in
                                session.setOption(name: option.name, value: value)
                            }
                        }
                    }
                    .padding(.trailing, 4)
                }
                .frame(maxHeight: 260)
            } else {
                Text("Connect to an engine to configure its options.")
                    .foregroundStyle(.secondary)
                    .font(.callout)
            }

            Spacer(minLength: 0)

            HStack {
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(20)
        .frame(width: 460, height: 480)
    }

    private var pathRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Path to engine binary").font(.callout).foregroundStyle(.secondary)
            HStack {
                TextField("/usr/local/bin/stockfish", text: $enginePath)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit(connect)
                Button("Choose…", action: choose)
                Button("Connect", action: connect)
                    .keyboardShortcut("r", modifiers: .command)
            }
        }
    }

    @ViewBuilder
    private var statusRow: some View {
        switch session.state {
        case .idle:
            Label("Not connected", systemImage: "circle")
                .foregroundStyle(.secondary)
        case .starting:
            HStack(spacing: 6) {
                ProgressView().controlSize(.small)
                Text("Starting engine…")
            }
        case .ready:
            VStack(alignment: .leading, spacing: 2) {
                Label("Connected", systemImage: "checkmark.circle.fill")
                    .foregroundStyle(.green)
                if !session.name.isEmpty {
                    Text(session.name).bold()
                }
                if !session.author.isEmpty {
                    Text("by \(session.author)").font(.caption).foregroundStyle(.secondary)
                }
            }
        case .failed(let message):
            Label(message, systemImage: "exclamationmark.triangle.fill")
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
        case .stopped:
            Label("Engine stopped", systemImage: "stop.circle")
                .foregroundStyle(.secondary)
        }
    }

    // MARK: - Actions

    private func connect() {
        // Trim leading/trailing whitespace before using the path.
        let trimmed = enginePath.trimmingCharacters(in: .whitespacesAndNewlines)
        enginePath = trimmed
        session.start(path: trimmed)
    }

    private func choose() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.prompt = "Choose"
        panel.message = "Select a UCI chess engine binary"
        if panel.runModal() == .OK, let url = panel.url {
            enginePath = url.path
            connect()
        }
    }
}

/// A single editable engine option, rendered with a control appropriate to its
/// UCI type.
private struct OptionRow: View {
    let option: UCIOption
    let onChange: (String?) -> Void

    @State private var boolValue = false
    @State private var intValue = 0.0
    @State private var stringValue = ""
    @State private var comboValue = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(option.name)
                .frame(width: 150, alignment: .leading)
                .lineLimit(1)
                .help(option.name)
            control
        }
        .onAppear(perform: seedDefaults)
    }

    @ViewBuilder
    private var control: some View {
        switch option.type {
        case .check:
            Toggle("", isOn: $boolValue)
                .labelsHidden()
                .onChange(of: boolValue) { _, newValue in
                    onChange(newValue ? "true" : "false")
                }
        case .spin:
            HStack(spacing: 8) {
                Slider(value: $intValue,
                       in: Double(option.min ?? 0)...Double(max(option.max ?? 100, option.min ?? 0)),
                       step: 1)
                Text("\(Int(intValue))").monospacedDigit().frame(width: 56, alignment: .trailing)
            }
            .onChange(of: intValue) { _, newValue in
                onChange(String(Int(newValue)))
            }
        case .combo:
            Picker("", selection: $comboValue) {
                ForEach(option.vars, id: \.self) { Text($0).tag($0) }
            }
            .labelsHidden()
            .onChange(of: comboValue) { _, newValue in onChange(newValue) }
        case .string, .unknown:
            TextField("value", text: $stringValue)
                .textFieldStyle(.roundedBorder)
                .onSubmit { onChange(stringValue.trimmingCharacters(in: .whitespacesAndNewlines)) }
        case .button:
            Button(option.name) { onChange(nil) }
        }
    }

    private func seedDefaults() {
        switch option.type {
        case .check:
            boolValue = (option.defaultValue == "true")
        case .spin:
            intValue = Double(Int(option.defaultValue ?? "") ?? option.min ?? 0)
        case .combo:
            comboValue = option.defaultValue ?? option.vars.first ?? ""
        case .string, .unknown:
            stringValue = option.defaultValue ?? ""
        case .button:
            break
        }
    }
}
