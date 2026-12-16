import Carbon

@MainActor
final class GlobalHotKeys {
    private static var action: (@MainActor (UInt32) -> Void)?
    private var references: [EventHotKeyRef] = []
    private var handler: EventHandlerRef?

    func register(
        activeHotKeys: [UInt32: ShortcutCombination],
        action: @escaping @MainActor (UInt32) -> Void
    ) -> String {
        unregister()
        guard !activeHotKeys.isEmpty else { return "" }
        Self.action = action
        var eventType = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, _ in
                guard let event else { return OSStatus(eventNotHandledErr) }
                var identifier = EventHotKeyID()
                let result = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &identifier)
                guard result == noErr, identifier.signature == 0x4D4E_5443 else {
                    return OSStatus(eventNotHandledErr)
                }
                let number = identifier.id
                Task { @MainActor in GlobalHotKeys.action?(number) }
                return noErr
            }, 1, &eventType, nil, &handler)
        guard status == noErr else {
            Self.action = nil
            return "Failed to register the global shortcut event handler (\(status))."
        }
        var failures: [String] = []
        for (number, hotKey) in activeHotKeys.sorted(by: { $0.key < $1.key }) {
            var reference: EventHotKeyRef?
            let result = RegisterEventHotKey(
                UInt32(hotKey.keyCode), hotKey.modifiers,
                EventHotKeyID(signature: 0x4D4E_5443, id: number), GetApplicationEventTarget(), 0, &reference)
            if result == noErr, let reference {
                references.append(reference)
            } else {
                failures.append("\(hotKey.displayText) (error \(result))")
            }
        }
        return failures.isEmpty
            ? "" : "Failed to register global shortcuts: \(failures.joined(separator: "; "))."
    }

    func unregister() {
        for reference in references { UnregisterEventHotKey(reference) }
        references.removeAll()
        if let handler { RemoveEventHandler(handler) }
        handler = nil
        Self.action = nil
    }
}
