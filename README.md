# cleanmac

`cleanmac` is a macOS app to find and remove large dependency folders in your projects, mainly:

- `node_modules`
- `ios/Pods`

It helps you quickly free disk space across many projects inside one parent directory.

## What This App Does

- Lets you select a root folder.
- Scans nested folders to detect projects containing `node_modules` and/or `ios/Pods`.
- Groups results by project (newest changed first).
- Shows per-item size and full path.
- Lets you select/deselect items, then clean selected items.
- Shows cleaning progress and final result (success, fail, reclaimed size).

## Key Features

- Project-level and item-level checkbox selection.
- Project whitelist (`Add to whitelist`) so that project is not selected by default later.
- Live scanning/cleaning status with current path.
- Finder shortcut button to open target folder.
- Cached state when app closes/reopens (folder, scan result, selection, whitelist).

## Typical Workflow

1. Open app and click `Select Folder`.
2. Choose a parent directory that contains your projects.
3. Review projects and selected cleanup items.
4. (Optional) Add projects to whitelist.
5. Click `Clean Selected`.
6. Review popup summary:
   - cleaned count
   - failed count
   - storage saved

## Requirements

- macOS
- Xcode (for building/running from source)

## Notes

- This app permanently deletes selected folders (`node_modules`, `ios/Pods`).
- Use with care and re-run dependency install (`npm install`, `pnpm install`, `pod install`, etc.) when needed.
