import CoreGraphics
import Foundation
import IOKit
import MonitchCore

public actor NativeDisplayBackend: DisplayBackend {
    private var displays: [String: NativeDisplay] = [:]
    private var capabilityCache = InputCapabilityCache()

    public init() {}

    public func scan() async -> [DisplaySnapshot] {
        let discovered = NativeDisplay.discover()
        displays = Dictionary(uniqueKeysWithValues: discovered.map { ($0.id, $0) })
        capabilityCache.retainConnected(Set(displays.keys))
        var snapshots: [DisplaySnapshot] = []
        for display in discovered {
            let raw = display.read(command: 0x60)
            let selected = raw.flatMap {
                DisplayProfile.decodeInput(
                    $0, manufacturer: display.identity.manufacturer,
                    productCode: display.identity.productCode)
            }
            if capabilityCache.inputs(for: display.id) == nil {
                capabilityCache.record(display.capabilities(), for: display.id)
            }
            var ports = DisplayProfile.ports(
                manufacturer: display.identity.manufacturer, productCode: display.identity.productCode)
            if ports.isEmpty {
                ports = (capabilityCache.inputs(for: display.id) ?? []).map {
                    InputPort(code: $0, name: DisplayProfile.defaultName(for: $0), origin: .reported)
                }
            }
            if let selected, !ports.contains(where: { $0.code == selected }) {
                ports.append(
                    InputPort(
                        code: selected, name: DisplayProfile.defaultName(for: selected), origin: .observed))
            }
            snapshots.append(
                DisplaySnapshot(
                    id: display.id, name: display.identity.name, manufacturer: display.identity.manufacturer,
                    productCode: display.identity.productCode, ports: ports, selectedInput: selected,
                    rawInput: raw,
                    status: selected == nil ? .readFailed : .ready,
                    message: selected == nil
                        ? "Unable to confirm the current input; you can try switching using a specified port."
                        : nil))
        }
        snapshots.append(contentsOf: unsupportedDisplays(excluding: discovered))
        return snapshots.sorted { ($0.name, $0.id) < ($1.name, $1.id) }
    }

    public func selectInput(displayID: String, code: UInt16) async throws {
        guard (1...255).contains(code) else { throw DisplayError.invalidInput }
        guard let display = displays[displayID] else { throw DisplayError.unavailable }
        guard display.write(command: 0x60, value: code) else { throw DisplayError.writeFailed }
    }

    private func unsupportedDisplays(excluding reachable: [NativeDisplay]) -> [DisplaySnapshot] {
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &count) == .success else { return [] }
        var identifiers = [CGDirectDisplayID](repeating: 0, count: Int(count))
        guard CGGetOnlineDisplayList(count, &identifiers, &count) == .success else { return [] }
        return identifiers.prefix(Int(count)).compactMap { identifier in
            guard CGDisplayIsBuiltin(identifier) == 0 else { return nil }
            let vendor = CGDisplayVendorNumber(identifier)
            let model = CGDisplayModelNumber(identifier)
            let serial = CGDisplaySerialNumber(identifier)
            if reachable.contains(where: {
                $0.vendorNumber == vendor && UInt32($0.identity.productCode) == model
                    && ($0.numericSerial == serial || serial == 0)
            }) {
                return nil
            }
            return DisplaySnapshot(
                id: "unavailable-\(vendor)-\(model)-\(serial)-\(identifier)",
                name: "External Display \(identifier)", manufacturer: "",
                productCode: UInt16(truncatingIfNeeded: model),
                ports: [], selectedInput: nil, rawInput: nil, status: .unsupported,
                message:
                    "This connection does not provide a native DDC control channel; virtual screens do not support physical input switching."
            )
        }
    }
}

#if arch(arm64)
    @_silgen_name("IOAVServiceCreateWithService")
    private func ioAVServiceCreateWithService(_ allocator: CFAllocator?, _ service: io_service_t)
        -> Unmanaged<CFTypeRef>?
    @_silgen_name("IOAVServiceReadI2C")
    private func ioAVServiceReadI2C(
        _ service: CFTypeRef, _ chipAddress: UInt32, _ offset: UInt32,
        _ buffer: UnsafeMutableRawPointer, _ size: UInt32
    ) -> IOReturn
    @_silgen_name("IOAVServiceWriteI2C")
    private func ioAVServiceWriteI2C(
        _ service: CFTypeRef, _ chipAddress: UInt32, _ offset: UInt32,
        _ buffer: UnsafeMutableRawPointer, _ size: UInt32
    ) -> IOReturn
    @_silgen_name("IOAVServiceCopyEDID")
    private func ioAVServiceCopyEDID(_ service: CFTypeRef, _ edid: UnsafeMutablePointer<Unmanaged<CFData>?>)
        -> IOReturn
#endif

private struct NativeDisplay {
    let id: String
    let identity: EDIDIdentity
    let vendorNumber: UInt32
    let numericSerial: UInt32
    let service: CFTypeRef

