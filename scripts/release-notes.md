**Scout 0.5.0**: know what's in the cloud. Files in iCloud, OneDrive, Dropbox and other cloud drives show when they're uploading, downloading or stuck, and you can download or free up a whole cloud folder at once.

### Install
1. Download **Scout.zip** below and open it.
2. Drag **Scout** into **Applications** (replace the old one if you have it).
3. Open it. The first time, macOS says it can't verify the app: click **Done**, go to **System Settings ▸ Privacy & Security**, and click **Open Anyway** next to Scout. You only do this once.
4. When macOS asks whether Scout can see your Downloads, Desktop and Documents folders, click **Allow**.

Needs macOS 26 or later. Works on Apple silicon and Intel Macs. Ask Scout and smart names need Apple Intelligence; everything else works on any Mac.

Prefer to build it yourself? With Xcode 26 and Homebrew, it's `git clone`, `brew install xcodegen` and `./scripts/install.sh`, with no "Open Anyway" step. See [Build Scout from source](https://github.com/jackpawlik26/scout/blob/main/docs/BUILDING.md).

### Added
- **Live sync badges**: files in cloud drives show when they're uploading, downloading or waiting to upload, in list, icon and column view. The badges update on their own.
- **Sync problems**: a red badge marks a file that can't sync. Point at it to see the reason.
- **Shared files**: shared files and folders have a badge, and the info panel says who shared them.
- **Whole folders at once**: right-click a cloud folder and choose **Download Folder…** or **Remove Downloads…**, or right-click a cloud drive in the sidebar to do the whole drive. Scout shows the size first, and files that haven't finished uploading always stay on your Mac.

See the [docs](https://scoutformac.com/docs/) and the [changelog](https://scoutformac.com/changelog/). Found a bug? [Open an issue](https://github.com/jackpawlik26/scout/issues/new/choose).
