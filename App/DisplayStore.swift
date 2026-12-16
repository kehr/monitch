import AppKit
import Carbon
import Combine
import MonitchCore

struct DisplayConfiguration: Codable {
    var name: String
    var ports: [InputPort] = []
    var hiddenCodes: [UInt16] = []
}

struct ShortcutBinding: Codable, Equatable {
    var displayID: String
    var code: UInt16
}

struct ShortcutCombination: Codable, Equatable {
    var keyCode: UInt16
    var modifiers: UInt32
    var keyLabel: String

    private var hasControl: Bool { modifiers & UInt32(controlKey) != 0 }
    private var hasOption: Bool { modifiers & UInt32(optionKey) != 0 }
    private var hasShift: Bool { modifiers & UInt32(shiftKey) != 0 }
    private var hasCommand: Bool { modifiers & UInt32(cmdKey) != 0 }

    var displayText: String {
        var symbols: [String] = []
        if hasControl { symbols.append("Control") }
        if hasOption { symbols.append("Option") }
        if hasShift { symbols.append("Shift") }
        if hasCommand { symbols.append("Command") }
        return (symbols + [keyLabel]).joined(separator: " + ")
    }

    var symbolComponents: [String] {
        var symbols: [String] = []
        if hasControl { symbols.append("⌃") }
        if hasOption { symbols.append("⌥") }
        if hasShift { symbols.append("⇧") }
        if hasCommand { symbols.append("⌘") }
        return symbols + [keyLabel]
    }

    var menuKeyEquivalent: String? {
        keyLabel.count == 1 ? keyLabel.lowercased() : nil
    }

    var menuModifierMask: NSEvent.ModifierFlags {
        var flags: NSEvent.ModifierFlags = []
        if hasControl { flags.insert(.control) }
        if hasOption { flags.insert(.option) }
        if hasShift { flags.insert(.shift) }
        if hasCommand { flags.insert(.command) }
        return flags
    }
}

@MainActor
final class DisplayStore: ObservableObject {
    @Published private(set) var displays: [DisplaySnapshot] = []
    @Published private(set) var configurations: [String: DisplayConfiguration] = [:]
    @Published private(set) var isRefreshing = false
    @Published private(set) var switchingDisplayID: String?
    @Published private(set) var feedback: [String: String] = [:]
    @Published var shortcutStatus = ""
    @Published private(set) var shortcutFeedback: String?
    @Published private(set) var shortcutBindings: [UInt32: ShortcutBinding] = [:]
    @Published private(set) var shortcutCombinations: [UInt32: ShortcutCombination] = [:]
    @Published private(set) var recordingShortcutNumber: UInt32?
    @Published var shortcutRecordMessage: String?
    @Published var targetDisplayID: String {
        didSet { defaults.set(targetDisplayID, forKey: "shortcutTarget") }
    }
    @Published private(set) var persistenceError: String?

    private let backend: any DisplayBackend
    private let defaults: UserDefaults
    private var generation = 0
    private var refreshPending = false
    private var stopped = false
    private var polling: Task<Void, Never>?
    private var operation: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?

    init(backend: any DisplayBackend, defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults
        targetDisplayID = defaults.string(forKey: "shortcutTarget") ?? ""
        if let data = defaults.data(forKey: "displayConfigurations") {
            do {
                configurations = try JSONDecoder().decode([String: DisplayConfiguration].self, from: data)
            } catch {
                persistenceError =
                    "Unable to read the saved input configuration; the original data is preserved and overwrites are blocked until relaunch."
            }
        }

        if let data = defaults.data(forKey: "shortcutBindings") {
            shortcutBindings = (try? JSONDecoder().decode([UInt32: ShortcutBinding].self, from: data)) ?? [:]
        }

        if let data = defaults.data(forKey: "shortcutCombinations") {
            shortcutCombinations =
                (try? JSONDecoder().decode([UInt32: ShortcutCombination].self, from: data))
                ?? defaultShortcutCombinations
        } else {
            shortcutCombinations = defaultShortcutCombinations
        }
    }

