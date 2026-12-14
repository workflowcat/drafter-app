# Look

Drafter looks like a macOS app. No themes, no bundled fonts or art. Light, dark and your accent colour follow
macOS by themselves. Colours, type and symbols are in `app/Look.swift`; the floating-panel pieces (ground, key caps, buttons, rows,
tips) in `app/Panel.swift`.

## The rules

- **Font:** the system font (SF Pro) for words, `.monospacedDigitSystemFont` where numbers must line up
  (times, lengths, counts, keys). Sizes as macOS uses them: 13 pt body.
- **Colours:** semantic system colours only. Words `labelColor`, second words `secondaryLabelColor`, hints
  `tertiaryLabelColor`, hairlines `separatorColor`, grounds `windowBackgroundColor` and `controlBackgroundColor`,
  the accent `controlAccentColor`; states `systemRed` (live, recording), `systemGreen` (done), `systemOrange` (a fix).
  No hex palettes in the interface.
- **Controls:** native: the system switch, pickers and buttons. Rounded corners: 4-5 pt keys and tags, 6-8 pt controls,
  18 pt floating glass.
- **Symbols:** SF Symbols. The app's own names (`bookmark`, `waves`, `verified`) map to symbols in `Native.symbols`.
- **Grey text stays plain:** the field's own font, a lighter shade, no fade, no animation.
- **The strip stays black** in both appearances (it merges with the notch) and draws its words in the dark
  label colours; never the faintest grey on it (`tests/strip_rules.swift` checks contrast on black).

## Glossary

The words the window, Help and these docs use, one meaning each:

- **Take:** one dictation, from Right Option to the words going in at the caret.
- **Recording:** a call or a long spoken note (⇧ Right Option). Its audio, transcript and notes stay together.
- **Meeting notes:** a recording started for a calendar event, from the strip's offer.
- **The stream:** the window's main view: what you typed, said, copied and recorded, by day.
- **Snippets:** short cues like `;mail` that put in a longer text (the Snippets page, ⌘J).
- **Copy for agent:** puts a line on the clipboard that points a coding agent at the open recording (⇧⌘A).
- **Share notes:** puts a recording's notes on the clipboard, for you to paste where you want.
- **To do:** the follow-ups found in a recording's notes. Written "To do", never "To-dos".

## Rebuild B: what floats is glass (26 November 2026)

Drafter floats over your work and fades when you are done. Shared pieces in `app/Panel.swift`, tokens in `app/Look.swift`.

- **Glass:** a floating panel sits in a `GlassHost` (the popover material, the app below blurred) and its ground
  draws a light tint, a bright rim and a 0.5 pt hairline over it (`Panel.ground(..., glass: true)`). 18 pt corners.
  The one soft shadow is drawn outside the card only. SwiftUI: `.glassCard()` and `.panelGround()`.
- **One key pill:** the keys of a panel sit in one near-black pill, each a faint white cap with its word; the main
  action is the pill's blue end with its own cap (`Panel.pill`, SwiftUI `HudPill`). The blue end is `systemBlue`
  even with a graphite accent, so "do it" always reads. Footers with loose key caps are gone.
- **No page titles:** a page names itself with a small glass chip (`PlaceChip`, inside `PageHeader`), its one muted
  line after it. Every page is on the window's icon rail at the left (`app/WindowRail.swift`); the ⋯ menu keeps them
  too, with their keys.
- **The chosen line lifts:** the open row in the stream and the current Welcome step become a near-white card with
  the float shadow (`Native.lift`); done steps fade, the rest wait folded.
- **Motion:** a panel fades in and rises 6 pt in 80 ms (`Panel.appear`, SwiftUI `.riseIn`); nothing moves with
  Reduce Motion on.
- **Live stays black:** the strip and the recording notch keep the black housing.
- Inside a panel: 12 pt in, 8 pt between, 13 pt words, rows as in the journal (`Panel.row`), buttons bordered with
  their key cap (`Panel.button`). Light key caps (`Panel.keycap`, `PanelKeyCap`) stay for keys named inside text.

## Kinds

`Kind` in `app/Look.swift` gives each kind of offer one symbol and one colour, the same at the caret, in the strip
and in the window: items (snippet, person, fact, voice, link, next message) in the accent colour, actions (action,
translate, rework) purple, a fix orange.

## The journal stream

The journal window is one calm column, at most 680 pt, search first (`app/Stream.swift`, rules
`app/StreamRules.swift`; zoom and topics in `app/StreamZoomViews.swift` and `app/StreamTopicViews.swift`).

- **Top:** the big search field with the scope menu at its start; the bar holds only Record and ⋯. Record is a
  bordered menu button; while recording it shows the title, the time, a two-bar level meter, Pause and Stop.
- **Rows:** one line each, 34 pt, one mark at the start (the kind symbol, or a picture's thumbnail in the same
  30 × 20 slot), then the text, the app, the time. Day headings while the stream is in time order; "Best matches"
  with the date on each row while words are searched.
