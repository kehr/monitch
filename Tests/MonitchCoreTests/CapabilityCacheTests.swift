import MonitchCore
import Testing

@Suite
struct CapabilityCacheTests {
    @Test func recoversAfterInitialReadFailure() {
        var cache = InputCapabilityCache()
        cache.record(nil, for: "monitor-a")
        #expect(cache.inputs(for: "monitor-a") == nil)
        cache.record("(vcp(60(11 15)))", for: "monitor-a")
        #expect(cache.inputs(for: "monitor-a") == [17, 21])
    }

    @Test func distinguishesSuccessfulEmptyCapabilitiesFromFailure() {
        var cache = InputCapabilityCache()
        cache.record("(vcp(10 12))", for: "monitor-a")
        #expect(cache.inputs(for: "monitor-a") == [])
        #expect(cache.inputs(for: "monitor-b") == nil)
    }

    @Test func invalidatesDisconnectedDeviceWithoutClearingOthers() {
        var cache = InputCapabilityCache()
        cache.record("(vcp(60(11 15)))", for: "monitor-a")
        cache.record("(vcp(60(0F)))", for: "monitor-b")
        cache.retainConnected(["monitor-b"])
        #expect(cache.inputs(for: "monitor-a") == nil)
        #expect(cache.inputs(for: "monitor-b") == [15])
    }
}