    var knownDisplays: [(id: String, name: String)] {
        var names = configurations.mapValues(\.name)
        for display in displays { names[display.id] = display.name }
        return names.map { (id: $0.key, name: $0.value) }.sorted { $0.id < $1.id }
    }

    func displayName(for id: String) -> String {
        knownDisplays.first { $0.id == id }?.name ?? "Display"
    }

    func inputName(displayID: String, code: UInt16) -> String {
        configurablePorts(for: displayID).first { $0.code == code }?.name ?? "Input \(code)"
    }

    func hiddenPorts(for id: String) -> [InputPort] {
        let configuration = configurations[id]
        let hidden = Set(configuration?.hiddenCodes ?? [])
        if let display = displays.first(where: { $0.id == id }) {
            let customCodes = Set(configuration?.ports.map(\.code) ?? [])
            return display.ports.filter { hidden.contains($0.code) && !customCodes.contains($0.code) }
        }
        return (configuration?.hiddenCodes ?? []).sorted().map {
            InputPort(code: $0, name: "Input \($0)", origin: .reported)
        }
    }

    func setShortcutBinding(_ number: UInt32, displayID: String, code: UInt16?) {
        guard persistenceError == nil else { return }
        var updated = shortcutBindings
        if let code {
            updated[number] = ShortcutBinding(displayID: displayID, code: code)
        } else {
            updated.removeValue(forKey: number)
        }
        persistShortcutBindings(updated)
    }

    func shortcutBinding(for number: UInt32) -> ShortcutBinding? {
        shortcutBindings[number]
    }

    func shortcutCombination(for number: UInt32) -> ShortcutCombination? {
        shortcutCombinations[number]
    }

    func beginShortcutRecording(_ number: UInt32) {
        recordingShortcutNumber = number
        shortcutRecordMessage = nil
    }

    func cancelShortcutRecording() {
        recordingShortcutNumber = nil
        shortcutRecordMessage = nil
    }

    func handleRecordedShortcut(_ event: NSEvent) -> Bool {
        guard let number = recordingShortcutNumber else { return false }
        if event.keyCode == UInt16(kVK_Escape) {
            cancelShortcutRecording()
            return true
        }

        let modifiers = Self.carbonModifiers(from: event.modifierFlags)
        guard
            modifiers & UInt32(controlKey) != 0
                || modifiers & UInt32(optionKey) != 0
                || modifiers & UInt32(cmdKey) != 0
        else {
            shortcutRecordMessage = "A shortcut must include Control, Option, or Command."
            return true
        }

        let combination = ShortcutCombination(
            keyCode: event.keyCode,
            modifiers: modifiers,
            keyLabel: Self.keyLabel(for: event))
        guard
            !shortcutCombinations.contains(where: {
                $0.key != number && $0.value.keyCode == combination.keyCode
                    && $0.value.modifiers == combination.modifiers
            })
        else {
            shortcutRecordMessage = "This shortcut is already used by another action."
            return true
        }

        shortcutCombinations[number] = combination
        persistShortcutCombinations(shortcutCombinations)
        cancelShortcutRecording()
        return true
    }

    var activeShortcutNumbers: Set<UInt32> {
        var numbers = Set(shortcutBindings.keys)
        if !targetDisplayID.isEmpty { numbers.insert(0) }
        return numbers
    }

    var activeShortcutCombinations: [UInt32: ShortcutCombination] {
        activeShortcutNumbers.reduce(into: [:]) { result, number in
            if let combination = shortcutCombinations[number] {
                result[number] = combination
            }
        }
    }

    func canPerformShortcut(_ number: UInt32) -> Bool {
        if number == 0 {
            guard let display = displays.first(where: { $0.id == targetDisplayID }) else { return false }
            return canSelect(display)
                && display.status == .ready
                && display.selectedInput != nil
                && ports(for: display).contains { $0.code == display.selectedInput }
        }
        guard let binding = shortcutBindings[number],
            let display = displays.first(where: { $0.id == binding.displayID })
        else { return false }
        return canSelect(display) && ports(for: display).contains { $0.code == binding.code }
    }

