# Dock-Browser

A small macOS browser that lives in the Dock: browse a page through its live Dock tile and control it from the Dock context menu.

![macOS 12+](https://img.shields.io/badge/macOS-12%2B-111111?logo=apple&logoColor=white) ![Swift](https://img.shields.io/badge/Swift-project%20source-orange?logo=swift&logoColor=white) ![Apple Silicon](https://img.shields.io/badge/Architecture-Apple%20Silicon%20%28arm64%29-blue)

## Demo
## Demo

<table>
  <tr>
    <th align="center">Aperçu de la démonstration</th>
  </tr>
  <tr>
    <td align="center">

https://github.com/user-attachments/assets/3ab00abb-c2eb-41c4-9863-6a9969ce73a6

</td>
  </tr>
</table>


## Features

- A `WKWebView` browser hosted in an invisible window; the page is shown as a live preview in the macOS Dock tile.
- Dock preview refresh is requested at about 15 frames per second, with overlapping snapshots skipped. The preview fills a square, rounded-corner tile.
- A single running instance, no visible browser window, and clicking the Dock icon does not open a window. The app continues running until explicitly quit.
- Right-click the Dock icon for the current page title and controls:
  - **Search the Web…** opens a compact address/search panel. URLs (including bare domains) navigate directly; other text is searched with DuckDuckGo.
  - **Navigate** provides Reload, Go to Top, Back, Forward, Scroll Up, and Scroll Down.
  - **Links** lists links visible in the current page viewport.
  - **Buttons** lists visible button-like controls and activates a selected one.
  - **Text Fields** lets you choose a visible editable field, then enter text in a small panel.
- New-window links (`target="_blank"`) are loaded in the same browser view.

## How it works

The app is a native Cocoa application written in Swift. A `WKWebView` is hosted by an alpha-transparent window so WebKit can render and run page JavaScript without presenting a normal browser window. `BrowserController` periodically requests snapshots and scans the current viewport for links, button-like elements, and editable fields. `DockTileManager` draws the page snapshot into the Dock tile; the Dock menu is built from the latest cached page information.

## Requirements

- macOS 12 or later
- Apple Silicon Mac (`arm64`); Intel is not supported by the Makefile build
- Xcode Command Line Tools, including `swiftc`, plus standard macOS tools (`codesign`, `lipo`, `open`, and `hdiutil` for the corresponding targets)

## Build & Run

Run these commands from the project directory:

```sh
make build
make run
```

| Make target | What it does |
| --- | --- |
| `make` / `make all` | Default target; builds the app. |
| `make build` | Compiles `build/DockBrowser.app` for `arm64` with a macOS 12 deployment target and ad-hoc signs it. |
| `make run` | Builds if needed, then opens the app. |
| `make install` | Builds and copies the app to `/Applications/DockBrowser.app`, replacing an existing copy. |
| `make dmg` | Builds and creates `build/DockBrowser-1.0.0.dmg`. |
| `make clean` | Removes the `build/` directory. |
| `make sign` | Applies an ad-hoc signature to the built app bundle. |

## Usage

1. Build and launch with `make run` (or install with `make install`).
2. Find **DockBrowser** in the Dock. The current page preview appears in its tile.
3. Right-click the Dock icon to see the page title and menu.
4. Choose **Search the Web…** to enter a URL or search terms. Use **Navigate** for page history, reload, and scrolling.
5. Choose a visible item from **Links** or **Buttons**. To type into a page field, choose it under **Text Fields** and submit the text in the panel.
6. Choose **Quit** from the app menu to exit; the Dock icon is restored when the app terminates.

## Project structure

```text
.
├── Makefile                  # Build, run, install, DMG, signing, cleanup
├── Info.plist                # App bundle metadata; minimum macOS version
├── Resources/
│   └── AppIcon.icns          # App icon
├── scripts/
│   └── make-dmg.sh           # DMG staging and creation
└── Sources/
    ├── main.swift            # Cocoa application entry point
    ├── AppDelegate.swift     # Lifecycle, singleton behavior, Dock integration
    ├── BrowserController.swift # WebKit, navigation, snapshots, page controls
    ├── DockTileManager.swift # Rounded Dock snapshot rendering
    ├── MenuBuilder.swift     # Dock menu and action routing
    ├── AddressPanel.swift    # Address/search entry panel
    ├── TextEntryPanel.swift  # Text field entry panel
    └── OptionsHelper.swift   # Dock/login/Finder helper routines
```

## Limitations & known caveats

- **Apple Silicon only:** the Makefile compiles an `arm64` binary. Intel Macs are unsupported.
- **Ad-hoc signed:** this project does not use an Apple Developer ID or notarization. Gatekeeper may block a downloaded build. Try Control-clicking the app and choosing **Open** on first launch; for a quarantined local build, `xattr -d com.apple.quarantine /Applications/DockBrowser.app` may be needed. Only remove quarantine from software you trust.
- **Dock refresh is best-effort:** the app requests snapshots at roughly 15 fps, but actual update cadence and visual smoothness depend on WebKit, the page, and macOS Dock behavior.
- **Viewport-scoped controls:** links, buttons, and fields are discovered only when visible in the current WebView viewport, and the menu uses periodic cached results. Dynamic pages may not always expose every control reliably.
- `OptionsHelper.swift` contains routines for Dock persistence, login launch, and Finder reveal, but those actions are not currently connected to the Dock menu in this source state.
- This is a minimal browser experiment, not a replacement for a full browser; the project does not provide a conventional address bar, tabs, or download manager.

## Roadmap

- Reconnect the existing Dock/login/Finder helpers to a clearly labeled **Options** submenu.
- Improve discovery and refresh feedback for controls on dynamic pages.


## Disclaimer

Dock-Browser is a fun experiment in using the macOS Dock as a browser surface. It is provided as-is, with no warranty. Use it for experimentation rather than sensitive browsing.
