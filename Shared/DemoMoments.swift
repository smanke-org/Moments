#if DEBUG
import CoreGraphics
import CoreLocation
import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers

/// `-demo`: made-up moments at public places, in memory and never in iCloud, for screenshots.
@MainActor
enum DemoMoments {
    nonisolated static let isOn = CommandLine.arguments.contains("-demo")

    static func open() {
        Store.useTemporary()
        let context = Store.container.mainContext
        add(0, 17, 12, "Baker Beach", 37.7936, -122.4836, 4, 14, "Partly Cloudy", "cloud.sun", 17,
            "The fog held off until the sun was almost down. We stayed for all of it.", .sunset)
        add(0, 12, 40, "Ferry Building", 37.7955, -122.3937, 3, 16, "Mostly Sunny", "sun.max", 11, "Oysters, then coffee on the pier.", nil)
        add(0, 9, 5, "Golden Gate Bridge", 37.8078, -122.4750, 67, 12, "Foggy", "cloud.fog", 21, "", nil)
        add(3, 15, 20, "Emerald Bay", 38.9541, -120.1102, 2_050, 3, "Clear", "sun.max", 6,
            "Snow on the peaks and not a ripple on the water.", .mountains)
        add(9, 19, 45, "Griffith Observatory", 34.1184, -118.3004, 346, 15, "Mostly Clear", "moon.stars", 8, "City lights all the way to the ocean.", .night)
        context.fetchFirst()?.markJournaled()
        try? context.save()
    }

