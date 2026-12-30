import Foundation
import Testing
@testable import PlanPlayTogether

struct UpdatePlanBodyTests {
    private static let plan = PlanFixtures.lisbonDetail

    private func encoded(_ body: UpdatePlanBody) throws -> String {
        String(decoding: try JSONCoding.encoder().encode(body), as: UTF8.self)
    }

    @Test func anUntouchedDraftChangesNothing() throws {
        let body = UpdatePlanBody(from: Self.plan, to: PlanDraft(plan: Self.plan))

        #expect(body.isEmpty)
        #expect(try encoded(body) == #"{"version":3}"#)
    }

    @Test func onlyChangedFieldsAreSentAndTrimmed() throws {
        var draft = PlanDraft(plan: Self.plan)
        draft.title = "  Lisbon & Sintra "
        draft.endDate = CalendarDate("2026-12-15")!

        let body = UpdatePlanBody(from: Self.plan, to: draft)

        #expect(try encoded(body) == #"{"endDate":"2026-12-15","title":"Lisbon & Sintra","version":3}"#)
    }

    @Test func whitespaceOnlyEditsAreNoChange() {
        var draft = PlanDraft(plan: Self.plan)
        draft.title = Self.plan.title + "  "
        draft.destination = " " + (Self.plan.destination ?? "")

        #expect(UpdatePlanBody(from: Self.plan, to: draft).isEmpty)
    }

    @Test func blankOptionalFieldsAreClearedWithNull() throws {
        var draft = PlanDraft(plan: Self.plan)
        draft.destination = "   "
        draft.description = ""

        let body = UpdatePlanBody(from: Self.plan, to: draft)

        #expect(try encoded(body) == #"{"description":null,"destination":null,"version":3}"#)
    }

    @Test func aFieldTheServerOmittedIsSetWhenFilled() throws {
        let plan = PlanSettingsFixtures.plan(destination: nil)
        var draft = PlanDraft(plan: plan)
        draft.destination = "Porto"

        #expect(try encoded(UpdatePlanBody(from: plan, to: draft)) == #"{"destination":"Porto","version":3}"#)
        draft.destination = ""
        #expect(UpdatePlanBody(from: plan, to: draft).isEmpty)
    }

    @Test func aCoverChangeAloneIsAChange() throws {
        let body = UpdatePlanBody(from: Self.plan, to: PlanDraft(plan: Self.plan), cover: .set("m1"))

        #expect(!body.isEmpty)
        #expect(try encoded(body) == #"{"coverMediaId":"m1","version":3}"#)
    }

    @Test func patchValuesComeFromTheOldAndNewValue() {
        #expect(PatchValue<String>.change(from: "a", to: "a") == .unchanged)
        #expect(PatchValue<String>.change(from: nil, to: nil) == .unchanged)
        #expect(PatchValue<String>.change(from: "a", to: "b") == .set("b"))
        #expect(PatchValue<String>.change(from: nil, to: "b") == .set("b"))
        #expect(PatchValue<String>.change(from: "a", to: nil) == .clear)
    }

    @Test func draftsTellWhichFieldsChangedAndCopyThem() {
        let original = PlanDraft(plan: Self.plan)
        var edited = original
        edited.title = "New"
        edited.startDate = CalendarDate("2026-12-11")!

        #expect(edited.changedFields(from: original) == [.title, .startDate])
        #expect(edited.fieldsAnsweringProblems(since: original) == [.title, .startDate, .endDate])

        var other = original
        other.take(.title, from: edited)
        #expect(other.title == "New")
        #expect(other.startDate == original.startDate)
    }
}
