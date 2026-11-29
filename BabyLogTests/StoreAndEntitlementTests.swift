import Foundation
import XCTest
@testable import BabyLog

final class StoreAndEntitlementTests: XCTestCase {
    private let day: TimeInterval = 86_400
    private let zone = TimeZone(secondsFromGMT: 0)!

    func testLegacyEntitlementWithoutTrialDaysKeepsItsOriginalThirtyDays() throws {
        let firstOpen = Date(timeIntervalSince1970: 1_700_000_000)
        let paidStart = firstOpen.addingTimeInterval(120 * day)
        let legacy = try JSONSerialization.data(withJSONObject: [
            "firstOpen": firstOpen.timeIntervalSinceReferenceDate,
            "proStartedAt": paidStart.timeIntervalSinceReferenceDate,
            "purchasedPro": false
        ])
        var entitlement = try JSONDecoder().decode(Entitlement.self, from: legacy)
        XCTAssertEqual(entitlement.trialDays, 30)
        XCTAssertEqual(entitlement.trialStart, paidStart)
        XCTAssertEqual(entitlement.trialEnd, paidStart.addingTimeInterval(30 * day))
        XCTAssertEqual(entitlement.remainingDays(at: paidStart), 30)
        XCTAssertTrue(entitlement.hasPro(at: paidStart, free: false))
        XCTAssertEqual(entitlement.remainingDays(at: entitlement.trialEnd.addingTimeInterval(-1)), 1)
        XCTAssertTrue(entitlement.hasPro(at: entitlement.trialEnd.addingTimeInterval(-1), free: false))
        XCTAssertEqual(entitlement.remainingDays(at: entitlement.trialEnd), 0)
        XCTAssertFalse(entitlement.hasPro(at: entitlement.trialEnd, free: false))
        XCTAssertTrue(entitlement.hasPro(at: paidStart.addingTimeInterval(90 * day), free: true))

        entitlement.applyTrialReceipt(paidStart.addingTimeInterval(10 * day), revoked: false)
        XCTAssertEqual(entitlement.trialStart, paidStart)
        let originalReceipt = paidStart.addingTimeInterval(-7 * day)
        entitlement.applyTrialReceipt(originalReceipt, revoked: false)
        XCTAssertEqual(entitlement.trialStart, originalReceipt)
        entitlement.applyTrialReceipt(originalReceipt, revoked: true)
        XCTAssertEqual(entitlement.trialStart, paidStart)
    }

    func testNewInstallStartsFreeAndStaysFreeAfterEncoding() throws {
        let firstOpen = Date(timeIntervalSince1970: 1_700_000_000)
        let new = Entitlement(firstOpen: firstOpen)
        let disk = try JSONEncoder().encode(new)
        let reloaded = try JSONDecoder().decode(Entitlement.self, from: disk)
        XCTAssertEqual(reloaded, new)
        XCTAssertEqual(reloaded.trialDays, 0)
        XCTAssertEqual(reloaded.trialEnd, firstOpen)
        XCTAssertEqual(reloaded.remainingDays(at: firstOpen), 0)
        XCTAssertFalse(reloaded.hasPro(at: firstOpen, free: false))
        XCTAssertFalse(reloaded.hasPro(at: firstOpen.addingTimeInterval(day), free: false))
    }

    func testRestoredLegacyReceiptRetainsOnlyItsOriginalWindow() {
        let now = Date(timeIntervalSince1970: 1_700_000_000)
        let originalPurchase = now.addingTimeInterval(-29 * day)
        var entitlement = Entitlement(firstOpen: now)
        entitlement.applyTrialReceipt(originalPurchase, revoked: false)
        XCTAssertEqual(entitlement.remainingDays(at: now), 1)
        XCTAssertTrue(entitlement.hasPro(at: now, free: false))
        XCTAssertFalse(entitlement.hasPro(at: now.addingTimeInterval(day), free: false))
        entitlement.applyTrialReceipt(originalPurchase, revoked: true)
        XCTAssertEqual(entitlement.trialDays, 0)
        XCTAssertFalse(entitlement.hasPro(at: now, free: false))
    }

    func testVerifiedPurchaseRetainsOfflineAccessAndRefundRemovesIt() {
        let start = Date(timeIntervalSince1970: 1_700_000_000)
        let now = start.addingTimeInterval(31 * day)
        var entitlement = Entitlement(firstOpen: start)
        XCTAssertFalse(entitlement.hasPro(at: now, free: false))
        entitlement.applyProReceipt(true)
        entitlement.applyProReceipt(nil)
        XCTAssertTrue(entitlement.hasPro(at: now, free: false))
        entitlement.applyProReceipt(false)
        XCTAssertFalse(entitlement.hasPro(at: now, free: false))
    }

