# Cool Head for Chrome: privacy

Last changed 2 December 2026.

Cool Head for Chrome puts tabs you are not using to sleep, so Chrome holds less memory. Everything it reads stays on your computer. The extension itself sends nothing over the internet: it has no account, no analytics, no ads, and no server, and its pages are built so they cannot open a network connection at all (their content security policy sets `connect-src 'none'`). Chrome loads web pages, as it does for any tab, when you open a link or press a button in the extension that opens a page (such as Gmail's settings, or Cool Head's page on GitHub), when a sleeping tab wakes, and when the extension reloads, reopens, or moves tabs for you.

## What it reads, and why

All of this is read and used on your computer only.

- **Your tabs' addresses and titles,** to find pages that are open twice, to list the tabs it's keeping loaded and say why, and to show your tabs when you start a session.
- **When you switch tabs,** to know which tabs you use most, so those stay loaded. This is kept only until Chrome quits.
- **Whether a page has text you typed and have not sent,** so that tab never sleeps and loses it. Only a yes or no leaves the page, never what you typed. This needs access to sites, which you can give or remove at any time.
- **Whether a page is using your camera, microphone, or screen sharing,** so a call is not put to sleep. Only a yes or no leaves the page, never sound or video. This also needs access to sites.
- **When each page started, and whether Gmail's Chat is loaded in a Gmail tab,** to offer reloading tabs open for days and to say what Chat costs. Only a time and a yes or no leave the page. This also needs access to sites.
- **A sleeping tab's title,** to put "zzZ" before it just before the tab sleeps, so you can see the tab is asleep; the page brings back its own title when it wakes. The title is read and changed inside the page, and nothing comes back from the page but whether it worked. Chrome's history and its Recently closed list keep the marked title while the tab sleeps, and keep it if the tab is closed while asleep. This also needs access to sites.
- **Your list of extensions,** only if you turn on pausing extensions or ask to remove a tab suspender after moving its tabs: to turn off extensions that are not on your safe list, during a session or when memory is very tight, and turn them back on when the session ends or memory clears; to show their names in your safe list; and to name the tab suspender whose tabs it moved and remove it, which Chrome asks you to confirm.
- **How much memory your computer has free,** from Chrome.
- **Its own bookmark folder,** only if you use Saved windows. Saving a window writes its pages' addresses and titles to a folder named "Cool Head windows" in Other bookmarks. It reads that folder to list what's saved, and Tidy moves anything it did not put there to Other bookmarks. To find Other bookmarks, it asks Chrome for your bookmarks, which Chrome gives as the whole list; it looks only at which top folder is Other bookmarks, and keeps and sends none of the rest. This needs permission to change your bookmarks, which Chrome asks you for the first time.

## What it keeps

In Chrome's own storage on your computer: your settings, the sites you've chosen to keep awake (by host name), the tabs you've chosen to keep loaded (with their address and title, so it can find them again after Chrome restarts), the tabs it put to sleep, your session, your safe list of extensions, which bookmark folders it saved, and an activity log of what it did in the last 30 days (sites by host name only, never a full address or a title, and the names of extensions it paused or left on), which you can read and clear from Settings. Until Chrome quits, it also keeps what it needs for this run of Chrome, by tab and window number: which tabs you switch to, and when; which tabs play sound, are on a call, or have typing not sent (a yes or no for each); when each page started and on which site, and which Gmail tabs have Chat loaded; Cool Head's latest memory figures; what its last tool changed (which tabs, and the names of tab groups it moved), so Undo can put it back within a minute; which windows are minimized and since when, and which of their front tabs it put to sleep, so it can wake them when the window comes back; which tab is in front in each window; the last counts it sent to Cool Head; how far a move of a tab suspender's tabs has got; the tab suspenders it moved tabs from (their extension IDs), so it can offer to remove them; from when you save a window until it closes, the addresses of its pages and the words you gave it, so the close is finished even if Chrome stops the extension in between; and the titles of duplicate tabs it just closed, to say which closed. Removing the extension deletes all of it. Tab icons in its lists come from Chrome's own icon cache on your computer. A tab it could not move from another tab suspender (one whose address downloads a file) gets a page of the extension's own whose address holds the tab's title and address, so Chrome's history keeps them, as it does for any page. A saved window is an ordinary bookmark folder, so it stays in your bookmarks until you reopen or remove it, even if you remove the extension, and Chrome syncs it like any bookmark if you use Chrome sync.

## With Cool Head on a Mac

If you install Cool Head, the free Mac app, the extension can link to it through a small helper that Chrome starts on your Mac. They talk only to each other, on your Mac. The extension sends its version, counts, such as how many tabs are asleep and how many are kept loaded for each reason, its Effort level, whether a session is running, and whether it can see unsent typing, never an address or a title. Cool Head sends its version; how much memory your Mac has free and how much Chrome, its tabs you aren't looking at, and its extensions use; how tight memory is (fine, tight, slowing your Mac, or very tight); and whether you let Auto follow Cool Head. Cool Head can ask the extension to do what you click in Cool Head, such as putting hidden tabs to sleep, closing duplicate tabs, folding tab groups you haven't used today, reloading tabs open for days, or opening Gmail's settings at Chat, and the extension answers with whether it worked, how many, and a short sentence saying so.

## What it never does

It does not sell or share anything, use what it reads for advertising or anything other than the features above, or let anyone else, including the people who make it, see your tabs. Its use of information follows the Chrome Web Store User Data Policy, including the Limited Use requirements.

## Questions

Ask on [Cool Head's issues page](https://github.com/ThePhilDiamond/SnowSquirrel/issues). The extension's code is open, in [Extension/chrome](https://github.com/ThePhilDiamond/SnowSquirrel/tree/main/Extension/chrome).
