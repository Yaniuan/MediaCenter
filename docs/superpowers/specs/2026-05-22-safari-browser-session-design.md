# Safari-Style Browser Session Design

## Goal

Give the MediaCenter browser platforms a Safari-like browsing experience that survives app restarts:

- restore the previous session after the app relaunches
- restore the active tab the user was last using
- support pinned tabs on a per-tab basis
- support bookmarking the current page and reopening bookmarks later

This work applies only to the browser-style platforms already managed by `PersistentWebViewManager` such as Zhihu, GitHub, Google, Bing, Bilibili, Douyin, and Weibo.

## Decisions Confirmed

- Bookmarks use the compact UI: no always-visible favorites bar
- Pinned tabs are tab-level, not platform-level
- Pinned tabs are managed from the tab context menu
- Session restore should restore the last active tab and preserved history position
- The browser toolbar star is for bookmarks only, not pinning

## Existing Context

The current browser implementation already has:

- a shared `PersistentWebViewManager` that owns `WKWebView` instances
- multi-tab support for several platforms
- per-tab `BrowserState` used by the toolbar
- `UserDefaults` and `Codable` used elsewhere in the app for lightweight persistence

The new design should follow that pattern instead of adding a database or a separate profile system.

## Architecture

Add a session persistence layer that sits next to `PersistentWebViewManager` and owns all serializable browser state. `PersistentWebViewManager` remains the runtime owner of live `WKWebView` instances, while the new persistence layer owns the app-restart-safe representation of tabs, history, bookmarks, pinned state, and active selections.

At startup, the browser manager restores the persisted model first, then lazily recreates the needed `WKWebView` instances for visible tabs. While the app runs, tab changes, navigation changes, bookmark changes, and pinning changes update the persisted model and trigger a throttled save.

## Data Model

### `BrowserBookmark`

Represents a saved page in the bookmark menu.

- `id: UUID`
- `platform: MediaPlatform`
- `title: String`
- `url: URL`
- `createdAt: Date`

Title fallback rules:

- use the current page title when available
- otherwise use the page host
- otherwise use the full URL string

### `PersistedBrowserTab`

Represents one browser tab that can be restored after relaunch.

- `id: UUID`
- `platform: MediaPlatform`
- `title: String`
- `currentURL: URL`
- `historyURLs: [URL]`
- `currentHistoryIndex: Int`
- `isPinned: Bool`
- `isTitleManuallyEdited: Bool`

Rules:

- `historyURLs[currentHistoryIndex]` must always equal `currentURL`
- pinned state is stored on the tab itself
- restored tabs keep the same `UUID` so existing selection logic stays stable

### `PersistedPlatformSession`

Represents all tabs for one browser platform.

- `platform: MediaPlatform`
- `tabs: [PersistedBrowserTab]`
- `activeTabID: UUID?`

Rules:

- pinned tabs are stored in the same array as normal tabs
- render order is derived as pinned tabs first, then unpinned tabs
- manual drag ordering is preserved inside the pinned region and inside the unpinned region

### `BrowserSessionSnapshot`

Top-level payload saved to `UserDefaults`.

- `platformSessions: [PersistedPlatformSession]`
- `bookmarks: [BrowserBookmark]`
- `lastSelectedPlatform: MediaPlatform?`

## Persistence Layer

Add a `BrowserSessionStore` responsible for:

- loading the snapshot from `UserDefaults`
- decoding failures safely
- saving updates with throttling
- exposing helpers for bookmark membership and snapshot updates

Storage approach:

- use `Codable`
- store a single JSON blob in `UserDefaults`
- use a dedicated key such as `browser_session_snapshot`

Save triggers:

- add tab
- close tab
- duplicate tab
- move tab
- activate tab
- rename tab
- pin tab
- unpin tab
- navigation finished
- title changed
- bookmark added
- bookmark removed
- selected browser platform changed

Save behavior:

- use throttling or debouncing so multiple rapid state changes become one write
- avoid synchronous write churn during redirects or SPA title updates

## Runtime Session Behavior

### Startup restore

On app launch or first browser appearance:

1. load the persisted snapshot
2. restore tab groups and active tab ids into `PersistentWebViewManager`
3. if no valid snapshot exists for a platform, create the default homepage tab
4. restore the last selected browser platform when it is still valid
5. only instantiate the visible tab's `WKWebView` immediately
6. lazily instantiate hidden restored tabs when the user activates them

