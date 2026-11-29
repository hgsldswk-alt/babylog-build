import Foundation

struct Entitlement: Codable, Equatable, Sendable {
    static let legacyTrialDays = 30
    private static let secondsPerDay: TimeInterval = 86_400

    var firstOpen: Date
    var trialClaimedAt: Date?
    var purchasedPro: Bool
    var proStartedAt: Date?
    var trialDays: Int

    init(firstOpen: Date, trialClaimedAt: Date? = nil, purchasedPro: Bool = false,
         proStartedAt: Date? = nil, trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.trialClaimedAt = trialClaimedAt
        self.purchasedPro = purchasedPro
        self.proStartedAt = proStartedAt
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, trialClaimedAt, purchasedPro, proStartedAt, trialDays
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try values.decode(Date.self, forKey: .firstOpen)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decode(Bool.self, forKey: .purchasedPro)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    private var effectiveTrialDays: Int {
        trialClaimedAt == nil ? trialDays : max(trialDays, Self.legacyTrialDays)
    }

    var trialStart: Date {
        let localStart = proStartedAt ?? firstOpen
        return min(localStart, trialClaimedAt ?? localStart)
    }

    var trialEnd: Date { trialStart.addingTimeInterval(Double(effectiveTrialDays) * Self.secondsPerDay) }

    func remainingDays(at now: Date) -> Int {
        guard now >= trialStart, now < trialEnd else { return 0 }
        return Int(ceil(trialEnd.timeIntervalSince(now) / Self.secondsPerDay))
    }

    func hasPro(at now: Date, free: Bool) -> Bool {
        free || purchasedPro || remainingDays(at: now) > 0
    }

    mutating func applyProReceipt(_ verifiedOwnership: Bool?) {
        if let verifiedOwnership { purchasedPro = verifiedOwnership }
    }

    mutating func applyTrialReceipt(_ purchasedOn: Date, revoked: Bool) {
        if revoked {
            if trialClaimedAt == purchasedOn { trialClaimedAt = nil }
        } else {
            trialClaimedAt = min(trialClaimedAt ?? purchasedOn, purchasedOn)
        }
    }
}

