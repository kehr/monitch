import MonitchCore
import SwiftUI

@MainActor
struct SettingsView: View {
    @ObservedObject var store: DisplayStore
    @State private var displayID = ""
    @State private var originalCode: UInt16?
    @State private var isAdding = false
    @State private var inputName = ""
    @State private var codeText = ""
    @State private var validationMessage: String?

    private let titleColumnWidth: CGFloat = 112
    private let controlColumnWidth: CGFloat = 250
    private let rowColumnSpacing: CGFloat = 12
    private let editorLabelWidth: CGFloat = 102

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                displayCard
                shortcutCard
                inputCard
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)
            .padding(.top, 16)
            .padding(.bottom, 20)
        }
        .frame(width: 600, height: 580)
        .background(Color(nsColor: .controlBackgroundColor))
        .accessibilityLabel("Monitch Settings")
        .onAppear {
            if displayID.isEmpty {
                displayID =
                    store.targetDisplayID.isEmpty
                    ? (store.knownDisplays.first?.id ?? "") : store.targetDisplayID
            }
        }
        .onChange(of: displayID) { _, _ in resetEditor() }
    }

    private var displayCard: some View {
        settingsCard(title: "Display") {
            settingsRow("Display") {
                targetDisplayPicker
            }

            cardDivider()
            settingsRow("Status") {
                HStack(spacing: 6) {
                    if let status = connectionStatus {
                        StatusBadge(text: status.text, color: status.color)
                    }
                    if let inputStatus = currentInputStatus {
                        Text(inputStatus)
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .trailing)
            }

            if let feedback = store.feedback[displayID], !feedback.isEmpty {
                Text(feedback)
                    .font(.callout)
                    .foregroundStyle(feedback.lowercased().contains("failed") ? .red : .secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var shortcutCard: some View {
        settingsCard(
            title: "Global Shortcuts",
            footer: "Click a shortcut to record it. Press the new combination to save, or Esc to cancel."
        ) {
            shortcutInputRow(number: 1, title: "First input")
            cardDivider()
            shortcutInputRow(number: 2, title: "Second input")
            cardDivider()
            shortcutRotationRow

            if store.recordingShortcutNumber != nil || shortcutHasError
                || store.shortcutFeedback != nil || store.shortcutRecordMessage != nil
            {
                cardDivider()
                shortcutStatus
            }
        }
    }

    @ViewBuilder
    private var shortcutStatus: some View {
        if let recordingNumber = store.recordingShortcutNumber {
            Text(
                "Recording \(shortcutActionName(recordingNumber)). Press the new combination to save, or Esc to cancel."
            )
            .font(.callout)
            .foregroundStyle(.tint)
        }

        if shortcutHasError {
            Text(store.shortcutStatus)
                .font(.callout)
                .foregroundStyle(.red)
        }

        if let feedback = store.shortcutFeedback {
            Text(feedback)
                .font(.callout)
                .foregroundStyle(.red)
        }

        if let recordMessage = store.shortcutRecordMessage {
            Text(recordMessage)
                .font(.callout)
                .foregroundStyle(.red)
        }
    }

    private var inputCard: some View {
        settingsCard(
            title: "Inputs",
            footer:
                "Edit is available from the More menu beside each input. Default inputs can be hidden and restored; delete only removes custom inputs."
        ) {
            if store.configurablePorts(for: displayID).isEmpty {
                Text("No configurable inputs")
                    .font(.callout)
                    .foregroundStyle(.secondary)
            } else {
                let ports = store.configurablePorts(for: displayID)
                ForEach(ports.indices, id: \.self) { index in
                    if index > 0 {
                        cardDivider()
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        inputRow(ports[index])
                        if originalCode == ports[index].code {
                            inputEditor(title: "Edit Input", saveTitle: "Save Changes")
                        }
                    }
                }
            }

            cardDivider()
            if isAdding {
                inputEditor(title: "Add Input", saveTitle: "Add Input")
            } else {
                HStack {
                    Spacer()
                    Button("Add Input") {
                        originalCode = nil
                        isAdding = true
                        inputName = ""
                        codeText = ""
                        validationMessage = nil
                    }
                    .disabled(!canConfigureSelectedDisplay)
                }
                .padding(.vertical, 7)
            }

            if !hiddenInputs.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Hidden default inputs")
                        .font(.footnote.weight(.medium))
                    ForEach(hiddenInputs) { port in
                        HStack {
                            Text(port.name)
                                .font(.callout)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            Button("Restore") {
                                store.restorePort(displayID: displayID, code: port.code)
                            }
                            .disabled(store.persistenceError != nil)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }

            if let error = store.persistenceError {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.red)
            }
        }
    }

    private func settingsCard<Content: View>(
        title: String,
        footer: String? = nil,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.body.weight(.semibold))

            VStack(alignment: .leading, spacing: 0) {
                content()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 5)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color(nsColor: .quaternarySystemFill), in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if let footer {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func settingsRow<Content: View>(
        _ title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        HStack(alignment: .center, spacing: rowColumnSpacing) {
            Text(title)
                .font(.body)
                .frame(width: titleColumnWidth, alignment: .leading)

            content()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 11)
    }

    private var targetDisplayPicker: some View {
        Picker("Display", selection: $displayID) {
            ForEach(store.knownDisplays, id: \.id) { display in
                Text(displayLabel(id: display.id, name: display.name)).tag(display.id)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .controlSize(.regular)
    }

    private func shortcutInputRow(number: UInt32, title: String) -> some View {
        HStack(alignment: .center, spacing: rowColumnSpacing) {
            Text(title)
                .font(.body)
                .frame(width: titleColumnWidth, alignment: .leading)

            shortcutTargetPicker(number: number, title: "\(title) target input")
                .frame(width: controlColumnWidth, alignment: .leading)

            Spacer(minLength: 8)

            shortcutRecordButton(number: number)
        }
        .padding(.vertical, 6)
    }

    private var shortcutRotationRow: some View {
        HStack(alignment: .center, spacing: rowColumnSpacing) {
            Text("Rotate input")
                .font(.body)
                .frame(width: titleColumnWidth, alignment: .leading)

            rotationTargetPicker
                .frame(width: controlColumnWidth, alignment: .leading)

            Spacer(minLength: 8)

            shortcutRecordButton(number: 0)
        }
        .padding(.vertical, 6)
    }

    private func shortcutTargetPicker(number: UInt32, title: String) -> some View {
        Picker(title, selection: shortcutSelection(number)) {
            Text("Unbound").tag(ShortcutOption?.none)

            ForEach(store.knownDisplays, id: \.id) { display in
                Section(store.displayName(for: display.id)) {
                    ForEach(store.configurablePorts(for: display.id)) { port in
                        Text(port.name).tag(
                            ShortcutOption?(ShortcutOption(displayID: display.id, code: port.code))
                        )
                    }
                }
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .controlSize(.regular)
        .disabled(store.persistenceError != nil)
    }

    private var rotationTargetPicker: some View {
        Picker("Rotation target display", selection: $store.targetDisplayID) {
            Text("None").tag("")

            ForEach(store.knownDisplays, id: \.id) { display in
                Text(displayLabel(id: display.id, name: display.name)).tag(display.id)
            }
        }
        .pickerStyle(.menu)
        .labelsHidden()
        .controlSize(.regular)
    }

    private func cardDivider() -> some View {
        Divider()
            .opacity(0.45)
    }

    private func shortcutSelection(_ number: UInt32) -> Binding<ShortcutOption?> {
        Binding {
            guard let binding = store.shortcutBinding(for: number) else { return nil }
            return ShortcutOption(displayID: binding.displayID, code: binding.code)
        } set: { option in
            store.setShortcutBinding(number, displayID: option?.displayID ?? "", code: option?.code)
        }
    }

    private func shortcutRecordButton(number: UInt32) -> some View {
        let combination = store.shortcutCombination(for: number)
        let isRecording = store.recordingShortcutNumber == number
        let currentValue = combination?.displayText ?? "Not set"
        let helpText =
            isRecording
            ? "Recording \(shortcutActionName(number)); press Esc to cancel"
            : "\(shortcutActionName(number)): \(currentValue); click to change"

        return Button {
            if isRecording {
                store.cancelShortcutRecording()
            } else {
                store.beginShortcutRecording(number)
            }
        } label: {
            HStack(spacing: 3) {
                if isRecording {
                    shortcutKeycap(
                        "···",
                        foreground: .accentColor,
                        border: Color.accentColor.opacity(0.5)
                    )
                } else if let combination {
                    ForEach(combination.symbolComponents.indices, id: \.self) { index in
                        shortcutKeycap(combination.symbolComponents[index])
                    }
                } else {
                    shortcutKeycap("Not set", foreground: .secondary)
                }
            }
            .frame(minWidth: 112, minHeight: 28, alignment: .trailing)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(helpText)
        .accessibilityLabel("Change \(shortcutActionName(number)) shortcut")
        .accessibilityValue(isRecording ? "Recording" : currentValue)
    }

    private func shortcutKeycap(
        _ label: String,
        foreground: Color = .primary,
        border: Color? = nil
    ) -> some View {
        Text(label)
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .foregroundStyle(foreground)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 5)
            .frame(minWidth: 19, minHeight: 21)
            .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 5))
            .overlay {
                if let border {
                    RoundedRectangle(cornerRadius: 5)
                        .stroke(border, lineWidth: 1)
                }
            }
    }

    private func inputRow(_ port: InputPort) -> some View {
        let isCurrent = selectedDisplay?.status == .ready && selectedDisplay?.selectedInput == port.code
        let isDefaultPort = selectedDisplay?.ports.contains { $0.code == port.code } ?? false

        return HStack(alignment: .center, spacing: rowColumnSpacing) {
            Text(port.name)
                .font(.body.weight(isCurrent ? .semibold : .regular))
                .foregroundStyle(isCurrent ? Color.accentColor : Color.primary)
                .lineLimit(1)
                .truncationMode(.middle)
                .layoutPriority(1)

            Spacer(minLength: 10)

            if isCurrent {
                Text("Current")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.tint)
            }

            HStack(spacing: 10) {
                detailText(sourceName(for: port))
                detailText("Code \(port.code)")
            }

            Menu {
                Button("Edit") {
                    startEditing(port)
                }

                Divider()

                Button(
                    isDefaultPort ? "Hide Default Input" : "Delete Custom Input",
                    role: .destructive
                ) {
                    store.deletePort(displayID: displayID, code: port.code)
                    if originalCode == port.code { resetEditor() }
                }
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.body)
                    .foregroundStyle(.secondary)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.hidden)
            .accessibilityLabel("Manage \(port.name)")
            .accessibilityHint("Edit, hide, or delete the input")
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(rowAccessibilityLabel(port, isCurrent: isCurrent))
    }

    private func inputEditor(title: String, saveTitle: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: rowColumnSpacing) {
                Text("Name")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: editorLabelWidth, alignment: .leading)

                TextField("", text: $inputName)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("Input name")
            }

            HStack(alignment: .center, spacing: rowColumnSpacing) {
                Text("DDC code")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(width: editorLabelWidth, alignment: .leading)

                TextField("", text: $codeText)
                    .textFieldStyle(.roundedBorder)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityLabel("DDC code")
            }

            if let validationMessage {
                Text(validationMessage)
                    .font(.callout)
                    .foregroundStyle(.red)
            }

            HStack(spacing: 8) {
                Spacer()

                Button("Cancel") { resetEditor() }
                    .keyboardShortcut(.cancelAction)

                Button(saveTitle) {
                    validationMessage = store.savePort(
                        displayID: displayID, originalCode: originalCode,
                        name: inputName, codeText: codeText)
                    if validationMessage == nil { resetEditor() }
                }
                .keyboardShortcut(.return, modifiers: [])
                .buttonStyle(.borderedProminent)
                .disabled(store.persistenceError != nil)
            }
        }
        .padding(10)
        .background(Color(nsColor: .controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private func shortcutActionName(_ number: UInt32) -> String {
        switch number {
        case 1: "First input"
        case 2: "Second input"
        default: "Rotate input"
        }
    }

    private func startEditing(_ port: InputPort) {
        originalCode = port.code
        isAdding = false
        inputName = port.name
        codeText = String(port.code)
        validationMessage = nil
    }

    private func resetEditor() {
        originalCode = nil
        isAdding = false
        inputName = ""
        codeText = ""
        validationMessage = nil
    }

    private var canConfigureSelectedDisplay: Bool { selectedDisplay?.status != .unsupported }

    private var selectedDisplay: DisplaySnapshot? {
        store.displays.first { $0.id == displayID }
    }

    private var hiddenInputs: [InputPort] {
        store.hiddenPorts(for: displayID)
    }

    private var connectionStatus: (text: String, color: Color)? {
        if store.switchingDisplayID == displayID {
            return ("Switching", .accentColor)
        }

        guard let display = selectedDisplay else {
            if store.isRefreshing { return ("Scanning", .secondary) }
            return ("Disconnected", .secondary)
        }

        switch display.status {
        case .ready:
            return ("Connected", .green)
        case .readFailed:
            return ("Input read failed", .orange)
        case .unsupported:
            return ("Input switching unsupported", .red)
        case .disconnected:
            return ("Disconnected", .secondary)
        }
    }

    private var currentInputStatus: String? {
        guard let display = selectedDisplay, display.status == .ready,
            let selectedInput = display.selectedInput
        else { return nil }
        return "Current \(store.inputName(displayID: displayID, code: selectedInput))"
    }

    private var shortcutHasError: Bool {
        store.shortcutStatus.lowercased().contains("failed")
    }

    private func sourceName(for port: InputPort) -> String {
        switch port.origin {
        case .custom: "Custom"
        case .reported: "Auto-detected"
        case .observed: "Read-back"
        case .profile: "Model profile"
        }
    }

    private func rowAccessibilityLabel(_ port: InputPort, isCurrent: Bool) -> String {
        let current = isCurrent ? ", current input" : ""
        return "\(port.name), \(sourceName(for: port)), code \(port.code)\(current)"
    }

    private func displayLabel(id: String, name: String) -> String {
        let suffix = store.displays.contains { $0.id == id } ? "" : " (disconnected)"
        let duplicates = store.knownDisplays.filter { $0.name == name }
        let index = duplicates.firstIndex { $0.id == id }.map { " (Display \($0 + 1))" } ?? ""
        return "\(name)\(duplicates.count > 1 ? index : "")\(suffix)"
    }
}

private struct ShortcutOption: Hashable {
    let displayID: String
    let code: UInt16
}

private struct StatusBadge: View {
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(text)
                .font(.callout)
        }
    }
}

private func detailText(_ text: String) -> some View {
    Text(text)
        .font(.caption)
        .foregroundStyle(.secondary)
        .lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
}
