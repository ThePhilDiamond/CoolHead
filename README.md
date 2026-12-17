<p align="center"><img src="docs/images/logo.png" width="128" alt="Cool Head logo: a white snowflake melting into a pale puddle, on a blue rounded square"></p>

<h1 align="center">Cool Head</h1>

<p align="center"><em>Let cooler heads prevail.</em><br>Is your Mac running hot or slow? Cool Head says why in one sentence, with options to act in one click, plus tools to test your network, check your Mac's power and hardware, and clear space.<br>A free, open-source menu bar app for macOS.</p>

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/panel-dark.png">
    <img src="docs/images/panel-light.png" width="400" alt="The Cool Head panel on a hot Mac: the top row says Running hot, 1 needs a look, and macOS is slowing your Mac a little to cool it, with gauges for Chip load at Medium, Memory at Tight, and Chip temp at 198°F; a card says a Google Chrome tab is still working hard after 1 hour, which is more than usual, and only Google Chrome knows which tab; under One click, with 2 more options folded, Run this tab cooler, tagged Helps, says it slows only that tab and can be undone, and Cool Head recommends it; Do it yourself is folded to a line saying 2 options; the tools along the bottom are This Mac, Power, Network, Cleaner, Report, Trusted, and Settings">
  </picture>
</p>

## What it is

Activity Monitor shows numbers. Cool Head reads what a busy process is actually doing (its command, what started it, the files it writes, the progress it reports) and tells you, in one short sentence, whether that's fine:

> **Photo Export is 16% done. Ready around 8:26pm.**

> **Spotlight is indexing your files. That's normal.**

> **A Google Chrome tab is working hard.**

> **Google Drive is syncing your files.**

> **Memory is tight. Google Chrome is using the most (3.7 GB).**

A card that needs a look has a **Show more info and options** button; a calm one has **Learn more**. Behind it are the options in two groups: **One click**, which Cool Head does for you, then **Do it yourself**, where Cool Head takes you to the right place and shows how. One option is recommended: it's blue, first in its group, with a line saying why ("Cool Head recommends this because it helps in one click."). An option Cool Head does in one click that helps is recommended over a task; once it's done, it goes, and the next is recommended. Within each group, the options that do the most come first, and each is tagged with what it does about the problem: **Fixes the cause**, **Helps**, **Helps later**, **Tells you more**, or, for Send this case, **Improves Cool Head**. An option with consequences that can't be undone or known is tagged **Caution** (stopping a program, force quitting, restarting a browser, or quitting an app in the middle of something: containers, a call, a game, a browser's tabs); quitting an app that asks to save, or that loses nothing, such as Slack, isn't. Each says in a few words what it would do. The clock in a card's corner hides it for 10 minutes, 30 minutes, or an hour, and it comes back sooner if things get worse.

It keeps a cool head: a big job isn't a problem just because it's big, and stopping is recommended only when a job has stalled. When Cool Head can't tell, it says so.

## What it knows

