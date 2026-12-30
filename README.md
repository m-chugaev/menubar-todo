# Menubar Todo for macOS

A small macOS menu bar app with two lists, **Goals** and **Tasks**. Add items, check them off, and drag them to reorder by importance.

![License: MIT](https://img.shields.io/badge/license-MIT-green)
![macOS](https://img.shields.io/badge/macOS-13%2B-lightgrey?logo=apple&logoColor=white)
![Swift](https://img.shields.io/badge/Swift-SwiftUI-F05138?logo=swift&logoColor=white)

## Features

- **Menu bar icon**: a checklist symbol with the number of open tasks next to it. Click it to open the panel.
- **Goals and Tasks**: two sections in one panel, each with its own quick-add field. Press Return to add an item; new items go to the bottom of the list.
- **Importance by order**: open items are numbered 1, 2, 3… from top to bottom. The top item is shown in bold on a highlighted background. Drag a row to move it, or right-click it and choose **Move Up**, **Move Down**, or **Move to Top**.
- **Complete**: tick the checkbox. Completed items move to a collapsible **Done** area at the bottom of their section, which has a **Clear done** button. Unticking an item returns it to the open list.
- **Rename**: double-click an item, or right-click it and choose **Rename**. Return saves, Escape cancels.
- **Delete**: right-click an item and choose **Delete**, or hover over it and click the ✕ button.
- **Launch at login**: a checkbox in the footer, using `SMAppService`.
- **Quit**: the **Quit** button in the footer (⌘Q).
- **Local data only**: everything is stored in a JSON file on the Mac.

## Requirements

- macOS 13 or later

## Install from a release

Run this in Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/m-chugaev/menubar-todo/main/scripts/install.sh | bash
```

Or, from a clone of the repository:

```bash
bash scripts/install.sh
```

The script downloads `MenubarTodo.zip` from the latest release, installs `MenubarTodo.app` to `/Applications` (or `~/Applications` if `/Applications` is not writable), removes the quarantine attribute, and launches the app. Run the same command again to update to the latest release.

To install manually, download [`MenubarTodo.zip`](https://github.com/m-chugaev/menubar-todo/releases/latest/download/MenubarTodo.zip) or run:

```bash
curl -fsSLO https://github.com/m-chugaev/menubar-todo/releases/latest/download/MenubarTodo.zip
ditto -x -k MenubarTodo.zip .
mv MenubarTodo.app /Applications/
xattr -dr com.apple.quarantine /Applications/MenubarTodo.app
open /Applications/MenubarTodo.app
```

The app is signed ad hoc, not notarized. On first launch, macOS may block a manually downloaded copy. If that happens, open **System Settings → Privacy & Security** and choose **Open Anyway**, or remove the quarantine attribute with the `xattr` command above.

The app has no Dock icon. Look for the checklist icon in the menu bar.

## Build from source

You need Xcode or the Command Line Tools (`xcode-select --install`), which provide `swiftc`. No Xcode project is needed.

```bash
git clone https://github.com/m-chugaev/menubar-todo.git
cd menubar-todo
bash build.sh
open MenubarTodo.app
```

`build.sh` compiles the Swift sources in `Sources/` for the current architecture with a macOS 13 deployment target, creates `MenubarTodo.app`, and signs it ad hoc. `bash build.sh --install` also copies the app to `~/Applications`.

## Data

Items are saved to:

```
~/Library/Application Support/MenubarTodo/todos.json
```

The file is written after every change. The folder button in the footer shows the file in Finder.

## Uninstall

1. Untick **Launch at login** and click **Quit**.
2. Delete `/Applications/MenubarTodo.app` (or `~/Applications/MenubarTodo.app`).
3. To remove the saved items, delete `~/Library/Application Support/MenubarTodo`.

## Development

The GitHub Actions workflow [`.github/workflows/build.yml`](.github/workflows/build.yml) builds the app on `macos-latest` for every push and uploads `MenubarTodo.zip` as an artifact. Pushing a tag that starts with `v` also creates a GitHub Release with the zip attached.

```
Sources/MenubarTodoApp.swift   App entry point and menu bar icon
Sources/ContentView.swift      Panel UI: sections, rows, drag and drop, footer
Sources/TodoStore.swift        Data model and JSON persistence
build.sh                       Build and sign script
scripts/install.sh             Install the latest release
```

## License

[MIT](LICENSE) © 2026 Mikhail Chugaev
