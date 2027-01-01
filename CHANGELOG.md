# Changelog

What changed in each version of Cool Head, newest first, in plain words. The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and version numbers follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html): see [RELEASING.md](RELEASING.md). Each release's notes on GitHub are copied from its section here, and the app shows a short version of them once, after it updates.

## [Unreleased]

Changes waiting for the next release are in [changes/](changes/), one file each, so pull requests don't edit the same lines here. The release pull request gathers them into this file (see [RELEASING.md](RELEASING.md)).

## [0.23.1] - 2027-01-01

### Changed

- Cool Head is now Snow Squirrel. Download it from snowsquirrel.app, then quit and delete Cool Head. Your settings do not carry over.

## [0.23.0] - 2026-12-10

### Added

- While nothing needs a look, an animation sits at the top of the panel, under the top row, with "Scanning your Mac…" under it during the first look after Cool Head opens, then "Monitoring your Mac". Calm cards sit below it; when a card needs a look, it slides away. It shows with Whimsy on, runs only while the panel is open, and stands still with Reduce motion on. It takes the place of the first look's earlier drawing.
- A storage card. Cool Head reads how much of the startup disk is free every 5 minutes and keeps the last 48 hours. When free storage keeps falling and at its rate will be low (under 30 GB) within 3 days, or is low already, a card says so and when, and that low storage may slow the Mac and stop macOS updates. It names the cause when it can see it: a folder it can read that grew, or one of your programs that wrote that much in the same hours, with a way to quit the app or show the folder; for the part of macOS that stores app icons, a guide to clear its store with two commands you copy into Terminal. When it cannot see the cause, it says so.
- Cool Head for Chrome: a third toolbar icon style, the Blue tile, for people who want more contrast. It's the extension's own icon, a white snowflake on Cool Head blue, with the Status badge's green circle, yellow triangle, or red octagon outlined in near-black. Choose it in the extension's Settings, under Toolbar icon.
- Whimsy, a new switch in the welcome and in Settings under Look, off to start, with the line "Strictly optional. Mildly magical." On, Cool Head has its charming touches: animations in a few places, frost on what Cool Head is holding back, and the gauges as dials. Off, each has a plain version. Turning it on has a small surprise of its own. Reduce motion still holds everything still. If you are updating, the touches are off until you turn Whimsy on, and a card at the top of the panel offers it once.
- A monthly tidy-up of your rules. Cool Head now keeps two dates on each Trusted and Always cooler rule: when you added it, and the last time it was needed (a trusted program's card kept calm, or something run cooler). Once a month, a card under the cards lists the rules not needed on 30 days Cool Head was running, with Tidy to remove them all in one click, or Keep them until next month; See all rules shows every rule with its dates. The card also says when a CPU limit has held something back on every day it ran (at least 7 days in the last 30), with Lift the limit and Keep it. Rules you made before this update count from the day you update.
- `coolhead overhead`, which watches Cool Head's own CPU, memory, and graphics-chip use for 5 minutes and prints each figure beside its limit: with the panel closed, under 2% of one core on average and under 8% in any one minute, and no use of the graphics chip; and under 150 MB of memory. Each CPU limit is a share of one core, so it means the same on every Mac.
- The Time Machine card, while a backup runs, offers Skip this backup, with the steps to skip it from Time Machine's own menu. Your latest changes are backed up at its next backup.
- A card about Cool Head itself, when it passes its own limits: 2% of one core on average, 8% in any one minute, 150 MB of memory, or the graphics chip used with its panel closed. The time its own heavy work runs, such as a Cleaner scan or a network test, is left out, and while that work runs the card is hidden, so a restart never cuts it short. It offers Restart Cool Head, Quit Cool Head, and Send this case; Restart names any limit you set once that a restart would end.
- With Whimsy on, the Cleaner shows an animation while it looks for what it can clean. With Whimsy off, the box pulses as before; Reduce motion holds the animation still.
- Settings, General, has a "Check for slowed programs" row; its Check button (Check again, after the first look) lists your programs running slowed that Cool Head has no record of slowing, each with an Undo that sets just that one back to full speed. It changes nothing until you press Undo, and says "slowed by something" because another app, macOS, or a command could have slowed it.

### Changed

- The bar back to the cards says "1 card needs a look" when none of them recommends anything, since "watch" now means only the calm state. The yellow level is named "Needs a look" in place of "Worth watching", in Settings and for VoiceOver. The first look says it is "Checking" a busy program for up to a minute, in place of "Watching".
- Cards say each figure once and keep their headlines short. A forecast reads "It finishes at about 3:45pm.", or "It finishes on 3 December." when it is a day or more away, with its time in Nerdy stuff. A charger that gives too little power says "The battery drains while plugged in." A time range on one day says its day once: "It slept on 16 November from 4:40am to 12:15pm." The contacts card's steps say what to do, and the Tell Apple option on a stuck macOS process says what to report without repeating how long. The line under a trusted app or job says "it is probably stuck" or "it is busy past the limit for trusted programs", and the promise reads "Cool Head still shows it if it is probably stuck, your Mac gets hot, or it is busy for 8 hours.", on the card, in the Trust tab, and in the README.
- The notification says a job "is probably stuck", as its card does, in place of "looks stuck". The other notification says "Something is busy longer than usual." Two times on a card put their day first and say it once: "It slept yesterday from 1:10pm to 5:30pm.", "Backblaze crashed 5 times yesterday from 11:03pm to 11:27pm, then stopped."; across days each time keeps its own day beside it ("from 11:40pm yesterday to 7:15am today"). Crashes within one minute say "all within a minute", and Nerdy stuff says when Cool Head counted a crash loop as stopped.
- Settings opens on General every time, instead of on whichever tab was open when it last closed. Switching to Look still holds until Settings closes.
- The memory card says what happened. When Sleep tabs finds nothing to sleep, it says how many tabs Cool Head for Chrome already put to sleep and how many it keeps awake, and why ("Slept no tabs. 42 tabs out of sight are already asleep, and 3 are kept awake, like tabs playing sound."), in place of "the rest are in use or held for a reason"; a press of Cool Head for Chrome's that worked and did nothing shows in the text color with an info mark, not in green with a check. When memory clears while its card is open in the panel, the panel says so ("Memory is OK again at 3:17pm. No option on its card was used.", or what was done on the card before it cleared) for 5 minutes or until the panel closes, in place of turning calm without a word. The top row says only the effect of full memory ("Your Mac is slower than it could be.", "Everything on your Mac is slower."), since the card below says the cause. The week's line counts only the minutes memory slowed the Mac, not the whole spell of tight memory around them, so a Mac at warning for hours with a few minutes of moving memory to storage no longer reads as slowed for hours; spells saved before this release still count whole until they are a week old.
- Cool Head for Chrome's menu opens on its tools: Sleep tab, Sleep others, Merge, and Session, each with a line saying what it does, and Undo after Sleep others, Sleep tab, and Merge.
  - Merge brings another window's tabs into this one, after its tabs, with pinned tabs pinned and groups together.
  - Sleep others says why, counted, when no tab could sleep.
  - The cards are on a Suggestions page; a row under the tools says how many there are and which is recommended.
  - Effort is always in view above the bottom bar, with Auto set apart and pills for how many tabs each level puts to sleep.
  - The bottom bar is Tools, Saved, Always on (was Protected), and Settings.
  - The menu's title row is gone; the icon in the top band's corner says whether it is working with Cool Head, and opens Settings.
- The top and bottom bars of the panel are glass now, like the rest of it, with a light wash of color (a little more in dark mode, so their small text stays easy to read over a bright desktop), so the whole panel reads as one piece.
- Appearance, in Cool Head's Settings and in Cool Head for Chrome's, is now the same pill as Effort: System, Light with a sun, and Dark with a moon, the chosen one in white on deep blue. System, the default, keeps a faint gray place of its own when Light or Dark is chosen, as Auto does in Effort.
  - In Effort, the chosen level is in the same deep blue, the dividers are easier to see, and Auto fills the pill's height.
- The panel puts what to do first. At the top, Do this first: the one click that helps most now, from the card that most needs it ("Sleep 14 Chrome tabs"), with what it does under it, and More fixes for the rest of that card. Under it, anything else to act on, one line each, saying what to do ("Restart your Mac") and what it's about, opening to its card. Everything working as expected, such as a build, test tools that crash while testing, or a warm Mac with nothing working hard, is folded into one line ("2 things are working as expected"), and copies of one program doing the same are one line in it.
  - The top row counts what there is to act on ("Running warm · 2 to act on"). With a tool open, the bar back to the cards names the action ("Do this first: Sleep 14 Chrome tabs") or your task ("To do: Restart your Mac"), and with nothing to act on there is no bar, where before it counted any recommendation, even one to let the Mac cool.
  - While the panel is open, nothing moves: a card you dealt with keeps its place until the panel closes, so what a press did stays in view.
- A Mac that is slow because programs queue for the chip now gets the card for its causes even when it isn't warm, with one option for each of the busiest groups.
  - Warm or cool, programs queued for the chip for a minute set the snowflake on fire, as a full memory does, and the top of the panel says everything on your Mac is slower. A short burst, such as a quick build, doesn't.
  - The card shows beside the fast-charging card too, and a card you chose to wait on while the Mac was busy comes back once programs queue.
- On a light menu bar, the menu bar icon is easier to see: each badge has a dark edge in its own color, the flame has a dark red edge, and the drops are a deeper blue. The dark menu bar is unchanged.
- Cool Head for Chrome: on a light toolbar, the icon is easier to see, as Cool Head's menu bar icon is: each badge has a dark edge in its own color, the flame has a dark red edge, and the drops are a deeper blue. A dark toolbar, and the Blue tile, are unchanged.
- On a light menu bar on a display without Retina, the menu bar icon's badges and flame have deeper edges, so they stay easy to see; on Retina displays, the drops and puddle have a thin clear gap around them, so they stand apart from the snowflake. Cool Head for Chrome's toolbar icon does the same: deeper edges at its small size, and the gap at its large size.
- Cards for work that goes on for as long as something uses it (kernel_task, macOS's sound service, DisplayLink Manager, and a local AI model) no longer say how long it "usually takes". Once it runs long, the card says it is still working after that time without a break, when it works, and what a stretch that long means: "It is still working hard after 1 hour without a break. It works only while apps play or record sound, so this long often means an app keeps sound running." Nerdy stuff says the usual time is "at a time". It says so only while it is busy and Cool Head has timed the stretch; without that timing (as in `coolhead why`) the card reads as usual.
  - A card for one of macOS's programs that is not busy now no longer says it is still busy and longer than usual; it shows its usual text.
- Cool Head does less work while the Mac is calm and the panel is closed. It reads a light sample every 10 seconds and takes the rest of a sample only when something could need a card, and the panel's contents leave its window 2 minutes after it closes, so the closed panel does no work, and it still opens quickly.
- Cool Head for Chrome: Save this window moved from the Saved tab to the last row on Tools, after Session, so it is where the other things you do to a window are. It does what it did: a small dialog for a few words, its tabs into a bookmark folder, then the window closes. Saved now lists what you saved, and Command-Shift-Y (Ctrl+Shift+Y) opens the same dialog over Tools.
- Cool Head for Chrome: when there are suggestions, the row that says how many and which is recommended is now above the tools, where it is seen first; with none, there is no row and the tools are where they were. A session's card stays under the tools.

### Fixed

- The Power page no longer grows when the week's energy use arrives. While macOS's power log is read, a faded box pulses where the three that used the most will be, at their size.
- Test my network keeps its height when you start a test, so the page no longer jumps. A box for advice is there from the start: it says any advice from the test will appear there, pulses gently while the test runs, then shows the advice, or good news when there is nothing to improve. A result that is fine apart from downloads too slow for 4K video now says so. When you test again, the last advice stays in place, faded and paused, until the new result replaces it. The warning that no server is set to look up website names now shows, from the moment the connection is read, and the DNS tile turns red; it never showed before.
- The top of the panel no longer contradicts itself on a warm Mac.
  - Chip temp turns yellow when the title says Running warm, and red when it says Running hot. The Hardware page's temperature tiles follow the same colors, and expect a battery to be warm while it charges.
  - When no single program has a card, the card about the heat now reads the same chip load as the Chip load dial. It says nothing works hard only while the dial says Light. From Medium up, it says many programs together keep the chip busy and names the two busiest, each with the programs it started.
  - When programs queue for the chip, with twice as many ready to run as it has cores, that card says everything on your Mac is slower, gives the numbers, and recommends seeing what's busy in Activity Monitor rather than waiting.
  - The card that says nothing works hard no longer counts as something adding to the heat, so the title no longer counts it as needing a look or as a job running.
  - The card about many programs together now offers one option for each of the busiest groups: run an app's tools cooler (its builds and tests, a shell's commands), quit an app you are not using, or sleep the tabs of the browser you are using. Tools run cooler show at the top of the panel with Speed up, and go back to full speed when Cool Head quits.
- The panel's switches have a clear edge when they're off, in light and dark, and the keyboard reaches them: with Keyboard navigation on in System Settings, Tab moves to a switch, a blue ring shows it, and Space turns it on or off. VoiceOver calls each one a switch and says whether it's on or off.
- Test my network gives advice for whatever its result names, even when the network is otherwise fine: a Wi-Fi signal that isn't strong gets "Get a stronger Wi-Fi signal", downloads too slow for 4K video get "Compare with what you pay for", and uploads too slow for a video call get a new guide, "Check what's uploading". "Compare with what you pay for" shows only when downloads are slow. After a test that couldn't finish, the responsiveness line says it wasn't measured. A double click on Start test, Stop, or Test again presses only the first button. While Test again runs, the last advice stays readable, with only the box behind it pulsing. With no server to look up website names, the DNS tile shows a warning sign, and the red words are easier to read. Stop also ends the check of where websites see you. With VoiceOver, the result is announced when it arrives, the paused advice and the DNS tile read as one item each, and the signal tile can be pressed; with Reduce motion, the measuring dashes and signal bars stay still.
- Clicking the menu bar icon while the panel is open closes the panel, so you can take a quick look and put it away; before, the panel flickered and stayed open.
- Cool Head for Chrome: Save this window shows that it is saving. Once you press Save and close, a bar and the number of tabs take the button's place, then a tick once the folder is saved, a moment before the window closes, and pressing again no longer saves the window twice. Until then, the line under the field reads "Will be saved as", not "Saved as".
- On macOS 27, an empty Cool Head Settings window no longer opens when Cool Head starts, and Command-comma opens the Settings page in the panel.
- A reminder under Managed by Cool Head that it's time to resume syncing is easier to read: on the frost, with Whimsy on, it's in a deeper orange, and on the plain card, with Whimsy off, its words are in the panel's usual ink beside an orange icon.
- The last line under Managed by Cool Head is easier to read in dark mode with Whimsy on: the frosted frame has a little more room at its foot, and the frost's bottom corners grow shorter ferns, so the words no longer sit over the frost.
- The menu bar icon's previews on the Settings page change with Appearance at once; before, they showed the look from before the switch.
- The privacy and security notes say exactly what Cool Head and Cool Head for Chrome read, keep, and send: every setting Cool Head saves, the file it writes for Cool Head for Chrome, Test my network's request to Cloudflare, the request to Ollama on your Mac, and, for the extension, what Chrome loads when it opens or moves a tab, what it keeps until Chrome quits, and everything the link with Cool Head carries.
- VoiceOver now says what each menu bar icon style looks like at each level in Settings, such as "All good: a green circle", and Cool Head for Chrome's toolbar icon choices do the same for screen readers, so the styles can be compared without seeing them.
- In Cool Head for Chrome, moving the pointer along the Effort bar no longer flashes the chosen level's line between two others, and the bar no longer jumps when the line under it wraps to two rows.
- A CPU limit or Run it cooler set from a card, a rule switched to This once, and a rule at full speed for now last through an update of Cool Head and through Restart Cool Head: each comes back on the same app or job if it is still running, and still ends when it quits, so Restart's card no longer says those limits end. Quitting Cool Head still ends them, and now also sets what they slowed back to full speed, rather than leaving it running cooler with no line to undo it.
- When Cool Head crashes or is force quit, the next time it opens it sets back to full speed what it had slowed from a card or with This once, rather than leaving it running cooler with no line in the panel to undo it. What an Always cooler rule slowed comes back with its line, unless the rule no longer slows it: its app is in front, or it is now on the list Cool Head leaves alone; then it too is set back. The same holds for a rule's processes after a plain Quit.
- Cool Head for Chrome: Save this window handles the moment before the window closes better. An http page that moves to https just then is saved once rather than twice, a window still closes if Chrome pauses the extension in that moment (or stays open if you may have gone on using it), and if the window has to stay open the popup says why even when that news arrives early.
- Two different apps with the same name are no longer counted as one when they crash. Each is counted on its own, so 3 crashes of each is not a loop, and when both crash in a loop, each card's title names the app's bundle ID: "Docker (com.docker.docker) crashed 5 times starting at 11:03pm, the latest at 11:43pm." An app that crashes alone keeps its plain name.
- Nerdy stuff on the WindowServer and Docker virtual machine cards no longer says they are usually busy for "under 1000 hours". It says there is no set time, and what that means: Cool Head never calls Docker's virtual machine longer than usual, and calls WindowServer probably stuck after a day without a break, and stuck if a restart does not clear it, as it does any part of macOS. Neither card turns "longer than usual" after weeks of running.
- A part of macOS is no longer called stuck after a break: quiet for over an hour, or your Mac asleep that long, starts its count again.
- "Still busy after …" no longer counts the time your Mac was asleep.
- A job is no longer called stuck because your Mac was asleep: only time awake counts since its last progress, and after more than an hour asleep the count starts again.
- A job's own finish time moves later by the time your Mac was asleep.
- A job is no longer called stuck because it was paused, by Cool Head until you connected the charger or by anything else: paused time does not count since its last progress, after a pause of over an hour the count starts again, and its own finish time moves later by the pause.
- A job Cool Head holds to a CPU limit is no longer called stuck for being slow; the count starts when the limit lifts.
- Speeding up an app's tools now also speeds up a program one of them was just starting. Before, such a program could stay slow until it ended.
- Back to full speed, removing a rule, and quitting Cool Head now speed up the programs a slowed process started while it was slow, too; before, they stayed slow until they ended.
- Removing a rule, or quitting Cool Head, while its app is in front now also speeds up what the app started while it was slowed; before, those stayed slow until they ended. Speed up on an app's tools no longer touches what a program with its own slowing started.
- After a crash or a quit and reopen, Cool Head now also remembers programs that started under something it slowed, and programs a rule slowed that were speeded up while their app was in front, so what they started is set back to full speed too, even when the program that started them has ended. Before, those stayed slow until they ended.
- Back to full speed no longer sets back a program that started before you slowed the one above it. Such a program cannot have been slowed by Cool Head (something else, such as a command run by hand, slowed it), so it is left as it was. Before, it was set back along with everything else under the program.
- Back to full speed now also leaves a program that started before an Always cooler rule slowed the one above it, as it already did for ones you slowed with Run it cooler. Such a program was slowed by something else, so Cool Head leaves it as it was. What started while the rule had the program slowed is still set back, including when its app came to the front and went again in between.
- In Cool Head for Chrome, Merge's choice of windows opens directly under the Merge row and in view, and the popup no longer changes width as it opens and closes.
- Cool Head never offers to stop, slow, or limit security software, VPN software, macOS's own services, or programs that are not yours, and no rule or limit can hold one. Before, Always cooler's + button accepted security and VPN apps, the CPU limit and the rules could hold a program that should never be held, and a quit option could be offered for security software.
- On the light panel, the words and symbols for a reading's level are easier to read on the This Mac, Power, and Network pages: a deeper green and red, and the fair level in dark on yellow. Dark mode keeps its colors.
- Cool Head for Chrome's menu shows which tool the keyboard is on: the ring around a row of the tools list was cut off by the list's rounded edge, and is now drawn inside the row, in light, dark, and high-contrast colors.
  - In the Save this window dialog, a screen reader reads "Will be saved as" when you reach the name field, not at every key you type.
  - The bar shown while a window is saving now has a name ("Saving 12 tabs…") for a screen reader.

## [0.22.0] - 2026-11-30

### Added

- Cool Head for Chrome: Saved windows. Save a window you're done with for now into a bookmark folder named with a few words, how many tabs, and the date, and close it; reopen it later with every tab asleep, which removes the folder, or open it with Chrome's own Open all. Command-Shift-Y (Ctrl+Shift+Y) saves the window you're in: it opens the save dialog, ready for its words.
- Cool Head for Chrome: a sleeping tab shows "zzZ" before its title, so you can see which tabs are asleep; it goes away when the tab wakes. The letters are plain text, so Chrome draws them in your theme's own text color, light, dark, or colored. It needs the extension's access to sites, the same access that keeps tabs with unsent typing or a call awake.
- Verbose mode, in Settings under Look, for anyone who wants the figures first. With it on, each card shows its key readings from Nerdy stuff in place of its explanation: the figures it rests on, the top three of its list, what it is, and the rule behind the card. Busy cards say how hard in the headline too ("still using about 1.5 cores after 1 hour"). Sources, Terminal checks, and the log stay in Nerdy stuff, and the line defining memory and storage is hidden.
- Nerdy stuff says where a busy or stuck program comes from and how often it showed up this week: under What it is, an app's version, who signed it (Apple, the Mac App Store, a developer's name and Team ID, or not signed), and the launch item that starts it; under What Cool Head saw, how many cards like it showed in the last 7 days. Copying a card also copies what was installed or updated on the Mac in the last 7 days. The card record keeps each card as a scrambled ID, never a program's name, and forgets it after 7 days (SECURITY.md).
- Cool Head for Chrome lists tabs whose page loaded 2 days ago or more, with one button to reload them, since a page open for days often uses much more memory than a fresh one; never the tab in front of any window, a session's, or one with a call, screen sharing, sound, or unsent typing, and only while the tab is still on the site its page started on. It also says when Gmail's Chat is loaded in a Gmail tab, about 300 MB even if you never open it, with a button that opens Gmail's settings at Chat and Meet in that tab, for its account and without reloading it (a tab with a call or unsent typing is left alone); I use Chat hides that for good, and without access to all sites the card goes once the button has been used, since only Gmail knows whether Chat was turned off. Cool Head's Chrome memory card offers both too, by the extension's own counts, and only in a profile whose count says there is something to do.
- Cool Head's Chrome memory card offers Close duplicate tabs only while a copy is awake, since closing a sleeping copy frees nothing (with an extension from before 1.4.0, while there are copies), with how many; it is now tagged Helps, as the extension tags it, where it was tagged Fixes the cause, so it comes after the options that fix the cause. Its Nerdy stuff shows what the extension reports: tabs asleep, protected and why, a session, duplicates, and extensions paused.
- Cool Head for Chrome keeps an activity log of what it did, for 30 days in Chrome on this computer, opened from Settings: tabs it slept and why, tabs that woke or that Chrome or another extension unloaded, and what Cool Head asked. Sites appear by name only. Text in the popup no longer leaves one word alone on a line's end.
- Appearance, in Settings under Look: System, Light, or Dark, for the panel. System follows your Mac, as before; the right-click menu and the windows Cool Head opens, such as About, always do. Set against your Mac, Light on a Mac in Dark mode for one, the panel is solid rather than glass, so it is not tinted by the desktop behind it. Cool Head for Chrome has the same choice in its Settings, where System follows Chrome.
- Settings has the switch for Cool Head for Chrome's Auto that the extension points to, and says what the extension does at the Effort level it is set to.

