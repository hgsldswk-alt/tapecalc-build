import Foundation

struct Entitlement: Codable, Equatable {
    var firstOpen: Date
    var proStartedAt: Date?
    var trialClaimedAt: Date?
    var purchasedPro = false
    var trialDays: Int

    static let legacyTrialDays = 30
    private static let day: TimeInterval = 86_400

    init(firstOpen: Date = Date(), trialDays: Int = 0) {
        self.firstOpen = firstOpen
        self.trialDays = trialDays
    }

    private enum CodingKeys: String, CodingKey {
        case firstOpen, proStartedAt, trialClaimedAt, purchasedPro, trialDays
    }

    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        firstOpen = try values.decode(Date.self, forKey: .firstOpen)
        proStartedAt = try values.decodeIfPresent(Date.self, forKey: .proStartedAt)
        trialClaimedAt = try values.decodeIfPresent(Date.self, forKey: .trialClaimedAt)
        purchasedPro = try values.decodeIfPresent(Bool.self, forKey: .purchasedPro) ?? false
        trialDays = try values.decodeIfPresent(Int.self, forKey: .trialDays) ?? Self.legacyTrialDays
    }

    var trialStart: Date {
        let localStart = proStartedAt ?? firstOpen
        return min(trialClaimedAt ?? localStart, localStart)
    }

    var trialEnd: Date { trialStart.addingTimeInterval(Double(trialDays) * Self.day) }

    mutating func startPaidMode(at date: Date) {
        if trialDays > 0 && proStartedAt == nil { proStartedAt = date }
    }

    mutating func recordTrialReceipt(_ original: Date) {
        trialClaimedAt = min(trialClaimedAt ?? original, original)
        if trialDays == 0 { trialDays = Self.legacyTrialDays }
    }

    func hasPro(at now: Date, free: Bool) -> Bool {
        free || purchasedPro || (trialDays > 0 && now >= trialStart && now < trialEnd)
    }

    func remainingDays(at now: Date) -> Int {
        guard trialDays > 0 else { return 0 }
        return Int(ceil(max(0, min(Double(trialDays), trialEnd.timeIntervalSince(now) / Self.day))))
    }
}