### Navigation history

`WKBackForwardList` cannot be relied on for cross-process restore, so browser history must be tracked in the app model.

Rules:

- every successful top-level navigation appends or replaces entries in `historyURLs`
- if the user navigates after stepping backward, truncate forward entries first
- toolbar back/forward buttons update both the model index and the `WKWebView`
- after relaunch, the restored tab opens at `currentURL` and the app model still knows whether back/forward should be available

First version restore behavior:

- after relaunch, the current page and history position are restored
- back and forward availability comes from the persisted history model
- the app drives re-navigation using the stored history list rather than trying to rebuild the native `WKBackForwardList`

### Active tab restore

When the app closes and reopens, the previously active tab in each platform is restored, and the currently selected browser platform returns to the last browser platform the user was using.

## UI and Interaction

### Tab bar

- pinned tabs render on the left side of the tab strip
- pinned tabs use a narrower pill style than normal tabs
- normal tabs render after pinned tabs
- both pinned and normal tabs remain draggable within their own region
- pinned tabs remain closable by explicit user action

Context menu:

- normal tab: `Rename`, `Duplicate Tab`, `Pin Tab`
- pinned tab: `Rename`, `Duplicate Tab`, `Unpin Tab`, `Close Tab`

The toolbar does not include a pin button.

### Bookmark UI

Toolbar additions:

- star button for bookmarking the current page
- bookmark menu button for opening the bookmark list

Behavior:

- if the current page is not bookmarked, the star adds it
- if the current page is already bookmarked, the star removes it
- the bookmark menu lists saved bookmarks
- opening a bookmark creates a new normal tab instead of replacing the current page

The bookmark menu should keep the first version small and focused:

- current page action at the top
- separator
- saved bookmarks list

No always-visible bookmark bar is added.

### Close protection

The browser should never collapse into an empty platform state.

Rules:

- if a platform has no tabs after restore or decode fallback, create one default tab
- if the user closes the last remaining tab, immediately recreate a default tab or prevent the closure
- pinned tabs do not get special immortality; they are protected only by explicit close behavior, not by bulk actions

## Error Handling

- If snapshot decoding fails, log the failure and fall back to the default browser setup
- If a stored URL is malformed or unsupported, skip that tab and continue restoring the rest
- If restoring a platform would produce zero valid tabs, create one default homepage tab
- If a restored page no longer loads, keep the tab and let the web view show its normal failure state
- If bookmark decoding fails, restore an empty bookmark list rather than blocking browser startup

## Testing Strategy

Add focused model and persistence tests instead of trying to UI-test `WKWebView` internals.

Tests should cover:

- encode and decode of a full snapshot
- restoring active tab ids correctly
- pinned tabs sorting ahead of normal tabs
- preserving relative order within pinned and unpinned groups
- bookmark add, remove, and duplicate prevention
- history index updates when navigating back, forward, and then to a new page
- close behavior chooses the expected next active tab
- invalid snapshot data falls back safely

## Manual Verification

Verify these flows in the running app:

1. Open multiple tabs, reorder them, quit the app, relaunch, and confirm order is restored
2. Pin one or more tabs, quit the app, relaunch, and confirm pinned tabs stay pinned on the left
3. Bookmark the current page, open it again from the bookmark menu, and confirm it opens in a new normal tab
4. Navigate backward within a tab, quit the app, relaunch, and confirm the same tab and history position are restored
5. Close pinned and unpinned tabs and confirm the active tab selection moves predictably
6. Corrupt or clear persisted state and confirm the browser falls back to default platform homepages instead of breaking the view

## Out of Scope

The first version does not include:

- cross-device sync
- import/export of bookmarks
- a sidebar bookmark manager
- bookmark folders
- a global history UI
- rebuilding native Safari-like `WKBackForwardList` internals

## Files Expected To Change

Likely implementation touch points:

- `ViewModels/PersistentWebViewManager.swift`
- `Views/MediaView.swift`
- new browser session model and store files under `Models/` or `ViewModels/`
- test files under `Tests/`

## Risks And Notes

- Some websites may still require the user to log in again depending on their own cookie and session policy
- Restoring app-managed history is functionally similar to Safari for the user, but is not the same as restoring WebKit's internal back-forward stack
- Save throttling is important because page title updates and redirects can be noisy
