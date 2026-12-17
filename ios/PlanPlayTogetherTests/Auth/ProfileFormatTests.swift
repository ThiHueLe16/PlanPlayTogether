import Testing
@testable import PlanPlayTogether

/// Mirrors the backend `HandleNormalizer` and the display-name length rule.
struct ProfileFormatTests {
    @Test func handlesAreTrimmedAndLowerCased() {
        #expect(HandleFormat.normalized("  Anna_S.2 ") == "anna_s.2")
        #expect(HandleFormat.normalized("abc") == "abc")
        #expect(HandleFormat.normalized(String(repeating: "a", count: 30)) != nil)
    }

    @Test(arguments: ["ab", String(repeating: "a", count: 31), "anna-s", "anna s", "änna", "\u{212A}elvin", "anna🙂"])
    func refusesInvalidHandles(_ handle: String) {
        #expect(HandleFormat.normalized(handle) == nil)
    }

    @Test func displayNamesCountCodePointsAfterTrimming() {
        #expect(DisplayNameFormat.normalized("  Anna Schmidt ") == "Anna Schmidt")
        #expect(DisplayNameFormat.normalized("   ") == nil)
        #expect(DisplayNameFormat.normalized(String(repeating: "é", count: 60)) != nil)
        #expect(DisplayNameFormat.normalized(String(repeating: "é", count: 61)) == nil)
        // A family emoji is one character but 5 code points, which is what the server counts.
        #expect(DisplayNameFormat.normalized(String(repeating: "👨‍👩‍👧", count: 12)) != nil)
        #expect(DisplayNameFormat.normalized(String(repeating: "👨‍👩‍👧", count: 13)) == nil)
    }
}