    static func discover() -> [NativeDisplay] {
        #if arch(arm64)
            var iterator = io_iterator_t()
            guard
                IOServiceGetMatchingServices(
                    kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iterator)
                    == KERN_SUCCESS
            else { return [] }
            defer { IOObjectRelease(iterator) }
            var result: [NativeDisplay] = []
            while case let entry = IOIteratorNext(iterator), entry != 0 {
                defer { IOObjectRelease(entry) }
                let location =
                    IORegistryEntryCreateCFProperty(entry, "Location" as CFString, kCFAllocatorDefault, 0)?
                    .takeRetainedValue() as? String
                guard location == "External",
                    let service = ioAVServiceCreateWithService(kCFAllocatorDefault, entry)?
                        .takeRetainedValue()
                else { continue }
                var reference: Unmanaged<CFData>?
                guard ioAVServiceCopyEDID(service, &reference) == kIOReturnSuccess,
                    let data = reference?.takeRetainedValue() as Data?, let identity = EDIDIdentity(data)
                else { continue }
                var path = [CChar](repeating: 0, count: 1024)
                guard IORegistryEntryGetPath(entry, kIOServicePlane, &path) == KERN_SUCCESS else { continue }
                let locationID = String(
                    decoding: path.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
                let bytes = [UInt8](data)
                let vendor = UInt32(bytes[8]) << 8 | UInt32(bytes[9])
                let serial =
                    UInt32(bytes[12]) | UInt32(bytes[13]) << 8
                    | UInt32(bytes[14]) << 16 | UInt32(bytes[15]) << 24
                let baseID = identity.connectionScopedID(path: locationID)
                result.append(
                    NativeDisplay(
                        id: baseID, identity: identity, vendorNumber: vendor,
                        numericSerial: serial, service: service))
            }
            return result
        #else
            return []
        #endif
    }

    private func transmit(_ packet: [UInt8]) -> Bool {
        #if arch(arm64)
            var data = packet
            for _ in 0..<2 {
                usleep(10_000)
                let result = data.withUnsafeMutableBytes { buffer in
                    ioAVServiceWriteI2C(service, 0x37, 0x51, buffer.baseAddress!, UInt32(buffer.count))
                }
                if result != kIOReturnSuccess { return false }
            }
            return true
        #else
            return false
        #endif
    }

    private func receive(count: Int) -> [UInt8]? {
        #if arch(arm64)
            var reply = [UInt8](repeating: 0, count: count)
            usleep(100_000)
            let result = reply.withUnsafeMutableBytes { buffer in
                ioAVServiceReadI2C(service, 0x37, 0x51, buffer.baseAddress!, UInt32(buffer.count))
            }
            if ProcessInfo.processInfo.environment["MONITCH_DDC_TRACE"] == "1" {
                let bytes = reply.map { String(format: "%02X", $0) }.joined(separator: " ")
                FileHandle.standardError.write(Data("DDC result=\(result) reply=\(bytes)\n".utf8))
            }
            return result == kIOReturnSuccess ? reply : nil
        #else
            return nil
        #endif
    }

    func read(command: UInt8) -> UInt16? {
        for _ in 0..<3 {
            var request: [UInt8] = [0x82, 0x01, command, 0]
            request[3] = request.prefix(3).reduce(0x6E ^ 0x51, ^)
            guard transmit(request), let reply = receive(count: 12),
                let parsed = DDCReply.parse(reply, command: command)
            else { continue }
            return parsed.current
        }
        return nil
    }

    func write(command: UInt8, value: UInt16) -> Bool {
        var data: [UInt8] = [0x84, 0x03, command, UInt8(value >> 8), UInt8(value & 0xFF), 0]
        data[5] = data.prefix(5).reduce(0x6E ^ 0x51, ^)
        return transmit(data)
    }

    func capabilities() -> String? {
        #if arch(arm64)
            var collected: [UInt8] = []
            for _ in 0..<32 {
                let offset = collected.count
                var request: [UInt8] = [0x83, 0xF3, UInt8(offset >> 8), UInt8(offset & 0xFF), 0]
                request[4] = request.prefix(4).reduce(0x6E ^ 0x51, ^)
                guard transmit(request), let reply = receive(count: 40),
                    reply[0] == 0x6E, reply[2] == 0xE3
                else { return nil }
                let length = Int(reply[1] & 0x7F)
                guard length >= 3, length + 3 <= reply.count,
                    Int(reply[3]) << 8 | Int(reply[4]) == offset,
                    reply.prefix(length + 3).reduce(UInt8(0x50), ^) == 0
                else { return nil }
                let data = reply[5..<(length + 2)]
                if data.isEmpty { return String(bytes: collected, encoding: .ascii) }
                if let terminator = data.firstIndex(of: 0) {
                    collected.append(contentsOf: data[..<terminator])
                    return String(bytes: collected, encoding: .ascii)
                }
                collected.append(contentsOf: data)
            }
        #endif
        return nil
    }
}
