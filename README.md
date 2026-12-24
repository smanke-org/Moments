<img src="Resources/AppIcon.png" width="128" alt="Moments icon">

# Moments

Moments captures the details of a moment while it's happening, and holds them until you're ready to write about it in Apple's Journal. One tap on your iPhone, iPad, Apple Watch or Vision Pro saves the place, the time and the weather, with a photo if you want one. Your moments sync to your Mac.

When you write a Journal entry after the fact, the weather and the exact spot are gone, and you're left guessing. With Moments they're already in the entry, and all that's left is to tell the story.

1. **Capture** the moment with one tap.
2. **Stage it**: add notes and photos whenever you like, then send it to Journal.
3. **Expand on it** later in Journal, with the place and weather already there.

## Download

### [⬇ Download Moments for Mac](https://github.com/smanke-org/Moments/releases/latest/download/Moments.dmg)

Open the disk image and drag Moments to Applications. Requires macOS 26 or later. Free. Signed and notarized by Apple.

The Mac app shows and edits moments captured on your other devices. The iPhone, iPad, Apple Watch and Vision Pro apps aren't on the App Store yet; until then you can [build them yourself](#building).

## Features

- **One-tap capture** of place, altitude, time and weather. The place is saved first, so a failed weather lookup never loses a moment, and you can retry it later.
- **Capture buttons** for Control Center, the Lock Screen and the Home Screen.
- **Arrival suggestions** (off by default): a few minutes after you stop somewhere, Moments offers to save it. Choose New Places or Every Stop. Nothing is saved unless you say so.
- **Photos and notes**, added whenever you like, with as many photos as you want.
- **Voice notes**: speak, and the words are added to your notes. It happens on your device and the sound isn't kept.
- **Your own place names**: rename "12 Main St" to "Home" once, and new moments there use it.
- **Search** by place, note, weather or date.
- **Sent to Journal mark**, so you don't add the same moment twice by accident.
- **Backup and restore** to an ordinary folder with your moments, photos and a readable text file.
- **Apple Watch app** with a watch face button, a Control Center button, and Action button support on Apple Watch Ultra (Settings > Action Button > Workout > Moments, after tapping Set Up Action Button in the app; or Shortcut > Capture Moment). Your iPhone adds the weather and place name; if it's out of reach, the capture waits until it's back.
- **Vision Pro app**: apps can't use its cameras, so tap Take Photo and press the top button. The new photo goes into your moment.
- **iPad layout** with your moments and the open one side by side, in any orientation.
- **iCloud sync** between iPhone, iPad, Mac and Vision Pro, with a **Refresh** button on every device that checks for changes right away. On Apple Watch it sends anything still waiting to your iPhone.
- **Settings sync** (off by default): one switch keeps your Macs' settings the same, another does the same for iPhone, iPad and Vision Pro.
- **Mac app** to search moments, edit notes, drag photos into other apps and start Journal entries. It can live in the Dock, the menu bar or both, has built-in help, and updates itself.
- **Command line tool and MCP server** on the Mac, so scripts and AI assistants can list, search and edit moments.

<p>
<img src="docs/images/iphone-list.webp" width="200" alt="Moments on iPhone: a list of captured places with their weather">
<img src="docs/images/iphone-moment.webp" width="200" alt="One moment on iPhone, with its map, time, weather and photo">
<img src="docs/images/watch.webp" width="170" alt="Moments on Apple Watch, with a large Capture button">
</p>

<img src="docs/images/mac.webp" width="780" alt="Moments on the Mac, with the list of moments beside the open one">

<img src="docs/images/ipad.webp" width="520" alt="Moments on iPad, side by side">

<img src="docs/images/vision.jpg" width="640" alt="Moments on Apple Vision Pro">

*The moments in these pictures are made up.*

## Using it with Journal

