import Foundation
import SwiftData

/// What goes to Journal: one moment, or a whole day of them.
@MainActor
struct JournalEntry {
    let id: UUID
    let title: String
    let text: String
    let date: Date
    let moments: [Moment]

    init(_ moment: Moment) {
        id = moment.id
        title = moment.title
        text = Self.credited(moment.journalText, [moment])
        date = moment.date
        moments = [moment]
    }

    /// Nil when the day has no moments.
    init?(day: Date) {
        let moments = Self.moments(on: day)
        guard let first = moments.first else { return nil }
        if moments.count == 1 { self.init(first); return }
        let text = moments.map { moment in
            let heading = "\(moment.date.formatted(date: .omitted, time: .shortened)) · \(moment.title)"
            return [heading, moment.factsLine, moment.trimmedNote].filter { !$0.isEmpty }.joined(separator: "\n")
        }.joined(separator: "\n\n")
        self.init(id: DayID.id(for: day), title: first.date.formatted(.dateTime.weekday(.wide).month(.wide).day()),
                  text: Self.credited(text, moments), date: first.date, moments: moments)
    }

    private init(id: UUID, title: String, text: String, date: Date, moments: [Moment]) {
        self.id = id
        self.title = title
        self.text = text
        self.date = date
        self.moments = moments
    }

    /// Ends the text with Apple's weather credit when it includes any weather.
    static func credited(_ text: String, _ moments: [Moment]) -> String {
        moments.contains { $0.weatherLine != nil } ? text + "\n\n" + WeatherCredit.notice : text
    }

    var photos: [Data] { moments.flatMap(\.pictures).compactMap { $0.load() } }

    /// Journal's share sheet dates entries today, so an older entry says when it happened.
    var shareText: String {
        let when = Calendar.current.isDateInToday(date) ? "" : date.formatted(date: .long, time: moments.count == 1 ? .shortened : .omitted)
        return [title, when, text].filter { !$0.isEmpty }.joined(separator: "\n")
    }

    var alreadySent: Date? { moments.compactMap(\.journaledAt).max() }

    func markSent() {
        moments.forEach { $0.markJournaled() }
        try? Store.container.mainContext.save()
    }

    static func moments(on day: Date) -> [Moment] {
        guard let interval = Calendar.current.dateInterval(of: .day, for: day) else { return [] }
        let (start, end) = (interval.start, interval.end)
        return (try? Store.container.mainContext.fetch(FetchDescriptor<Moment>(
            predicate: #Predicate { $0.date >= start && $0.date < end }, sortBy: [SortDescriptor(\.date)]))) ?? []
    }
}

/// Shortcuts looks things up again by ID between actions, so a day's ID contains the day.
enum DayID {
    private static let mark = Array("MOMNTDAY".utf8)
    private static var calendar: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = .current; return c }

    static func id(for day: Date) -> UUID {
        let parts = calendar.dateComponents([.year, .month, .day], from: day)
        let number = UInt64(parts.year! * 10_000 + parts.month! * 100 + parts.day!)
        let b = mark + withUnsafeBytes(of: number.bigEndian, Array.init)
        return UUID(uuid: (b[0], b[1], b[2], b[3], b[4], b[5], b[6], b[7], b[8], b[9], b[10], b[11], b[12], b[13], b[14], b[15]))
    }

    static func day(from id: UUID) -> Date? {
        let bytes = withUnsafeBytes(of: id.uuid, Array.init)
        guard Array(bytes.prefix(8)) == mark else { return nil }
        let number = Int(bytes.suffix(8).reduce(UInt64(0)) { $0 << 8 | UInt64($1) })
        return calendar.date(from: DateComponents(year: number / 10_000, month: number / 100 % 100, day: number % 100, hour: 12))
    }
}

/// What the shortcut's actions return: whatever Add to Journal was just tapped for,
/// otherwise the newest moment.
@MainActor
enum JournalPick {
    private static var id: UUID?
    private static var expires = Date.distantPast

    static func choose(_ entry: JournalEntry) { id = entry.id; expires = .now.addingTimeInterval(60) }
    static func clear() { id = nil }

    static func entry() throws -> JournalEntry {
        if let id, expires > .now, let picked = try entry(for: id) { return picked }
        var latest = FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)])
        latest.fetchLimit = 1
        guard let moment = try Store.container.mainContext.fetch(latest).first else { throw MomentIntentError.empty }
        return JournalEntry(moment)
    }

    static func entry(for id: UUID) throws -> JournalEntry? {
        if let day = DayID.day(from: id) { return JournalEntry(day: day) }
        return try Store.container.mainContext
            .fetch(FetchDescriptor<Moment>(predicate: #Predicate { $0.id == id })).first.map(JournalEntry.init)
    }
}