- **A warm Mac has a cause.** When your Mac warms up, each thing warming it gets a card with something to do, and the menu bar icon turns yellow.
- **Slow it down, don't stop it.** **Run it cooler** moves a job to the efficiency cores: slower, cooler, and undoable. Anything Cool Head is slowing, pausing, limiting, or has turned off is a line in the **Managed by Cool Head** section, frosted with Whimsy on, at the top of the panel ("GoogleUpdater's background helper is turned off"), which is open whenever nothing else is, and folds to one line with its count while a card or tool is open; open, each line says what it is and since when, with the button to undo it on the line itself (**Resume**, **Turn on**); something slowed has a slider from **Barely running** to **Full speed** instead.
- **Every time, if you want.** After Run it cooler works, a card offers **Every time**: an app is then slowed whenever you aren't using it, a few seconds after you switch away, and is back to full speed the moment you switch to it; a job or script is slowed whenever it runs. While it's slowing something, it's in Managed by Cool Head under **Every time**, with its slider and a **This once | Every time** switch: **Full speed** there lasts until the app quits, and the rule stays. Everything set to run cooler every time is listed under **Always cooler** in Trusted, where + adds an app and − removes one. Trusting something takes it off the list, and the other way round, since the two are opposites.
- **Chrome without quitting it.** It tells a busy tab, a busy extension, and Chrome's graphics work apart (also in Edge, Brave, and Arc), and offers what fits: run just that tab cooler, Energy Saver, turn off an extension, or close just that tab, before ever suggesting Quit. **Restart Chrome, keeping your tabs** closes Chrome normally (so it can ask about downloads) and reopens it with the same windows and tabs, freeing the memory it has built up; Incognito windows, unsent form text, and downloads in progress don't come back (also for Edge, Brave, Vivaldi, and Chromium).
- **Cool Head for Chrome.** A free companion extension ([in the Chrome Web Store](https://chromewebstore.google.com/detail/pobnaljpjmpbpokcdbjpmlkdaljhhcfm); source in [Extension/chrome](Extension/chrome/README.md)) puts tabs you aren't using to sleep, with sessions for a task, tabs you keep, and the tabs held in memory shown with why. It works alone, on any computer with Chrome; with Cool Head it follows Cool Head's reading of your Mac's memory, and Chrome's memory card works in one click. Set it up from Settings.
- **The graphics chip counts.** An app keeping the graphics chip busy gets a card even when it uses little CPU, saying how much of the chip it uses.
- **Games come first.** A game is never slowed down; other busy work is offered to run cooler instead, to leave the game more power.
- **Sync apps can wait.** Google Drive, Dropbox, OneDrive, and Box: **Pause syncing** for a set time, with a reminder to resume. If a build is writing lots of files into a folder one syncs, its card says so: build output in a synced folder makes it upload every file.
- **Security software is left alone.** Your employer's security, device management, and VPN software is never offered Stop, Run it cooler, or Quit.
- **Battery cards.** On battery, a really hungry job gets a card offering to run it cooler, so it uses less power and finishes later. Nothing is lost. A job you mean to run on battery can be trusted from its card, and one press turns battery cards off; Settings turns them back on.
- **Sleep and power.** It notices an app that has kept your Mac awake for hours, Low Power Mode left on with the charger while your Mac is busy, and a battery that drained while asleep because the Mac kept waking, and says what woke it.
- **Browser changes you didn't make.** It notices Chrome, Edge, or Brave managed by settings that adware uses (forcing an extension, or setting the search engine, home page, or a proxy) on a Mac no organization manages, and a browser a script started with an extension loaded from a folder.
- **Storage that fills by itself.** Free space on the startup disk is read every 5 minutes. When it keeps falling and will be low (under 30 GB free) within 3 days, or is low already, a card says when, and names the cause when Cool Head can see it: a folder it can read that grew, or one of your programs that wrote that much in the same hours. It says so when it cannot see the cause.
- **Apps that keep crashing.** An app that crashed 5 or more times in a day, its helpers counted with it, from macOS's own crash reports, with a way to look it up and see the reports. After an hour with no crash, the card is calm and says when the crashes ran; test tools such as Google Chrome for Testing are shown in one calm card, since their crashes are expected while testing.
- **Quiet hangs count too.** A process can be stuck while using almost nothing: paused by something else, waiting on a network drive that dropped, or an app macOS marks Not Responding. Each gets a card saying what started it and what may be waiting on it, with **Resume**, checking the drive, or **Force quit** (it asks first).
- **Always trust** an app or job you know is fine: it stays listed but calm, and Cool Head still shows it if it is probably stuck, your Mac gets hot, or it is busy for 8 hours.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/pinned-dark.png">
    <img src="docs/images/pinned-light.png" width="400" alt="The Cool Head panel on a calm Mac: the top row says All calm, 1 job running, and a normal temperature, at full speed; under it, the lake, a stone in the air over water below wooded hills and a setting sun (a crescent moon in dark mode), with Monitoring your Mac; then the Managed by Cool Head section, opened: frosted lines saying GoogleUpdater's background helper is turned off with Turn on, and Time Machine skips DerivedData in Xcode with Back it up, then Report a problem with one of these, above a card saying Photo Export is 96% done, with Learn more">
  </picture>
</p>

## Editions

Cool Head, including Cool Head for Chrome, is free and open source under the GNU AGPL v3.0 only, and its source is in this repository.

A paid edition, Cool Head Pro, is coming. It is built on the same open source core and adds automation, meaning things Cool Head does on its own so you don't have to; what it adds is closed source. Some features that are free today may move to Cool Head Pro. Every version already released stays under the AGPL for anyone who has it.

Cool Head is changing to a free core plus a paid Pro edition because I want to support the community and provide as much value as I can to users so they can protect their computers and sessions easily and effortlessly. I also need to eat and support my family, so to maintain it, I need to make a modest living. I do my best to balance these needs and avoid compromises at the expense of the user.

## Privacy

Everything runs on your Mac. No account, no analytics, and nothing stored about what happened, except when memory was tight on this Mac in the last 30 days (when, how long, and the kind of program using the most, never a name), so it can tell whether memory is what slows your Mac and say how often on the This Mac page; how much of the startup disk was free in the last 48 hours (numbers only), so a restart of Cool Head does not lose a fall in storage; when each card appeared in the last 7 days, kept as a scrambled ID, never a name, so a card can say how often it showed this week; the names of macOS's own services that stay busy, each forgotten two days after it was last busy, so one still busy after a restart can be told apart; and when each Trusted and Always cooler rule was added and last did something, so it can offer to tidy away the ones that no longer do. Otherwise it remembers your own choices and its own settings, kept on this Mac: apps and jobs you mark Always trust (listed under Trusted, along the bottom of the panel), apps and jobs you chose to run cooler every time (listed under Always cooler, in Trusted), reminders to resume a sync app you paused, what it changed at your press so it can undo it (helpers it turned off, folders it left out of Time Machine, what is under a CPU limit, and an app's tools it runs cooler), the date it set Chrome's Memory Saver to Maximum, so it does not offer that again for 30 days, and the list of what the Cleaner moved to the Trash (so it can put each back; an item drops off once it leaves the Trash). The only automatic network use is a daily check with GitHub for a newer version of Cool Head (turn it off on the Settings page's General tab; see [docs/UPDATES.md](docs/UPDATES.md)). When memory is tight and Ollama is among the biggest users, Cool Head also asks Ollama, on this Mac, which models it has loaded, and, if you press Unload, asks Ollama to unload them; those requests never leave the Mac. These buttons reach outside, and only when you press them:

