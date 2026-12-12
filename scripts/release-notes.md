**Scout 0.4.2**: cloud drives in the sidebar show their own logos, so OneDrive, Dropbox, Google Drive, Proton Drive and the rest are easy to tell apart. Plus everything in 0.4: your own fields, links on folders, saved layouts and more.

### Install
1. Download **Scout.zip** below and open it.
2. Drag **Scout** into **Applications** (replace the old one if you have it).
3. Open it. The first time, macOS says it can't verify the app: click **Done**, go to **System Settings ▸ Privacy & Security**, and click **Open Anyway** next to Scout. You only do this once.
4. When macOS asks whether Scout can see your Downloads, Desktop and Documents folders, click **Allow**.

Needs macOS 26 or later. Works on Apple silicon and Intel Macs. Ask Scout and smart names need Apple Intelligence; everything else works on any Mac.

Prefer to build it yourself? With Xcode 26 and Homebrew, it's `git clone`, `brew install xcodegen` and `./scripts/install.sh`, with no "Open Anyway" step. See [Build Scout from source](https://github.com/jackpawlik26/scout/blob/main/docs/BUILDING.md).

### Changed
- **Cloud drive logos**: cloud drives in the sidebar show their service's logo instead of a plain cloud: OneDrive, Dropbox, Google Drive, Box, Proton Drive, MEGA, Nextcloud, ownCloud and Tresorit. A cloud drive you pin to Favorites keeps its logo.
- Synology Drive, pCloud Drive and Egnyte get their proper names in the sidebar and in paths.

### Fixed
- Box shows as "Box" instead of "Box (Box)".

See the [docs](https://scoutformac.com/docs/) and the [changelog](https://scoutformac.com/changelog/). Found a bug? [Open an issue](https://github.com/jackpawlik26/scout/issues/new/choose).
