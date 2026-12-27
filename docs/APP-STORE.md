# App Store submission notes

Everything to paste into App Store Connect for Moments 1.0.0. Nothing has been uploaded yet.

## Builds

Three archives, all 1.0.0 (11), are in Xcode's Organizer (Window > Organizer), dated December 24, 2026:

| Archive | Covers | Bundle ID |
| --- | --- | --- |
| Moments iPhone 1.0.0 | iPhone, iPad and Apple Watch | com.maclive.Moments |
| Moments Vision 1.0.0 | Apple Vision Pro | com.maclive.Moments |
| Moments Mac App Store 1.0.0 | Mac | com.maclive.Moments |

All three share one bundle ID, so make one app record with the iOS, macOS and visionOS platforms.
For each archive choose Distribute App > App Store Connect.

**Don't submit the Mac 1.0.0 archive.** 1.0.1 fixes its menus and Dock icon with Show in Dock off, and
stops About and What's New contacting GitHub. Archive it with the `MomentsMac App Store` scheme. The
iPhone and Vision Pro archives aren't affected. Apple reviews each platform on its own.

## App information

- **Name:** Moments: Capture for Journal
- **Subtitle:** Place, time and weather, kept
- **Category:** Lifestyle; secondary Travel
- **Price:** Free
- **Availability:** every country or region except China mainland
- **Copyright:** 2026 Steve Manke
- **Support URL:** https://stevemanke.com/app-support/
- **Marketing URL:** https://stevemanke.com/moments/
- **Privacy policy URL:** https://stevemanke.com/moments-privacy-policy/

## Promotional text

Capture the moment now, and write about it later. One tap saves the place, the time and the weather, ready for your next Journal entry.

## Description (iPhone and iPad)

The best time to write in a journal is rarely the moment itself. By the time you sit down to write, the weather has changed, you've left the place, and you're working from memory.

Moments splits the job in two. While it's happening, one tap saves the exact spot, the time and the weather, with a photo or a few words if you have a second. Later, when you're ready to write, hand the moment to Apple's Journal and start with details you could never get back afterward.

CAPTURE
• One tap saves the place, altitude, time and weather
• Capture from Control Center, the Lock Screen, the Home Screen, your watch face or the Action button
• On Apple Watch Ultra, the Action button runs a capture as a very short workout through HealthKit; Moments reads no health data and saves no workout
• Optional suggestions when you arrive somewhere, off until you turn them on

STAGE
• Add photos and notes whenever you like
• Speak a note and have it written down on your device
• Give places your own names, such as Home
• Search by place, note, weather or date

EXPAND
• Send a moment, or a whole day, to Journal
• Send it to any other app that accepts text and photos
• Moments you've sent are marked, so you don't add one twice

YOURS ALONE
• No accounts, no ads, no analytics
• Moments sync through your own private iCloud
• Back up to an ordinary folder you can open anywhere

Weather data comes from Apple Weather. Journal is an app by Apple.

## Description (Vision Pro)

The best time to write in a journal is rarely the moment itself. By the time you sit down to write, the weather has changed, you've left the place, and you're working from memory.

Moments splits the job in two. While it's happening, one tap saves the exact spot, the time and the weather. Later, when you're ready to write, hand the moment to Apple's Journal and start with details you could never get back afterward.

CAPTURE
• One tap saves the place, altitude, time and weather
• Tap Take Photo, press the top button, and the new picture goes into your moment

STAGE
• Add photos and notes whenever you like
• Speak a note and have it written down on your device
• Give places your own names, such as Home
• Search by place, note, weather or date

EXPAND
• Send a moment, or a whole day, to Journal
• Send it to any other app that accepts text and photos
• Moments you've sent are marked, so you don't add one twice

YOURS ALONE
• No accounts, no ads, no analytics
• Moments sync with your iPhone, iPad and Mac through your own private iCloud
• Back up to an ordinary folder you can open anywhere

Weather data comes from Apple Weather. Journal is an app by Apple.

## Description (Mac)

Moments for Mac is where you turn the moments you captured on your iPhone, iPad, Apple Watch or Vision Pro into journal entries.

Capture happens on those devices: one tap saves the place, the time and the weather. Your moments then sync to your Mac through your own iCloud, ready for when you sit down to write.

STAGE
• See every moment with its map, weather, photos and notes
• Add photos and notes, by typing or by speaking
• Give places your own names, such as Home
• Search by place, note, weather or date

EXPAND
• Send a moment, or a whole day, to Journal
• Drag photos into other apps
• Moments you've sent are marked, so you don't add one twice

YOURS ALONE
• No accounts, no ads, no analytics
• Moments sync through your own private iCloud
• Back up to an ordinary folder you can open anywhere

The Mac app doesn't capture moments itself. You need Moments on an iPhone, iPad or Vision Pro signed in to the same iCloud account.

Weather data comes from Apple Weather. Journal is an app by Apple.

## Keywords

diary,location,weather,photo,note,travel,log,memory,timeline,place,watch,trip,capture,day,moment

## App Privacy answers

Data Not Collected. Moments sync through the person's own iCloud, which the developer can't read, and coordinates go only to Apple for place names and weather.

## Notes for App Review

No account or sign-in is needed. Tap Capture, allow location, and a moment appears with its place, time and weather.

- **Location:** While Using is enough for captures. Always is requested only when Arrival Suggestions is turned on in Settings.
- **Health (Apple Watch):** watchOS offers the Action button to an app like this only through a workout. The app starts a workout session for the few seconds a capture takes. It reads no health data and saves no workout.
- **Weather:** the Apple Weather mark and the link to its data sources appear wherever weather is shown.
- **Journal:** moments go to Journal through the standard share sheet. The shortcut in Settings is optional.

### Mac

The Mac app shows, searches and edits moments captured on the person's other devices; it doesn't capture. To review it without another device, unzip the attached sample backup, open Settings > Backup, and restore it. The moments in it are made up. Then select a moment to add a note or photo, or click Add to Journal.

(Attach a zipped sample backup to the Mac submission.)

## Screenshots

In `Code Test/Moments App Store Screenshots` (not in this repository), PNG, no transparency, already at Apple's sizes. The moments in them are made up.

| Folder | Upload to | Pictures |
| --- | --- | --- |
| iPhone medium 1206x2622 | iPhone with Dynamic Island (medium display), required | 4 |
| iPhone large 1320x2868 | iPhone with Dynamic Island (large display) | 4 |
| iPad 13-inch 2064x2752 | iPad 13" | 3 |
| Apple Watch Ultra 3 422x514 | Apple Watch | 2 |
| Vision Pro 3840x2160 | Apple Vision Pro | 2 |
| Mac 2880x1800 | Mac | 3 |

To retake them, run a debug build with `-demo`: `-demoDetail` opens a moment, `-demoPick 3` chooses the fourth, and on the Mac `-demoLight` uses the light look.

## Still needed

- Age rating questionnaire and export compliance (standard encryption only).