- **Search the web** opens a web search for the process name.
- **Send this case**, on cards Cool Head can't explain, shows you an anonymised report of that process.
- **Start test**, in Test my network, runs Apple's own network test, which downloads and uploads test data with Apple's servers for up to 30 seconds, and asks Cloudflare's public trace page where your connection appears to come from (a second time around a VPN that carries websites' traffic, to tell whether it hides your address). Cloudflare sees your internet address, as any website does; Cool Head shows only the country, and never stores or logs the address.
- **Report a problem**, along the bottom of the panel or under what Cool Head is managing, is for when a fix caused trouble or Cool Head isn't working: your own words plus Cool Head's activity from the last 6 hours (which cards appeared, which buttons were pressed, what happened), kept in memory only and anonymised the same way. What you type is kept if the panel closes or you open a tool, until you send it or press Cancel.
- **Check Now**, on the Settings page, makes the same check with GitHub at once and, if there is a newer version, downloads and installs it, as **Install** does. **What's new** opens its page on GitHub in your browser, and **Set up**, for Cool Head for Chrome, writes the one file Chrome needs to start Cool Head's helper (see [SECURITY.md](SECURITY.md)), then opens the extension's page in the Chrome Web Store, in Chrome (in your usual browser if Chrome isn't in Applications).