- **An open row:** standard bordered buttons at normal size, each with its key in quieter text after the word. One
  is prominent: Insert for text, Play for audio. Delete is labelled (Pin was cut in step 17). The rest sit in More.
- **Player:** Play (prominent), back 10 s, the time, a scrubber, the length, forward 10 s, speed. The line playing
  is marked with the selection colour; a click on a line plays from there.
- **Editing:** a real multi-line field in place, Save (⌘↵, prominent) and Cancel (Esc) under it.
- **Foot:** one line: the notice with Undo, the picked rows with Combine, or what the keys do here.
- No toolbar of icons. Controls show on the open row or on hover only.

## Motion

- A chip fades in over 80 ms. Grey text has no fade.
- When a take lands, the `verified` mark draws in from left to right.
- Reduce Motion turns the motion off.

## Preview renders

The app draws its own screens with made-up data, without a microphone, an engine or your files
(`app/Preview.swift`, `UIShots.run`).

```sh
zsh scripts/look-preview.sh /tmp/drafter-look
```

The script builds a scratch copy in a temp folder whose home is an empty temp folder, renders `<out>/light` and
`<out>/dark` with `--ui-preview <dir>` (and `--dark`), then deletes the copy. It never installs or starts the app.

## Soft 2: the new look, in progress (7 December 2026)

The owner approved a new look, Soft 2: a warm cream ground (a warm plum-brown in dark), the rounded system font,
everything pressable on a hard ledge that it sinks onto when pressed, one hue per kind in round glyph chips, a tinted
lifted pill for the chosen row (never an outline), and a character, the "Short nib". It replaces the rules above
screen by screen; until a screen moves over, it keeps the look above.