    func testEmptyFirstLaunchIsDistinguishedFromAnExistingProfileWithoutRecords() async throws {
        let store = try await LogStore.open(isolated: true)
        let existingBeforeBootstrap = try await store.hasStoredProfiles()
        XCTAssertFalse(existingBeforeBootstrap)

        let snapshot = try await store.bootstrap()
        XCTAssertTrue(snapshot.entries.isEmpty)
        let existingAfterBootstrap = try await store.hasStoredProfiles()
        XCTAssertTrue(existingAfterBootstrap)
    }

    func testFreeDailyCapKeepsExistingEntriesEditableAndResetsWithDate() async throws {
        let store = try await LogStore.open(isolated: true)
        let id = try await store.bootstrap().selectedID
        let zone = Launch.zone
        let calendar = LogTime.calendar(zone)
        let now = calendar.startOfDay(for: .now).addingTimeInterval(12 * 3_600)
        let free = LogAccess(premium: false)
        var draft = LogDraft(kind: .nursing, date: now, zone: zone)
        let insert = LogMutation.record(draft, babyID: id, editing: nil, now: now)
        for count in 1...5 {
            let saved = try await store.apply(insert, access: free)
            XCTAssertEqual(saved.snapshot.entries.count, count)
        }
        do {
            _ = try await store.apply(insert, access: free)
            XCTFail("The sixth free record on one date must be locked.")
        } catch LogProblem.locked {}

        let premiumWrite = try await store.apply(insert, access: .init(premium: true))
        let existing = try XCTUnwrap(premiumWrite.inserted)
        draft.side = .left
        let edit = try await store.apply(.record(draft, babyID: id, editing: existing, now: now), access: free)
        XCTAssertEqual(edit.snapshot.entries.count, 6)
        XCTAssertEqual(edit.snapshot.entries.first { $0.id == existing }?.side, .left)

        let secondBaby = try await store.apply(.addBaby("Kai", allowed: true)).snapshot.selectedID
        let other = try await store.apply(.record(draft, babyID: secondBaby, editing: nil, now: now), access: free)
        XCTAssertEqual(other.snapshot.entries.count, 1)

        let nextDay = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: now))
        draft.date = nextDay
        let next = try await store.apply(.record(draft, babyID: id, editing: nil, now: nextDay), access: free)
        XCTAssertEqual(next.snapshot.entriesByBaby[id]?.count, 7)
    }

    func testFreeHistoryIncludesTodayAndSixPriorCalendarDays() throws {
        let zone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
        let calendar = LogTime.calendar(zone)
        let now = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 3, day: 10, hour: 0)))
        let access = LogAccess(premium: false)
        XCTAssertEqual(access.firstVisibleDay(at: now, zone: zone), "2026-03-04")
        let id = UUID()
        let records = try [7, 6, 0].map { offset in
            let date = try XCTUnwrap(calendar.date(byAdding: .day, value: -offset, to: now))
            return try LogDraft(kind: .nursing, date: date, zone: zone).record(babyID: id, now: now)
        }
        XCTAssertEqual(access.visibleRecords(records, at: now, zone: zone).map(\.day), ["2026-03-04", "2026-03-10"])
        XCTAssertEqual(LogAccess(premium: true).visibleRecords(records, at: now, zone: zone).count, 3)
    }

    func testSamplesPersistSeparatelyAndFailedUseCanBeReturned() throws {
        let suite = "BabyLogSamplesTests.\(UUID())"
        let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
        defer { defaults.removePersistentDomain(forName: suite) }
        let first = PremiumSamples(defaults: defaults)
        first.setUsed(true, for: .csv)
        first.setUsed(true, for: .charts)
        let reloaded = PremiumSamples(defaults: try XCTUnwrap(UserDefaults(suiteName: suite)))
        XCTAssertTrue(reloaded.hasUsed(.csv))
        XCTAssertTrue(reloaded.hasUsed(.charts))
        XCTAssertFalse(reloaded.hasUsed(.history))
        reloaded.setUsed(false, for: .csv)
        XCTAssertFalse(first.hasUsed(.csv))
        XCTAssertTrue(first.hasUsed(.charts))
    }

    func testWidgetRoutesRoundTripAndRejectUnexpectedURLs() throws {
        for route in WidgetRoute.allCases { XCTAssertEqual(WidgetRoute(url: route.url), route) }
        for value in ["https://widget/feed", "com.hgsldswk.babylog://widget/unknown",
                      "com.hgsldswk.babylog://other/feed", "com.hgsldswk.babylog://widget/feed?extra=value"] {
            XCTAssertNil(WidgetRoute(url: try XCTUnwrap(URL(string: value))))
        }
    }

    func testStoreBootstrapRollbackUndoUnitAndLockedProfile() async throws {
        let store = try await LogStore.open(isolated: true)
        let first = try await store.bootstrap()
        let second = try await store.bootstrap()
        XCTAssertEqual(first.babies.count, 1)
        XCTAssertEqual(first.selectedID, second.selectedID)
        let other = try await store.apply(.addBaby("Kai", allowed: true)).snapshot.selectedID
        do {
            _ = try await store.apply(.addBaby("Locked", allowed: false))
            XCTFail("Adding an extra profile requires Premium.")
        } catch LogProblem.locked {}

        let _ = try await store.apply(.select(first.selectedID))
        let now = Date.now
        var invalid = LogDraft(kind: .bottle, date: now, zone: zone, unit: .ml)
        invalid.amount = "bad"
        do {
            _ = try await store.apply(.record(invalid, babyID: first.selectedID, editing: nil, now: now))
            XCTFail("Invalid input must fail.")
        } catch LogProblem.amount {}
        invalid.amount = "90"
        let write = try await store.apply(.record(invalid, babyID: first.selectedID, editing: nil, now: now))
        let id = try XCTUnwrap(write.inserted)
        XCTAssertEqual(write.snapshot.entries.count, 1)
        let changed = try await store.apply(.presets(first.selectedID, MilkPresets(unit: .oz)))
        XCTAssertEqual(changed.snapshot.selected?.presets.unit, .oz)
        XCTAssertEqual(changed.snapshot.entries.first?.unit, .ml)

        let switched = try await store.apply(.select(other))
        XCTAssertTrue(switched.snapshot.entries.isEmpty)
        let record = LogDraft(kind: .nursing, date: now, zone: zone)
        let secondWrite = try await store.apply(.record(record, babyID: other, editing: nil, now: now))
        let removed = try await store.apply(.delete(id: id, babyID: first.selectedID))
        XCTAssertEqual(removed.snapshot.entries.map(\.id), [try XCTUnwrap(secondWrite.inserted)])
        XCTAssertTrue(removed.snapshot.entriesByBaby[first.selectedID]?.isEmpty ?? true)
        XCTAssertEqual(removed.snapshot.babies.count, 2)
    }

    func testCoreReviewRequiresThreeActionsOnTwoLocalDates() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Asia/Tokyo"))
        let firstDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 11, day: 23, hour: 23)))
        let nextDay = firstDay.addingTimeInterval(2 * 3600)
        let empty = try JSONDecoder().decode(CoreReviewProgress.self, from: Data("{}".utf8))
        XCTAssertFalse(empty.isEligible)
        var progress = CoreReviewProgress.recording(empty, at: firstDay, calendar: calendar)
        var twoDays = progress
        twoDays.record(at: nextDay, calendar: calendar)
        XCTAssertFalse(twoDays.isEligible)
        progress.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(progress.isEligible)

        var sameDay = progress
        sameDay.record(at: firstDay, calendar: calendar)
        XCTAssertFalse(sameDay.isEligible)

        let data = try JSONEncoder().encode(progress)
        progress = try JSONDecoder().decode(CoreReviewProgress.self, from: data)
        progress.record(at: nextDay, calendar: calendar)
        XCTAssertTrue(progress.isEligible)
    }

    func testSevenDistinctDaysAcrossProfilesAndDaytimeReview() async throws {
        let store = try await LogStore.open(isolated: true)
        let initial = try await store.bootstrap()
        let second = try await store.apply(.addBaby("", allowed: true)).snapshot.selectedID
        let noon = Date(timeIntervalSince1970: 1_728_648_000)
        for offset in 0...5 {
            let date = noon.addingTimeInterval(-Double(offset) * day)
            let record = LogDraft(kind: .nursing, date: date, zone: zone)
            _ = try await store.apply(.record(record, babyID: initial.selectedID, editing: nil, now: noon))
        }
        let sameDay = LogDraft(kind: .diaper, date: noon, zone: zone)
        let six = try await store.apply(.record(sameDay, babyID: second, editing: nil, now: noon)).snapshot
        XCTAssertEqual(six.allDays.count, 6)
        XCTAssertFalse(six.earnedMilestone)

        let earlier = LogDraft(kind: .diaper, date: noon.addingTimeInterval(-6 * day), zone: zone)
        let seven = try await store.apply(.record(earlier, babyID: second, editing: nil, now: noon))
        XCTAssertTrue(seven.snapshot.earnedMilestone)
        let calendar = LogTime.calendar(zone)
        let start = calendar.startOfDay(for: noon)
        XCTAssertFalse(seven.snapshot.shouldAskForReview(at: start.addingTimeInterval(12 * 3600), zone: zone))
        let shared = try await store.apply(.shareHandoff).snapshot
        XCTAssertFalse(shared.shouldAskForReview(at: start.addingTimeInterval(2 * 3600), zone: zone))
        XCTAssertTrue(shared.shouldAskForReview(at: start.addingTimeInterval(12 * 3600), zone: zone))
        let rated = try await store.apply(.requestReview).snapshot
        XCTAssertFalse(rated.shouldAskForReview(at: start.addingTimeInterval(12 * 3600), zone: zone))
        let seen = try await store.apply(.seeMilestone).snapshot
        XCTAssertTrue(seen.milestoneSeen)
        let deleted = try await store.apply(.delete(id: try XCTUnwrap(seven.inserted), babyID: second))
        XCTAssertTrue(deleted.snapshot.earnedMilestone)
    }
}