    func shortcutActionTitle(for number: UInt32) -> String {
        if number == 0 { return "Rotate input" }
        guard let binding = shortcutBindings[number],
            let display = displays.first(where: { $0.id == binding.displayID }),
            let port = ports(for: display).first(where: { $0.code == binding.code })
        else {
            return shortcutBindings[number] == nil ? "No input bound" : "Input unavailable"
        }
        let shouldIncludeDisplay =
            knownDisplays.count > 1
            || !displays.contains { $0.id == binding.displayID }
        return shouldIncludeDisplay ? "\(display.name): \(port.name)" : port.name
    }

    func start() {
        guard polling == nil else { return }
        stopped = false
        refresh()
        polling = Task { [weak self] in
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(5)) } catch { return }
                self?.refresh()
            }
        }
    }

    func stop() {
        stopped = true
        generation += 1
        polling?.cancel()
        polling = nil
        operation?.cancel()
    }

    func ports(for display: DisplaySnapshot) -> [InputPort] {
        let configuration = configurations[display.id]
        let hidden = Set(configuration?.hiddenCodes ?? [])
        let custom = configuration?.ports ?? []
        let defaults = display.ports.filter { !hidden.contains($0.code) }.map { port in
            custom.first(where: { $0.code == port.code }) ?? port
        }
        let defaultCodes = Set(display.ports.map(\.code))
        return defaults + custom.filter { !defaultCodes.contains($0.code) }
    }

    func configurablePorts(for id: String) -> [InputPort] {
        if let display = displays.first(where: { $0.id == id }) { return ports(for: display) }
        return configurations[id]?.ports ?? []
    }

    func canSelect(_ display: DisplaySnapshot) -> Bool {
        !stopped && switchingDisplayID == nil
            && (display.status == .ready || display.status == .readFailed)
    }

    func refresh() {
        guard !stopped else { return }
        guard !isRefreshing, switchingDisplayID == nil else {
            refreshPending = true
            return
        }
        isRefreshing = true
        refreshPending = false
        let version = generation
        refreshTask = Task { [weak self, backend] in
            let result = await backend.scan()
            guard let self else { return }
            self.migrateLegacyShortcuts(in: result)
            if !self.stopped, self.generation == version { self.displays = result }
            self.isRefreshing = false
            self.refreshTask = nil
            self.drainRefresh()
        }
    }

    func select(displayID: String, code: UInt16) {
        guard let display = displays.first(where: { $0.id == displayID }), canSelect(display),
            ports(for: display).contains(where: { $0.code == code })
        else { return }
        guard display.status != .ready || display.selectedInput != code else {
            feedback[displayID] = "Input \(inputName(displayID: displayID, code: code)) is already selected."
            return
        }
        generation += 1
        let version = generation
        switchingDisplayID = displayID
        feedback[displayID] = "Switching and waiting for read-back confirmation…"
        let precedingRefresh = refreshTask
        operation = Task { [weak self, backend] in
            await precedingRefresh?.value
            guard !Task.isCancelled else { return }
            var writeError: String?
            do {
                try await backend.selectInput(displayID: displayID, code: code)
            } catch {
                writeError = error.localizedDescription
            }
            do { try await Task.sleep(for: .milliseconds(800)) } catch { return }
            let result = await backend.scan()
            guard let self, !self.stopped, self.generation == version else { return }
            self.displays = result
            if let writeError {
                self.feedback[displayID] = "Switch request failed: \(writeError)"
            } else if let confirmed = result.first(where: { $0.id == displayID }),
                confirmed.status == .ready, confirmed.selectedInput == code
            {
                self.feedback[displayID] =
                    "Confirmed input \(self.inputName(displayID: displayID, code: code))."
            } else {
                self.feedback[displayID] =
                    "Request sent, but the target input was not read back; switching is not confirmed."
            }
            self.switchingDisplayID = nil
            self.operation = nil
            self.drainRefresh()
        }
    }

    func performShortcut(_ number: UInt32) {
        if number != 0 {
            guard let binding = shortcutBindings[number] else {
                shortcutFeedback = "Shortcut not run: bind an input in Settings first."
                return
            }
            guard let display = displays.first(where: { $0.id == binding.displayID }) else {
                shortcutFeedback = "Shortcut not run: the bound display is not connected."
                return
            }
            shortcutFeedback = nil
            guard canSelect(display),
                ports(for: display).contains(where: { $0.code == binding.code })
            else {
                feedback[display.id] =
                    "Shortcut not run: the input is unavailable or the display is switching."
                return
            }
            select(displayID: display.id, code: binding.code)
            return
        }

        guard let display = displays.first(where: { $0.id == targetDisplayID }) else {
            shortcutFeedback = "Shortcut not run: select a rotation target display."
            return
        }
        shortcutFeedback = nil
        guard canSelect(display) else {
            feedback[display.id] = "Shortcut not run: the display cannot switch or is switching."
            return
        }
        let inputs = ports(for: display)
        if number == 0 {
            guard display.status == .ready, let current = display.selectedInput,
                let index = inputs.firstIndex(where: { $0.code == current }), !inputs.isEmpty
            else {
                feedback[display.id] =
                    "Cannot rotate: the current input is unknown or is not among the configured inputs."
                return
            }
            select(displayID: display.id, code: inputs[(index + 1) % inputs.count].code)
        }
    }

    func savePort(displayID: String, originalCode: UInt16?, name: String, codeText: String) -> String? {
        guard persistenceError == nil else { return persistenceError }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "Enter an input name." }
        guard let code = InputCode.parse(codeText) else {
            return "The code must be 1...255; hexadecimal using 0x is supported."
        }
        guard
            !configurablePorts(for: displayID).contains(where: { $0.code == code && $0.code != originalCode })
        else { return "This code already exists; edit the existing input." }
        var configuration = configuration(for: displayID)
        if let originalCode {
            configuration.ports.removeAll { $0.code == originalCode }
            if originalCode != code, !configuration.hiddenCodes.contains(originalCode) {
                configuration.hiddenCodes.append(originalCode)
            }
        }
        configuration.hiddenCodes.removeAll { $0 == code }
        configuration.ports.append(InputPort(code: code, name: trimmed, origin: .custom))
        persist(configuration, for: displayID)
        if let originalCode, originalCode != code {
            var updatedBindings = shortcutBindings
            for (number, binding) in shortcutBindings
            where binding.displayID == displayID && binding.code == originalCode {
                updatedBindings[number] = ShortcutBinding(displayID: displayID, code: code)
            }
            persistShortcutBindings(updatedBindings)
        }
        return nil
    }

    func deletePort(displayID: String, code: UInt16) {
        guard persistenceError == nil else { return }
        var configuration = configuration(for: displayID)
        let isDefaultPort = displays.first { $0.id == displayID }?.ports.contains { $0.code == code } ?? false
        if isDefaultPort {
            configuration.ports.removeAll { $0.code == code }
            if !configuration.hiddenCodes.contains(code) { configuration.hiddenCodes.append(code) }
        } else {
            configuration.ports.removeAll { $0.code == code }
        }
        persist(configuration, for: displayID)

        let updatedBindings = shortcutBindings.filter {
            $0.value.displayID != displayID || $0.value.code != code
        }
        persistShortcutBindings(updatedBindings)
    }

    func restorePort(displayID: String, code: UInt16) {
        guard persistenceError == nil else { return }
        var configuration = configuration(for: displayID)
        configuration.hiddenCodes.removeAll { $0 == code }
        persist(configuration, for: displayID)
    }

    private func configuration(for id: String) -> DisplayConfiguration {
        configurations[id]
            ?? DisplayConfiguration(name: displays.first(where: { $0.id == id })?.name ?? id)
    }

    private func persist(_ configuration: DisplayConfiguration, for id: String) {
        var updated = configurations
        updated[id] = configuration
        do {
            let data = try JSONEncoder().encode(updated)
            defaults.set(data, forKey: "displayConfigurations")
            configurations = updated
        } catch {
            persistenceError = "Failed to save input configuration: \(error.localizedDescription)"
        }
    }

    private func drainRefresh() {
        if refreshPending, !isRefreshing, switchingDisplayID == nil { refresh() }
    }

    private func persistShortcutBindings(_ bindings: [UInt32: ShortcutBinding]) {
        do {
            let data = try JSONEncoder().encode(bindings)
            defaults.set(data, forKey: "shortcutBindings")
            shortcutBindings = bindings
        } catch {
            persistenceError = "Failed to save shortcut bindings: \(error.localizedDescription)"
        }
    }

    private var defaultShortcutCombinations: [UInt32: ShortcutCombination] {
        [
            1: ShortcutCombination(
                keyCode: UInt16(kVK_ANSI_1), modifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "1"
            ),
            2: ShortcutCombination(
                keyCode: UInt16(kVK_ANSI_2), modifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "2"
            ),
            0: ShortcutCombination(
                keyCode: UInt16(kVK_ANSI_0), modifiers: UInt32(controlKey | optionKey | cmdKey), keyLabel: "0"
            ),
        ]
    }

    private func persistShortcutCombinations(_ combinations: [UInt32: ShortcutCombination]) {
        do {
            let data = try JSONEncoder().encode(combinations)
            defaults.set(data, forKey: "shortcutCombinations")
            shortcutCombinations = combinations
        } catch {
            persistenceError = "Failed to save custom shortcuts: \(error.localizedDescription)"
        }
    }

    private static func carbonModifiers(from flags: NSEvent.ModifierFlags) -> UInt32 {
        var modifiers: UInt32 = 0
        if flags.contains(.control) { modifiers |= UInt32(controlKey) }
        if flags.contains(.option) { modifiers |= UInt32(optionKey) }
        if flags.contains(.shift) { modifiers |= UInt32(shiftKey) }
        if flags.contains(.command) { modifiers |= UInt32(cmdKey) }
        return modifiers
    }

    private static func keyLabel(for event: NSEvent) -> String {
        switch event.keyCode {
        case UInt16(kVK_Return): return "Return"
        case UInt16(kVK_Tab): return "Tab"
        case UInt16(kVK_Space): return "Space"
        case UInt16(kVK_Delete): return "Delete"
        case UInt16(kVK_LeftArrow): return "Left"
        case UInt16(kVK_RightArrow): return "Right"
        case UInt16(kVK_DownArrow): return "Down"
        case UInt16(kVK_UpArrow): return "Up"
        default:
            if let functionLabel = Self.functionKeyLabels[event.keyCode] {
                return functionLabel
            }
            if let character = event.charactersIgnoringModifiers, !character.isEmpty {
                return character.uppercased()
            }
            return "Key \(event.keyCode)"
        }
    }

    private static let functionKeyLabels: [UInt16: String] = [
        UInt16(kVK_F1): "F1",
        UInt16(kVK_F2): "F2",
        UInt16(kVK_F3): "F3",
        UInt16(kVK_F4): "F4",
        UInt16(kVK_F5): "F5",
        UInt16(kVK_F6): "F6",
        UInt16(kVK_F7): "F7",
        UInt16(kVK_F8): "F8",
        UInt16(kVK_F9): "F9",
        UInt16(kVK_F10): "F10",
        UInt16(kVK_F11): "F11",
        UInt16(kVK_F12): "F12",
    ]

    private func migrateLegacyShortcuts(in displays: [DisplaySnapshot]) {
        guard defaults.object(forKey: "shortcutBindingsMigrated") == nil else { return }
        guard let display = displays.first(where: { $0.status == .ready && !ports(for: $0).isEmpty }) else {
            return
        }

        let inputs = ports(for: display)
        if inputs.count >= 2 {
            var migrated = shortcutBindings
            migrated[1] = ShortcutBinding(displayID: display.id, code: inputs[0].code)
            migrated[2] = ShortcutBinding(displayID: display.id, code: inputs[1].code)
            persistShortcutBindings(migrated)
        }
        defaults.set(true, forKey: "shortcutBindingsMigrated")
    }
}
