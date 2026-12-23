# Testing

What has been tested on a real Mac, what still has to be, and how. `swift test` covers
the cape format, the importers, editing, the history and the rules the engine and CapeKit
share. It can't touch the window server, so applying, resetting and the login agent need
a manual test. What these tests found out about macOS is in [NOTES.md](NOTES.md).

## Tested

**On macOS 15.6 and 27.0.1:**

- Applying and resetting capes, from the app and with `mousecloak`, including capes with
  more than 24 frames and with `ArrowS`/`IBeamS`. On macOS 27.0.1, reset brings back the
  standard arrow and I-beam.
- Opening `.cape` files from Finder; the library window stays open.
- Left-handed mode with a cape applied.
- Cursor sizes, measured with `Scripts/cursor-size-probe.swift`.
- Reset Colors in System Settings, to compare with Mousecape's reset.
- Unregistering (`Scripts/unregister-probe.swift`, on macOS 15.6 and 27.2.1): a cursor
  that another, finished process registered can't be removed with the non-global flag,
  but can with the global one ([NOTES.md](NOTES.md#registrations-last-for-the-session)).
  On macOS 15.8.3, names under `com.apple.coregraphics.` can't be removed with either.
- Frames picked by time (on macOS 15.8.3): Open Hand in the Miku cape, 8 frames with
  short steps, becomes 72 frames and plays as fast as the original, in Choose Frames and
  applied.
- The frame limit (`Scripts/frame-limit-probe.m`, on macOS 15.8.3 and 27.2.1): the
  public call refuses 25 frames or more, the internal IPC call it wraps registers 100
  ([NOTES.md](NOTES.md#frame-limit)). With `--play`, an arrow with 48 numbered frames
  plays all of them on screen.
- Long animations in the engine (on macOS 15.8.3 and 27.2.1, left-handed mode on): a
  cape with a 48-frame arrow applies with all 48 frames to `Arrow`, `ArrowS` and core
  cursor 0 and counts 1 to 48 on screen (mirrored); with `FrameDurations` alternating 2
  and 1 jiffies it applies 72 frames of 1/60 s; with `MOUSECAPE_SHORT_ANIMATIONS=1` it
  falls back to 24 frames; reset afterwards brings back the arrow.
- The app with long animations (on macOS 15.8.3): a 48-frame cursor has no warning and a
  frame stepper; a 300-frame one says it is reduced to 150, offers "Reduce to 150", and
  the frame chooser keeps every 2nd frame (150), with "Spread 256 evenly" and "First 256".
- Hostile capes and the reset (on macOS 15.8.5, with `mousecloak`): a cape whose cursor is
  named like a backup is refused and changes nothing; a cursor under a made-up name is
  gone after a reset; a reset whose arrow fails (simulated) keeps all nine backups, and
  the next one brings everything back; six applies and resets, three at a time, leave the
  backups as they were.
- Homebrew (on macOS 15.8.3, Homebrew 7.0.16): installing 3.4.0 from the tap, then
  upgrading to local test builds whose cask runs `mousecloak --repair-agent`: the old
  version's uninstall removes the agent's plist, the new version writes it again for
  `/Applications/Mousecape.app` with the new build. Homebrew's sandbox refuses
  `launchctl bootstrap` (error 5), so the agent starts only at the next login or when the
  app opens; run outside the sandbox, `--repair-agent` loads it at once. `brew uninstall`
  removes the app, the agent and its plist and keeps the setting.
- Import densities (on macOS 15.8.3): Bibata Modern Classic Regular for Windows (files
  up to 128 px) imports with 1x, 2x and 4x (the arrow 19 × 22 pt with 76 × 88 px), its
  busy cursor with 3x (96 px frames), and applies with all of them. Its Large and
  Extra-Large versions have the same image sizes with larger artwork.
- The agent from a copy (on macOS 15.8.3): `--repair-agent` moves an agent that ran from
  the bundle to `~/Library/Application Support/Mousecape/Agent/<bundle id>/mousecloak`,
  which then applies the cape; `lsof` finds no Mousecape process in the bundle. A test
  agent whose app doesn't exist removes its plist and copy and unloads itself after a
  minute. With the cask: install, upgrade and uninstall need no password, and uninstall
  removes the copy. Not tested yet: moving the app in the Finder with the agent on.
- For the probe on another Mac, copy the built probe and
  `Scripts/frame-limit-test.sh` there and run the script in Terminal; it writes
  `frame-limit-report-<build>.txt` next to itself.

**On macOS 27.3 (26C62):**

- The frame limit (`Scripts/frame-limit-probe.m`): unchanged, the public call refuses 25
  frames or more, the internal call registers 100 and reads them back.
- Unregistering (`Scripts/unregister-probe.swift`): unchanged, the global flag removes
  another process's cursor; names under `com.apple.coregraphics.` can't be removed.
- `mousecloak --list`: the same 11 system cursors as on 27.0.1. After the update's
  restart the agent applied a cape with a 36-frame Wait cursor (long animations work).
- `mousecloak --reset` and `--apply` with left-handed mode on: Apple's cursors come back
  (Wait with its 30 frames), and the cape applies again.
- Not tested yet on 27.3: display changes with the agent, the cursor size probe.

**On macOS 27.2.1** (the build released as 3.1.0):

- Applying a cape: the arrow and the I-beam are the cape's in Finder, Safari, Terminal
  and text fields, also in left-handed mode (mirrored). Reset brings back Apple's.
- Display changes with the login agent on: after a change of resolution or monitor, the
  cape and a cursor size above 1x come back.
- Several duplicates in one import are asked about one after the other.
- After an import, the sidebar shows the imported cape with the top row whole.

**On macOS 27.0.1:**

- With a cape applied, browsers show the cape's pointing hand over links, window edges
  show its resize cursors, and the cursor over the Dock is right. A newly applied cape
  shows without moving the mouse. (On macOS 15.8.2 the Dock's resize cursor stays
  Apple's; not followed up, since older versions are no longer a focus.)
- Image densities ([NOTES.md](NOTES.md#which-image-macos-shows)): a test arrow with 1x to
  10x images in different colours shows which one macOS picks at each cursor scale. Capes
  with 3x images (MaCursor's Softglow) and with fractional point sizes (Anya) apply without
  an error, look sharp, keep their transparency, and click where they point, although
  Mousecape marks them red.

**On macOS 15.8.4:**

- The MaCursor Gallery: the menu at the top left switches to it; it lists 102 themes
  with their pictures and creators, "No licence named" and no order menu. A search for
  "haand" finds Haand; a double-click installs it (6 cursors, "From MaCursor Gallery")
  and marks it Installed. The cape's `Source` holds `macursor`, `Haand`, the file name
  and the SHA-256. All 102 index entries pass the checks; Haand, Bibata Modern Ice and
  Anya convert without leaving out a cursor.
- MaCursor Gallery dates: Newest puts alex, Cocoa, Luxus3-Hand, Mocha and Rusty
  (28 Nov 2026) first, then the M3E themes (20 Nov 2026), each with its date. Reading the
  history took 7 requests to api.github.com; the next launch took one.
- New marks: with Mocha, Rusty and Cocoa removed from the stored visit, those three show
  New. On opendesktop.org, with the last visit set 30 days back, the themes added since
  (Bibata Aurora, HEXMask Frost, Rosier Emerald, …) show New. On a first visit nothing
  does.

**On macOS 15.8.3:**

- The online gallery: it lists the 1238 themes on pling.com with previews and licences;
  a search for "bibata" shows the Bibata variants; a theme's details show its previews,
  files and link. A double-click on Sweet cursors installs it (37 cursors, author
  eliverlara) and brings the library forward; installing it again asks whether to
  replace it. The download's temporary folder is gone afterwards. ⌘Z in the gallery's
  search field leaves the library alone. Edit → Find (⌘F) puts the focus in the
  gallery's search field and is disabled in the library window. Installing Sweet cursors
  again and choosing Replace marks it "Installed" in the grid and in its details, with
  "Show in Library" and "Install Again".
- Gallery preview: Preview… in the context menu of Sweet cursors (whose picture shows
  only a logo) shows its 37 cursors, animated; Bibata Extra (several files, about a
  minute to download) shows a menu of its versions, named by folder, kind and file. Preview… next to the file in the details of McMojave
  cursors opens on top of the details; a click next to it closes only the preview, and
  Install there adds the cape, closes both sheets and brings the library forward.
- Gallery updates (simulated: a wrong checksum in `Gallery.plist` and the arrow's hot spot
  moved in the installed cape): Sweet shows "Update Available", also under Installed;
  the comparison lists only the arrow's hot spot (9, 9 → 4, 4); Update saves it, keeps
  the cape's name, records the new checksum and puts the previous state in the history.
  With an unchanged cape the comparison says "Nothing Changes", and Mark as Up to Date
  removes the mark without a new history entry.
- The source in the cape: installing Sweet writes `Source` (site, ID, page, file, MD5)
  into the cape file, and the cape's page shows "From pling.com". A changed MD5 in the
  file shows as an update; Mark as Up to Date writes the new MD5 into the file and its
  original, so the cape stays byte-identical to its original (not edited).
- Versions of a theme: Install on Bibata Modern Classic downloads both files and asks
  between four versions: the Linux theme (suggested, first, 37 cursors, arrow 24 × 24 pt)
  and the Regular, Large and Extra-Large versions from the Windows zip (28 cursors,
  arrows 18 × 22, 22 × 26 and 26 × 32 pt, 4 cursors left out). The sample cursors show
  the sizes; cursor count and size are bold, sharpness and animation not. Installing
  Large alone writes `Variant` into its `Source`; asked again, Large is marked
  "Installed". The details say Install Again only on the installed file. The update
  comparison of the Linux version still works.
- Several versions at once: ticking Linux (installed) and Large shows "Install 2
  Versions"; one question asks to replace the Linux cape, and Replace keeps both capes
  with their `Variant`. Opening Bibata's Windows zip asks in the library window; Select
  All installs Regular, Large and Extra-Large as three capes, and one message names the
  four cursors each leaves out. Opening it again with all three asks once ("Replace 3
  Capes?"); Replace keeps three capes, Keep Both adds three more ("… 2").
- History limit in Settings: switching between "By number" and "By disk space" keeps
  each value; lowering the number to 1 moves the older saved state of Large to the
  Trash right away (original and newest state stay), and the space shown drops from
  4.4 to 3.9 MB. "Up to 1 state" is singular. Below the limit, Settings names the
  fullest history: "Most saved states now: 1 of 20, in “…Large Cursors”", or by space
  (set with launch arguments, not stored) "Largest history now: 494 kB of 10 MB"; then
  "All histories together take 3.9 MB, originals included."
- Importing again keeps the history: replacing an edited Large cape ("Large edited")
  leaves the old original and the edited state as saved states in its `Versions`
  folder, and the import becomes the new original (the cape isn't marked edited).
- Undo in the editor: typing a name and ⌘Z in the focused field gives back the old name
  in one step; the menu says "Undo Name", and ⇧⌘Z types it again. Removing the I-beam
  and ⌘Z brings it back and shows it. Cancel still asks before discarding.
- Undo of Move to Trash: the cape and its history folder come back; Redo moves them to
  the Trash again, and Undo again puts them back.
- `mousecloak --create` on a folder with a 1x/2x arrow and a six-frame Wait sheet: in a
  script (no terminal) it takes the options and defaults, and the cape applies; in a
  terminal it asks for the hot spots, the frames of the tall sheet and their duration,
  repeats a question after a wrong answer, and takes the default for an empty one.
- Reset removes the backups it restored (none are left after `mousecloak --reset` with
  left-handed mode off), and the next apply backs up again.
- The original Mousecape's arrow backup without one for `ArrowS` (simulated: a backup of
  the arrow and an `ArrowS` with its own hot spot, registered by a helper): applying a cape
  backs up `ArrowS` anyway, and a reset brings back that `ArrowS`, not a copy of the arrow.
- A variant a cape registered (`ArrowS` from `ArrowS-Test.cape`) can't be removed; reset
  gives it the default arrow.

**On macOS 15.6:**

- Login agent after an update: the first start of a build whose plist has no build number,
  or another one, restarts the agent (new process, build in the plist), also with the new
  build at the old one's path; starting the same build again leaves the agent running.
- Several duplicates in one import (two `.cape` files and two MaCursor themes already in
  the library): the app asks about each in turn; Cancel, Replace and Keep Both each do
  their part, and the questions stop after the last.
- Display changes: switching the resolution and back makes the login agent apply the cape
  once per change (it did twice before).
- `mousecloak --export` of a cursor capture (TIFF images) and of Svanslös (PNG) writes
  only PNG files, one per image.
- The sidebar scrolls to an imported cape that lands outside the visible part (at the
  top or the bottom of a long list); clicking a visible row doesn't move the list.
- Core cursors 0 and 1: applying a cape with only an arrow registers its images as
  `com.apple.cursor.0` too, mirrored like the arrow in left-handed mode; a reset removes
  that registration again (both checked with `mousecloak --dump`).
- The editor lists Softglow's 3x images under the wells; Softglow is no longer marked
  red.
- MaCursor themes: all 87 `.cursor` files in MaCursor's repository convert; 13 of them get
  warnings about image sizes the cape format doesn't know. Two opened with "Open With"
  land in a throwaway library with name and author; MD3E Cursors applies, its 280-frame
  Wait cursor reduced to 24.

- Double-clicking a cape in the sidebar applies it; a single click only selects it, and
  the context menu still works.
- Re-apply at launch: with the macOS cursors on screen but a cape marked as applied,
  starting the app applies that cape (checked with `mousecloak --list`).
- The login agent re-applies the cape and the cursor size when it starts (as at login)
  and after a display change (simulated by switching the resolution). It keeps running
  across rebuilds without the app being opened.
- Left-handed mode without a cape: reset, the Settings switch, and the agent at start and
  on display changes all mirror the macOS cursors.
- Left-handed settings per cursor: a cape with an automatic arrow, an I-beam set to
  *Mirror*, an open hand set to *Don't Mirror* (normally mirrored) and a pointing hand
  with own images registers exactly that (checked through a cursor dump: images and hot
  spots).
- Capture Current Cursors: the capture has no problems and applies.
- The editor: setting the hot spot by click, Choose Frames, saving; resizable sheets.
- Sheets (macOS 15): the editor can't be dragged below 860×540 (before, down to 6×1); the
  details of a gallery theme grow and shrink to 620×520. A click in the window next to
  them closes the details and an unchanged editor; an editor with a change stays open,
  and closes again once the change is taken back. A click in the title bar leaves the
  sheet open.
- Mirrored animations backwards (left-handed mode, Obsidian applied with mousecloak -a):
  the log says "Playing com.apple.cursor.4 backwards" and the same for Wait; no errors.
  Not yet looked at on screen whether the spinner now turns the drawn way, nor the
  editor switch with a real cape.
- Gallery order: Newest chosen, the app quit and opened again: the gallery opens with
  Newest, the cards show the dates added.
- Selection after Move to Trash: Geared Brass 64x (third) → McMojave Cursors selected;
  Svanslös Blue (last) → Obsidian; ⌘Z twice brought both back.
- HiDPI from the images: Obsidian, broodwar and both Geared (1x only) no longer show
  HiDPI, McMojave (1x and 2x) still does; the editor says "Yes, sharp on Retina displays"
  for McMojave.
- Geared (opendesktop.org 2358112, six .7z files): Choose Versions… in the details shows
  all six after about 6 seconds; Brass 32x and 64x installed side by side, and the
  download folders were gone afterwards. Before the fix it never finished (dnd-ask holds
  its last frame for 2,000,000,000 ms). The wait on error 429 is covered by tests only;
  the error didn't come again.
- Cursors as applied (left-handed mode on, Obsidian): the library shows Arrow, the hands
  and Copy mirrored and Help not (the one the warning names), the sidebar's arrows
  mirrored too; Show cursors as applied off shows them as drawn at once. Not yet looked
  at: the gallery preview, and a cape with own left-handed images.
- Gallery author filter: More by vinceliuice shows his 9 themes with "Themes by
  vinceliuice" at the top; Installed then shows only McMojave, and the x shows everyone's
  again. Under Installed, "supermario" finds Miku Cursors by its author. The author link
  in the details of Hatsune Miku Cursors leaves the search and shows all 161 themes by
  pxryzl. A search typed right after opening the gallery ("miku") finds its 6 themes.
- History with Previous (Obsidian saved twice, HiDPI off and on again): Current shows
  HiDPI – → ✓ against the saved state, the saved state ✓ → – against the original, and
  the original "Nothing came before Original."
- Simp1e Cursors (49 files): Install offers 96 versions (48 files, and 48 again from
  Simp1e-All), named without quotes, with the text to compare the cursors shown.
- Which Version (Bibata Extra, 16 versions) grows with the sheet and shrinks to 660×420.
- The editor reopens at its last size (1020×669) without a visible resize: every resize
  happens while the sheet window is still hidden.
- Windows cursors: a theme `.zip`, a theme folder and a single `.cur` import; the
  converted animated theme applies.
- Capes drawn for the left hand (macOS 15.8.3, left-handed mode on): a copy of
  Svanslös Blue with every image flipped and the hot spots moved (arrow 15,4 of 20×24)
  applies unmirrored, the registered arrow keeps 15,4 and Wait 23,4; the 3.2.0 engine
  turned it back to 4,4. The plain Svanslös Blue is still mirrored (arrow 4 → 15). The
  editor shows the arrow pointing to the top right in the left-handed preview, and
  "Automatic (Don't Mirror)" with the explanation.
- Online gallery order: Newest shows the date added on each card (Claude Cursors, Nov 23,
  2026 first), Highest Rated the rating (Bibata Modern Ice 9.2 first), Most Downloaded
  the downloads. Recently Updated shows the date of the last change (Horse Cursor Theme,
  added in August, second with Nov 21, 2026). The details show "rated 9.2 of 10" and "added Oct 30, 2017" on a
  second line without wrapping.
- CPU use while open (on macOS 15.8.3 in a VM): before, 5 to 6 % with Obsidian or
  Svanslös Blue selected, also while the app was hidden, and 0 % with an empty library.
  With the previews played by Core Animation, 0 % for both; the previews still animate,
  and clicks and the context menu on a sidebar preview still reach the row.

## Still to verify

- [ ] **Closing sheets by a click next to them** on macOS 27, and for Which Version,
      Update, History and Choose Frames (Choose Frames stays open once other frames are
      picked).
- [ ] **Unregistering `com.apple.coregraphics.` names on macOS 27.** Run
      `Scripts/unregister-probe.swift`: its second name should stay registered, as on
      macOS 15.8.3.
- [ ] **Backups with the original Mousecape on macOS 27.** Apply a cape with the original
      Mousecape, then one with this version, then reset: `ArrowS` and `IBeamS` should come
      back as the system's (`mousecloak --list` shows a backup for them while the cape is
      on). Simulated on macOS 15.8.3 only (above).

- [ ] **A real login with a cape applied**, ideally on macOS 27. The agent's part is
      checked on macOS 15.6 (see above), but not a real logout and login.
- [ ] **Wait backup in a fresh session.** Reset backs up before restoring, so the first
      apply after a login should save the real beach ball. After the next login on macOS
      27, apply a cape and check `mousecloak --list`: the Wait backup should read
      24x24 pt, 15 fr (the 30-frame system cursor, reduced), not 28x40.
- [ ] **Left-handed mode without a cape on macOS 27.** Checked on macOS 15.6 only.
- [ ] **Own left-handed images on macOS 27.** Checked on macOS 15.6 only.
- [ ] **Images in the editor:** drop a PNG from Finder into a scale well, and use
      "Choose Image…".
- [ ] **Windows cursors in the editor:** drop a `.cur`/`.ani` on an image well.
- [ ] **MightyMouse import** with a real `.MightyMouse` file (none at hand).
- [ ] **Linux (Xcursor) themes:** import a theme folder and a `.tar.xz`, then apply the
      cape. Covered by `swift test` only.
- [ ] **Archives other than `.zip`:** `.7z` and `.tar.*` are covered by `swift test` only,
      `.rar` not at all (`tar` can't create one for a test).
- [ ] **History:** compare two states, Restore This Version, Remove Saved States… and
      Revert to Original… in the app. Covered by `swift test` only.
- [ ] **Dropping an archive with versions** on the library window. Opening it with the
      app is tested (above); a drop takes the same path.
- [ ] **History after importing again:** the History sheet of a replaced cape should list
      the old original and the edited state, and restore either. The files are checked
      (above), not the sheet.
- [ ] **Fast user switching** in left-handed mode with a cape applied: switch to another
      user and back; the cape should still be there and marked as applied. Only the check
      of the user name is covered by `swift test`.
- [ ] **The new reset on macOS 27**, with `ArrowS`/`IBeamS` registered: apply, reset, apply
      another cape, reset; `mousecloak --list` should show the system's cursors.
- [ ] **macOS 26.** Tested on 15.6 and 27.x only.

## Tools

- **`mousecloak --list`** shows what the window server has registered for every cursor
  (size, hot spot, frames, pixel sizes), the backups, and the window server's own cursor
  names. Compare it before and after an apply or reset.
- **`MOUSECAPE_LIBRARY=/some/dir`** points the app at a throwaway library.
- **`Examples/ArrowS-Test.cape`** replaces only `ArrowS` with a magenta arrow marked "S".
  Apply it to see whether apps show `ArrowS` or `Arrow`, then reset: the normal arrow
  should come back.
- **`Scripts/cursor-size-probe.swift`** measures the size macOS really draws cursors at.
  Run it on each new macOS version.
- **`Scripts/unregister-probe.swift`** checks whether a process can remove a cursor that
  another process registered.

## Test themes

Themes from [EXAMPLES.md](EXAMPLES.md) that exercise less common paths:

- **Many frames:** animated `.ani` themes from the RW Designer library can have more
  than 24 frames, which macOS's registration call refuses and Mousecape reduces.
- **Long Linux animations:** Bibata's busy cursors have 54 frames, apple_cursor's 40.
- **Left-handed variants:** Bibata's `-Right` packages are drawn for left-handed use;
  compare them with Mousecape's own mirroring.
- **Large collections:** Microtribute/mac-cursors and KingJayan/mousecape-cursors import
  dozens of capes at once.
- **File names with UUIDs:** GinoXiscatti/MacOS-Cursors-Collection, for the library's
  renaming to `<identifier>.cape`.
- **Size folders and `.7z`:** windows-cursors-modern keeps each size (`x1` … `x5`) in a
  folder of its own; the import should take the largest.
- **MightyMouse import:** the Macintosh Repository cursor packs, once unpacked.
