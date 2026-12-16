import Foundation

public enum DDCReply {
    public static func parse(_ bytes: [UInt8], command: UInt8) -> (current: UInt16, maximum: UInt16)? {
        guard bytes.count >= 11, bytes[0] == 0x6E, bytes[1] & 0x7F == 8,
            bytes[2] == 2, bytes[3] == 0, bytes[4] == command,
            bytes.prefix(11).reduce(UInt8(0x50), ^) == 0
        else { return nil }
        return (
            UInt16(bytes[8]) << 8 | UInt16(bytes[9]),
            UInt16(bytes[6]) << 8 | UInt16(bytes[7])
        )
    }
}

public enum CapabilitiesParser {
    public static func inputCodes(in text: String) -> [UInt16] {
        guard let start = text.range(of: "vcp\\s*\\(", options: [.regularExpression, .caseInsensitive])
        else { return [] }
        let suffix = text[start.upperBound...]
        var depth = 1
        var section = ""
        for character in suffix {
            if character == "(" { depth += 1 }
            if character == ")" { depth -= 1 }
            if depth == 0 { break }
            section.append(character)
        }
        guard depth == 0,
            let expression = try? NSRegularExpression(
                pattern: "(?:^|\\s)60\\s*\\(([^)]*)\\)", options: .caseInsensitive),
            let match = expression.firstMatch(
                in: section, range: NSRange(section.startIndex..., in: section)),
            let values = Range(match.range(at: 1), in: section)
        else { return [] }
        var seen = Set<UInt16>()
        return section[values].split(whereSeparator: { $0.isWhitespace }).compactMap { token in
            guard let code = UInt16(token, radix: 16), (1...255).contains(code), seen.insert(code).inserted
            else { return nil }
            return code
        }
    }
}

public enum DisplayProfile {
    public static func ports(manufacturer: String, productCode: UInt16) -> [InputPort] {
        guard manufacturer == "PHL", productCode == 0xC31E else { return [] }
        return [
            InputPort(code: 17, name: "HDMI", origin: .profile),
            InputPort(code: 21, name: "USB-C", origin: .profile),
            InputPort(code: 15, name: "DisplayPort", origin: .profile),
        ]
    }

    public static func decodeInput(_ raw: UInt16, manufacturer: String, productCode: UInt16) -> UInt16? {
        if (1...255).contains(raw) { return raw }
        guard manufacturer == "PHL", productCode == 0xC31E else { return nil }
        let value = raw & 0xFF
        return ports(manufacturer: manufacturer, productCode: productCode).contains { $0.code == value }
            ? value : nil
    }

    public static func defaultName(for code: UInt16) -> String {
        switch code {
        case 1: "VGA 1"
        case 3: "DVI 1"
        case 15: "DisplayPort 1"
        case 16: "DisplayPort 2"
        case 17: "HDMI 1"
        case 18: "HDMI 2"
        case 27: "USB-C"
        default: String(format: "Input 0x%02X", code)
        }
    }
}

public struct EDIDIdentity: Sendable, Equatable {
    public let manufacturer: String
    public let productCode: UInt16
    public let serial: String
    public let name: String

    public init?(_ data: Data) {
        let bytes = [UInt8](data)
        guard bytes.count >= 128,
            Array(bytes.prefix(8)) == [0, 255, 255, 255, 255, 255, 255, 0]
        else { return nil }
        let manufacturerCode = UInt16(bytes[8]) << 8 | UInt16(bytes[9])
        let letters = [(manufacturerCode >> 10) & 31, (manufacturerCode >> 5) & 31, manufacturerCode & 31]
        guard letters.allSatisfy({ (1...26).contains($0) }) else { return nil }
        manufacturer = String(letters.map { Character(UnicodeScalar(Int($0) + 64)!) })
        productCode = UInt16(bytes[11]) << 8 | UInt16(bytes[10])
        var productName = ""
        var textSerial = ""
        for offset in stride(from: 54, through: 108, by: 18)
        where bytes[offset] == 0 && bytes[offset + 1] == 0 && bytes[offset + 2] == 0 {
            let text = String(
                decoding: bytes[(offset + 5)..<(offset + 18)].prefix { $0 != 10 }, as: UTF8.self
            )
            .trimmingCharacters(in: .whitespacesAndNewlines)
            if bytes[offset + 3] == 0xFC { productName = text }
            if bytes[offset + 3] == 0xFF { textSerial = text }
        }
        let numericSerial =
            UInt32(bytes[12]) | UInt32(bytes[13]) << 8
            | UInt32(bytes[14]) << 16 | UInt32(bytes[15]) << 24
        serial = textSerial.isEmpty ? (numericSerial == 0 ? "" : String(numericSerial)) : textSerial
        name = productName.isEmpty ? "\(manufacturer) \(String(format: "%04X", productCode))" : productName
    }

    public func stableID(fallback: String) -> String {
        "\(manufacturer)-\(String(format: "%04X", productCode))-\(serial.isEmpty ? fallback : serial)"
    }

    public func connectionScopedID(path: String) -> String {
        serial.isEmpty ? stableID(fallback: path) : "\(stableID(fallback: path))@\(path)"
    }
}