Reports never hold file names, paths, or project names. You see every word first; then **Open in GitHub** opens it as an issue for you to submit (posted under your GitHub account, only if you press Submit), or **Copy** keeps it on your Mac to send however you like. Details: [SECURITY.md](SECURITY.md).

## System requirements

macOS 15 Sequoia or later, on Apple Silicon or Intel. Cool Head still opens on macOS 14 Sonoma, but it isn't tested there, and a later version will need macOS 15. The updater won't install a version your Mac can't run.

## Quick start

1. Download the latest `Cool-Head-….zip` from [Releases](../../releases), and unzip it.
2. Move **Cool Head** to Applications and open it. The first time, macOS may say it can't check the app (it isn't notarized yet): open **System Settings ▸ Privacy & Security** and choose **Open Anyway**.
3. Look for the melting snowflake in the menu bar. Its badge shows the state by shape and color: a green circle when all is good, a yellow triangle when something needs a look, a red octagon for a problem. Prefer something sillier? Pick the **Melting snowflake** on the Look tab of the Settings page (the gear at the right end of the panel's toolbar): it stays whole when all is good, melts when something is slowing your Mac or needs a look, and bursts into flames for a serious problem, such as a stuck job, very tight memory, or macOS slowing it hard to cool it down.

<p align="center"><img src="docs/images/menu-icons.png" width="270" alt="The menu bar icons: Melting Snowflake whole, drooping, and in flames; and one melting snowflake with a green circle, yellow triangle, or red octagon, on dark and light menu bars"></p>

Click the snowflake for the panel. At its top is how your Mac is running, in a row tinted green, yellow, or red: the snowflake whole, melting, or in flames, always the same as the menu bar icon's level; what's happening in a few words, such as "1 needs a look" over "Your Mac is slower than it could be"; and, if you turn them on in Settings, three dials: Chip load and Memory, for how busy the chip and memory are, and Chip temp, for how hot the chip is, or the battery or drive when one is nearer its own limit, named under its dial. For about 10 seconds after Cool Head opens, or up to a minute if programs were already busy, it takes a first look: cards it can tell at once, such as tight memory, show straight away, with "Scanning your Mac…", and until something needs a look the row has no color and a faint snowflake, and the menu bar icon's badge is a slowly turning dashed ring, which stands still with Reduce motion on (a faint snowflake in the melting style), so it never says all is calm before it has measured. With Whimsy on, while nothing needs a look, an animation sits under the top row, with "Monitoring your Mac" under it; calm cards sit below it, and it slides away when a card needs a look. It runs only while the panel is open and stands still with Reduce motion on; with Whimsy off, the panel says "Nothing needs a look." instead. Its tools are along the bottom: This Mac (the model and serial number, how much of the startup disk is free with a button to macOS's Storage settings, the drive's life used, what it has written, its hours on, whether Time Machine backs it up, the chip's, battery's, and drive's temperatures, crash restarts in plain words, and port errors), Power (a battery with a bolt, or a plug on a Mac with no battery: the battery's health, and the three apps or programs that used the most energy this week from macOS's power log, with one click for the rest at 5% or more and every one in Nerdy stuff), Test my network (a test carries on if you close it or the panel, with dashes circling the globe while it runs (a neon rainbow with Whimsy on, Cool Head blue with it off) and the result's mark on it when it's done; its results stay for 30 minutes, with the time and date of the test), Cleaner (a hard disk with sparkles: Quick clean moves what nothing uses to the Trash with one click, such as background helpers whose program is gone and logs more than 30 days old; Deep clean is a list to choose from, with what rebuilds itself ticked, such as Xcode's build data, and what Cool Head can't be sure of left for you to tick, such as settings panes in the System Settings sidebar whose app is gone; everything goes to the Trash, and Cool Head can put it back), and, at the right after a line, Report a problem, Trusted, and Settings. Settings has notifications, Open at login, automatic update checks (a minute after Cool Head opens, then once a day; you choose when to install), the version and the day it was released with Check Now, the menu bar icon (shown in pictures to pick from; both work without color, the badge by its shape and the snowflake by melting, then burning), whether the tools' names show, whether the gauges show (off to start), Whimsy (off to start: with it on, animations in a few places, frost on what Cool Head holds back, and the gauges as dials; with it off, plain words, a plain card, and the gauges as a picture, a shape for the level, and a word; turning it on has a small surprise of its own, which Reduce motion keeps still), verbose mode (off to start: each card shows the key figures from its Nerdy stuff in place of its explanation), About, and Quit. Right-click the snowflake for a short menu: Settings…, About and Quit.