### Changed

- Cool Head for Chrome: each tool (Effort, Protected, Saved windows, Settings, and Moving from a tab suspender) has a back arrow beside its title in place of the X, since it goes back a level; an X now only cancels a task, as in Start a session and the new save dialog.
- Limit it now has fixed levels: Barely running is a fifth of one core, Slow and steady half of one (50% in Activity Monitor), and Easy pace, in place of Half speed, one whole core (100%), so a limit holds the same amount from every launch. A rule kept at Half speed becomes Easy pace. On Managed by Cool Head, Just this once | Every time has a row of its own, so a line's words are never cut short; every word reads clearly over the frost; and the slider's chosen level is highlighted under it.
- The gauges at the top of the panel are now three dials, like a car's temperature gauge, with a word under each: Chip load (Light, Medium, or Heavy, over about the last 30 seconds), Memory (OK, Tight, or Full), and the temperature of whichever part is nearest its limit, labeled Chip temp, Battery temp, or Drive temp. Memory no longer shows a percentage that could read "51%" while memory was tight, and the labels are larger, with no headings over them.
- Cool Head for Chrome: the tab in front of a minimized window now sleeps by the same rules as any tab you've left, counting from when you minimized the window, and loads again when you bring the window back. A window that's only behind another keeps its tab in front awake, since it may be on screen.
- With Cool Head for Chrome, the memory card's sleep option now says how many tabs it will sleep in its title ("Sleep 12 tabs you are not looking at"), by the extension's own count, and afterwards how much less memory Chrome uses, measured ("Chrome: 5.1 GB → 3.1 GB (2.0 GB less)"), in place of "Frees about 4.0 GB", which counted protected tabs and memory macOS had already squeezed or moved to the disk. The count is said once, in the title, so the card's explanation no longer repeats it. With the extension in more than one Chrome profile, the count is all of them together. When none can sleep, the option says so and is not recommended. The count needs the extension's next version; until then the title gives no figure.
- On a card, an open group of options (One click or Do it yourself) is now one box, with the group's name as its top line and its options inside it, so the options read as part of the group rather than as a second box under it. Folded, the group is the same box with just that line and how many options it holds; open, it no longer says how many, since none are hidden. The arrow that opens a group is lighter than an option's arrow, which acts. The Network page's extra options look the same.
- Every card now follows one template, in simple English that's easier to read if English is not your first language. The headline says what it's about, how it's doing, and what Cool Head thinks, from a short fixed list ("A Google Chrome tab is still working hard after 1 hour. This is more than usual.", "Model made its last progress at 1:39pm. It is probably stuck."); how hard something works, in cores, is in Nerdy stuff. A memory card says what's using it rather than that the Mac is low ("Apps and programs are using almost all of your Mac's memory. Google Chrome uses the most, 5.1 GB."). Each option says what it does, then what you lose, then whether you can undo it ("This slows it, so it makes less heat. You can undo this."), and explanations are 3 sentences at most. Cards no longer use contractions, idioms, or "we", and use one word for each idea; Look it up is now Search the web, and Share this case is now Send this case. When a card mentions memory or storage, one line under the cards says what each is ("Memory is where apps and programs work. Storage is where your files are kept.").
- The memory card says each figure once. Quit for the app using the most no longer repeats the size the headline gives, and an option that frees something says how much in its title ("Quit Slack instead to free 1.1 GB", "Unload llama3.2:3b to free 3.2 GB", "Delete Xcode's build data to free 14 GB of storage"), unless the headline already says it. An app that's probably leaking says what it grew from and to ("Pages grew from 1.1 GB to 8.5 GB in the last 3 hours. It probably leaks memory."), and its option says about how much restarting it gives back.
- Every option on a card has a small tag for what it does about the problem: Fixes the cause, Helps, Helps later, or Tells you more, beside Caution where an option is risky. The tags sit top right where they fit beside the option's name, otherwise on their own line under it.
- The recommended option no longer has a Recommended label. It's the blue one, first inside its group (One click or Do it yourself), and a line under it says why: "Cool Head recommends this because it helps in one click.", or just "Cool Head recommends this." where there's no reason to give beyond the card's own. The Network page's options are grouped the same way.
- An option Cool Head does in one click that helps is now recommended over one that only tells you more, as it already was over a task, except one that closes an app whose card cannot tell what it's doing (Blender may be rendering, so Search the web stays the recommendation there).
- DisplayLink Manager running long: Restart DisplayLink Manager is now one click, Cool Head quitting it and opening it again, so its screens come back by themselves.
- After an option works, it says what was done, and a few seconds later it goes, since it cannot be done again, and the next option is recommended. The rest of the options stay, instead of all giving way to the note.
- Each option's name and icon share one line, so its words run the tile's full width.
- The other options Cool Head can do in one click are a pale blue instead of gray, so none looks switched off; the recommended one stays deep blue.
- The Caution tag is white on red, the same red in light and dark, where red words on a pale tag were hard to read.
- Where a card offers to restart an app and to quit it, Quit now says when it's the one to use: "Use this only if you are no longer using it."
- Cool Head for Chrome: one button on the home screen is deep blue at a time, the recommended one, with a line under it saying why ("Cool Head for Chrome recommends this because it is the only option that helps."). The other cards' main buttons are a pale blue of the same size, so none looks switched off. Close duplicates is recommended when a copy is loaded, since it frees memory now; Allow and choose otherwise; Start a session when neither does.
- Cool Head for Chrome: the duplicates and extensions cards say what their button does about the problem, as Cool Head's options do: Helps, and Helps later.
- Cool Head for Chrome: after Close duplicates, what closed shows for a few seconds, then the card goes and the next one turns blue, with no Done to press. If Chrome closes none, the card stays, with a line saying so and its button to try again, and Cool Head's card says it did not work; if it closes only some, it says how many it did not.
- Cool Head for Chrome: Close duplicates now checks which copies Chrome actually closed, instead of counting every copy it asked to close.
- Cool Head for Chrome: "Turn off extensions you do not need" is written without a contraction, as Cool Head's cards are.
- Every card's Nerdy stuff now follows the same five parts: What Cool Head saw, Why this verdict, Why this option, What it is, and What Cool Head did. Each figure says where it came from in macOS, by its technical name, and when it was read, and many come with a Terminal command to check it yourself.
- Lists in Nerdy stuff show the first five, then one line for the rest: other busy programs, the biggest users of memory, the energy week (copying still copies every row), and what woke the Mac.
- Copying Nerdy stuff puts your Mac first: model, cores, macOS, memory, uptime, startup disk, and heat, for a forum post or an issue.
- Sentences a card moves out of its explanation now show in Nerdy stuff on every card; before, only the memory card showed them.
- Cool Head's own log lines, and a few lines on cards, Nerdy stuff, and the Cleaner, say "more than" instead of "over" before an amount, and avoid contractions.
- Cool Head for Chrome shows its version on its own line at the top of About in Settings, so it's easy to find.
- Cool Head for Chrome spells out "cannot", "do not", and other negatives, which many readers misread when shortened, in the extension, its setup page, and its store listing.
- Cool Head's words follow GOV.UK's rule on contractions, in the panel, Settings, Nerdy stuff, and the `coolhead` tool: "it's" and "you're" stay, but negative ones such as "can't", "don't", and "isn't" are spelled out, since they are easy to misread as the opposite.
- Send this case now has its own tag, Improves Cool Head, in place of Tells you more, since sending a case does not help the card in front of you; it helps Cool Head's makers improve it. Its line now ends "so they can make Cool Head better for you and others."
- Cool Head for Chrome's popup opens from Cool Head, or from the Save this window shortcut, even when the Chrome window in front cannot show it (an app's own window, or Chrome behind another app): it brings the last Chrome window you used forward and opens there, where it used to report "Could not find an active browser window" as an error.
- Cool Head's buttons in the panel, on its pages (Cleaner, Settings, Network, Power, and This Mac), on cards, and on the welcome, are easier to read, in the same colors as the cards' options, in light and dark; Test my network's Start test was white on a light blue in dark.
- Settings is in two tabs, General and Look, so it fits in the panel without scrolling; it opens on the tab you last used.
- The crash card counts an app's helpers with it, so Google Chrome and its helpers are one card, not one each, and its explanation says so ("The count includes the programs Google Chrome runs as parts of it."). A run whose crashes fall in one minute gives that time once ("at 7:20pm").
- A run of crashes that stopped over an hour ago is shown calm, saying when it ran ("from 12:43am to 2:17am, then stopped"); it needs nothing, and the card warns you if the crashes start again.
- Test tools, Google Chrome for Testing and Cool Head's own coolhead-test- tools, are shown in one calm card, "which is expected while testing", never as an app that keeps crashing.

