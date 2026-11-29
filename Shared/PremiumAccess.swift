import Foundation

enum PremiumAccess {
    static let freeItemLimit = 5
    static let freeTapeLimit = 1
    static let freePinLimit = 1
}

enum PremiumSample: String, Identifiable {
    case csv, editableFile, templates, history, statistics, theme, reminders

    var id: String { rawValue }
}
