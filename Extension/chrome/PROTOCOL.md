# Cool Head and Cool Head for Chrome: the link, version 1

The spec for the link between Cool Head and this extension, which implements it in src/link-client.js, src/logic/protocol.js, and src/logic/framing.js.

Both sides work alone; this is only what they say when linked. Unknown message types and fields are ignored, so either side can be newer. Each side reads only messages of its own version. Adding a message or a field keeps the number; it changes only when a message's meaning changes, so a side that would misread the new meaning ignores it.

## Pieces

1. **The extension** (`Extension/chrome/`, Manifest V3) calls `chrome.runtime.connectNative("io.github.thephildiamond.coolhead")`.
2. **The host** (`coolhead-chrome-host`, a small executable inside `Cool Head.app/Contents/Helpers/`), which Chrome starts for that connection. Chrome finds it through a manifest named `io.github.thephildiamond.coolhead.json` in Chrome's `NativeMessagingHosts` folder (for a test profile, `<user-data-dir>/NativeMessagingHosts/`), listing the host's path and `allowed_origins: ["chrome-extension://<id>/"]`. The extension's ID is fixed by a `key` in its manifest while loaded by hand.
3. **Cool Head** (the app) listens on a Unix socket at `~/Library/Application Support/Cool Head/chrome-link.sock` (folder mode 700, socket 600). The host relays between Chrome and the socket, adding only its own `link` message (below).

## Framing

- Chrome to host and back: Chrome's native messaging framing, a 4-byte little-endian length then UTF-8 JSON; at most 1 MB from the host.
- Host to Cool Head and back: one JSON object per line (newline-delimited), UTF-8.
- Every message: `{"v": 1, "type": "...", ...}`.

## Messages

From the host itself:
- `{"type": "link", "app": "running" | "notRunning"}`: sent first, and again if the socket closes. With `notRunning`, the host keeps trying the socket every 10 seconds while Chrome keeps it open, so opening Cool Head later links them.

Extension to Cool Head:
- `hello`: `extension` (version), `browser` ("chrome"), `level` ("auto" | "light" | "balanced" | "focus").
- `report`, at most every 10 seconds and on change: `asleep` (tabs it has unloaded and that are still unloaded), `held` (counts by reason: `sound`, `call`, `screen`, `typing`, `pinned`, `kept`, `session`), `session` (`{"active": bool, "tabs": int}`), `duplicates` (int), `extensionsResting` (int), `level`, and, from 1.4.0, `toSleep` (int: the tabs `sleepHidden` would sleep now, out of sight and not protected; Cool Head's memory card says how many, never how much), `toReload` (int: the tabs `reloadOld` would reload now, whose page said it loaded 2 days ago or more and that are still on that page's origin, not in front of any window, not a session's, and with no call, screen sharing, sound, or typing not sent; 0 without access to all sites, since only the pages can say when they started and whether they have typing), `chatTabs` (int: Gmail tabs, under mail.google.com/mail/, with Chat loaded; without that access, all Gmail tabs awake until Gmail's settings are opened from the Chat card, and 0 after, since only Gmail knows whether Chat was turned off; 0 once the person says they use Chat), and `duplicatesAwake` (int: of the copies `duplicates` counts, those whose page is loaded, so closing them frees memory; a sleeping copy frees nothing); and, after 1.4.0, `groupsToFold` (int: the tab groups `hideUnusedGroups` would change now, none of whose tabs is in front or was used since midnight, left out when already folded with every tab asleep or protected; the field is left out when Chrome will not list its groups) and `checksTyping` (bool: whether the extension has access to all sites, without which it cannot see unsent typing or calls, so Cool Head promises they stay awake only when it is true).
- `result`: `id` (from the request), `ok` (bool), `done` (a short sentence in Cool Head's voice, such as "Put 23 tabs to sleep."), `count`.

Cool Head to extension:
- `hello`: `app` (version).
- `state`, every 10 seconds and on change: `memory` ("fine" | "tight" | "slowed" | "veryTight"; "slowed" is Cool Head's gate: macOS has said warning or critical for a minute and memory is moving to disk), `freeMB`, `chromeMB`, `hiddenTabsMB` (or null), `extensionsMB` (or null), `auto` (bool: the person lets Auto follow Cool Head).
- `request`: `id`, `action`: "sleepHidden" (sleep tabs you are not looking at, protections and safe list kept) | "closeDuplicates" | "hideUnusedGroups" | "restExtensions" (Cool Head does not send it yet; only with Pause extensions on, and while Auto says memory is slowed or very tight, so the pause ends when memory clears; otherwise nothing is paused, with `ok` false; the report with the new count can come after the result) | "openExtensionsList" | "openPopup" | from 1.4.0, "reloadOld" (reload the tabs `toReload` counts) | "openChatSettings" (open Gmail's settings at Chat and Meet in a Gmail tab that `chatTabs` counts, changing only the part of its address after "#", so Gmail does not reload and stays on its account; a tab with a call, screen sharing, or typing not sent is left as it is, with `ok` false and a sentence saying so; a profile whose `chatTabs` is 0 opens nothing and answers `ok` false with an empty `done`). While Chrome is offline with the offline hold on, "sleepHidden", "hideUnusedGroups", and "reloadOld" do nothing, with `ok` false and a sentence saying why.

## Privacy

No addresses, titles, or extension names cross the link: only counts, the person's level, whether a session is running, whether typing is checked, Cool Head's memory figures and whether Auto may follow it, the requests and their answers, and, in each hello, the sender's version and, from the extension, its browser. Nothing goes over the network. The socket and host accept only this user's connections.

## Auto, decided together

Cool Head's `memory` sets how hard the extension works when its level is Auto: fine, nothing; tight, nothing; slowed, tabs unused 30 minutes sleep, one at a time, oldest first; veryTight, 5 minutes. Back to nothing after memory has been fine for 5 minutes. Without a link, Auto is unavailable and the extension says so.