- Tokens and tables: `app/Soft2Rules.swift` (every colour light and dark, radii, ledges, spacing, the type scale, the
  character's paths, states, sizes and motion), tested by `tests/soft2_rules.swift`. Soft 2 colours are fixed values
  from the design, so the "no hex palettes" rule above does not apply to them.
- Parts in SwiftUI: `app/Soft2.swift` (key cap, plain / main / ink / big / round buttons, chip, row, selection pill,
  label); the character and the menu-bar icon shape: `app/Soft2Char.swift`; entity pills and the entity card:
  `app/Soft2Entity.swift`. The same parts for drawn AppKit views: `app/Soft2Draw.swift`.
- Moved over: the clipboard picker (`app/QuickView.swift`, the boards VSoft2Quick and VSoft2Quick-alt). Render it with
  `PREVIEW_ONLY=quick zsh scripts/look-preview.sh <out>`.
- Moved over: the notch (board VSoft2Notch): the voice strip (`app/ComposerStrip.swift`, layout in
  `app/StripRules.swift`), the small record notch and the call offer (`NotchView`, `NotchOfferView` in
  `app/RecordWindow.swift`). Black with a flat top and straight sides in both themes (a 1 pt light edge in dark); the
  character, listening and calm; the bottom edge is the user's level: one smooth swell (`S2Swell` in
  `app/Soft2Rules.swift`: fast up, slow down; under Reduce Motion three still steps), moved only by the level updates
  that already arrive. Made smaller on 7 December 2026 (the owner: "it's covering half the screen"): while the user
  speaks the notch is a glance, not a reader: the housing with 50 pt a side (the 22 pt character, its eye looking
  around, left; the time right), one 12 pt line of the newest words cut at the start (fewer words, never a bigger
  notch). No state word, "into" or keys while speaking (the line says "Listening", "No microphone signal", "Can't hear you yet" or
  "Waking" before the first word). One width for the whole dictation (8 December 2026, the owner: "the sizes of all
  the notches are a little different", "one with no jump, a stronger edge, more reactive, ... smoother close"):
  listening, speaking, finishing, the draft, every receipt and a voice note's short messages are the record notch's
  width (housing + 46 a side, `StripRules.voiceWidth`; a 277 pt panel with the black 1 pt in from each side, its
  corner of 3, no fillets, as the record notch). Finishing and "In the field" are the speaking size with the state in
  the line; a draft and the other receipts only grow downward: small lines under the state line (the newest 3 in the
  journal, a draft's 4, the start cut "… "), the draft's Insert and Drop under them; a hint ("⌘Z undo", "↳ into
  Notes") sits at the line's right when it fits. Sizes on a 14-inch screen: speaking, finishing, In the field 277 by
  21-36 pt under the menu bar; on the clipboard 42; in the journal up to 74; a draft up to 124 (main's largest);
  without a housing 300 wide. The width is set at once and only the height slides (0.18 s), the drawing centred on
  the panel; "In the field" stays 1.2 s, the journal 4 s, the clipboard 3.5 s; the close is a 0.14 s fade rising 8 pt into the housing (at once under Reduce Motion). The edge:
  `S2Swell.speech` spreads the meter's speech range (0.35-0.85) over the whole travel, 3 pt at rest to 18 at the
  loudest, a narrower bump under the centre, a 30 ms attack, drawn at up to 30 frames a second and not at all while
  flat; the character's size follows the voice (1-1.12) and its eye still looks around. A recording, the offers and
  other messages keep main's (pre-Soft 2) footprint (the character and state left of the housing, the keys as small
  notch key caps right, the words in lines of 20, a calm edge of 8 taken out of main's bottom room); the record notch
  is main's band (housing + 46 a side) with a soft edge
  of 3-8 pt under it; the call offer main's 400 by bar + 46 (one row of 48 without a housing). The caps are
  `NotchCaps` in `app/NotchRules.swift`; `tests/notch_rules.swift` fails if any state is drawn larger. Render every
  state on a 1512x982 screen at true scale with `PREVIEW_ONLY=notchscale zsh scripts/look-preview.sh <out>`; the
  older `PREVIEW_ONLY=notch` shows them closer; `PREVIEW_ONLY=notchflow` renders a whole dictation frame by frame for
  each result (the frames while the height slides and while it closes included); `PREVIEW_ONLY=notchbench` prints
  what one level update costs. A strip button never takes clicks over main's size (`NotchCaps.buttonClicks`).
- Moved over: the caret (board S2Caret): ghost words in a mauve tint with a dotted line (`GhostRules.ghostColour`: a
  see-through deep tint over light fields, a pale one over dark fields, picked from the field's text colour; an
  opaque mauve when the field gives no colour), one small paper tip under the caret naming today's keys (⇥ take,
  ⇧⇥ all when there is more than one word, ⌫ back right after a ⇥ while that setting is on), a short glow on the words
  ⇥ just took (one Core Animation fade; under Reduce Motion none), the fix ghost drawn as on main ("→ word" at the
  caret, the tip only repeats it), and a word Drafter changed as grey dots with a "yours: word" tip over it (⇥ only
  while the caret is in the word). The ghost's panel keeps main's geometry and movement; only its paint changed. The
  tip and the glow are panels of their own (never key or main, never the mouse), owned by `app/Ghost.swift`; parts in
  `app/CaretSoft2.swift`, the "yours" tip in `app/FixMarks.swift`. They take the light or dark palette of the field
  under them, not the Mac's. The tip is a passing hint: placed when a ghost is newly shown, or once after a ⇥ at the
  caret the field reports (the next word, or ⌫ back), by `GhostRules.place` on the screen holding the caret (flipped
  over the caret on the bottom line, slid inside the screen's sides, left out when it cannot fit). It goes at the first
  thing that could make it stale and never follows or changes its words in place: a typed letter, a ⇥, a scroll,
  another Space, app or field, a caret jump, secure input, a new screen layout, a hide. The same events stop the glow.
  ⌫ back is named only while KeyHooks' undo record can
  still run (`KeyHooks.backLive`: no key since the ⇥, the same app and field, inside 10 s). The glow lights at the
  caret the field reports after the ⇥ (Keys.accept's place), on the same line only, and stops on the next letter, a
  moved caret or a hide. `GhostRules.takeTipEveryGhost` is the one place to turn off the take tip under every ghost
  (then a tip shows only for a fix, "yours" and ⌫ back). The "yours" tip clicks on its solid pill
  (`GhostRules.yoursHit`) and only when the mouse brought it up; brought up by the caret it takes no clicks (⇥ does
  it); with no room on the screen it is not shown and takes nothing. Another Space hides the fix marks until they are
  checked again. Secure input clears the ghost, the tip and the fix marks at every check while it is on, and drawing already on
  its way stops itself.
  Chips at the caret (map 1.4 several fixes, 1.6 snippet, 1.7 person detail, 1.8 lookup, free times) and the boxed grey
  words take the tip's paper pill on the tip drop, its tail up to the caret: a round glyph chip in the kind's hue
  (`CaretChipRules`: text for a snippet or grey words, solid for a person, main for a fix, voice for words said, link ink
  for a lookup or anything that opens), the words in 13.5/600 ink, and ⇥ on a key cap at the right end only when Tab
  takes the chip (KeyRules.tabRunsChip; a chip only a click runs shows no key). They take the field's light or dark, as
  the tip. The next-message card and the mid-line card keep their look for now. Render with
  `PREVIEW_ONLY=caret zsh scripts/look-preview.sh <out>`; `PREVIEW_ONLY=ghostbench` prints the ghost's cost per letter,
  per new ghost, per ⇥ and per fix.
  Every typing surface of the screens map (1.1 to 1.13: grey words, fix, fixed word, the chips, the next-message card,
  the lookup results, the ; lists, the marked name, which one?, context to attach) renders with `PREVIEW_ONLY=typing`;
  `PREVIEW_ONLY=typingbench` prints what each one costs to show and to draw whole.
- A known name at the caret (map 1.11) is one solid soft band, 4 pt in `--ent-u`, 3 pt under the letters (`.s2-ment`,
  `EntityDots`); two things sharing the name add a small grey 2. A word Drafter fixed keeps the grey dots, so the two
  never look alike (owner's pick through the coordinator, 14 December 2026; its own commit, so another mark can replace it).
- Moved over: capture (boards S2Capture and S2Stack). The overlay (`CaptureView` in `app/Capture.swift`): the warm dim
  (`s2pDim`), the hole ringed in paper, a dragged region's 8 knobs and its size chip, a paper hint at the top naming
  the keys that work now (space window or region, ↵ whole screen, esc), and the capture pill (`S2Pill`): a paper bar on
  its ledge, each 42 pt button a symbol over its key cap, the chosen ones lifted on the selection tint, the word in the
  tip. Its buttons, keys, words and hit areas are round 5's; the markup pill and the strip keep `app/ShotPill.swift`.
  The deck (`HandView` in `app/DeckHand.swift`): one paper panel on a 6 pt ledge (painted by a ground panel under the
  deck's window, so the window stays main's size and a click on the ledge reaches the app below); the head with the screenshot chip,
  "Shots", the count, a round + for the next shot and the close x; the selected shot open on the selection tint
  (number, time for one shot or in the number's tip for several, round Mark up, Voice, Take again, Delete, the picture, its caption; the big Copy and Insert are the
  foot's alone since 12 December 2026: with several shots the card has them as round symbols left of Mark up, with one
  shot not at all, `DeckRules.cardRow`); the others folded to 52 pt rows (number, small picture, caption, time; on hover the same actions as round symbols); the foot
  with "All N, in order", Copy all and Insert all. No click area is larger than round 5's. Pin left the deck (its
  button and ⌘P, the owner's cut on 7 December 2026); app/Pin.swift went in step 17. Not built (they need the owner): words
  under the pill's buttons, the board's K and T without words, the shot flying into the stack, "Copied" after Copy,
  the folded rows' tilt and overlap, a typed caption field. Render with
  `PREVIEW_ONLY=capture zsh scripts/look-preview.sh <out>` (the overlay, the deck, markup and the scrolling capture).
- Moved over: the record window (boards S2Recorder and S2CallStudio; `RecordView` in `app/RecordWindow.swift`, sizes
  and words in `app/RecordLookRules.swift`). On top the lid: the notch hanging inside the window (black, round top
  corners) with the character, "Recording" or "Paused", the title and the clock, its bottom edge swelling with the
  louder side on the meter's own frames (flat while paused, still steps under Reduce Motion). Under it the level bars
  and the pin, the warning, the brief, the Notes | Transcript switch, "Heard so far", "My notes" on a host card, the
  closing hint and Pause (plain) and Stop (the main button) on their ledges. Every button keeps main's action and is no
  larger than main's. Not built (new behaviour, the owner's): a time stamp per note, the "Saving to" folder chip, the
  call studio's speakers, talk time, "speaking now" and per-speaker lines, the 48 pt foot buttons. Render with
  `PREVIEW_ONLY=record-window zsh scripts/look-preview.sh <out>`; it fails if a control is larger than main's.
  The call offer's Record and Esc take clicks over main's Record and ✕ sizes at most (`NotchPlace.hitArea`);
  `PREVIEW_ONLY=record` fails if either is larger.
- Moved over: Pick parts (board S2Parts; `PickView` in `app/PickPanel.swift`, sizes and words in
  `app/PickLookRules.swift`). A paper panel on its ledge. The window is main's 640x470; the drop and ledge round it
  are a ground panel behind it that takes no mouse and no keys (`app/GroundPanel.swift`, sizes in
  `app/GroundRules.swift`), so a click just outside the card still reaches the app below and closes Pick. The idle
  filter is a keyboard hint (glyph, "/" cap, "Filter"; no field until typing starts); a row under the foot takes no
  clicks (hit areas are cut to the list). The filter field left and the five levels right as a
  segmented well (digits 1-5 as before); each piece with a tick box, a picked one on a tinted pill with its ledge, the
  row the keys act on on a soft pill (no outline, no blue); the foot on the host band with the count and the first
  line, then Copy (↵, the main button: keeps the pick as a clip and copies it, as before), Insert (⌘↵, ink) beside it,
  Keep the rest (⌥↵), Undo (⌘Z) and Marks (M). Keys, picks and what is copied, kept or inserted are unchanged
  (`zsh tests/pick_output_vs_main.sh` compares them with main byte for byte); no control is larger than main's
  (`PREVIEW_ONLY=pick` fails otherwise). Not built (new behaviour or unconfirmed keys): the title row with the clip's
  name and time, This clip | Pack of 4, numbers 1-7 that pick a part, ⌘C Copy, Return as Insert, entity pills in the
  text, the big 48 pt foot buttons, the lift and tilt of a picked row.
- Moved over: the main window's shell (board S2Journal's frame; `app/WindowRail.swift`, `app/WindowSoft2.swift`, numbers
  in `app/WindowLookRules.swift`). The same window as before (opens 1040x760, smallest 520x380, the system frame and
  shadow) on Soft 2 paper. A wide window shows the sidebar on `--host` (226 pt, 8 from the edges): the window's lights
  moved inside it (`WindowLightsPlacer` places them again after every title-bar layout; full screen is AppKit's), the character (idle, calm, 24) and "Drafter", then every page by its one name (12 December 2026: the title, the menus and Help say the same),
  and Settings and Help at the foot, each with its key cap (none for Journal, Settings, Help, nor "What Drafter sees",
  which has no room for it); the narrow rail says Links and Sees for the two long names; the page
  you are on on the flat selection pill. Below 714 pt it is main's icon rail in Soft 2 colours, so a page never gets
  less room than main gave it. Each place takes clicks over its whole drawn row at main's 42 high: page navigation is the one named exception to
  "no larger than main's" (ruling of 7 December 2026); the click check lists it and fails anything else that grows. Page heads: the
  title 28/34 800, the count after it, the page's line under it. The bar above (Back, Record, ⋯) is unchanged but for
  its hairline. First page: Snippets (board S2Snippets), the same sections, fields and buttons on `--host` panes,
  labels, well fields, pills on a ledge drawn under them, a trigger as its key cap; every control keeps main's frame.
  Render with `PREVIEW_ONLY=main zsh scripts/look-preview.sh <out>`; it fails when a control is larger than main's.
  Not built (new behaviour or the owner's): the status card "Ready to listen", the page head's search field, the
  board's list and detail layout with Copy and Insert, "Try it", the frame's own 32 pt corners and ledge.
- Moved over: Help (no board; `app/HelpViews.swift`): the same sections and text on `--host` panes, keys as key caps,
  rounded body type.
- Moved over: Dictionary (board S2Words; `app/Dictionary.swift`) and Links & Files (board S2Links; `app/LinksView.swift`):
  palette colours, panes, the search field, well fields, the chosen row and the filter on the tinted pill. Fonts, rows
  and every control that changes stored data (Learn, Ignore, Edit, Remove, Add word, Save, Undo) and every row action
  keep main's exact code for size and place: `zsh tests/window_controls_vs_main.sh` compares those views with
  origin/main after setting colours and drawn grounds aside and fails on any other difference. Not built: the boards'
  list and detail layouts, Copy and Insert on these pages. Links has no forget control today, so none was added.
- Moved over: What Drafter sees (`app/InspectorView.swift`) and Settings (`app/SettingsView.swift`, `TapeSettings`,
  `ModelSettings`, `ParitySettings`, `VoiceStyleSettings`, `ConnectSection` in `app/Connect.swift`): Soft 2 colours
  through `S2Ink` (dynamic colours with S2Palette's values), panes, section heads, the search field and fields, the chosen
  category and word on the selection pill, soft grounds without outlines. The state colours (ready, waiting, needs
  attention) stay the system's. The same rows, order, words, switches and keys; every switch, picker, slider, field and
  button is the system's or main's at main's size and place, checked by `tests/window_controls_vs_main.sh`. Not built:
  the board's moving of menu switches into Settings, panes round each Settings group, Soft 2 switches.
- Moved over: Names (`app/Names.swift`), the Tidy names and Tidy topics sheets (`app/NamesTidyView.swift`,
  `app/TopicTidyView.swift`), a name's workspace (`app/EntityWorkspaceView.swift`) and a recording's page (`DocView`
  in `app/Recordings.swift`): Soft 2 colours, the search field, pills (main's words, so main's exact size), the chosen
  kind, row, topic, tab, level and chapter and the playing turn on the selection pill; the row a merge goes into on a
  main-colour ledge instead of an outline. A recording's people and project show as entity pills (`S2EntityPill`,
  small), shown only, no click. Merge, rename, hide, tidy, archive, combine, naming a speaker and Share notes keep
  main's code for size and place (`tests/window_controls_vs_main.sh`; the two pills are its only named shown-only
  parts). Not built: a person or project page, pills on Names rows, the workspace head as an entity page.
- Moved over, step one of two: the Journal page (board S2Journal; `app/Stream.swift`, `DayFoldLine` in
  `app/StreamTopicViews.swift`, `S2Segments` in `app/WindowSoft2.swift`). The command and search field is a well (46
  high as before) that turns to the paper face on a small ledge while typing, no blue ring; the "Try" chips keep main's
  frame and words on well pills; a searched name shows as an entity pill where the line already named it, shown only.
  Day heads in the label type with the count in a small well, on the paper ground. Time-view rows keep main's height,
  places and words; each kind is a Soft 2 chip (voice, text, copied, link on their hues, a call on the record colour,
  a file on the well; a picture keeps its thumbnail); the chosen and the picked rows sit on the tinted selection pill
  with its ledge, a hovered row on the well, never an outline; the open row on the pane's face on a ledge. The foot:
  the key hints in the rounded type, Time | Topics as a well with the chosen word on a paper face (`S2Segments`, no
  larger than main's segmented control, checked by `PREVIEW_ONLY=main`), the zoom words in Soft 2 colours. The row
  actions that copy, insert, pin, delete or forget (`RowMenu`, `ActionRow`, `EditorButtons`) keep main's code:
  `tests/window_controls_vs_main.sh` compares them. `PREVIEW_ONLY=journalbench` times a scroll step on 2,003 made-up
  rows, a keystroke in the field and a keystroke in an open row's editor. Scrolling runs in alternating passes in one
  window, the rows and day heads drawn as main drew them (`StreamRowMain`, `StreamDayHeadMain`, bench only) and in
  Soft 2, three passes each (five when the first six are more than 5% apart); the preview fails when Soft 2 is more than
  5% over main's, the median of each Soft 2 pass against the main pass beside it. The open row's editor keystroke is held
  the same way, against main's rows and editor box (`TextEditorBoxMain`, bench only). To keep it there the kind
  chips are drawn once per kind and theme into kept images (`JournalChip`), a plain row draws no ground, the
  rows' and day heads' rounded fonts are made once (`JournalType`), and the label type's line height is measured once
  per size (Soft 2 colours too: kept per token and theme in `S2Kept`, tested in tests/soft2_rules.swift;
  `PREVIEW_ONLY=main` draws every token light, dark, light, dark and fails on a wrong value) (a live chip per row and the day heads' label made a step about
  15% slower than main's on 7 December 2026).
- Moved over, step two of two: the rest of the Journal (`app/Stream.swift`, `app/StreamTopicViews.swift`,
  `app/StreamZoomViews.swift`, `CommandOptions` in `app/Window.swift`). Topics and the zoom lines (sessions, days,
  weeks) in the rounded type, a hovered line on the well, the chosen line on the selection pill, the week's bars in the
  Soft 2 greys. The open row: its text and the voice and transcript lines in Soft 2 ink (the line playing and the
  searched words on the selection tint, no blue), the editor a well that turns to the paper face on a small ledge
  while typing (no blue ring), tags on well pills in main's frame, a found thing on a well, its chosen action on the
  selection pill, the picture without an outline. The Combine card on the pane's face on its ledge (`S2PaneGround`,
  shared with the open row); Go to a day and the ⌘K options on the pane's face without an outline, the chosen result
  on the selection pill, esc as a key cap; the empty state in the rounded type; Record's dot, title and time and the
  level meter in Soft 2 colours. Standard macOS buttons, menus, the slider and the link buttons stay the system's.
  The row actions keep main's code for size and place: `RowMenu`, `ActionRow`, `EditorButtons`, a transcript line
  (`TurnLine`: its Save and Cancel, main's fonts) and the Combine card (main's fonts) are compared by
  `tests/window_controls_vs_main.sh`. No action was added. The open row's order follows the rule (owner's ruling of 7
  December 2026): Copy is the main button with Insert beside it on every row that has both (typed, voice, copied text,
  links, files, pictures, code and the other copied kinds; on a row with sound Play stays main and Copy, Insert follow
  it); recordings (Copy, no Insert) and screenshots (Insert, no Copy) are unchanged (`StreamRules.openRowOrder`, a
  named ruling in the controls check). Keys stay: ⌘C copy, ⌘↵ insert, ↵ edit on a text row. Not built: the
  native menus and buttons of the foot's notice and picked bar are unchanged system controls.
- Moved over, step 16: Welcome (`app/Welcome.swift`, board S2Welcome) and the Studio, a recording's page
  (`app/CallStudioView.swift` and `DocView`'s Share notes). Welcome: the character saying hi, full and moving, 96
  (`WelcomeLook`), the title in the welcome type, the page on the pane's face on its ledge, the step you are on lifted
  on the selection tint with its ledge (never an outline), step numbers on solid, done on the ok green, fields as
  Soft 2 fields at main's sizes, the main button as main's one-key pill on the main face (`WelcomeDone`, main's frame): Next on steps 1 to 5, Done on 6
  (`WelcomeRules`, 12 December 2026). Return presses it, as its cap says (`WelcomeWindow`): not while a word is being
  composed, not in the box to try Drafter in, not in Connect a model's fields. The same
  six steps, words, buttons and keys; switches and the other buttons stay the system's. The 2 s check now redraws
  only when a permission, the engine or the connected model changed. The Studio: Soft 2 colours, no outlines (the
  stage, the notes field), the frame on screen on the selection tint with its ledge, You on solid and the other side
  on the "them" green on the timeline, Play on the main colour. One main button per surface wears the Soft 2 main
  face over the system button that keeps main's size, click area and keys (`S2MainFace`: the open row's Copy, Play,
  Share notes, Open Accessibility); `tests/window_controls_vs_main.sh` sets the painted face aside like an outline.
  The moving character runs on its own 15-a-second timer in its own hosting view (`S2Island`), not a TimelineView,
  which kept the window's update cycle going between ticks. `PREVIEW_ONLY=idle` covers Welcome: 0 layout passes in a
  window that is not key; counted as shown and key, the character alone draws 45 frames and lays out 45 times in 3 s
  (held to 15 a second). Not built (new on the board): the "Hi!" bubble, "Hi, I'm Drafter." and the board's shorter
  words, three permission cards in place of today's six steps, the big Right ⌥ key to try, the Studio's chapters and
  speakers side, entity underlines, the entity card over the page, "My notes" column, ⌘F search this recording.
- Idle cost (7 December 2026): the character is calm inside working surfaces and moves only on Welcome and empty
  states. The sidebar's and the recording window's characters are one still drawing (`S2Character.still`, no timer);
  a moving one ticks at most 15 times a second and only while its window is shown, uncovered and key
  (`S2WindowShown`), and stands still under Reduce Motion. The sidebar's selection pill moves at once (its spring laid
  the window out thousands of times per page switch). The Journal's level meter has no clock while paused; the record
  notch redraws only when its time, pause or warning changes. `PREVIEW_ONLY=idle` opens the main window off screen on
  each page, the recording window paused, the notch paused, a moving character in a window that is not key and the
  voice strip not speaking, lets each sit for 3 s and fails when any lays out or draws more than 5 times; then a real
  voice strip off screen, spoken into silence (only its time turns), and after a take's close (nothing may draw or
  keep running).
- Moved over, as far as AppKit allows: the menu-bar menu (board S2MenuBar). It stays a plain NSMenu with today's items,
  titles, keys and order; `MenuLook` in `app/MenuBar.swift` (`app/MenuBarLookRules.swift`) adds the board's marks in
  AppKit's own image column (red mic on Start meeting notes, Recent takes and Transcribe file, green copy on Clipboard
  history, plain symbols on Open Drafter and Quit) and a state light on the first line (green ready, amber starting or
  secure input, grey paused, red recording). The menu is never wider or taller than before. Not built (a custom paper
  popover would be new behaviour): the state card with the character and the next call, the four starters with key
  caps, Recent rows, Settings, the 46 pt rows, moving the switches to Settings, the nib icon (not settled). Render a
  proof with `PREVIEW_ONLY=menubar zsh scripts/look-preview.sh <out>` (AppKit draws the real menu only on screen); it
  fails if the look makes the menu larger or changes an item.
- Copy is the main button, Insert sits beside it in ink. Colour lives only in chips, the selection, the state light and
  the one main button; no gradients, no blue.
- Reduce Motion: parts sink at once instead of animating, and the character stands still (in working the ink shows full).
- Gallery: `zsh tests/render_soft2_gallery.sh <out>` draws every swatch, type role, part and character state to
  light and dark PNGs without building the app.

## Soft 2 step 17: the cuts in the app logic (owner, 7 December 2026)

The owner cut Rework, Pin, Actions and the to-do list, from the logic as well as the screen. AI summaries were on the
first list and stay (owner, 8 December 2026): the live outline, the call summary and title, Ask your notes, Share notes
and Share brief, day summaries and Topics. Each group is its own commit, so one revert brings a group back. Stored data is never deleted or migrated: old
pins, promises and action files stay on disk as they are. A freed key stays free. `tests/window_controls_vs_main.sh` names
every removed control (`removed`), and `tests/key_map.swift` (`cuts`) keeps them out of the key list and Help.

- Rework: the ⌥⇥ list on a selection (app/Rework.swift), its offline synonyms (app/SynonymRules.swift,
  engine/synonyms.py), the leftover rework mode in the clipboard picker, engine `/rework` and `/synonyms`, and the
  Settings switch. ⌥⇥ still attaches a marked name's context in AI apps. ⌫ right after a rewrite still brings the text
  back (`app/TakeBack.swift`). `engine/rework.py` stays because the pause rewrite uses it. The `rework` value in
  settings stays on disk; nothing reads it for ⌥⇥.
- Pin: the Journal row's Pin or Unpin (the open row's button, the right-click item, ⌘P and its hint), the shot row's
  Pin, the Pinned scope and its ⌘2 (⌘2 is not taken and goes on to the app; ⌘1 and ⌘3-9 keep their scopes),
  `is:pinned` in search (typed, it matches nothing and the line under the field says the filter is gone), pins in the
  clipboard picker (⌘P there now closes it and goes on to the app), the Pinned entry of the old Tape sidebar, and the
  floating shot pin (app/Pin.swift, no caller since the deck). Review of 8 December 2026: `data/quick-pins.json` holds
  its own copies of texts the history may have lost, so the picker still reads it and shows them as ordinary rows (no
  mark, no pinned-first order); deleting such a text in the Journal takes it out of the file, as before, and nothing
  else writes it. A row pinned before the cut (in that file, or a Journal draft's stored flag) keeps its guards: Tidy,
  Combine and the topic de-duplication leave it alone. It no longer ranks: the search index's pin lift and the zoom
  card's pinned highlight stay in the code, always off. Kept and asked: pinning a tag ("Pin this tag" on a Related-to
  tag) and the record window's keep-on-top pin.
- Actions: the chip actions at the caret (the engine's `/chip` ask and its action files), Ask Drafter (the ⌘K line's
  Claude Haiku reading), the calendar, reminder and free-time jobs the app ran for the engine (`/pending`, `/done`,
  `/free`, `/act` and the 1 s poll), Add to calendar and Remind on a date the found-thing reader saw, and ⌘Z in the old
  command panel. The ⌘K field stays with its one plain row: a ;snippet looked up by its exact key, inserted or copied,
  no model. Kept and asked: speaking over a selection (the cloud voice rewrite), which belongs to the `rewrite` switch.
- To-dos (promises): the engine no longer reads sent lines for promises (engine/promises.py and its `/promises`,
  `/promises/done`, `/promises/drop` routes), the Open Promises list on the Snippets page, a name's Promises tab in its
  workspace (Share notes keeps role, facts and links), the today thread's open promises and their 30 s poll, and the
  pre-meeting "5-second brief" on a call, which showed open promises only. `data/promises.json` stays on disk, unread.
  A call's summary and its to-dos belong to the AI summaries, which stay.

## Soft 2: the Recordings page (owner, 8 December 2026)

A place in the sidebar after Journal, with no key (today's app has none for recordings), opens a full page of every
call and long note, newest first, grouped under the Journal's day heads. A row is the Journal row's look at its 34 high
(the kind chip, the title, the length or "recording" while live, who or which app, the date and time); the whole row
opens the recording's page, and Esc or Back there comes back to the list. No new store and no new read: the page shows
what `WindowModel.readDocs` already reads (`app/RecordingsPageRules.swift`, `tests/recordings_page_rules.swift`). No
search on the page (the list code has none). The empty page shows the character, still. `PREVIEW_ONLY=recordings` draws
it with made-up recordings; `PREVIEW_ONLY=idle` holds it at 0. The narrow rail fits the word "Recordings" by letting a
long label shrink to three quarters; the shorter words are unchanged.

## Soft 2 step 18: the unhappy states (12 December 2026)

Empty pages and errors, on the board S2Unhappy's idea: the character says which kind of trouble it is, the words stay
the app's own. `app/UnhappyRules.swift` (tested by `tests/unhappy_rules.swift`) reads a short message and says whether
something did not work, there is nothing, or all is fine; `app/Unhappy.swift` holds the parts (`S2Empty`, `S2Notice`,
`S2ListStatus`, `S2StateLight`, `S2UnhappyMark`, and `S2UnhappyDraw` for the AppKit surfaces). They only show: no
button, key or click area. The character is one still drawing everywhere, full on an empty page, calm beside an error.

- Empty pages: nothing there yet is asleep (64 pt: the Journal, Recordings, Links & Files, the clipboard picker; 48 in
  Names, Dictionary and the sheets), nothing found looks around (48), nothing left to tidy smiles. Both drew a
  blank list before; they now say the Journal's "Nothing here" and "Nothing matches".
- Errors in the windows: the calm character (24) stands before a line that says something did not work (the Journal's
  notice, which ticked "Could not save" before; Names, Dictionary, Links & Files, the workspace, notes, Snippets, Connect
  a model, the model picker, Welcome), in place of the orange dot over Settings' permissions (24) and on What Drafter
  sees (32), over a recording with no words (40) and in the record window's warning. An engine that failed says "Engine
  not running" and "Not running" ("Engine loading" and "Loading" before), and Welcome stops its spinner for it.
- The notch, the picker's foot and the corner: a notch message gets its tick only when it went well; one that says
  something did not work has the calm character, "No recent voice note" and its like the looking-around one. No
  microphone signal, words left on the clipboard for want of a field, and the record notch's warning (a "⚠" before) have
  it too. The short line at the screen's top right ("Text has changed", `Ghost.flash`) sits on a paper capsule
  (`S2Toast`) where it was grey text on the wallpaper; it still goes after 1.6 s and never takes the mouse.
- A nearly full or full disk uses the same warning line, message and corner capsule (docs/voice-and-calls.md, A full disk).
- Typed words that could not be saved: the record window shows the warning line over My notes (the box stays as it is);
  elsewhere the line says they are on the clipboard (record-window-notes-unsaved, toast-notes-clipboard in the unhappy previews).
- The window's status messages ("Could not combine", "This recording has no audio to play") show in the Journal's notice,
  and on the other pages as the same line on a capsule at the bottom (`PageNotice`), 8 s. A line that ends in "…" has no
  tick. Playback, the picked rows and the command list keep their own places (`NoticeRules`).
- `PREVIEW_ONLY=unhappy` draws all of them with made-up words; `PREVIEW_ONLY=idle` holds the empty pages at 0;
  `tests/window_controls_vs_main.sh` names each changed line and refuses one that holds a control.
