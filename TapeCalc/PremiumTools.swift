import Charts
import SwiftUI
import UserNotifications

enum TapeTheme: String, CaseIterable {
    case blue, green, terracotta

    var label: String {
        switch self {
        case .blue: return "themeBlue"
        case .green: return "themeGreen"
        case .terracotta: return "themeTerracotta"
        }
    }

    var color: Color {
        switch self {
        case .blue: return Palette.blue
        case .green: return Color(red: 0.07, green: 0.36, blue: 0.29)
        case .terracotta: return Color(red: 0.55, green: 0.23, blue: 0.17)
        }
    }
}

struct TapeStatistics: View {
    let tape: Tape

    private struct Point: Identifiable {
        let id: Int
        let amount: Decimal
    }

    private var points: [Point] {
        tape.lines.enumerated().compactMap { index, line in
            guard let value = line.canonical.flatMap({ Decimal(string: $0, locale: Amount.locale) }) else { return nil }
            return Point(id: index + 1, amount: value)
        }
    }

    var body: some View {
        let amounts = points
        if amounts.isEmpty {
            ContentUnavailableView(L.t("noStats"), systemImage: "chart.bar.xaxis")
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Chart(amounts) { point in
                        BarMark(x: .value(L.t("itemsPerTape"), String(point.id)),
                                y: .value(L.t("amount"), NSDecimalNumber(decimal: point.amount).doubleValue))
                            .foregroundStyle(point.amount < 0 ? Palette.error : Palette.blue)
                    }
                    .chartXAxis(.hidden)
                    .frame(height: 220)
                    LabeledContent(L.t("total"), value: tape.formatted(tape.summary.value))
                    LabeledContent(L.t("averageAmount"), value: tape.formatted(tape.summary.value / Decimal(amounts.count)))
                    LabeledContent(L.t("itemsPerTape"), value: String(amounts.count))
                }
                .padding(20)
                .background(Palette.paper, in: RoundedRectangle(cornerRadius: 20))
                .padding(16)
            }
            .background(Palette.canvas)
        }
    }
}

@MainActor struct TapeReminders: View {
    @ObservedObject var purchases: Purchases
    var requestAdvanced: (@escaping (Bool) -> Void) -> Void
    @State private var time = Date()
    @State private var lead = 15
    @State private var message: String?
    @State private var hasReminder = false
    @State private var busy = false

    private static let basicID = "tape-review-daily"
    private static let earlyID = "tape-review-early"
    private static let sampleID = "tape-review-early-single"

    var body: some View {
        Form {
            Section(L.t("basicReminder")) {
                DatePicker(L.t("reminderTime"), selection: $time, displayedComponents: .hourAndMinute)
                Button(L.t("saveReminder")) { Task { await save(early: nil) } }
                if hasReminder {
                    Button(L.t("removeReminder"), role: .destructive) {
                        Self.center.removePendingNotificationRequests(withIdentifiers: [Self.basicID, Self.earlyID, Self.sampleID])
                        hasReminder = false
                        message = L.t("reminderRemoved")
                    }
                }
            }
            Section(L.t("advancedReminder")) {
                Picker(L.t("reminderLead"), selection: $lead) {
                    ForEach([15, 30, 60], id: \.self) { minutes in
                        Text(L.f("minutesValue", minutes)).tag(minutes)
                    }
                }
                Button(L.t("saveEarlyReminder")) {
                    requestAdvanced { sample in
                        Task { await save(early: lead, sample: sample) }
                    }
                }
            }
            if let message { Text(message).font(.footnote) }
        }
        .disabled(busy)
        .task {
            let request = await Self.center.pendingNotificationRequests().first { $0.identifier == Self.basicID }
            if let trigger = request?.trigger as? UNCalendarNotificationTrigger,
               let next = trigger.nextTriggerDate() {
                time = next
                hasReminder = true
            }
        }
    }

    private static var center: UNUserNotificationCenter { .current() }

    static func removeRecurringPremiumReminder() {
        center.removePendingNotificationRequests(withIdentifiers: [earlyID])
    }

    private func save(early: Int?, sample: Bool = false) async {
        guard !busy else { return }
        busy = true
        defer { busy = false }
        do {
            guard try await Self.center.requestAuthorization(options: [.alert, .sound]) else {
                message = L.t("reminderPermission")
                return
            }
            let calendar = Calendar.current
            let daily = calendar.dateComponents([.hour, .minute], from: time)
            guard let lead = early else {
                try await add(Self.basicID, matching: daily, repeats: true)
                Self.center.removePendingNotificationRequests(withIdentifiers: [Self.earlyID, Self.sampleID])
                hasReminder = true
                message = L.t("reminderSaved")
                return
            }
            let recurring = Launch.isFree || purchases.entitlement.purchasedPro
            guard recurring || sample && purchases.canSample(.reminders) || purchases.hasPro else { return }
            let offset = TimeInterval(lead * 60)
            let now = Date()
            guard let nextDaily = calendar.nextDate(after: now.addingTimeInterval(offset), matching: daily,
                                                    matchingPolicy: .nextTime) else { return }
            let earlyDate = nextDaily.addingTimeInterval(-offset)
            if !recurring && !sample && earlyDate >= purchases.entitlement.trialEnd {
                message = L.t("reminderUnavailable")
                return
            }
            let components = calendar.dateComponents(recurring ? [.hour, .minute] : [.year, .month, .day, .hour, .minute],
                                                     from: earlyDate)
            let id = recurring ? Self.earlyID : Self.sampleID
            try await add(id, matching: components, repeats: recurring)
            do { try await add(Self.basicID, matching: daily, repeats: true) }
            catch {
                Self.center.removePendingNotificationRequests(withIdentifiers: [id])
                throw error
            }
            hasReminder = true
            if sample { purchases.consumeSample(.reminders) }
            message = L.t("reminderSaved")
        } catch {
            message = L.t("reminderUnavailable")
        }
    }

    private func add(_ id: String, matching components: DateComponents, repeats: Bool) async throws {
        let content = UNMutableNotificationContent()
        content.title = L.t("appName")
        content.body = L.t("reminderBody")
        content.sound = .default
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        try await Self.center.add(UNNotificationRequest(identifier: id, content: content, trigger: trigger))
    }
}