### Fixed

- Cool Head for Chrome: the shortcut that sleeps the tab you're on now shows the next awake tab to its right, so pressing it again and again sleeps one tab after another; it used to go back to the tab you used before, which bounced between two tabs.
- With a tool or Settings open and the gauges on, the panel no longer shifts to the left. The way back to the cards is now a full-width bar set in under the top row, in yellow or red, saying what the cards hold; it shows only while they need a look.
- Right after launch or an update, Cool Head no longer says all is calm before it has measured anything: for about its first 10 seconds, or up to a minute when programs were already busy, it shows "Scanning your Mac…" over a small drawing of a stone skipping across water, and the menu bar icon's badge is a turning dashed ring (a faint snowflake in the melting style); what it can tell at once, such as tight memory, shows straight away. When macOS says memory is tight, the memory card now always needs a look; it was shown as calm when Chrome was using the most but nothing was being moved to disk, or when you trusted the app using the most, and Macs slowed badly in both cases. This Mac now says how often memory was tight this week, rather than that it had not slowed your Mac.
- Dragging a Limit it slider applies only where you let go, so a drag from Slow and steady to Full speed no longer passes through Cooler and loses an Every time rule's level. A rule's limit also holds its amount each time it slows the app, where before it held the app to about a tenth of a core until it was first in front.
- A warm or hot battery or drive now turns the top of the panel and the menu bar icon yellow or red, and the title says so ("Battery hot"), even when its card has been set aside; before, a hot battery could sit under "All calm". A card set aside while yellow comes back as soon as it turns red, and a hot battery's card cannot be set aside, since heat is a safety matter.
- Closing Nerdy stuff or a card no longer flashes a scroll bar that rewrapped the cards' text, with scroll bars set to always show; and Nerdy stuff is easier to click, with a click just off it no longer closing the card.
- Cool Head no longer stops when a card's Nerdy stuff is opened or closed; the panel's window now takes its size only from what it shows.
- The panel's thin edge changes with the Mac between light and dark; it kept the color it had when Cool Head started.
- Cool Head for Chrome no longer puts tabs to sleep or reloads them while Chrome is offline with Do not sleep tabs while you're offline on, whether Cool Head, the popup, or a keyboard shortcut asks, and says when tabs sleep in the same words as Cool Head.
- Cool Head's Chrome options match what Cool Head for Chrome does: Fold tab groups not used today in place of Hide tab groups, offered only when a group would fold; Choose which Chrome extensions pause in place of Turn off extensions, opened once rather than in every profile; Turn off Chat in Gmail says how to tell the extension you use Chat; and Sleep tabs promises unsent typing stays awake only when the extension can see it.
- Cool Head for Chrome recognizes twelve widely used password managers by their store ID as well as their name, so one starts kept on even if its name changes. A request from Cool Head to pause extensions turns nothing off unless Pause extensions is on and memory is short, and extensions paused for memory come back on once it clears. An extension you move to Always on while it is paused comes back on at once.

