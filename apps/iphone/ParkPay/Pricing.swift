import Foundation

func money(_ cents: Int, _ currency: String) -> String {
    (Double(cents) / 100).formatted(.currency(code: currency).locale(Locale(identifier: "en_CA")))
}

func duration(_ minutes: Int) -> String {
    minutes < 60 ? "\(minutes) min" : String(format: "%d h %02d min", minutes / 60, minutes % 60)
}

func instant(_ stamp: String?) -> Date? {
    guard let stamp = stamp else { return nil }
    let parser = ISO8601DateFormatter()
    parser.formatOptions.insert(.withFractionalSeconds)
    return parser.date(from: stamp) ?? ISO8601DateFormatter().date(from: stamp)
}

struct RatePlan: Decodable {
    struct Rule: Decodable {
        let days_of_week: [Int]
        let start_time, end_time: String
        let price_per_hour_cents, priority: Int
    }
    let name, currency: String
    let grace_minutes, min_charge_cents: Int
    let daily_max_cents: Int?
    let rules: [Rule]

    private func rate(_ date: Date, _ calendar: Calendar) -> Int {
        let c = calendar.dateComponents([.weekday, .hour, .minute], from: date)
        let day = ((c.weekday ?? 1) + 5) % 7 + 1
        let time = String(format: "%02d:%02d", c.hour ?? 0, c.minute ?? 0)
        return rules.filter { $0.days_of_week.contains(day) && $0.start_time <= time && time < $0.end_time }
            .max { $0.priority < $1.priority }?.price_per_hour_cents ?? 0
    }

    private func calendar(_ zone: String) -> Calendar {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: zone) ?? .current
        return cal
    }

    func currentRate(_ zone: String) -> Int { rate(Date(), calendar(zone)) }
    func hourly(_ zone: String) -> String { money(currentRate(zone), currency) }

    // Mirrors packages/shared/src/fee.ts for previews. The receipt uses end_session.
    func estimate(from start: Date, to end: Date, zone: String) -> String {
        guard end.timeIntervalSince(start) > Double(grace_minutes * 60) else { return money(0, currency) }
        let first = floor(start.timeIntervalSince1970 / 60) * 60
        let minutes = Int(ceil((end.timeIntervalSince1970 - first) / 60))
        let cal = calendar(zone)
        var sum = 0
        for i in 0..<minutes { sum += rate(Date(timeIntervalSince1970: first + Double(60 * i)), cal) }
        var cents = (sum + 59) / 60
        if let cap = daily_max_cents { cents = min(cents, cap * ((minutes + 1439) / 1440)) }
        return money(max(cents, min_charge_cents), currency)
    }
}
