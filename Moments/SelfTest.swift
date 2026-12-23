#if DEBUG
import AppIntents
import CoreLocation
import SwiftData
import UIKit

/// `-selfTest`: checks the logic on an empty store in memory and prints each result.
@MainActor
enum SelfTest {
    private static var failures = 0
    private static func check(_ name: String, _ ok: Bool) { if !ok { failures += 1 }; print("SELFTEST", ok ? "pass" : "FAIL", name) }

    private static func jpeg(_ color: UIColor) -> Data {
        UIGraphicsImageRenderer(size: .init(width: 60, height: 40)).jpegData(withCompressionQuality: 0.8) { color.setFill(); $0.fill(.init(x: 0, y: 0, width: 60, height: 40)) }
    }

    static func run() async {
        Store.useTemporary()
        let context = Store.container.mainContext
        do {
            let noon = Calendar.current.date(bySettingHour: 12, minute: 0, second: 0, of: .now)!
            func add(_ hours: Double, _ name: String, latitude: Double) -> Moment {
                let moment = Moment(date: noon.addingTimeInterval(hours * 3600), coordinate: .init(latitude: latitude, longitude: -80), altitude: nil)
                moment.placeName = name
                context.insert(moment)
                return moment
            }
            let a = add(-2, "Cafe", latitude: 40), b = add(1, "Park", latitude: 41), old = add(-50, "Museum", latitude: 40.0002)
            let (red, green, blue) = (jpeg(.red), jpeg(.green), jpeg(.blue))

            [red, green, blue].forEach(a.addPhoto)
            try context.save()
            check("photos keep their order", a.pictures.map { $0.load() } == [red, green, blue])
            a.removePicture(a.pictures[0].id); try context.save()
            check("next photo becomes first", a.pictures.map { $0.load() } == [green, blue])
            a.removePicture(a.pictures[1].id); try context.save()
            check("later photo removed", try a.pictures.map { $0.load() } == [green] && context.fetchCount(FetchDescriptor<MomentPhoto>()) == 0)
            a.addPhoto(red); b.addPhoto(blue); a.note = "Great coffee"; b.condition = "Sunny"; try context.save()

            check("search", a.matches("coffee cafe") && b.matches("sunny") && !b.matches("coffee"))
            check("search by month", a.matches(noon.formatted(.dateTime.month(.wide))))

            PlaceNames.remember("Our Spot", at: a.location); try context.save()
            check("name used nearby", await CaptureService.placeName(for: CLLocation(latitude: 40.0003, longitude: -80)) == "Our Spot")
            check("name not used far away", PlaceNames.near(b.location) == nil)
            check("others here", PlaceNames.others(near: a).map(\.id) == [old.id])
            PlaceNames.remember("Better Name", at: old.location); try context.save()
            check("renaming doesn't duplicate", try context.fetch(FetchDescriptor<NamedPlace>()).map(\.name) == ["Better Name"])

            let day = JournalEntry(day: noon)!
            check("day has both, in order", day.moments.map(\.id) == [a.id, b.id])
            check("day text", day.text.contains("Cafe\nGreat coffee") && day.text.contains("Park") && !day.text.contains("Museum"))
            check("day photos", day.photos == [green, red, blue])
            check("day found again by ID", try JournalPick.entry(for: day.id)?.moments.count == 2)
            check("moment ID isn't a day", DayID.day(from: a.id) == nil)

            JournalPick.choose(day)
            let sent = try await GetLatestMomentIntent().perform().value
            check("shortcut gets the day", sent?.id == day.id && sent?.title == day.title)
            check("shortcut gets every photo", try await GetLatestMomentPhotoIntent().perform().value?.count == 3)
            check("day marked sent", a.journaledAt != nil && b.journaledAt != nil && old.journaledAt == nil)
            JournalPick.choose(JournalEntry(old))
            check("shortcut gets the chosen moment", try await GetLatestMomentIntent().perform().value?.id == old.id)
            JournalPick.clear()
            check("shortcut falls back to the newest", try await GetLatestMomentIntent().perform().value?.id == b.id)

            let capture = WatchCapture(date: .now, latitude: 40.0001, longitude: -80, altitude: 12)
            check("watch message survives", WatchCapture(message: capture.message) == capture)
            #if os(iOS)
            let before = try context.fetchCount(FetchDescriptor<Moment>())
            async let first = WatchLink.save(capture)
            async let second = WatchLink.save(capture)
            let replies = try await [first, second]
            check("watch capture saved once", try context.fetchCount(FetchDescriptor<Moment>()) == before + 1)
            check("watch reply has the place", replies.contains { $0["title"] == "Better Name" })
            #endif

            let firstStore = Store.container
            defer { withExtendedLifetime(firstStore) {} }
            let folder = try Backup.make()
            let total = try context.fetchCount(FetchDescriptor<Moment>())
            check("restore skips what's here", try Backup.restore(from: folder) == (0, total))
            Store.useTemporary()
            check("restore into empty", try Backup.restore(from: folder) == (total, 0))
            let back = try Store.container.mainContext.fetch(FetchDescriptor<Moment>()).first { $0.id == a.id }
            check("restored moment matches", back?.note == "Great coffee" && back?.date == a.date && back?.pictures.map { $0.load() } == [green, red] && back?.journaledAt != nil)
            check("restored place names", PlaceNames.near(a.location)?.name == "Better Name")
            check("a wrong folder is refused", (try? Backup.restore(from: .temporaryDirectory)) == nil)
        } catch { check("no error: \(error)", false) }
        print("SELFTEST done, \(failures) failed")
    }
}
#endif
