*DiscoJanice* is an app for iOS and macOS that will choose a random album from your Discogs collection.

It's called *DiscoJanice* because Disco=Discogs and Janice=Rand... as in Yoeman Janice Rand from original Star Trek, and rand being short for random. Get it???

## Features

- **Random Album** — Pick a random album from your Discogs collection with artwork, background art, and an Apple Music link
- **Smart Selection** — Recently picked albums are excluded from random picks so you hear something different. Customize the no-repeat window from 0 to 365 days in Settings
- **Collection** — Browse your full Discogs collection sorted by artist (ignoring "The", "A", "An", etc.), with an item count and a refresh button to sync from the API
- **History** — See every album you've selected with artist, title, and timestamp. Swipe an entry left to delete it or right to load it back on the Album tab, or clear the whole history
- **Siri Shortcut** — Ask Siri to suggest an album via App Intents, with selections saved to your history
- **Ask To Play** — Have your device speak a command to Sonos or Siri to play the selected album, with each integration toggled independently in Settings
- **iCloud Sync** — Settings and history sync across all your devices via iCloud

## Getting Started

Discogs requires a personal access token for every request, even for public collections.

1. Sign in at [discogs.com/settings/developers](https://www.discogs.com/settings/developers) and select **Generate new token**
2. In DiscoJanice, open **Settings** and enter your Discogs username
3. Paste the token into **Personal Access Token**

The token is stored in your Keychain and syncs to your other devices through iCloud Keychain.

## What's New in 2.3.1

- **Release pipeline fix** — The automated App Store upload no longer reports a failure after a successful upload. No changes to the app itself

## What's New in 2.3

- **Works with Discogs again** — Discogs now requires authentication on every request, which stopped Random Album from working. Add your personal access token in Settings to get going again
- **Private collections** — Because requests are made with your own token, private collections now work too
- **Clear error messages** — If something goes wrong, such as a missing or rejected token, an unknown username, or too many requests, the Album tab now tells you instead of doing nothing
- **Small collection fix** — Fixed a crash with collections of 100 albums or fewer

## What's New in 2.2

- **Accurate album art** — Cover art now comes straight from your Discogs collection instead of being matched through a music search, so the correct artwork shows up
- **Siri & Sonos toggles** — Turn each voice integration on or off in Settings; the Ask To Play button adapts automatically (a menu when both are on, a single button when one is on, and hidden when both are off)
- **Swipe actions in History** — Swipe an entry left to delete it, or right to load that album back on the Album tab
- **Faster Collection tab** — Large collections load and scroll smoothly
- **macOS stability fix** — Fixed a freeze that could happen when the app was left open for a long time

## What's New in 2.1

- **Background album art** — The Album tab now displays a blurred version of the cover art as a background
- **Siri history** — Albums suggested via Siri are now saved to your selection history
- **Customizable no-repeat days** — Set how many days before an album can be picked again (0–365), replacing the fixed 3-day window
- **Smarter collection sorting** — Artists are sorted ignoring leading articles (The, A, An, Le, La, Los, Die, etc.)
- **Collection item count** — The Collection tab title shows the total number of items
- **iCloud sync** — Your Discogs username, settings, and selection history now sync across all your devices

## Need Help?
[Create a new GitHub Issue with the question tag](https://github.com/aanklewicz/DiscoJanice/issues/new?assignees=&labels=question&projects=&template=question.md&title=).

[Create a new Issue from template](https://github.com/aanklewicz/DiscoJanice/issues/new/choose) to report a bug or request a new feature.


## Screenshots

### iOS

| Album | Collection | History |
|:---:|:---:|:---:|
| ![Album Tab](screenshots/iOS/v2.2/AlbumTab.png) | ![Collection Tab](screenshots/iOS/v2.2/CollectionTab.png) | ![History Tab](screenshots/iOS/v2.2/HistoryTab.png) |

### macOS

| Album | Collection | History |
|:---:|:---:|:---:|
| ![Album Tab](screenshots/macOS/v2.2/AlbumTab.png) | ![Collection Tab](screenshots/macOS/v2.2/CollectionTab.png) | ![History Tab](screenshots/macOS/v2.2/HistoryTab.png) |

## Examples
[Video](https://youtube.com/shorts/4Y_LSs58Bqw?si=emdO1CWZDpoB8QFM)

## Requirements

iOS 18 or higher
[Download from the App Store here](https://apps.apple.com/ca/app/discojanice/id6740820977)

## Contributing

*DiscoJanice* is an ongoing project and contributions are welcome.

## Author

Adam Anklewicz


## License

**DiscoJanice** is available under the MIT license. See the LICENSE file for more info.
