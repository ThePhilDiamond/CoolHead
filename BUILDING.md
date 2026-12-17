# Building Cool Head

You need macOS 15 or later on Apple Silicon or Intel (it still builds on macOS 14, which isn't tested), and the Xcode Command Line Tools. Xcode itself is not needed.

```bash
xcode-select --install
```

## The command-line tool

```bash
swift build -c release
```

```bash
.build/release/coolhead now
```

`coolhead now` shows the Mac's heat, power, battery, and memory, and a card for each busy process. `coolhead why <name or PID>` shows one process's card and the facts behind it: type the process's name or PID from Activity Monitor in place of `<name or PID>`, as in `.build/release/coolhead why mds_stores`. `coolhead selftest` checks every recorded example still gives the card it should.

## The menu bar app

```bash
scripts/build-app.sh
```

This builds `build/Cool Head.app`, ad-hoc signed, with the command-line tool in `Contents/MacOS` beside the app and the helper that links it with Cool Head for Chrome, `coolhead-chrome-host`, in `Contents/Helpers`. Open it from Finder; it appears in the menu bar, not the Dock. Because the build is not notarized by Apple, macOS may ask you to confirm the first time you open it.

To see the panel without clicking (for screenshots or checks), this waits 25 seconds and writes `/tmp/panel-light.png`, `/tmp/panel-dark.png` and `/tmp/panel-menu.png` (the menu bar icons), then quits. The value of `COOLHEAD_SNAPSHOT`, here `/tmp/panel`, is the prefix: the start of each file's path, which the settings below call `<prefix>`.

```bash
COOLHEAD_SNAPSHOT=/tmp/panel "build/Cool Head.app/Contents/MacOS/Cool Head"
```

Screenshots for the project must never show your own processes. These settings shape them; each goes before the command, like `COOLHEAD_SNAPSHOT` above:

- `COOLHEAD_SNAPSHOT_SAMPLES=<sample names>`, such as `COOLHEAD_SNAPSHOT_SAMPLES="crash-loop|job-with-progress"`: show made-up example cards instead of this Mac's. The names are the ones in square brackets in what `.build/release/coolhead wording` prints; separate several with `|`, and keep the quotes.
- `COOLHEAD_SNAPSHOT_RUNNING=cool`, `warm`, `warm-medium`, `warm-busy`, `cool-busy`, `hot`, or `fire`: show made-up values at the top of the panel (heat and fans) instead of this Mac's. `warm` is warm with a light chip load, `warm-medium` with a medium one, and `warm-busy` with a heavy one; with them, the samples `warm-calm`, `warm-together`, `warm-saturated`, and `warm-saturated-chrome` show the warm card in each of its forms, with an option for each kind of busy group (`warm-saturated-chrome` as if Cool Head for Chrome were linked). `cool-busy` is a normal temperature with a heavy load; with it, the sample `cool-saturated` shows the card a cool Mac gets when programs queue for the chip (busy without a queue, a cool Mac gets none).

- `COOLHEAD_SNAPSHOT_ONLY=<phrase>`, such as `COOLHEAD_SNAPSHOT_ONLY=Spotlight`: show only cards whose headline contains that phrase (and no welcome or What's new). For several, separate them with `|` and put the whole value in quotes.
- `COOLHEAD_SNAPSHOT_AFTER=<seconds>`, such as `COOLHEAD_SNAPSHOT_AFTER=70`: wait this many seconds first (a job needs a minute of being busy before it gets a card).
- `COOLHEAD_SNAPSHOT_OPEN=1`: show cards open.
- `COOLHEAD_SNAPSHOT_SETTINGS=1`: show the Settings page open, on its General tab; `=look` shows its Look tab.
- `COOLHEAD_SNAPSHOT_WELCOME=1`: show the first-launch welcome, even beside made-up example cards.
- `-showGauges YES` or `-showGauges NO`, after the command: show or hide the gauges for this screenshot only (they start off), without changing your own setting.
- `-whimsy YES` or `-whimsy NO`, after the command: Whimsy on or off for this screenshot only (it starts off), without changing your own setting. On: the lake, the frost on what Cool Head holds back, the drawn dials, and the network ring's rainbow; off: their plain versions (docs/ANIMATION.md).
- `-toolLabels YES` or `-toolLabels NO`, after the command: show or hide the tools' names for this screenshot only, without changing your own setting.
- `COOLHEAD_SNAPSHOT_STEPS=1`: show each option's mini-guide open.
- `COOLHEAD_SNAPSHOT_WARM=1`: treat the Mac as warm.
- `COOLHEAD_SNAPSHOT_WHIMSY_T=<seconds>`, such as `COOLHEAD_SNAPSHOT_WHIMSY_T=0.45`, with `-whimsy YES`: hold the Whimsy switch's illuminated word and its confetti still at that many seconds after it was turned on; the confetti shows from 0 to 2.6. Use it with `COOLHEAD_SNAPSHOT_WELCOME=1` or `COOLHEAD_SNAPSHOT_SETTINGS=look`.
- `COOLHEAD_SNAPSHOT_WHIMSY_HOVER=1`: draw the word Whimsy as the pointer rests on it, its letters wiggling and sparkles round it.
- `COOLHEAD_SNAPSHOT_WHIMSY_ASK=1`: show the card that offers Whimsy once to someone updating from before it; screenshots never show it otherwise.
- `COOLHEAD_SNAPSHOT_CLEAR=1`: draw nothing behind the panel, so the screenshot is see-through where the panel's glass would be, to lay over a picture of a desktop; screenshots can't capture the glass itself.
- `COOLHEAD_SNAPSHOT_LAKE_T=<seconds>`, such as `COOLHEAD_SNAPSHOT_LAKE_T=0.3`, with `-whimsy YES`: hold the lake still at that many seconds into the stone's throw, from 0 to 3.4; the stone is in the air or on the water up to about 2.2, and after that only its ripples show.
- `COOLHEAD_SNAPSHOT_SCENE_T=<seconds>`, such as `COOLHEAD_SNAPSHOT_SCENE_T=0.6`, with `-whimsy YES`: hold every scene still at that many seconds after it appeared, drawn as one picture: the wind farm in the Power page's waiting box (with `COOLHEAD_SNAPSHOT_ENERGY_STATE=loading`), whose turbines all turn steadily from about 2.9 seconds, the animation in the Cleaner's waiting box (with `COOLHEAD_SNAPSHOT_CLEANER=looking`), which repeats every 8 seconds, and the good-news seal on the Network page, drawn in by 1.2. Without it, a screenshot shows each scene at its still moment, as Reduce motion does.
- `COOLHEAD_SNAPSHOT_CLEANER=looking`: show the Cleaner page as it is while it looks, "Looking…" over its waiting box, and with `-whimsy YES` its animation, which shows a made-up volume (Macintosh HD, 256 GB, 24 GB FREE), never this Mac's. `=open` shows the page with its lists open.
- `COOLHEAD_SNAPSHOT_FIRSTLOOK=1`: show the first look after launch (screenshots skip it otherwise). It ends at the first full reading, about 10 seconds in, or up to about 70 seconds if programs were already busy, so use it with `COOLHEAD_SNAPSHOT_AFTER=4`.
- `COOLHEAD_SNAPSHOT_BATTERY=1`, with `COOLHEAD_SNAPSHOT_SAMPLES`: the Power page, with a made-up battery and a made-up week of energy use; add `COOLHEAD_SNAPSHOT_ENERGY_MORE=1` to show everything at 5% or more, or `COOLHEAD_SNAPSHOT_ENERGY_ALL=1` to open Nerdy stuff.
- `COOLHEAD_SNAPSHOT_ENERGY_STATE=loading`, `few`, or `none`, with the two above: the Power page's week while macOS's power log is read (the pulsing box), with only three that used the most (no line opening the rest), or with nothing to show. A screenshot with `COOLHEAD_SNAPSHOT_SAMPLES` never reads this Mac's power log.
- `COOLHEAD_TEST_MEMORY=1`: treat memory as tight, so the memory card shows.
- `COOLHEAD_HANG_SECONDS=<seconds>`, such as `COOLHEAD_HANG_SECONDS=10`: show a card for a paused, drive-waiting, or Not Responding process after this long, instead of minutes.
- `COOLHEAD_SNAPSHOT_COOL=<phrase>`, with a phrase from a card's headline as for `COOLHEAD_SNAPSHOT_ONLY`: run that card's process cooler first. `COOLHEAD_SNAPSHOT_BATTERY_OFF=1` shows the panel's note and the switch in Settings once battery cards are off.
- `COOLHEAD_SNAPSHOT_ABOUT=1`: also draw the About panel to `<prefix>-about-light.png` and `-dark.png`.
- `COOLHEAD_SNAPSHOT_NETWORK=reading`, `ready`, `testing`, `done`, `fair`, `uploads`, or `failed`: show Test my network in that state, with made-up figures, never this Mac's network; `fair` is a result that is a little slow to respond, with the advice it brings, `uploads` a fine result but for slow uploads, with the advice for that, and `failed` a test that could not finish.
- `COOLHEAD_SNAPSHOT_NETWORK_FROM=<a state>`, with `COOLHEAD_SNAPSHOT_NETWORK`: show the page in the first state, then the second as if Start test or Test again had been pressed on it (with `ready`, as if Stop had then been pressed), and write the panel's height before and just after, in points, to `<prefix>-heights.txt`. With `testing`, or `ready` after it, the two should match; with a result it shows the height still held, which the app lets go as the result arrives.
- `COOLHEAD_SNAPSHOT_NETWORK_VPN=all`, `some`, `off`, or `nodns`, with `COOLHEAD_SNAPSHOT_NETWORK`: a made-up VPN that carries everything (the default), only a few addresses, or none; `nodns` has no VPN and no server to look up website names; in `done`, `fair`, and `uploads`, a made-up country websites see you in.

The README's screenshots use made-up example cards. The top one, `docs/images/panel-*.png`, is `COOLHEAD_SNAPSHOT_SAMPLES="chrome-tab" COOLHEAD_SNAPSHOT_RUNNING=hot COOLHEAD_SNAPSHOT_OPEN=1 COOLHEAD_SNAPSHOT_AFTER=6`, with `-showGauges YES -whimsy YES` after the command. The calm one, `docs/images/pinned-*.png`, is `COOLHEAD_SNAPSHOT_SAMPLES="held-back|job-with-progress" COOLHEAD_SNAPSHOT_RUNNING=cool COOLHEAD_SNAPSHOT_LAKE_T=0.3 COOLHEAD_SNAPSHOT_AFTER=6`, with `-whimsy YES` after the command; `held-back` adds the two made-up lines under Managed by Cool Head.

## The icon

The logo and app icon are drawn in code. To redraw them:

```bash
swift scripts/make-icon.swift build/icon app
```

```bash
iconutil -c icns build/icon/AppIcon.iconset -o Resources/AppIcon.icns
```

The README's logo is the same drawing at 512 pixels:

```bash
sips -z 512 512 build/icon/logo.png --out docs/images/logo.png
```

Then redraw the social card, which uses it: `swift scripts/social-card.swift`.

The menu bar icon, a snowflake, is drawn in `Sources/CoolHeadApp/CoolHeadApp.swift` (`MenuIcon`). The logo ideas that weren't chosen can still be drawn: `sheet`, `linesheet`, `facesheet`, and `facesheet2`, and the logo before the melting snowflake, the smiling face, with `face`.

## Layout

- `Sources/CoolHeadCore`: everything that reads the Mac and decides what a card says. `Proc.swift` (kernel calls), `MacState.swift` (heat, power, battery, memory), `Evidence.swift` (the facts about one process, including games and browser parts), `Progress.swift` (reading a job's own progress lines), `Catalogue.swift` (known patterns), `Card.swift` (the decision, and the order of options), `MemoryAdvice.swift` (the memory card), `Protected.swift` (security software and sync apps), `Trust.swift` (Always trust and its limits), `Pauses.swift` (paused jobs and sync reminders), `CaseReport.swift` and `ProblemReport.swift` (the anonymised reports), `Watcher.swift` (sampling, in memory only), `Fixtures.swift` (examples for selftest).
- `Sources/coolhead`: the command-line tool.
- `Sources/CoolHeadChromeLink`: the link with Cool Head for Chrome: how messages are framed, what they hold, the socket, and the file that tells Chrome where the helper is.
- `Sources/coolhead-chrome-host`: that helper, which Chrome starts and which relays messages between Chrome and Cool Head.
- `Sources/CoolHeadApp`: the SwiftUI menu bar app, including `Updater.swift` (signed updates). It builds as a library, `CoolHeadAppKit`, so that a build can start the same app with more added.
- `Sources/CoolHeadAppLauncher`: the app's starting point, which starts that library with nothing added: the free build.
- `scripts`: packaging and icon drawing.
