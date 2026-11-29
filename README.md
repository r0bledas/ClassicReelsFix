# ClassicReelsFix (Instagram v376.0.0 + Regram Companion Tweak)

A lightweight, **JIT-less / LiveContainer-compatible** Objective-C companion tweak (`ClassicReelsFix.dylib`) and binary patcher (`patch_ipa.py`) for **Instagram v376.0.0** (with Regram).

All custom toggles are **disabled (`OFF`) by default** and integrated directly into **Regram Settings → Interface**.

---

## Features

### 1. Interface → Feed
- **Stories + Messages Merged Mode (Relaunch)** (`crf2_mergedStoriesMessages`)
  - Replaces the Home Feed post stream with the live **Messages (`IGDirectInboxViewController`)** list (Search, Notes, and Chats) pinned directly below the **Stories Tray**.
  - Programmatically initializes `IGMainAppScrollingContainerViewController`'s lazy Direct Inbox controller on cold launch so chats appear immediately without needing to swipe first.
  - **Unified Hairline Separator + Live Collapsible Notes Dropdown (`CRFStoriesDividerView`):** Renders a crisp `1px` (`1 / scale`) split hairline divider (`──────────  Notes ▴ / ▾  ──────────`) between the Stories Tray and Messages. Tapping the `Notes` capsule smoothly expands or collapses the Instagram Notes row (`IGDirectNotesTrayRowViewModel`) in real time with haptic feedback and 2-way syncs with Regram's **Hide DM Active Bar** (`rgHideDMNotesTray`).
  - **Seamless Stories & Chats Refresh Sync:** Suppresses `IGMainFeedViewController`'s duplicate pull-to-refresh spinner bar so tapping the **Home** icon refreshes Stories **in place** (and scrolls both Stories & Chats back to the top) with zero downward shift or chat overlap. Pulling down on the Messages list also refreshes **both Chats and Stories** simultaneously.
  - Hides the duplicate DM navigation header (`_navigationHeaderView`), removes the redundant top-right Messages icon from `IGMainAppHeaderView`, and locks right-to-left swiping into the empty Direct slot (while preserving left-to-right Story Camera swiping).
  - Tapping any chat pushes `IGDirectThreadViewController` onto the main navigation stack.
- **Separator Only (Hide Notes Dropdown)** (`crf2_hideMergedNotesDropdown`)
  - Optional toggle for Merged Mode that hides the interactive `Notes` capsule on the divider, leaving a pure full-width `1px` hairline separator between Stories and Messages.
- **Hide All Feed Reels (Strict)** (`crf2_hideFeedReels`)
  - Filters out Clips/Sundial/Reels models (`IGFeedScrollableClipsModel`, `IGDiscoveryTopReelsModel`, `rgIsReelItem`, `isClipsMedia`, `clipsMetadata`, etc.) from `IGMainFeedListAdapterDataSource` (`objectsForListAdapter:`) from the very first startup pass.
- **Hide 'Caught Up' Banner** (`crf2_hideEndOfFeed`)
  - Filters `IGEndOfFeedDemarcator` / `CaughtUp` view models from the feed.
- **Hide Empty Feed Spinner** (`crf2_hideFeedSpinner`)
  - Filters `IGSpinnerLabelViewModel` / `TailLoading` models so an empty feed doesn't show an infinite loading wheel.

### 2. Interface → Tab Bar & DM Header
- **Messages Tab & Swipe (Relaunch)** (`crf2_showMessagesTab`)
  - Enables native swipeable tabs (`_TtC25IGNavShuffleConfiguration25IGNavShuffleConfiguration`) with the Messages tab in the bottom bar.
  - Pure Objective-C surface filtering on `IGTabBarController` and `IGTabBarControllerSwipeCoordinator` keeps `_tabBarSurfaces`, `_tabButtons`, and the swipe pager 1-to-1 aligned when Regram hides tabs (`rgHideTabReels`, `rgHideTabCamera`, `rgHideTabExplore`), preventing swipe-through-Reels and off-by-1 tab highlight bugs.
- **Start on Messages Tab** (`crf2_startOnMessagesTab`)
  - Automatically switches to the Messages tab on launch using the exact `IGMainAppSurfaceIntent` instance from `_tabBarSurfaces` so the Messages icon is properly highlighted.
