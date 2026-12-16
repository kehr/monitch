public struct InputCapabilityCache: Sendable {
    private var entries: [String: [UInt16]] = [:]

    public init() {}

    public func inputs(for displayID: String) -> [UInt16]? {
        entries[displayID]
    }

    public mutating func record(_ response: String?, for displayID: String) {
        guard let response else { return }
        entries[displayID] = CapabilitiesParser.inputCodes(in: response)
    }

    public mutating func retainConnected(_ displayIDs: Set<String>) {
        entries = entries.filter { displayIDs.contains($0.key) }
    }
}
