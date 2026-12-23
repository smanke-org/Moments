<img src="Resources/AppIcon.png" width="128" alt="Moments icon">

# Moments

Moments remembers where you were and what the weather was like. One tap on your iPhone or iPad saves the place, the time and the weather; add a photo or notes then or later. Your moments sync to your Mac, ready to turn into Journal entries.

Journal is a good place to write, but by the time you sit down the details are gone. Moments catches them when they happen.

## Download

There is no download yet. Moments is an early version that you build yourself; see [Building](#building).

## Features

- **One-tap capture** of place, altitude, time and weather. The place is saved first, so a failed weather lookup never loses a moment, and you can retry it later.
- **Capture buttons** for Control Center, the Lock Screen and the Home Screen.
- **Arrival suggestions** (off by default): a few minutes after you stop somewhere, Moments offers to save it. Choose New Places or Every Stop. Nothing is saved unless you say so.
- **Photos and notes**, added whenever you like.
- **iPad layout** with your moments and the open one side by side, in any orientation.
- **iCloud sync** between iPhone, iPad and Mac.
- **Mac app** to search moments, edit notes, drag photos into other apps and start Journal entries.

## Using it with Journal

**On the Mac:** select a moment and click **Add to Journal**. Journal accepts either a photo or a map from one share, so Moments sends the photo when there is one. Hold the button to send the map instead. Journal dates these entries today; older moments include their own date in the text.

**On the iPhone or iPad:** open a moment and tap **Add to Journal**. It runs a shortcut you make once, named **Create Entry** (or set another name in Moments' Settings), with three actions:

1. **Get Latest Moment** (Moments)
2. **Get Latest Moment Photo** (Moments)
3. **Create Entry** (Journal), with Message set to the moment's Journal Text, Title to its Title, Date to its Date, and Media Items to Get Latest Moment Photo

The button sends the moment you're viewing; running the shortcut by itself sends the latest one. Shortcuts may ask to allow the entry the first time. This keeps the original date and time. Journal's Location field doesn't accept a value from another action, so these entries have no map.

## Privacy

Moments are stored on your devices and in your own private iCloud database, with places, notes and weather encrypted. The list of places you've visited, used for New Places, stays on the device that noticed them. Coordinates go to Apple to look up place names and weather. There are no accounts, analytics or other servers.

## Requirements

iOS 26, iPadOS 26 or macOS 26, and an iCloud account for sync.

## Building

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Set your own team and bundle ID in `project.yml`, and your iCloud container there and in `Shared/Moment.swift`.
2. In your Apple developer account, turn on WeatherKit for the App ID on **both** the Capabilities and App Services tabs. Without the second one, weather fails with an authentication error.
3. Run `xcodegen generate`, then build the `Moments` scheme (iPhone and iPad) or `MomentsMac` (Mac).

Before a release build, deploy the CloudKit schema to Production. Debug builds use the Development environment, whose data doesn't carry over.

| Folder | Contents |
| --- | --- |
| `Shared` | Data model, capture, weather and Shortcuts actions |
| `Moments` | iPhone and iPad app, and arrival suggestions |
| `Widgets` | Control and widgets |
| `Mac` | Mac app |
| `Tools` | Icon generator (`Tools/make_icns.sh`) |

Debug builds take `-testWeather`, `-testArrival` and `-testSync` launch arguments that print a result. `-logSync` makes the Mac app print its sync activity.

## License

© 2026 Steve Manke. All rights reserved.
