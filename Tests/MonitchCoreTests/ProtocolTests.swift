import Foundation
import MonitchCore
import Testing

@Suite
struct ProtocolTests {
    // Published Philips reply: https://github.com/rockowitz/ddcutil/issues/162
    let philipsReply: [UInt8] = [0x6E, 0x88, 0x02, 0, 0x60, 0, 0x20, 0x0E, 0, 0, 0xFA]

    @Test func decodesPublishedReply() throws {
        let value = try #require(DDCReply.parse(philipsReply, command: 0x60))
        #expect(value.current == 0)
        #expect(value.maximum == 0x200E)
    }

    @Test func decodesCapturedReplyAndRejectsNullReply() throws {
        let captured: [UInt8] = [0x6E, 0x88, 2, 0, 0x60, 0, 0x20, 0x0E, 0x35, 0x15, 0xDA, 0x20]
        let parsed = try #require(DDCReply.parse(captured, command: 0x60))
        #expect(parsed.current == 13589)
        #expect(DDCReply.parse([0x6E, 0x80, 0xBE, 0, 0, 0, 0, 0, 0, 0, 0, 0], command: 0x60) == nil)
    }

    @Test func rejectsCorruptedChecksumAndTruncation() {
        var bad = philipsReply
        bad[9] = 21
        #expect(DDCReply.parse(bad, command: 0x60) == nil)
        #expect(DDCReply.parse(Array(philipsReply.prefix(10)), command: 0x60) == nil)
        #expect(DDCReply.parse(philipsReply, command: 0x10) == nil)
    }

    @Test func rejectsUnsupportedCommandResult() {
        var unsupported = philipsReply
        unsupported[3] = 1
        unsupported[10] ^= 1
        #expect(DDCReply.parse(unsupported, command: 0x60) == nil)
    }

    @Test(arguments: [("17", UInt16(17)), ("0x15", UInt16(21)), (" 0X11 ", UInt16(17))])
    func acceptsValidatedInputCodes(text: String, expected: UInt16) {
        #expect(InputCode.parse(text) == expected)
    }

    @Test(arguments: ["", "0", "256", "-1", "HDMI", "0x100", "0x"])
    func rejectsInvalidInputCodes(text: String) {
        #expect(InputCode.parse(text) == nil)
    }

    @Test func extractsOnlyInputValuesInsideVCPSection() {
        let capabilities = "(prot(monitor)model(60(99))vcp(10 12 60(0F 11 15 11) D6(01 04)))"
        #expect(CapabilitiesParser.inputCodes(in: capabilities) == [15, 17, 21])
        #expect(CapabilitiesParser.inputCodes(in: "(model(60(11))vcp(10 12))") == [])
        #expect(CapabilitiesParser.inputCodes(in: "(vcp(60(11 15)") == [])
    }

    @Test func isolatesObservedPhilipsHighByteQuirk() {
        // Values recorded on the real display in USB-C and HDMI modes.
        #expect(DisplayProfile.decodeInput(13589, manufacturer: "PHL", productCode: 0xC31E) == 21)
        #expect(DisplayProfile.decodeInput(8465, manufacturer: "PHL", productCode: 0xC31E) == 17)
        #expect(DisplayProfile.decodeInput(13589, manufacturer: "DEL", productCode: 0xC31E) == nil)
        #expect(DisplayProfile.decodeInput(13589, manufacturer: "PHL", productCode: 1) == nil)
        #expect(DisplayProfile.decodeInput(0, manufacturer: "PHL", productCode: 0xC31E) == nil)
        #expect(DisplayProfile.decodeInput(17, manufacturer: "DEL", productCode: 1) == 17)
    }

    @Test func profileDoesNotClaimVideoSignalPresence() {
        let ports = DisplayProfile.ports(manufacturer: "PHL", productCode: 0xC31E)
        #expect(ports.map(\.code) == [17, 21, 15])
        #expect(ports.allSatisfy { $0.signal == .unsupported })
        #expect(DisplayProfile.ports(manufacturer: "DEL", productCode: 1).isEmpty)
    }

    @Test func distinguishesIdenticalModelsWithoutSerialByPhysicalLocation() throws {
        var bytes = [UInt8](repeating: 0, count: 128)
        bytes.replaceSubrange(0..<8, with: [0, 255, 255, 255, 255, 255, 255, 0])
        bytes[8] = 0x41
        bytes[9] = 0x0C
        bytes[10] = 0x1E
        bytes[11] = 0xC3
        let identity = try #require(EDIDIdentity(Data(bytes)))
        #expect(identity.manufacturer == "PHL")
        #expect(identity.productCode == 0xC31E)
        #expect(identity.serial.isEmpty)
        #expect(identity.stableID(fallback: "port-a") != identity.stableID(fallback: "port-b"))
        #expect(EDIDIdentity(Data(bytes.prefix(64))) == nil)
        bytes[12] = 42
        let duplicateSerial = try #require(EDIDIdentity(Data(bytes)))
        #expect(duplicateSerial.stableID(fallback: "port-a") == duplicateSerial.stableID(fallback: "port-b"))
        #expect(
            duplicateSerial.connectionScopedID(path: "port-a")
                != duplicateSerial.connectionScopedID(path: "port-b"))
        #expect(
            duplicateSerial.connectionScopedID(path: "port-a")
                == duplicateSerial.connectionScopedID(path: "port-a"))
    }
}