    /// The newest, or `-demoPick 3` for the fourth in the list.
    static var picked: Moment? {
        let all = (try? Store.container.mainContext.fetch(FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        return all.dropFirst(UserDefaults.standard.integer(forKey: "demoPick")).first
    }

    private static func add(_ daysAgo: Int, _ hour: Int, _ minute: Int, _ place: String, _ latitude: Double, _ longitude: Double,
                            _ altitude: Double, _ temperature: Double, _ condition: String, _ symbol: String, _ wind: Double,
                            _ note: String, _ scene: Scene?) {
        let day = Calendar.current.date(byAdding: .day, value: -daysAgo, to: .now)!
        let date = Calendar.current.date(bySettingHour: hour, minute: minute, second: 0, of: day)!
        let moment = Moment(date: date, coordinate: .init(latitude: latitude, longitude: longitude), altitude: altitude)
        moment.placeName = place
        moment.temperatureC = temperature
        moment.condition = condition
        moment.conditionSymbol = symbol
        moment.windKph = wind
        moment.note = note
        if let scene { moment.setPhoto(picture(scene)) }
        Store.container.mainContext.insert(moment)
    }

    private enum Scene { case sunset, mountains, night }

    /// Drawn here, so no one's photo is ever in a screenshot.
    private static func picture(_ scene: Scene) -> Data {
        let (w, h) = (1600.0, 1200.0)
        let space = CGColorSpace(name: CGColorSpace.sRGB)!
        let c = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
        func rgb(_ hex: Int, _ alpha: Double = 1) -> CGColor {
            CGColor(srgbRed: Double(hex >> 16 & 255) / 255, green: Double(hex >> 8 & 255) / 255, blue: Double(hex & 255) / 255, alpha: alpha)
        }
        func fade(_ colors: [Int], from top: Double, to bottom: Double) {
            c.saveGState()
            c.clip(to: CGRect(x: 0, y: bottom, width: w, height: top - bottom))
            let gradient = CGGradient(colorsSpace: space, colors: colors.map { rgb($0) } as CFArray, locations: nil)!
            c.drawLinearGradient(gradient, start: .init(x: 0, y: top), end: .init(x: 0, y: bottom), options: [])
            c.restoreGState()
        }
        func glow(_ x: Double, _ y: Double, _ radius: Double, _ hex: Int, _ alpha: Double) {
            let gradient = CGGradient(colorsSpace: space, colors: [rgb(hex, alpha), rgb(hex, 0)] as CFArray, locations: nil)!
            c.drawRadialGradient(gradient, startCenter: .init(x: x, y: y), startRadius: 0, endCenter: .init(x: x, y: y), endRadius: radius, options: [])
        }
        func ridge(_ base: Double, _ height: Double, _ seed: Double, _ hex: Int, sharp: Bool = false) {
            c.move(to: .init(x: 0, y: 0))
            for x in stride(from: 0.0, through: w, by: 4) {
                let t = x / w * 6 + seed
                let wave = sharp ? abs(sin(t * 1.1)) * 0.6 + abs(sin(t * 2.7 + 1)) * 0.28 + abs(sin(t * 9)) * 0.07
                    : sin(t) * 0.35 + sin(t * 2.3 + 1) * 0.18 + 0.5
                c.addLine(to: .init(x: x, y: base + height * wave))
            }
            c.addLine(to: .init(x: w, y: 0))
            c.closePath()
            c.setFillColor(rgb(hex))
            c.fillPath()
        }
        func shimmer(_ x: Double, _ top: Double, _ hex: Int) {
            for row in 0..<34 {
                let y = top - 10 - Double(row) * 13
                let width = 60 + Double(row) * 9 + sin(Double(row) * 2.1) * 45
                c.setFillColor(rgb(hex, 0.5 - Double(row) * 0.012))
                c.fillEllipse(in: .init(x: x - width / 2 + sin(Double(row) * 1.7) * 24, y: y, width: width, height: 6))
            }
        }
        switch scene {
        case .sunset:
            fade([0x3B2F6B, 0x9A4C7F, 0xF07B5B, 0xFFC56B], from: h, to: 470)
            glow(1050, 520, 620, 0xFFE2A0, 0.85)
            c.setFillColor(rgb(0xFFF3CF)); c.fillEllipse(in: .init(x: 985, y: 470, width: 130, height: 130))
            c.saveGState(); c.clip(to: .init(x: 0, y: 0, width: 700, height: h)); ridge(455, 170, 1.4, 0x4B2E55); c.restoreGState()
            fade([0xE08A63, 0x7A4A75, 0x2E2A55], from: 470, to: 0)
            shimmer(1050, 470, 0xFFE0A0)
            ridge(60, 110, 4.4, 0x2A2140)
        case .mountains:
            fade([0x3F7FC1, 0x9CC7EA, 0xE9F3FA], from: h, to: 500)
            ridge(560, 420, 0.7, 0xDDE8F2, sharp: true)
            ridge(520, 300, 2.3, 0x8FA9C4, sharp: true)
            ridge(490, 130, 3.1, 0x2F5548, sharp: true)
            fade([0x2E7F93, 0x1B5E79, 0x0F3D57], from: 500, to: 0)
            shimmer(620, 495, 0xCDEBF2)
        case .night:
            fade([0x070B24, 0x1B2150, 0x55407A, 0xC9726B], from: h, to: 420)
            for i in 0..<160 {
                let s = Double(i), size = 1.5 + (s * 0.37).truncatingRemainder(dividingBy: 2.5)
                c.setFillColor(rgb(0xFFFFFF, 0.75))
                c.fillEllipse(in: .init(x: (s * 137.5).truncatingRemainder(dividingBy: w), y: 680 + (s * 71.3).truncatingRemainder(dividingBy: 510), width: size, height: size))
            }
            ridge(400, 130, 2.2, 0x141433)
            for i in 0..<900 {
                let s = Double(i), depth = (s * 0.618).truncatingRemainder(dividingBy: 1)
                c.setFillColor(rgb(i % 5 == 0 ? 0xFFFFFF : i % 3 == 0 ? 0xFF9F5A : 0xFFD58A, 0.35 + depth * 0.5))
                c.fillEllipse(in: .init(x: (s * 97.3).truncatingRemainder(dividingBy: w), y: 420 - pow(depth, 1.6) * 330, width: 2 + depth * 5, height: 2 + depth * 4))
            }
            ridge(20, 90, 5.2, 0x080A1C)
        }
        let data = NSMutableData()
        let out = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(out, c.makeImage()!, [kCGImageDestinationLossyCompressionQuality: 0.88] as CFDictionary)
        CGImageDestinationFinalize(out)
        return data as Data
    }
}

private extension ModelContext {
    func fetchFirst() -> Moment? { try? fetch(FetchDescriptor<Moment>(sortBy: [SortDescriptor(\.date)])).first }
}
#endif
