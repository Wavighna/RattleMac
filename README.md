# Rattle for Mac

A small Swift browser built with AppKit and the system WebKit engine. The Firefox-style tab strip, address bar and New Tab page use native views. Blank tabs allocate no WKWebView. A page opened in the background waits until you select it to load.

![Rattle in a private window in dark mode](Documentation/Browser.png)

## Build and run

Use macOS 14 or later and a recent Xcode or Command Line Tools installation with Swift 6 and Swift Testing. Open `Package.swift` in Xcode to edit. To build an optimized app bundle for the current Mac, run these commands from the project directory.

```sh
bash build.sh
open .build/Rattle.app
```

The bundle is sandboxed and signed locally for development. It has no Developer ID signature or notarization. Build from source on another Mac. The source has no third-party package dependencies.

## Tune for speed

Press **⌘,** or click the speedometer beside Reload. Pick **12** for frequent switching among a dozen sites. Choose **50** to keep more tabs ready at the cost of memory. The **4** default favors lower memory use. Choose **1** for the most aggressive sleeping.

![Performance and playback controls](Documentation/Performance.png)

These are per-window targets. Eligible pages can sleep after five seconds in the background when over budget, or after five minutes of inactivity (30 minutes with 12 or 50 selected). A macOS memory warning reduces the target to at most two and the grace period to two seconds. The tab count can exceed the target while pages are loading, playing media, edited, pinned or otherwise protected.

Sleeping releases the page. Selecting the tab requests its URL again and tries to restore scroll position and zoom. Unsaved app state and back/forward history can be lost. Right-click a tab and **Pin Tab** to exclude it, or turn off automatic sleep while doing important work. The form and media checks are best effort.

Use **⌘⌥]** to speed up, **⌘⌥[** to slow down and **⌘⌥0** to reset to 1×. The panel offers 0.5× through 16× for top-level HTML audio and video in the current tab. Sites can override the setting, mute high speeds or use embedded players the controls cannot reach.

## Everyday controls

| Action | Shortcut |
| --- | --- |
| Address / search | ⌘L |
| New, close, reopen tab | ⌘T, ⌘W, ⇧⌘T |
| Cycle tabs or jump to a tab | Control-Tab, ⌘1–9 |
| New private window | ⇧⌘P |
| Find on page | ⌘F |
| Bookmark | ⌘D |
| Back / forward | ⌘[ / ⌘] |

Drag tabs to reorder. Use the main menu to save and restore a list of tabs. The address field uses local suggestions. Search terms are sent to Google when submitted. Bare domains use HTTPS. Normal windows store history (up to 500 URLs), bookmarks and saved tabs in local preferences in readable form. Private windows use a nonpersistent website data store and an in-memory library. Downloads remain on disk. Clearing history also clears the saved tab list and leaves cookies and bookmarks intact.

## Development

- `Browser.swift`, `Navigation.swift` and `App.swift` manage windows, tabs, WebKit delegates and native commands.
- `Chrome.swift`, `Home.swift`, `Suggestions.swift` and `Menus.swift` implement the UI.
- `Policy.swift`, `Sleep.swift` and `Resources/sleep_guard.js` control page eviction. The guard runs in an isolated WebKit content world.
- `Speed.swift` controls playback and live page targets.

Run the policy tests, then launch the integration checks in a graphical login. Python 3 serves temporary pages on the loopback interface. The self-test opens and closes a separate private window.

```sh
swift test
python3 Tools/test_pages.py .build/Rattle.app
```

See [test results](Documentation/Results.md) for timing details. This is an early development build with limited permissions and popup handling. Camera and microphone requests are denied. Gecko, Firefox extensions, Firefox Sync and a password manager are outside this build.