**On the Mac:** select a moment, click **Add to Journal** and choose Journal in the share menu. Journal accepts either a photo or a map from one share, so Moments sends the photos when there are any. Hold the button to send the map instead, or the whole day. Journal dates these entries today; older moments include their own date in the text.

**On the iPhone or iPad:** open a moment, tap **Add to Journal** and choose Journal in the share sheet (tap More if you don't see it). In the list, the button beside a day sends the whole day as one entry.

**With a shortcut (optional):** this skips the share sheet and keeps the moment's original date. Turn on **Use a Shortcut** in Moments' Settings, which also shows these steps. Make a shortcut named **Create Entry** with three actions:

1. **Get Latest Moment** (Moments)
2. **Get Latest Moment Photo** (Moments)
3. **Create Entry** (Journal), with Message set to the moment's Journal Text, Title to its Title, Date to its Date, and Media Items to Get Latest Moment Photo

Running the shortcut by itself sends the latest moment. Shortcuts may ask to allow the entry the first time. Journal's Location field doesn't accept a value from another action, so these entries have no map.

## Privacy

Moments are stored on your devices and in your own private iCloud database, with places, notes and weather encrypted. The list of places you've visited, used for New Places, stays on the device that noticed them. Coordinates go to Apple to look up place names and weather. Weather data comes from  Weather and [other data sources](https://weatherkit.apple.com/legal-attribution.html). Voice notes are turned into text on the device. Backups aren't encrypted. There are no accounts, analytics or other servers. See the full [privacy policy](PRIVACY.md), which is also in the app's Settings.

## Requirements

iOS 26, iPadOS 26, macOS 26 or visionOS 26, watchOS 26 for the Watch app, and an iCloud account for sync.

## Building

You need Xcode 26 or later and [XcodeGen](https://github.com/yonaskolb/XcodeGen).

1. Set your own team and bundle ID in `project.yml`, and your iCloud container there and in `Shared/Moment.swift`.
2. In your Apple developer account, turn on WeatherKit for the App ID on **both** the Capabilities and App Services tabs. Without the second one, weather fails with an authentication error.
3. Run `xcodegen generate`, then build the `Moments` scheme (iPhone and iPad) or `MomentsMac` (Mac) or `MomentsVision` (Vision Pro). The `Moments` scheme includes the Watch app.

Before a release build, run the Mac debug build with `--init-schema` and deploy the CloudKit schema to Production. Debug builds use the Development environment, whose data doesn't carry over.

| Folder | Contents |
| --- | --- |
| `Shared` | Data model, capture, weather and Shortcuts actions |
| `Moments` | iPhone and iPad app, and arrival suggestions |
| `Widgets` | Control and widgets |
| `Watch`, `WatchWidgets` | Apple Watch app, watch face button and control |
| `Vision` | Vision Pro photo capture; the rest is shared with `Moments` |
| `Mac` | Mac app. `Mac/Suite` holds the parts shared with my other apps (updates, menus, settings, help) and `Mac/Agent` the command line tool |
| `Tools` | Icon generator (`Tools/make_icns.sh`) and disk image layout |

`./release.sh <version>` builds the Mac app, signs and notarizes it, and publishes a disk image as a GitHub release. The Mac app looks for updates there. `MomentsMac App Store` is the sandboxed build for the Mac App Store, without the updater.

### Command line

The Mac app's own binary is the tool, and it talks to the running app:

```sh
ln -s /Applications/Moments.app/Contents/MacOS/Moments ~/.local/bin/moments
moments help
moments list --search coffee --json
claude mcp add --scope user moments -- /Applications/Moments.app/Contents/MacOS/Moments mcp
```

Debug builds take `-selfTest`, `-testWeather`, `-testArrival`, `-testRefresh` and `-testSync` launch arguments that print a result, and `-demo`, which shows made-up moments for screenshots. `-logSync` makes the Mac app print its sync activity.

## License

© 2026 Steve Manke. All rights reserved.