- **Hide Top Create Button** (`crf2_hideTopCreateButton`)
  - Removes the top-bar `+` (`posting` / `camera`) button from `IGMainAppHeaderView` (`initWithFrame:...`, `_visibleButtons`, `layoutSubviews`) and `IGCreationBarButtonItem`.
- **Hide DM Call Buttons** (`crf2_hideDMCalls`)
  - Hides audio and video call buttons in DM threads (`IGDirectThreadCallButtonsCoordinator` + `UINavigationItem` filtering).
- **Hide DM Blend Button** (`crf2_hideDMBlend`)
  - Hides the Blend icon in DM threads (`IGDirectThreadBlendButtonController` + `UINavigationItem` filtering).
- **Hide DM Label / Flag Button** (`crf2_hideDMLabel`)
  - Hides the business/flag label button in DM threads (`_labelRightBarButtonItem:` + `UINavigationItem` filtering).

### 3. Classic Pure-Black Dark Mode (`patch_ipa.py`)
- Patches `FBSharedFramework` at offset `0x2fdb58` (`mov x0, #0; ret` / `000080d2c0035fd6`) and disables `isPrismColorsEnabled` / `isPrismAXBaseColorsEnabled` in Objective-C to restore the classic `#000000` pure-black dark mode background across launches.
- Injects `@executable_path/Frameworks/ClassicReelsFix.dylib` into `Instagram` via `LC_LOAD_DYLIB`.

---

## Repository Structure

```text
tweak/
├── ClassicReelsFix.m   # Companion dylib source (pure ObjC runtime hooks, JIT-less safe)
└── patch_ipa.py        # Binary patcher for FBSharedFramework + LC_LOAD_DYLIB injector
```

---

## Building & Installing

### Prerequisites
- macOS with Xcode Command Line Tools (`clang`, `codesign`, `xcrun`)
- **Your own Instagram v376.0.0 + Regram `.ipa`** extracted into `work/Payload/Instagram.app` (copyrighted app binaries are intentionally excluded from this repository).
- **Notes on Compatibility & Networking:**
  - The `FBSharedFramework` offset (`0x2fdb58`) in `patch_ipa.py` is specific to **Instagram v376.0.0**, whereas the Objective-C runtime hooks in `ClassicReelsFix.m` are version-agnostic as long as the underlying class/selector names match.
  - Sideloading via **LiveContainer + your own signing certificate** avoids anti-revoke DNS profiles or VPN tunnels, so cellular traffic routes directly to Instagram's servers.
  - *(Why the name? `ClassicReelsFix` started as a targeted fix for Regram's feed Reels hiding and classic pure-black dark mode before growing into a full companion tweak.)*

### 1. Compile `ClassicReelsFix.dylib`
```bash
SDK=$(xcrun --sdk iphoneos --show-sdk-path)
xcrun --sdk iphoneos clang \
  -arch arm64 \
  -isysroot "$SDK" \
  -mios-version-min=14.0 \
  -dynamiclib \
  -fobjc-arc \
  -O2 \
  -Wall \
  -framework Foundation \
  -framework UIKit \
  -framework CoreGraphics \
  -framework QuartzCore \
  -install_name "@executable_path/Frameworks/ClassicReelsFix.dylib" \
  -o work/Payload/Instagram.app/Frameworks/ClassicReelsFix.dylib \
  tweak/ClassicReelsFix.m

codesign -fs - work/Payload/Instagram.app/Frameworks/ClassicReelsFix.dylib
```

### 2. Patch `FBSharedFramework` & Inject `LC_LOAD_DYLIB` (First Time Only)
```bash
python3 tweak/patch_ipa.py
```

### 3. Package IPA
```bash
cd work && zip -qr ../MAININSTA_ClassicReelsFix.ipa Payload
```

### 4. Push Directly to LiveContainer on iPhone (Optional)
If you are using LiveContainer over USB/Wi-Fi with `devicectl`:
```bash
xcrun devicectl device copy to \
  --device <DEVICE_UDID> \
  --domain-type appDataContainer \
  --domain-identifier <LIVECONTAINER_BUNDLE_ID> \
  --source work/Payload/Instagram.app/Frameworks/ClassicReelsFix.dylib \
  --destination Documents/Applications/com.burbn.instagram.app/Frameworks/ClassicReelsFix.dylib
```
Then open LiveContainer (`livecontainer://livecontainer-launch?bundle-name=ui`), long-press **Instagram**, and tap **Force Sign** before launching.