## [0.21.0] - 2026-11-23

### Added

- Cool Head for Chrome recommends letting it turn off extensions you don't need, on its home screen and its welcome page, saying up front that password managers, banking, security, VPN, and work sign-in tools stay on. Banking and payments, work sign-in, and accessibility extensions now stay on by default too, and one that runs on every site you open is flagged and listed first, since it adds memory to every tab.
- In Cool Head for Chrome's Protected list, clicking a tab's title brings that tab to the front, in its own window, so it can be checked before keeping, sleeping, or closing it.
- Back to sleep after a quick look, in Cool Head for Chrome's Settings and on by default: a sleeping tab you open and leave within 10 seconds sleeps again at once and doesn't count as one you use.
- Limit it: when something is still using a core or more three minutes after Run it cooler, its card offers a slider from Barely running, Slow and steady, and Half speed to Cooler and Full speed. It takes effect at once. An app runs at full speed while you're using it, playing sound, recording, or downloading. Never offered for virtual machines, extensions Finder waits on, or call apps.

### Changed

- Pause until you plug in waits while a job is playing sound or downloading, so its sound doesn't cut out and its download doesn't stall. The card says why in place of the option ("Not paused while it's playing sound." or "Not paused while it's downloading."), and the option comes back once it stops. Downloading means at least 100 KB a second coming in for 10 seconds.
- In Protected, Keep is now Keep awake, and the list says it keeps a tab awake after its reason (a call, sound, typing) ends.
- Closing duplicate tabs lists each page and how many extra copies would close, each title showing a copy first, and afterwards lists what closed until Done.
- Start a session in Cool Head for Chrome says what it's for and how it works: tick the tabs a task needs, the others sleep until you end it, and ending can save them as a group.
- Set up for Cool Head for Chrome, in Settings and on Chrome's memory card, opens the extension's page in the Chrome Web Store, in Chrome, where Add to Chrome installs it, instead of the instructions for adding it by hand. The README links to the store page too.
- Cool Head for Chrome's toolbar icon is the melting snowflake with a status badge, like Cool Head's menu bar icon: a green circle when memory is fine, a yellow triangle when it's tight, a red octagon when it's very tight, and no badge without a reading from Cool Head. The count of sleeping tabs moved to the icon's tooltip.
- Its Settings offer the same two styles as Cool Head's: Status badge (shapes and colors), or Melting snowflake, which needs no color: a whole snowflake when memory is fine, drooping and dripping when it's tight, and on fire when it's very tight.
- Cool Head for Chrome's page after installing is a welcome: how to use it (pin it, click its icon, choose an Effort, and Auto with Cool Head), then the one choice about protecting unsent typing and calls, so it no longer opens on a question that could read as a warning.
- After Protect them on Cool Head for Chrome's setup page, the buttons wait while Chrome asks, and then a box with a check says it's protected (or that Chrome didn't allow it).
- A job's card says what it's doing when its log says so, such as "Archiver is backing up: 95% done.", or how far through it is ("96% through 26,512 passages"), and says plainly when the log doesn't name what it's doing.
- In Managed by Cool Head, anything slowed has the same slider and a This once | Every time switch, in place of Speed up, Speed up for now, and Stop every time. Full speed on an Every time line lasts until the app quits, and the rule stays, so it's one move back.

### Fixed

- Moving tabs from a tab suspender no longer counts a tab as moved when its address downloads a file instead of opening a page. That tab moves to a page of Cool Head for Chrome's own, with its title, its address, and Download it again, so nothing is left needing the suspender and removing it is offered.
- While Cool Head for Chrome is moving tabs from a tab suspender, its Settings show how far along it is instead of the button to move them, so a second move can't be started.

## [0.20.0] - 2026-11-22

### Added

- Run it cooler can now be every time: after it works, a card offers Every time, so an app is slowed whenever you aren't using it and is back to full speed the moment you switch to it, and a job or script is slowed whenever it runs. Rules are listed under Always cooler in Trusted, and Managed by Cool Head shows what they're slowing under Every time, with Speed up for now and Stop every time.
- Cool Head for Chrome can take over tabs a tab suspender holds: each opens once and goes straight to sleep, one at a time, so the suspender can then be removed without losing them. It's offered when first found, with Do it later, and stays in Settings.
- Cool Head for Chrome doesn't sleep tabs on its own while you're offline, since a sleeping tab can't reload until you're back; it's a setting, on by default, and a card says so when you're offline and memory is low.
- Cool Head for Chrome can keep every tab from a site awake, from Protected or the right-click menu, and Protected lists those sites with Remove.
- Cool Head for Chrome has keyboard shortcuts that put tabs to sleep: Command-Shift-S on a Mac and Ctrl+Shift+S elsewhere for the tab you're on, which gives way to the one you used before it, and one with no key until you choose it for the other tabs in the window. Settings shows the keys and opens Chrome's shortcuts page to change or remove them.

### Changed

- The open tool along the bottom is white on Cool Head's deep blue, easier to read than blue on pale blue; the top and bottom bars have a denser frost, so their text stays readable over a bright desktop; and a network test's rainbow shows while the Network tool is open too.
- Cool Head for Chrome's menu has a bottom bar like Cool Head's, with Effort, Protected, and Settings, each opening in the middle with a pill back home. Protected holds tabs, sites, and extensions together, extensions pause rather than rest, typing and calls is a switch in Settings, and the text throughout is shorter.
- A click anywhere on Nerdy stuff copies the details, and its terminal no longer shows a blinking cursor, since nothing can be typed there.

### Fixed

- Cool Head for Chrome's menu stays where you scrolled it. It jumped back to the top whenever a tab changed while it was open.
- With Cool Head for Chrome linked, the memory card offers Sleep Chrome tabs you aren't looking at whenever Chrome is among the apps using the most memory, not only when it uses the most. It comes before Restart and Quit, since it closes nothing.
- Cool Head for Chrome no longer pauses an extension that has tabs open on its own pages, such as tabs another extension has suspended, since Chrome would close those tabs.

## [0.19.0] - 2026-11-22

### Changed

- A card's Explore fixes and Show less are in Cool Head blue, like every link, rather than orange, which means "watch out". While a network test runs, the dashes around the Network tool's globe are a small neon rainbow.

### Fixed

- With scroll bars that take room, the panel no longer stays wider than its content after a long section closes, which showed the panel's edge at the sides.

## [0.18.0] - 2026-11-21

### Changed

- The recommended option is easier to read: a deeper blue with full-strength white text, in light and dark (7.4:1, up from 4.0:1 for its description line), and it no longer fades when you point at it.
- Cool Head for Chrome installed from the Chrome Web Store links with Cool Head, as well as a copy added by hand. If you already set it up, Cool Head updates the link for you when it opens.

## [0.17.0] - 2026-11-21

### Added

- Cool Head links with Cool Head for Chrome when both are installed: Settings and the welcome card offer Set up, which lets Chrome start Cool Head's helper and opens how to add the extension. Linked, Chrome's memory card can sleep tabs you aren't looking at, close duplicate tabs, hide unused tab groups, and open the extension's list of extensions, each in one click, and the extension's Auto level follows Cool Head's reading of memory. Each works alone too.
- Cool Head for Chrome, a companion extension in `Extension/chrome/`, loaded by hand for now: it puts tabs you aren't using to sleep so Chrome holds less memory; lists the tabs held in memory and why (a call, sound, unsent typing, pinned, or kept by you), with Keep, Sleep, or Close for each; starts a session that keeps only the tabs a task needs; closes duplicate tabs; and can rest extensions you choose. It works on its own, and with Cool Head it sleeps tabs only when memory is short.
- Cool Head for Chrome's link: a small helper inside the app, `coolhead-chrome-host`, that Chrome can start to pass messages between the Cool Head for Chrome extension and Cool Head on this Mac, adding nothing and using no network. Nothing sets it up in Chrome yet.

### Changed

- A new app icon: the menu bar's melting snowflake in white on Cool Head blue, in place of the smiling face. The Status badge menu bar icon now shows one melting snowflake, the same at every level, with the badge (green circle, yellow triangle, or red octagon) as the only change.

## [0.16.0] - 2026-11-21

### Added

- When Chrome uses a lot of memory, its card says how much is in tabs you aren't looking at (Chrome marks them itself, so no permission is needed) and how much in its extensions, which unloading tabs never reaches, with where to see each extension's memory. It offers to hide tab groups you aren't using, which Chrome keeps to open again. When Chrome's own program has grown past 2 GB, restarting Chrome is recommended, since only a restart gives that memory back; when Chrome has been open for days, the card says so.
- Cool Head now keeps when memory was tight on this Mac, for 30 days and on this Mac only, to tell whether memory is what slows it. The This Mac page says how often this week ("Memory slowed your Mac 3 times this week, about 40 minutes in all"), and Chrome's memory card says so from the second time. When Chrome uses the most memory but your Mac isn't moving memory to its disk, a calm card says your Mac is keeping up, instead of asking you to close tabs.
- When memory keeps slowing your Mac with Chrome using the most (twice this week, or on a Mac with 8 GB of memory or less), Chrome's memory card offers Set Memory Saver to Maximum. It restarts Chrome, keeping your tabs, and sets Memory Saver as your own setting, with no "managed by your organization": tabs you haven't looked at for 2 hours unload, and reload when you click them. Change it any time in Chrome's Performance settings.

### Changed

- Cool Head now has a color of its own, Cool Head blue, the same on every Mac, in place of your Mac's accent color. The recommended option, switches, and links read clearly in light and dark (white text on the blue measures 5.3:1), and the blue keeps "do this" apart from the yellow, orange, and red that say "watch out".

### Fixed

- Limit Chrome is gone, and Cool Head removes the settings it wrote for it. Chrome only applies that memory limit on a Mac an organization manages, so it never unloaded a tab, while Chrome said it was "managed by your organization". That notice goes within 15 minutes, or when Chrome is reopened.

## [0.15.0] - 2026-11-21

### Changed

- The dashes around the Network globe also show while Network is open, gray around an orange globe.
- Battery is now Power. A Mac with no battery shows a plug and gets the page too, with the week's energy use. The energy list shows the three that used the most without a click, "Show everything that used 5% or more this week" for the rest, and every one with its share in Nerdy stuff.
- Hardware is now This Mac. Its page shows your Mac's model and serial number, with a copy button, and how much of the startup disk is free, with a button to macOS's Storage settings and, when space is low, one to the Cleaner. The lines under the temperatures are gone: the ring at the top already says whose temperature it shows.
- The tools along the bottom are now in the order This Mac, Power, Network, and Cleaner: the three that show how your Mac is, then the one that changes things.
- With a tool open, a pill in the top row says what the cards hold, such as "2 fixes recommended", and goes back to them. The top row's sentence gives the cause without pointing at the cards ("The cards below need a look" is gone), and the tools bar along the bottom takes the same green, yellow, or red tint as the top row.

## [0.14.1] - 2026-11-19

### Changed

- Trusted moves to the right of the tools bar, between Report a problem and Settings, since it's Cool Head's own list rather than a tool for the Mac. Hardware's icon is now your Mac, drawn as a laptop or a desktop, and Cleaner's is an open hard disk with sparkles. While a network test runs out of sight, its dashes are orange and travel the other way, and the globe keeps its usual color. A poor network result is now red rather than orange.

## [0.14.0] - 2026-11-19

### Changed

- The Battery tool's icon is a battery a quarter full with a lightning bolt, so it reads as battery and power.
- Battery Saver is no longer a switch on the Battery page: on battery, a really hungry job always gets its card offering to pause it until you plug in. A job you mean to run on battery can be trusted from its card. If you had switched Battery Saver off, those cards show again.
- Report a problem asks what happened in a few words, up to 60 characters with a count in the corner, and uses them as the issue's title, so each report has its own. A report about something Cool Head is managing asks what went wrong with it instead, such as "Caused an app to crash or quit" or "Didn't help", and titles the issue with both: "Chrome's memory limit caused an app to crash or quit".
- Trends is gone from the tools. What used the most energy this week is on the Battery page, folded to one line until you open it. Why the Mac woke from sleep almost never led to anything to do, so it's no longer shown; when wakes cost battery overnight, the sleep card says so and what to do. `coolhead history` still prints both.
- The gauges at the top of the panel are off to start, for less to read: turn on Show usage and temperature in Settings to see how busy the chip and memory are and how hot the Mac is. The snowflake and its words still say how the Mac is running.
- A network test you start carries on when you open another tool or close the panel, and its results wait in Test my network. While it runs out of sight, dashes circle the Network globe; when it's done, the globe shows the result's mark (a green check when it's good) until you look. Only Stop, or quitting Cool Head, ends a test.
- Settings has a short line under more of its choices: when automatic update checks happen (when Cool Head opens, then once a day), and which menu bar icon is color-blind friendly.

## [0.13.0] - 2026-11-19

### Added

- Test my network keeps its results for 30 minutes after you close it or the panel, with the time and date of the test, so you can read them out on a call to your internet provider.

### Changed

- About says what Cool Head is in the same words as the README: "Is your Mac running hot or slow? Cool Head says why in one sentence, with options to act in one click, plus tools to test your network, check your battery and hardware, and clear space." Its license line now says GNU AGPL v3.0 only, as the license does.
- Managed by Cool Head is open whenever nothing else is: each time the panel opens, and when a tool or Settings closes. It folds while a card or tool is open.
- Learn more and Show less are centered on the card, and Show less is in the same color as Learn more, below a line that sets it apart from Nerdy stuff.
- Nerdy stuff opens as a small terminal, green on black, with its copy button in the title bar; folded, it has no copy button.
- Settings says "Cool Head version" before the number, and the day that version was released.
- Every tool closes with the same ✕ at the top right, Trends included, and with a tool open, clicking the top of the panel goes back to the cards.
- The gauges at the top are grouped under Usage and Temperature, each with its part's icon. The temperature ring shows the chip, or the battery or drive when one is nearer its own limit, named under the ring.
- A battery or drive warmer than its own limit gets a card that needs a look, so the status, the panel's color, and the menu bar icon agree with the temperature ring. A battery too warm to charge says so on that card.

### Fixed

- Quitting DisplayLink Manager is no longer marked Caution: its screens only go dark until it's running again. Quitting Docker still is, because its containers stop.
- The battery-lost-while-asleep card no longer counts a day of use as sleep: opening the lid now ends a sleep, as it should. Its sentence also says what macOS's own wakes are for.
- Options that open a page of System Settings, such as Open Battery settings, open it directly, instead of asking you to paste an address System Settings has no place for.
- Hardware's chip temperature is the same reading as the temperature ring at the top, taken every 3 seconds, and says so. It had shown a reading up to 10 minutes old.
- The switches in Settings show their color when on, whichever app is in front, like the panel's other switches.

## [0.12.0] - 2026-11-19

### Changed

- Cleaner's check for identical copies works on any folder you choose, with Downloads chosen to start, and the folders inside it, and also finds Finder's duplicates, such as Report copy.pdf beside Report.pdf. It skips hidden folders and the inside of apps, and stops after 100,000 files.
- The section at the top of the panel for what Cool Head is slowing, limiting, pausing, or has turned off is now called Managed by Cool Head, in place of On hold, which could read as turned off. Open, each line now shows what it is and since when, without a click.
- Opening a tool folds Managed by Cool Head, and opening Managed by Cool Head closes the tool, the way opening one tool closes another, so one thing is open at a time.
- What you type in Report a problem is kept if the panel closes or you open a tool, until you send it or press Cancel. It's kept in memory only, so quitting Cool Head drops it.
- In Trends, what each app's share of the energy means now shows under it, without a click.
- Trends' Why it woke from sleep now shows every wake as one bar split by reason, then a row for each reason with its color, a symbol, a short name, the count, and its share, and what it means under it.

### Fixed

- About now opens in front of the panel; in 0.11.0 it still opened behind it. Choosing a folder to check for identical copies no longer closes the panel.

## [0.11.0] - 2026-11-18

### Changed

- One thing opens at a time in the panel: a card, or On hold, which now folds to one frosted line with its count. An open card shows its recommended option, with One click and Do it yourself each folded to a line saying how many more options there are. Trends shows one section at a time.
- The panel is a little wider, and tall enough for all of Test my network.
- Cleaner: the check for identical copies in Downloads is now part of Quick clean, since the original always stays. A copy is a second download, such as Report (1).pdf beside Report.pdf, whose bytes match the original's in full.
- Cleaner's icon is macOS's bubbles and sparkles, in place of a drawn broom that was hard to make out at its size. Deep clean's heading has a checklist icon.
- Cleaner: every count of items shows their size too, in B, KB, MB, or GB: "Moved 3 items (272 MB) to the Trash", the question before moving, and the list of what Cool Head moved. Every item shows its size, however small.
- Cleaner: items under 20 MB fold into one line laid out like the others, such as "3 smaller items, each under 20 MB" with their total, and "Show each one" opens them, so the big ones stand out. One small item alone still shows.

### Fixed

- With scroll bars set to always show, opening a card no longer narrows the panel's middle and makes the On hold lines wrap: the panel grows by the scroll bar's width instead.
- The frost on held items could stop short of the row's bottom, most often after closing and quickly reopening the panel, until On hold was folded and opened again. It's now drawn afresh each time the panel opens and whenever the row changes size.
- About and the folder chooser for Check Downloads… opened behind Cool Head's panel; they now open in front of it.

## [0.10.0] - 2026-11-18

### Added

- When Google Chrome is using the most memory, its card offers **Show each tab's memory**: it opens Chrome's Appearance settings to turn on memory in tab hover cards, so pointing at any tab shows how much it uses. It isn't offered once that setting is on.
- Cleaner, a new tool along the bottom of the panel (a broom), for what deleted apps leave behind and what takes space and rebuilds itself.
  - Quick clean moves what nothing uses to the Trash with one click: background helpers whose program is gone, logs and crash reports over 30 days old, and saved windows of deleted apps.
  - Deep clean is a list to choose from: what rebuilds itself is ticked (Xcode's build data, Homebrew's and npm's downloads, and Chrome's cache while Chrome is closed); what Cool Head can't be sure of is left for you to tick and marked Caution, such as settings panes in the System Settings sidebar whose app is gone, a deleted app's caches, and old macOS installers.
  - Check Downloads… looks, in a folder you choose, for old installers and identical second downloads.
  - Everything goes to the Trash after a second click, and Cool Head can put it back; items in folders for all users ask for an administrator's password and leave nothing installed.
  - Links to Privacy & Security, where deleted apps can stay in the permission lists, and to Apple's Storage settings.

### Changed

- Test my network's tiles have bigger symbols, and Site lookup (DNS) has a magnifying glass over a page, easier to read than the letter it had.
- Lists of three or more in Cool Head's text, and in its documents, use a comma before the last "and" or "or".
- Steps that send you to Chrome's Task Manager say where the Window menu is, which heading to click, and what to close. Menu items, buttons, and settings named in steps are underlined, so they stand out.

## [0.9.0] - 2026-11-17

### Added

- The chip's temperature, in the top row's Heat gauge and under Hardware ▸ Temperatures. macOS has no public way to read it, so Cool Head reads it from macOS's sensor service, as monitoring tools do; SECURITY.md says how.
- Test my network has a Privacy section: whether a VPN is on, by name, and whether it carries all your traffic, only a few addresses, or lets IPv6 or website-name lookups go around it, with what to look for in its settings; who looks website names up (your router, or a service such as Cloudflare or Quad9) and who set that; and, from the test, the country websites see you in, which with a VPN is compared with the country they'd see without it. For that, the test also asks Cloudflare where the request came from; Cool Head shows only the country.
  - A VPN that carries only some addresses is now noticed; before, only one that was the Mac's main connection was.
  - When the router didn't give the Mac an address, the top line says so and what to do.
  - The Smart Queue steps give your router's own address to open its settings.
  - `coolhead network --test` asks it too, and `coolhead network --where` asks it alone.
- A card about a busy process now explains its recommendation in its Nerdy stuff, in plain words: what Cool Head saw, why it recommends what it does, what that costs or what it checked, and why a stronger option isn't recommended. `coolhead cards` lists every kind of card, the rule it comes from, and its samples.

### Changed

- A Caution option asks twice: the first click says why it's risky, and a second click goes ahead.
- Hardware shows the drive's life used, what it has written, and its hours on as tiles, a Temperatures section for the chip, battery, and drive, and says which parts it checked.
- The memory card says less: what's happening and what matters, with the other apps using a lot in Nerdy stuff.
- The top of the panel is one row, gently tinted green, yellow, or red: the snowflake, what's happening in plain words, and round gauges for the chip, memory, and the chip's heat.
- Cool Head reads less of macOS's power log: only each app's energy and why the Mac woke, no longer how often each app woke the chip.
- The snowflake in the menu bar and at the top of the panel always agree now: it melts when something is slowing your Mac or needs a look, and bursts into flames for a serious problem, such as a stuck job, very tight memory, or macOS slowing it hard to cool it down. A Mac that macOS is slowing a little melts now, instead of bursting into flames.
- Temperatures follow your Mac's setting in Language & Region: °F or °C.
- Trends says what each figure means: click an app for whether its share of the energy is worth doing anything about. macOS's own parts are one line, and the list of what woke the chip most often is gone, since it gave nothing to act on.
- Settings are in the panel: a gear at the right end of the toolbar opens a Settings page with notifications, Open at login, update checks, the version with Check Now, the menu bar icon (both styles shown to pick from), whether the tools' names show, About, and Quit. The first-launch welcome lets you pick the icon and Open at login, and the right-click menu is now just Settings…, About and Quit.
- What Cool Head is holding back is now a section titled On hold, with one Report a problem button under it in place of one under each line. Its form opens there and starts by asking which one caused the problem, and the report names it without file, folder, or project names. The report form's choices are now fields that open to a list, in place of radio buttons.

### Fixed

- The drive's health disappeared from Hardware after Cool Head first read it: Cool Head kept the drive's health record open, so every later read failed, in the app and in `coolhead hardware`, until it quit.
- A click anywhere in the frosted frame at the top of the panel opens the line beside it, including its edges.
- An app keeping your Mac awake while it's working, such as Claude during a long task, no longer gets a card. One appears only when the app has done almost nothing for half an hour, and it says for how long.
- The lines at the top of the panel for what Cool Head is holding back sit centered in their frosted frame, and their buttons have a backing, so they no longer blend into the frost.

## [0.8.0] - 2026-11-17

### Added

- Terms of use, in TERMS.md and linked from About: Cool Head is provided as is, a card is its best judgement and not a guarantee, and what you choose to do with it is your responsibility.
- A program pretending to be part of macOS now says so: "mdworker_local is pretending to be part of macOS", because it uses a macOS name from outside macOS's folders without Apple's signature. One click stops it and moves it to the Trash, where you can put it back.
  - Also a background item labelled like Apple's (`com.apple.…`) whose program Apple didn't sign: one click turns it off, stops it, and moves both to the Trash. And a copy in macOS's folders that isn't Apple's, said only where those folders could really have been changed: Cool Head advises turning macOS's protection back on, and offers a reinstall without recommending it.
  - A process named like part of macOS whose program couldn't be found is no longer taken for macOS's own; its card says it's probably part of macOS, but Cool Head couldn't confirm it.
- Cards about macOS's own background work read it by priority and time, not % CPU: Spotlight indexing at low priority says it runs on the efficiency cores and uses little power; after a macOS update it says "You updated to macOS 27.2 2 days ago", and that's normal for hours or days.
  - macOS's own work busy for over a day says it seems stuck, and advises a restart. Still busy after a restart, it says only Apple can fix it, and offers to check for a macOS update or tell Apple.
- A busy Intel app says it runs through Rosetta and won't open in macOS 28, with a search for its Apple silicon version; on macOS 27, where to see Apple's own list. An app set to open using Rosetta, though it has an Apple silicon version, shows how to run it natively.
  - On macOS 26.0 and 26.1, a busy WindowServer names the open apps built on an older Electron that slows the Mac, and recommends updating them.
- When memory is tight and Ollama is keeping an AI model loaded, one click unloads it and frees its memory; Ollama loads it again the next time it's asked something.
  - When the startup disk is nearly full, one click deletes Xcode's build data (it asks first); Xcode rebuilds what it needs.
- A Hardware tool along the bottom: the drive's wear and temperature and whether Time Machine backs it up, crash restarts explained in plain words with what to do, and port errors. At the top of the panel, how your Mac is running: the snowflake whole, melting, or in flames as it heats up, with how busy the chip and memory are.
- When memory is tight and the app using the most has kept growing for hours with the same windows open, the memory card says so plainly ("Pages is using more than it usually does"; it's at 8.5 GB, up from 1.1 GB three hours ago) and recommends saving your work, then Quit and reopen, which gives the memory back.
  - Options that quit an app now say to save your work first.
- Stop and Force Quit, which end a program at once with no chance to save, now warn on the option itself: "Anything unsaved will be lost. Click again to stop it." The second click within 5 seconds goes ahead. Quit stays a normal quit, where the app asks about anything unsaved.
- Cards for sleep and power: an app that has kept your Mac awake for hours (with Quit), Low Power Mode left on with the charger while your Mac is busy, and a battery that drained while asleep because the Mac kept waking, naming what woke it. The warm-but-nothing-busy card gives Apple's 10 to 35°C range, and a game's card says Game Mode gives it priority in full screen.
- Cards for browser changes you didn't make: Chrome, Edge, or Brave managed by settings Cool Head didn't make, on a Mac no organization manages (with a link to the browser's own policy page), and a browser a script started with an extension loaded from a folder (with the folder shown, and Quit).
- A card for an app that keeps crashing: 5 or more crashes in 24 hours, read from the first line of macOS's crash reports, with Look it up and See the crash reports (in Console).

### Changed

- Rest the pointer on a Caution label to see why the option is risky: "It ends at once, without a chance to save or finish what it was doing." Fixes the cause says why too.
- What Cool Head is holding back, at the top of the panel, has its undo as a button right on each line (Speed up, Remove limit, Turn on, and so on), and a chevron opens what each one is. The frost around them now grows along every edge. A folder left out of Time Machine shows its path starting with ~ rather than your account's name.
- Run it cooler is offered only where it helps: not for work already running at background priority (slowing it further does nothing), and never for macOS's own programs. For a virtual machine it warns that everything running inside it slows down sharply.
- When macOS shows web pages for another app (Mail, or an app with a web view such as Google Drive's), the card names that app and offers to quit it, instead of calling it a Safari tab. When macOS's own services work for an app, such as decoding video, the card says which app they're working for.
- A macOS service Cool Head doesn't know by name now says so: it's part of macOS, working in the background, and, when its work runs at low priority, that it uses little power even though it looks busy. Before, it got the card for an unknown program ("We can't tell why").
- Cool Head supports macOS 15 Sequoia or later. It still opens on macOS 14 Sonoma, but it isn't tested there, and a later version will need macOS 15.

### Fixed

- An update that needs a newer macOS than your Mac has is no longer installed over the copy that works: Cool Head says which macOS it needs, keeps your copy, and stops offering that version.

## [0.7.0] - 2026-11-16

### Added

- Hardware checks, with no password. A card appears, saying what to do (including how to run Apple Diagnostics), when:
  - the Mac's internal drive reports a fault, errors it couldn't correct, or heavy wear;
  - the battery needs service, has recorded a fault, or holds under 80% of its original charge;
  - it's plugged in but not charging, with the likely reason: on hold on purpose, too warm, or a charger that isn't keeping up;
  - the Mac restarted because of a crash, or crashed more than once in a week;
  - a device asked a USB-C port for more power than it can give, or keeps failing to connect.
  - `coolhead hardware` prints every check, and what can't be checked: the memory, and Apple Diagnostics' own results.
- Cool Head knows six more causes of heat, drain, or a Mac that won't sleep, each with its source and the macOS versions it was seen on:
  - macOS's sound service, which keeps the Mac awake while apps play or record sound; when it's busy for long, a virtual microphone or an app that hides the microphone dot is the likely cause.
  - Contacts syncing on macOS 26.4 and later, where a Contacts widget is the likely cause.
  - Messages catching up with iCloud.
  - Aerial wallpaper and screen saver downloads on macOS 14 and 15.
  - DisplayLink Manager drawing extra screens.
  - Local AI models in Ollama and LM Studio.
- **The past week**: which apps and parts of macOS used the most energy, which woke the chip most often, and why the Mac woke from sleep (on a timer, the lid, a charger, the Wi-Fi and Bluetooth chip), read from macOS's own power log. Cool Head reads only those figures, never the record of which app you were using, and keeps no copy. `coolhead history` prints the same in Terminal.
- The memory card says how much memory your Mac moved to its disk in the last 2 minutes, and shows even when macOS still calls memory normal if that's over 1 GB.
  - When memory is tight and the startup disk has less than 20 GB free, it says the disk limits how much your Mac can use as memory, and offers Free up disk space, which opens Storage settings.
- **Stop it starting by itself.** When a busy process is another app's background helper (Google's updater, for one), its card offers to turn the helper off: stopped now and kept from starting at login, which stopping alone can't do, since macOS starts a helper again. It's marked Caution, because what the helper does for its app stops too, and it asks first. Turn it back on from its line at the top of the panel.
- **Keep build output out of Time Machine.** When Time Machine is busy while a build keeps rewriting its output (Xcode's DerivedData, a project's build or node_modules folder), its card says so and offers to leave that folder out of later backups, in one click. Only folders a build makes again are offered. Back it up again from its line at the top of the panel.
- **Test my network**, a tool along the bottom of the panel, for a Mac that feels slow when nothing on it is busy. It shows how the Mac is connected without asking for any permission, and runs Apple's own network test only when you press Start test, since the test fills your connection for up to 30 seconds.
  - The page keeps one size from the moment it opens: the Wi-Fi signal (Strong, Fair, or Weak, with the numbers a click away), download, upload, and delay fill in as the test runs.
  - The result says in a few words whether the network is the problem, then in one plain sentence what the connection is fine for and only what isn't, and marks web, HD and 4K video, video calls, and games as Fine, Laggy, or Too slow, from the speeds the FCC, Netflix, and Zoom publish.
  - When something is wrong, it offers fixes for the causes it found (a sync app filling the connection, a weak Wi-Fi signal, a router setting, AirDrop, iCloud Private Relay, a VPN or proxy), most useful first. When the network is fine, it offers none.

### Changed

- A card's options are in two groups: **One click**, which Cool Head does for you, then **Do it yourself**, where Cool Head takes you there and shows how. Your tasks have a dashed outline; Cool Head's are filled.
  - When the recommended option would be a task for you, a safe one-click option that helps is recommended instead, such as Limit Chrome or Run it cooler.
  - Options with consequences that can't be undone or known are tagged **Caution** in the tile's corner: Stop, Force Quit, Restart the browser, and quitting an app in the middle of something (containers, a call, a game, a browser's tabs). Quitting an app that asks to save, or loses nothing, such as Slack, isn't, and is recommended when it's the way to free memory.
  - A task that fixes the cause when the recommended option only eases it, such as closing Chrome's heaviest tabs, is tagged **Fixes the cause**.
  - Within each group, the options that do the most come first.
  - The switches in the panel show their color when on, even while another app is in front.
- **Tools along the bottom, settings in the right-click menu.** The bottom of the panel is now a row of tools, each an icon with its name: Network (Test my network), Battery, Trends (the past week from macOS's power log, with a chart icon), Trusted, and Report at the right, each opening in the panel's middle. The Activity Monitor and Quit buttons are gone; Quit is in the right-click menu. The settings move into a **Settings** submenu of the right-click menu, each one a toggle: Notifications and Open at Login, then how Cool Head looks: a new Hide Tool Names, and Melting Snowflake Icon, which replaces the Menu Bar Icon choice. Check for Updates stays at the top of the menu, and About and Quit at the bottom.
  - **Battery** opens the battery's page, laid out like Test my network: whether it's healthy, three figures (how much charge it holds, its cycles against Apple's rating, its temperature), what it's doing now (on battery, charging, or plugged in and why it isn't charging), Low Power Mode, and the switch for **Battery Saver**, the setting first called Save Battery When Unplugged, which you may turn on and off as your day changes. The battery line above the tools is gone. A Mac with no battery has no Battery tool.
  - Trusted is now a list in the panel, the standard macOS way: select one and press − to stop trusting it, or press + to choose an app to trust.

### Fixed

- The Docker card says Docker's virtual machine stops on its own 5 minutes after the last container stops (Docker's Resource Saver, on by default); it had said the machine keeps running.

## [0.6.1] - 2026-11-16

### Fixed

- The Melting Snowflake icon's drawings are full size again: the yellow or red bar added in 0.6.0, which shrank them, is gone.

## [0.6.0] - 2026-11-16

### Added

- **The graphics chip.** Cool Head now sees how much of the graphics chip each app uses. Something keeping it busy, about half of it or more for over a minute, gets a card even when it uses little CPU, and the card says how much: "It's keeping about 70% of the graphics chip busy." An app doing this can be quit from its card. Games stay calm and are never slowed, and Chrome's graphics process and Safari's web pages say how much of the chip they use. Each card's details show the graphics chip too, and `coolhead now` lists what is busy on it.
- Cards for processes that are stuck while using almost nothing, which Cool Head didn't see before because it looked only at busy ones:
  - **Paused by something other than Cool Head** for 5 minutes: **Resume it** is recommended. A job you suspended in a Terminal window with Control-Z gets a calm card after 30 minutes, saying how to bring it back.
  - **Stuck waiting on a disk or network drive** for 2 minutes, naming the drive when it can: check or reconnect the drive. Nothing can stop such a process until the drive answers, so Stop isn't offered.
  - **Apps macOS marks Not Responding** for a minute: give it a few minutes, then, if it is still stuck and idle after 5 minutes, **Force quit** is recommended (it asks first).
  - Each says what started it, and names programs it started that may be waiting on it.
- `coolhead hangs` lists what's paused, waiting on a drive, or not responding right now.
- **Restart Chrome, keeping your tabs**: when memory is tight and Chrome is one of the three biggest users, one click closes Chrome the normal way (so it can ask about downloads first) and reopens it with the same windows and tabs, freeing the memory Chrome builds up over time. Incognito windows, text typed into a form and not sent, and downloads in progress don't come back; the option says so. If Chrome hasn't closed within 20 seconds (it may be asking you something), it isn't reopened, and Cool Head tells you. Also for Microsoft Edge, Brave, Vivaldi, and Chromium.
- When a sync app (Google Drive, Dropbox, OneDrive, Box) is busy and a build or other job is writing lots of files into a folder it syncs, its card says so and recommends keeping that project out of synced folders. For a job in the sync app's own folder it says "probably"; in Documents or Desktop, which it may be backing up, it says "may", since only the sync app's own settings say which folders it backs up and Cool Head doesn't read them.

### Changed

- Every option is a button. What Cool Head can't do itself, it opens the app where it's done and says how (Chrome's Task Manager, a game's settings, the Terminal window a job is suspended in), takes you to the settings page (Memory Saver, Edge's sleeping tabs), shows the folder in Finder, or shows the steps under the option (giving the Mac air, reconnecting a drive). Statements such as "macOS needs this" are now part of the card's explanation.
- Card wording, rewritten by hand: each fact said once (a long-running macOS task no longer gives its time twice, and the memory card no longer repeats the headline's figure), several facts about one thing joined into one sentence ("It's adding to the heat, competing with Hades, and draining your battery"), every step with a verb ("Choose Window ▸ Task Manager, then click CPU to put the busiest first"), and plain words for what started a process ("a command from a window or script that has since closed"). `coolhead wording` prints every card's text from the recorded examples.
- The Melting Snowflake icon gets a bar underneath when something needs a look: yellow when it's worth watching, red for a problem. When all is well it stays a plain snowflake.
- When a sync app (Google Drive, Dropbox, OneDrive, Box) uses the most memory, the memory card says quitting it loses nothing (it catches up when reopened), instead of "It'll ask to save first", and also offers Pause syncing, noting that pausing doesn't free its memory.
- Stop now works on a paused process: it lets it carry on just long enough to end.
- When a card names two things that look alike, it says what each is: "the Claude app" and "the claude command-line program", or "another ffmpeg" for a second copy of the same program.

## [0.5.0] - 2026-11-15

### Added

- **Limit Chrome**: when memory is tight and Chrome is one of the three biggest users, one click sets Chrome's own memory limit, with Memory Saver at Maximum. Past the limit, Chrome unloads tabs you aren't using; they reload when you click them. The limit is a quarter of your Mac's memory or what Chrome is using now, whichever is lower, so it frees memory straight away, and never below 2 GB. Chrome will then say it's "managed by your organization"; that's how Chrome shows any setting made this way. It isn't offered if Chrome already has these settings, and Cool Head only removes what it set.
- Anything Cool Head is slowing, pausing, or limiting (a job it's slowing to keep your Mac cool, a job paused until you plug in, a sync app you paused, the Chrome limit) is one line at the top of the panel saying so, with **Speed up**, **Resume**, or **Remove** to open it and put it back.

### Changed

- A click anywhere on a card opens it, and another click closes it. **Explore fixes** and **Show less** say so, with an arrow.
- Each option is its own bordered button, with what it does inside it. Options that close or end something have a red icon.
- Once an option has done something, the options give way to a note saying what was done, so nothing is left to press twice.
- Putting something back now happens only at the top of the panel, never in the right-click menu, which is for settings.
- When memory is tight and the Chrome limit is already on, the card says whether Chrome is within it, instead of offering to remove it.
- A warm Mac with nothing working hard says when tight memory is adding to the work.
- New screenshots for this version.

### Fixed

- The About window showed the version twice.
- Making screenshots could hide Cool Head's menu bar icon until it was restarted.

## [0.4.5] - 2026-11-15

### Changed

- A card that's warming your Mac shows **Explore fixes**, not Learn more.
- New screenshots and documentation for this version.

### Fixed

- **Turn on Energy Saver** and **Turn off the extension** now copy the settings address and bring Chrome forward, with the keys to press. Chrome doesn't open its own settings pages when another app asks, so the old buttons opened Chrome without the page.

## [0.4.4] - 2026-11-15

### Added

- Security, device management, and VPN software (CrowdStrike, Jamf, Microsoft Defender, Zscaler, and others) is never offered Stop, Run it cooler, or Quit: stopping it could leave your Mac unprotected or break your organization's rules. The list comes from System Sentinel, with thanks.
- Sync apps (Google Drive, Dropbox, OneDrive, Box) recommend **Pause syncing** for 1 hour, 3 hours, or until 8pm. Cool Head opens the app so you can pause it, and reminds you to resume, even after a restart.
- **Save Battery When Unplugged** (on by default, in the right-click menu): on battery, a really hungry job (two cores for 10 minutes) or a long one (a core for 30 minutes) is flagged even when your Mac is cool, with **Pause until you plug in**; below 50% battery, any job using a core for 10 minutes. Nothing is lost, and it carries on by itself when you plug in. Cool Head never leaves a job paused: quitting or restarting it lets the job carry on.

## [0.4.3] - 2026-11-15

### Added

- Chrome without quitting it. Cool Head tells a busy tab, a busy extension, and Chrome's graphics work apart (also in Edge, Brave, and Arc), and offers what fits: run just that tab cooler, turn on Energy Saver, turn off an extension, or close just that tab, before ever suggesting Quit.
- If an app speeds a slowed process back up (Chrome does when you switch to the tab), it's unpinned and Cool Head says so.

### Changed

- If you're using Chrome, Energy Saver comes first, since the busy tab may be the one you're on.

### Fixed

- Works with Chrome 157, which renamed its helper programs.

## [0.4.2] - 2026-11-15

### Added

- Games are recognised as games, wherever they're installed (Steam included), instead of "We can't tell why". A game is never slowed down: while your Mac is warm it suggests lower graphics settings, and Quit warns you to save first.

### Changed

- While a game is running, other busy work is offered to run cooler first, to leave the game more power.

## [0.4.1] - 2026-11-15

### Added

- A warm Mac now shows what's warming it. Each cause gets a card that says it's adding to the heat, with something to do, and the icon turns yellow. If nothing is working hard, a card says so and what usually explains it.
- **Always trust** an app or job from the clock in a card's corner. It stays listed but calm, and is flagged anyway if it looks stuck, your Mac gets hot, or it has been busy for 8 hours without a break. See and remove trusted items from the right-click menu.

### Changed

- Options come in one order everywhere: the recommended one first, marked **Recommended**; then ones you can undo; then ones that close or lose something; then sharing.
- Waiting is now a clock in each card's corner: check back in 10 minutes, 30 minutes, or an hour.
- The frozen border is frost on glass: crystals in the corners, a clear middle, no snowflakes.

## [0.4.0] - 2026-11-15

### Added

- Every option has an icon and a few plain words on what it does.
- After you act, a green note says what changed. If something fails, it says so in orange, with a way to report it.
- Anything you slow down stays pinned at the top, frosted over, until it finishes or you set it back.
- New menu bar icon option, from the right-click menu: **Melting Snowflake**, which melts into a puddle as things heat up.
- Notes like these, after each update.

### Changed

- Cards say less: one short sentence, then **Explore fixes** for anything worth watching, or **Learn more** for calm ones.
- "Nerdy stuff (detailed info)": the whole line opens it, with a button to copy the details.
- The memory card names the three biggest users and offers real fixes: close a browser's heaviest tabs, turn on Memory Saver, or quit an app, with what each costs. It no longer mentions disk swap on Macs that aren't using it.
- The panel is a clean rounded rectangle under the icon. Its top and bottom stay put, the middle scrolls when it's long, and it opens tidy every time.

## [0.3.2] - 2026-11-15

### Fixed

- Run it cooler said "macOS didn't apply it" even when it had worked. It now checks the right way.

## [0.3.1] - 2026-11-15

### Added

- Click **Cool Head v…** at the top right to check for updates.
- On first launch, the panel opens with a short welcome, since Cool Head has no window.

## [0.3.0] - 2026-11-15

### Added

- Cool Head updates itself. It checks once a day (you can turn that off), and installs an update only after checking it's genuinely signed by the project. From this version on, every release's download has a signature file.

## [0.2.0] - 2026-11-15

### Added

- **Report a problem**: your own words plus what Cool Head did recently, anonymised, sent as a GitHub issue only if you choose.

### Changed

- The memory card counts each app's processes together and offers fixes with their risks.
- No warning offers only "wait"; there's always something you can do.
- Choosing to wait turns the icon green until then, unless things get worse.
- A rounded caution triangle in a stronger yellow.

### Notes

- This download has no signature file: signing began with 0.3.0, the first version that updates itself.

## [0.1.0] - 2026-11-15

### Added

- The first public version: a menu bar app that explains what's keeping your Mac hot or busy, in one sentence, with options to act.
- It tells working jobs from stuck ones, and never suggests stopping a job just because it's big.
- **Share this case** for anything it can't explain, anonymised and shown to you first.
- A command-line tool, `coolhead`, for the same answers in Terminal.

### Notes

- This download has no signature file: signing began with 0.3.0, the first version that updates itself.

[Unreleased]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.23.1...HEAD
[0.23.1]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.23.0...v0.23.1
[0.23.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.22.0...v0.23.0
[0.22.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.21.0...v0.22.0
[0.21.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.20.0...v0.21.0
[0.20.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.19.0...v0.20.0
[0.19.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.18.0...v0.19.0
[0.18.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.17.0...v0.18.0
[0.17.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.16.0...v0.17.0
[0.16.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.15.0...v0.16.0
[0.15.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.14.1...v0.15.0
[0.14.1]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.14.0...v0.14.1
[0.14.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.13.0...v0.14.0
[0.13.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.12.0...v0.13.0
[0.12.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.11.0...v0.12.0
[0.11.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.10.0...v0.11.0
[0.10.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.9.0...v0.10.0
[0.9.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.8.0...v0.9.0
[0.8.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.7.0...v0.8.0
[0.7.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.6.1...v0.7.0
[0.6.1]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.6.0...v0.6.1
[0.6.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.5.0...v0.6.0
[0.5.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.5...v0.5.0
[0.4.5]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.4...v0.4.5
[0.4.4]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.3...v0.4.4
[0.4.3]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.2...v0.4.3
[0.4.2]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.1...v0.4.2
[0.4.1]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.4.0...v0.4.1
[0.4.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.3.2...v0.4.0
[0.3.2]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.3.1...v0.3.2
[0.3.1]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.3.0...v0.3.1
[0.3.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.2.0...v0.3.0
[0.2.0]: https://github.com/ThePhilDiamond/CoolHead/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/ThePhilDiamond/CoolHead/releases/tag/v0.1.0
