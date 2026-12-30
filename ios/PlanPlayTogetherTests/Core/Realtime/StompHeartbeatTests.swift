import Testing
@testable import PlanPlayTogether

struct StompHeartbeatTests {
    @Test func eachSideUsesTheLargerOfOfferAndWish() {
        let heartbeat = StompHeartbeat(offered: 10_000, serverHeader: "5000,20000")
        #expect(heartbeat.outgoing == .milliseconds(20_000))
        #expect(heartbeat.incoming == .milliseconds(10_000))
    }

    @Test func zeroSwitchesADirectionOff() {
        #expect(StompHeartbeat(offered: 10_000, serverHeader: "10000,0").outgoing == nil)
        #expect(StompHeartbeat(offered: 10_000, serverHeader: "10000,0").incoming == .milliseconds(10_000))
        #expect(StompHeartbeat(offered: 10_000, serverHeader: "0,10000").incoming == nil)
        #expect(StompHeartbeat(offered: 0, serverHeader: "10000,10000") == StompHeartbeat(offered: 0, serverHeader: nil))
        #expect(StompHeartbeat(offered: 10_000, serverHeader: "garbage").outgoing == nil)
    }
}
