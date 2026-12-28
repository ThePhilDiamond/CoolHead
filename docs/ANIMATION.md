# Animation in Cool Head

One set of rules, one style, one kit, and one catalogue for every animation in the panel, so each new drawing is checked against the same page.

## Two kinds of motion

- **Status** says something: Cool Head is busy, a test is running, something is held back, the Mac is hot. The menu bar snowflake's melting and flames, the first look's turning ring, the Network page's Wi-Fi bars, dash wave, and countdown, the pulsing placeholder boxes, and the frost on held-back items are status.
- **Whimsy** says nothing the words don't: it is there for delight. The lake, the wind farm on the Power page, the drive on the Cleaner page, the sky on the Network page, and the good-news drawing are whimsy.

A drawing that does both is split: its motion is status and its decoration is whimsy. The ring round the Network icon while a test runs moves as status; its rainbow and glow are whimsy.

## Rules

1. **Whimsy decides charming or plain; Reduce motion decides moving or still.** They are separate. Whimsy on with Reduce motion shows a still drawing; Whimsy off shows plain words or a standard motion, with or without Reduce motion. Status ignores Whimsy and obeys Reduce motion.
2. **Every whimsy has a plain twin** that says the same thing in words or a standard motion: the lake's twin is "Nothing needs a look."; a good-news drawing's twin is the green box's words. The twin ships first, or with it, never after.
3. **One switch, off to start.** Every whimsy checks `Whimsy.isOn` (CoolHeadCore) and nothing else; no drawing gets its own switch. Whimsy is off until the person turns it on, in the welcome or under Settings, Look.
4. **It fits the wait.** A drawing for a wait loops, or finishes inside the shortest usual wait; it is never cut off partway through a story, and never holds back an answer that is ready.
5. **It never says something false.** No loss, damage, or danger in a moment that has none (no crumbling, burning, or breaking), and no status color (green, yellow, orange, red) used for decoration.
6. **It costs almost nothing.** Drawn in code: no image files, video, Lottie, or Rive (in the drawing study, 1 to 2 December 2026, Lottie added 8.3 MB to the app and Rive 15 MB). What moves is moved by Core Animation layers wherever the same motion can be had (SceneLayers.swift): macOS's own drawing moves them, and the app does no work per frame, where a Canvas redrawn every frame took 2 to 5% of a core. Canvas draws only what stands still, once, and the held picture for a screenshot or Reduce motion, from the same functions the layers move by, so the two agree. A drawing Core Animation can't move is drawn with Canvas at no more than 30 frames a second. Its CPU use with the panel open is measured and recorded in its pull request.
7. **VoiceOver hears the words, not the drawing.** The drawing is hidden from VoiceOver; its plain words are what VoiceOver reads.
8. **It can be held still for a screenshot,** with a `COOLHEAD_SNAPSHOT_` setting naming the moment, as `COOLHEAD_SNAPSHOT_LAKE_T` does, and it is listed in BUILDING.md.
9. **It runs only while the panel is open,** and only while its moment lasts: the lake only while nothing needs action, a waiting drawing only while the wait lasts.
10. **Say more with what is already there.** Before adding an element, ask whether the shape or motion of one already drawn can carry it: the lake's water, curved inside its shore and lapping, shows depth without another line. What was considered and left out is recorded in the scene's design notes.
11. **It is clear at a glance.** A typical person knows what it shows without being told: enough of the scene to read it (the lake's trees and shore), natural shapes rather than many small details.
12. **The metaphor stays in the picture.** Words never borrow it: the snowflake melts in the icon, but no text says anything is melting.
13. **A scene is an easter egg.** Its pull request, its release note, and the README call it an animation and say when it shows; what is in it is left to be found. The catalogue below is the builder's reference.

## Style

- Hand-drawn, like pencil and watercolor: vibrant lines that vary a little in weight, as a pencil's do, with gentle, translucent fills here and there, and motion that flows. Drawn in code, so the hand-drawn look comes from the strokes themselves, not from images or textures.
- Few lines, matching the toolbar's line-drawing icons in spirit: strokes about 1 point, round caps.
- Low-fi and light: nothing that adds size to the app.
- No hard edges: a scene fades in at its edges, as the lake does.
- It follows the panel's appearance, light or dark; no bright white drawing in dark mode.
- Words drawn in a scene (a caption, a sentence written in) take their letters' outlines from macOS's own fonts, so they add nothing to the app; the same words are in the plain version.
- Pencil lines are drawn twice, the line and then a faint second pass set off by half a point, as a pencil goes over a line; washes are soft fills over the card's own color, paler toward their foot, and far things paler than near ones. The lake and the wind farm are the reference.
- The Cleaner's scenes are drawn with the hand-drawn kit (HandDrawn.swift): a pencil line that wavers, swells and thins, overshoots its ends, and lifts off now and then; a wash laid loose of its line, one hue bleeding into another, darker where it dried; and the paper's tooth. Every wavering comes from a seed, so lines never boil. The drive is the reference.
- A scene with things standing in it has one light. Each shadow is cast from where its thing stands, toward the same side, as long as the thing is tall (from its real height), with crisp edges; each thing is shaded on its side away from the light; and things keep their real sizes against each other (a 3.5-inch drive is about two thirds of a letter pad's width).
- Ink colors and Cool Head blue; the lake's fixed light and dark colors where Canvas needs fixed ones. Light and dark both drawn and both rendered before review.
- Calm in pace: nothing flashes, and nothing moves faster than the stone's hop. When in doubt, slower.
- Status motion takes the color of what it sits on (an unselected icon's gray, inverted on a selected one), not orange, which says "watch out". The network ring's rainbow is the one whimsy color on a status motion, and is blue with Whimsy off.

## Kit and the component contract

Every scene is made here, in one format, and dropped into its page by the thread that needs it. A thread asks with five things:

1. **The moment:** calm, waiting, good news, or a new one for the catalogue.
2. **Where:** the view it goes in, and the room it has (width, height, or "the box's height").
3. **The plain twin:** the exact words, or the plain view, shown with Whimsy off. It ships whether or not the scene does.
4. **How long:** the shortest and usual length of the wait, or "until dismissed"; this decides loop or one-shot.
5. **Any words drawn** in the scene, exactly as written.

It gets back:

- `Whimsical(plain:scene:)` (SceneClock.swift): shows the scene with Whimsy on and the plain twin with it off; while the scene shows, the plain twin is hidden from VoiceOver too, so the scene carries the words VoiceOver reads and hides its own drawing; never changes the room the page gives it, so switching Whimsy never moves the page.
- The scene in its own file. One that moves without end is built as Core Animation layers (`MovingScene` and `LayerScene`, SceneLayers.swift): its still pieces drawn once as images, and what moves given its animations in the scene's own seconds, under one clock layer that counts only while the panel shows the scene, so one made while the panel was closed starts when it's seen. Every animation is kept on its layer (`SceneLayers.keepWhenDone`), since Core Animation would otherwise drop the endless ones from a scene built with its clock stopped. Held still with Reduce motion and fixed for screenshots by `COOLHEAD_SNAPSHOT_SCENE_T`, both drawn by Canvas from the same functions. A scene that draws once and stops, as the good-news seal does, is drawn with Canvas on `SceneClock` (SceneClock.swift), which stops at the scene's end.
- Its rule in CoolHeadCore with a selftest check, its renders in light and dark, and its line in the catalogue below.

The pieces:

- `Pulse` (Pulse.swift, #161): the pulsing placeholder for a box that is waiting; plain, so it is the Whimsy-off look too.
- `HandDrawn` (HandDrawn.swift): the hand-drawn kit the Cleaner's scenes are drawn with (Style).
- Line drawings that draw themselves in: the good-news seal trims each stroke by the share its rule gives (GoodNewsRule); a shared helper waits for a second drawing that needs one.
- Each scene in its own file, as Lake.swift is, with its rule in CoolHeadCore so the selftest can check it.

## Catalogue of moments

| Moment | Whimsy on | Whimsy off | Where it stands |
|---|---|---|---|
| Calm: nothing needs a look | The lake in pencil and watercolor: a stone skipping across a curved lake from a beach of sand and pebbles, wooded hills on the far shore, a low sun setting behind them or a crescent moon with a few stars, a path of light that sways on the water under whatever of the sun or moon shows, the water lapping at the beach with foam as each stretch runs in, grass and rocks at the left and reeds at the right, stirring; everything repeats every 3.4 seconds; moved by Core Animation (its still parts one picture, and its moving parts drawn once as 68 pictures, 20 a second over the throw, which one layer shows in turn) | "Nothing needs a look." | Built (#149); redrawn and moved by Core Animation |
| Waiting: a page loading or a test running | The pulsing box | The pulsing box | On the Power page (#161) |
| Waiting: the Power page reading macOS's power log | A wind farm at the foot of the waiting box: green hills in layers before snowy mountains, six white turbines on the crests that start one after another and come up to a slow turn, wind curls (one crossing the sky, two gathering and fading where they are) and two birds (gulls, or bats in dark mode), clouds at different heights and depths, each its own lopsided heap, that gather, drift, and melt away (the far ones small and slow, low among the peaks and behind them; the near ones higher, larger, and faster), and a high sun, or a crescent moon; once the turbines are turning, everything repeats exactly every 40 seconds, so nothing jumps; moved by Core Animation; the box doesn't pulse while it shows, and the week replaces it whenever it arrives | The faded, dashed, pulsing box with "Reading macOS's power log…" | Built with the scenes |
| Waiting: the Cleaner looking for what it can clean | Under "Looking…", a desk drawn in pencil and watercolor: a 3.5-inch hard drive open and a little askew on a US letter pad, its platter turning under the reading arm while a brass magnifying glass drifts over it, the tracks larger in the lens; masking tape on the drive with the startup volume's name and the size it was sold as, and a small green display with its free space; a mug steaming on a cork coaster and a pencil on the pad, every shadow cast by one low light from the upper left; the scene fades out on every side and repeats exactly every 8 seconds; moved by Core Animation. One scene a week from a list (`CleanerScene`), the drive the only one for now | "Looking…" over the faded, dashed, pulsing box | Built |
| Waiting: a network test running, with no earlier advice on show | In the advice box's place and at its size, a strip of sky in pencil and watercolor: a folded paper plane crossing on a gentle swell with a trail of dashes that fades behind it, three small clouds that gather, drift, and melt away, and two wind curls; by day the sun with breathing rays, a bee, and a dragonfly that hovers and darts, and in dark mode twinkling stars, a crescent moon, and fireflies; neither the bee nor the dragonfly touches the plane, and the fireflies drift behind it; the sky fades out on every side and everything repeats exactly every 12 seconds; moved by Core Animation. VoiceOver reads the box's own words | The faded, dashed, pulsing box with "Any advice from the test will appear here." | Built |
| Turning Whimsy on, in the welcome, in Settings under Look, or in the card that asks someone updating once | Watercolor confetti, soft dabs of paint moved by Core Animation, for 2.6 seconds, and the word as an illuminated capital: a gold W on a blue square, then the letters in ink with a thin gold edge that widens and brightens where a shine passes. Pointing at the word only teases it: the plain letters wiggle and sparkles twinkle, even while off | The word in plain type | Built |
| Held back: a line under Managed by Cool Head | Frost on an ice tint | A plain card | Built |
| The top dials (Show usage and temperature) | Drawn dials with a needle | The part's icon in gray, a dot in the level's color with the word or temperature, and the label; a thermometer for heat | Built |
| A network test running | Dashes in a neon rainbow round the globe | Dashes in Cool Head blue, white on the open tool | Built |
| Good news: a network test finds nothing to improve | The seal drawn in once: its ring drawn round, the check drawn in, and a sparkle that comes and goes, in 1.2 seconds, then still until the page closes or a new test starts | The green box's seal and "Good news: the test found nothing to improve." | Built with the scenes |