After that, Cool Head keeps itself up to date: when a new version is out, the panel offers to install it, and checks the download is genuine first.

Or build it yourself: see [BUILDING.md](BUILDING.md).

## How it decides

[docs/DIAGNOSIS.md](docs/DIAGNOSIS.md) explains the method: symptom, suspects, identify, state, match, card. The [catalogue](Sources/CoolHeadCore/Catalogue.swift) holds what Cool Head knows about common macOS processes, each with its source, and `coolhead selftest` checks every recorded example still gives the right card.

## Command line

The app includes `coolhead`, a command-line tool that prints the same cards as text: to read them in full, to paste into a report, or to use in scripts. To use it:

1. Open **Terminal**: it's in Applications ▸ Utilities, or press Command-Space and type Terminal.
2. Paste a command and press Return. Until you do step 3, start each command with the tool's full path, in quotes, because macOS doesn't know where `coolhead` is:

   ```bash
   "/Applications/Cool Head.app/Contents/MacOS/coolhead" now
   ```

3. To type just `coolhead` from then on, run this once, then open a new Terminal window:

   ```bash
   echo "alias coolhead='/Applications/Cool\ Head.app/Contents/MacOS/coolhead'" >> ~/.zshrc
   ```

   It adds one line to `.zshrc`, the file Terminal reads when a window opens. To undo it, delete that line. If you built Cool Head yourself, the tool is at `.build/release/coolhead` in the project folder instead (see [BUILDING.md](BUILDING.md)).

| Command | What it prints |
|---|---|
| `coolhead now` | The Mac's heat, power, battery, and memory, and a card for each busy process |
| `coolhead why <name or PID>` | One process's card, and the facts behind it |
| `coolhead case <name or PID>` | What **Send this case** would show for one process (nothing is sent) |
| `coolhead memory` | Who is using the memory, counted by app, and what could be done |
| `coolhead hangs` | What's paused, stuck waiting on a drive, or not responding |
| `coolhead hardware` | The drive, battery, crash restarts, and ports |
| `coolhead network` | How the Mac is connected; add `--test` to run Apple's network test |
| `coolhead history` | What used the most energy in the past week, and why the Mac woke |
| `coolhead overhead` | Cool Head's own CPU, memory, and graphics-chip use over 5 minutes, each beside its limit |

**`<name or PID>`** stands for the process you're asking about. Type its name as Activity Monitor shows it, or its PID (the number in Activity Monitor's PID column), in place of `<name or PID>`, without the angle brackets:

```bash
coolhead why mds_stores
```

Part of a name is enough, and when several processes match, it picks the busiest. Put a name with spaces in quotes: `coolhead why "Google Chrome Helper"`.

What `why` and `case` print can include command lines and folder names. Read it before you paste it anywhere.

## Contributing

The most useful help is teaching Cool Head a pattern it doesn't know, or reporting a card it got wrong. See [CONTRIBUTING.md](CONTRIBUTING.md). Everyone whose work is in the project is listed in [CONTRIBUTORS.md](CONTRIBUTORS.md).

## License

Free and open source under the [GNU AGPL v3.0 only](LICENSE), with a commercial license for closed-source use: see [COMMERCIAL.md](COMMERCIAL.md). The name and logo are covered separately: see [TRADEMARKS.md](TRADEMARKS.md). Using Cool Head means you accept its [terms of use](TERMS.md): it's provided as is, its cards are its best judgement and not a guarantee, and what you choose to do with them is your responsibility.
