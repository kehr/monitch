import Foundation

public enum InputOrigin: String, Codable, Sendable {
    case reported, observed, profile, custom
}

public enum SignalState: String, Codable, Sendable {
    case unsupported, unknown, present, absent
}

public struct InputPort: Identifiable, Codable, Equatable, Sendable {
    public var code: UInt16
    public var name: String
    public var origin: InputOrigin
    public var signal: SignalState
    public var id: UInt16 { code }

    public init(code: UInt16, name: String, origin: InputOrigin, signal: SignalState = .unsupported) {
        self.code = code
        self.name = name
        self.origin = origin
        self.signal = signal
    }
}

public enum DisplayStatus: String, Codable, Sendable {
    case ready, readFailed, unsupported, disconnected
}

public struct DisplaySnapshot: Identifiable, Codable, Equatable, Sendable {
    public var id: String
    public var name: String
    public var manufacturer: String
    public var productCode: UInt16
    public var ports: [InputPort]
    public var selectedInput: UInt16?
    public var rawInput: UInt16?
    public var status: DisplayStatus
    public var message: String?

    public init(
        id: String, name: String, manufacturer: String, productCode: UInt16,
        ports: [InputPort], selectedInput: UInt16?, rawInput: UInt16?,
        status: DisplayStatus, message: String? = nil
    ) {
        self.id = id
        self.name = name
        self.manufacturer = manufacturer
        self.productCode = productCode
        self.ports = ports
        self.selectedInput = selectedInput
        self.rawInput = rawInput
        self.status = status
        self.message = message
    }
}

public protocol DisplayBackend: Sendable {
    func scan() async -> [DisplaySnapshot]
    func selectInput(displayID: String, code: UInt16) async throws
}

public enum DisplayError: Error, LocalizedError, Sendable {
    case unavailable, writeFailed, invalidInput

    public var errorDescription: String? {
        switch self {
        case .unavailable: "The display control channel is unavailable; check the connection and refresh."
        case .writeFailed: "Failed to send the switch request; check the display DDC/CI setting."
        case .invalidInput: "The input code must be between 1 and 255."
        }
    }
}

public enum InputCode {
    public static func parse(_ value: String) -> UInt16? {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        let hex = text.lowercased().hasPrefix("0x")
        guard let code = UInt16(hex ? String(text.dropFirst(2)) : text, radix: hex ? 16 : 10),
            (1...255).contains(code)
        else { return nil }
        return code
    }
}
