# TODO

Open work, known issues and ideas for this fork. [CHANGES.md](CHANGES.md) records what is
already done, [TESTING.md](TESTING.md) what has been tested and what still needs a test on
a real Mac.

## Known issues

- [ ] **Blocking work on the main thread.**
  - Applying runs there, so a large cape can freeze the UI for a moment. SnowGlow-aww
    decodes each cursor's images on all cores into premultiplied BGRA, the window
    server's own layout, before registering them in order: 0.40 s → 0.16 s for 52 cursors.
  - A library reload parses every cape fully (often several MB each). It happens at
    launch, when the app comes to the front and the folder changed, and after every save,
    import, gallery install or update, Move to Trash, Undo and Restore, so a big library
    stalls each time. Load the metadata first and the images on demand, and after a change
    made in the app read only the cape that changed.

- [ ] **Custom cursors fall back to the system's on a MacBook Neo** (`Mac17,5`, macOS 26),
      reported to MaCursor (issue #30, fixed by PR #47). The custom cursor shows only near
      the screen edges, during screen recording, or at a large pointer size. MaCursor's
      fix pads every frame with transparent space to the right and bottom, to at least
      96 × 96 points at 1x, keeping artwork, hot spot and timing; on by default, only on
      that model. Not checked here: no MacBook Neo at hand, and unknown whether macOS 27
      still does it. GPL-3.0, so only the idea. Our padding would go in the engine at
      apply time, not into the cape. KKKKeybird confirmed the fix on a `Mac17,5` for
      sdmj76/Mousecape-swiftUI (PR #42, issue #40: the cursor turns into the system's
      arrow as soon as it moves); its v1.3.0 pads to 96 × 96 points, on by default on
      that model.

- [ ] **The cursor scale after waking from sleep.** wayou/Mousecape-TahoeSupport says the
      window server puts back its own scale on wake, so its agent sets the user's scale
      again on `NSWorkspaceDidWakeNotification` (at once, after 1 s and after 5 s) and
      also checks it every 2 s. Our agent sets it only on display changes and at login.
      Test on the real Mac (the VM doesn't sleep properly) whether macOS 27 resets it on
      wake without a display change; if so, listen for wake too, which is cheap. A
      two-second poll only if wake isn't enough. Original licence: code may be taken.

- [ ] **Themes that aren't built yet: xcursorgen sources.** Old themes on opendesktop.org
      ship the sources that `xcursorgen` builds Xcursor files from, not the files: PNGs
      and one config per cursor, plus an `install.sh` or `Makefile` that runs
      `xcursorgen` on Linux. CursorCraft (opendesktop.org 999810, `src/*.cfg`) and The
      Neverhood (999267, `neverhoodCursor/src/*.conf`; its `.icons/*/cursors` folders
      are empty until `make` fills them) fail with "no cursor theme found". A config line
      is `size xhot yhot file.png [delay-ms]`, one per image and frame, and the config's
      name is the cursor's (`left_ptr.cfg`), so the files map onto `XcursorTheme.macNames`
      and can go through the same path as Xcursor images (`Xcursor.capeCursor` works
      from a list of sized, timed images). Aliases the install script makes with `ln`
      are missing; the base names usually cover macOS's cursors. The Neverhood also has
      colour variants (`png`, `pngOrange`, …) that its Makefile swaps in; take `png`
      first, perhaps the others as versions.
- [ ] **Hyprcursor importer.** Hyprland's own format, as in FrierenBLZ-hypr.zip (Frieren
      [Animated], opendesktop.org 2355662): a folder with `manifest.hl` (or
      `manifest.toml`, naming `cursors_directory`) and one `.hlc` per cursor, itself a
      zip with `meta.hl` (or `meta.toml`) and the images. `meta.hl` gives the hot spot as
      a fraction of the size (`hotspot_x = 0.0`), one `define_size = <size>, <file>,
      <delay-ms>` per image and frame, and `define_override` for more names. The names
      are Xcursor names, so the same mapping applies. Images are PNG, or SVG with size 0,
      which needs a check whether macOS 14 draws SVG well enough without a package.
      Such themes nearly always come with an Xcursor file too, which installs already;
      until then, say "Hyprcursor theme" in the details and in the error instead of "no
      cursor theme found". Shares the image list with the xcursorgen importer above.

## Build and release

Apple silicon only, on purpose. Apple's support for Intel Macs ends soon, and fewer of
them are in use every year, so this version puts no more work into the old architecture:
there is no x86_64 build.

- [ ] **CI.** A GitHub Actions workflow running `swift test` and `Scripts/build-app.sh` on
      a macOS runner.

## Features and ideas

- [ ] **Backwards when mirrored, for all capes and per cape.** Today only each cursor has
      the setting (`ReverseWhenMirrored`). Add one in Settings for all capes and one per
      cape; a cursor's own setting overrides its cape's, and a cape's overrides the one in
      Settings.
- [ ] **Localization**, String catalogs (`.xcstrings`) need
      `xcstringstool`, which the Command Line Tools don't include. Use plain
      `Localizable.strings` with SwiftPM resources instead, or compile the catalog on CI.
- [ ] **Export a cape as a MaCursor theme** (`.cursor`). Import exists
      (`MaCursorTheme`); writing is the same mapping the other way round.
- [ ] **Export a cape to a folder of PNGs.** The engine can already do this
      (`exportCape`, `mousecloak --export`); only the UI is missing. Also allow dragging a
      cape out of the window to share it.
- [ ] **Easier animated cursors.** Build the sprite sheet from several single-frame images
      or a GIF, so nobody has to stack frames by hand.
- [ ] **Theme import follow-ups.**
      - Windows packs with colour variants in one folder (`normal-select_black.cur`,
        `…_white.cur`): the first by name wins. Detect the variants and ask.
      - Xcursor themes that `Inherits=` another theme for missing cursors: the inherited
        theme isn't there on a Mac, so those cursors stay macOS's. Could fall back to a
        theme in the same archive.
      - KDE's SVG cursors (`cursors_scalable/<name>/metadata.json`, Plasma 6): prefer
        them to the theme's Xcursor files. macOS cursors are bitmaps, so they become
        images at fixed densities anyway, but Xcursor files usually end at 48 to 96
        pixels: Mousecape then makes up to 4x, and at a large Cursor size (4 makes a
        24-point arrow 192 pixels on a Retina display) macOS enlarges the largest image
        and the cursor turns soft. From SVG, 5x and 10x come out sharp. First check
        whether macOS 14 draws these SVGs well enough by itself; if not, weigh a library
        (CLAUDE.md). Hyprcursor themes can hold SVGs too and would share this.
      - `.tar.zst`: the system's libarchive has no built-in zstd.
- [ ] **Frame chooser follow-ups.** Drag across the filmstrip to select ranges; show the
      gap pattern of the kept frames; open it straight from the library's problem banner.
- [ ] **Set the left-handed mode for several cursors at once.** Kiriko needs it for about
      ten.
- [ ] **Discover cursor variants instead of listing them.** `CGSCursorNameForSystemCursor`
      returns the window server's own cursor names (learnt from Cursie). Up to macOS
      27.0.1 that is exactly the set the fork handles today
      ([NOTES.md](NOTES.md#system-cursor-names)). When a future macOS adds more, use this
      list for backup, reset and syncing instead of the fixed one.
- [ ] **Gallery follow-ups.** More sources than opendesktop.org and the MaCursor Gallery.
      cursors-4u.com (SkillzNoLogic/Mousecape-modern's "Explore") was checked on
      2026-12-20 and left out: it sits behind a Cloudflare challenge, so only an embedded
      web view could use it, which would bring the site's scripts and trackers into the
      app and break the gallery's rules (CLAUDE.md, "Security posture"). Its files are
      mostly single cursors for web pages and Windows; downloaded in a browser, they
      import already. MaCursor's gallery is a GitHub release we use without an agreement:
      if its `gallery.json` changes shape, the gallery shows an error or leaves out the
      entries it can't read, never wrong links.
- [ ] **Follow the system's pointer colours.** System Settings → Accessibility → Display →
      Pointer outline and fill colour (`cursorIsCustomized`, `cursorFill`, `cursorOutline`
      in `com.apple.universalaccess`) change only Apple's own cursors. wayou/Mousecape-
      TahoeSupport tints a cape at apply time: dark pixels take the fill colour, light ones
      the outline colour, blended by luminance, the wait cursor left alone; or own colours
      per cape. The agent would have to poll, since no notification tells about the
      change. Original licence: code may be taken.
- [ ] **Hide the pointer while applying and resetting** (`CGSHideCursor`, then
      `CGSShowCursor` only if hiding worked), so the cursors in between never show.
      sdmj76/Mousecape-swiftUI does it (no clear licence: the idea only). Needs a look on
      a real Mac first whether we flicker at all.
- [ ] **Comments and reviews in the gallery.** The API gives them without logging in:
      `GET https://api.pling.com/ocs/v1/comments/data/1/<theme id>/0?format=json`
      (`&page=`, `&pagesize=`; type 1 is the only one it supports). Each comment has
      `id`, `user`, `date`, `subject`, `text`, `childcount` and `score`: a review is a
      comment with a score (100, 90, … for 10, 9, …; the subject is "Awesome",
      "Excellent" …), a plain comment has `score: null`, and replies come nested under
      `children.comment`. WhiteSur (1411743) returns 21 top-level comments with replies
      (the theme's `comments` field, 28, counts the replies too); Frieren (2355662)
      answers "comment not found" although its field says 9, perhaps the same reason
      its page is a 404. Show them in a theme's details, reviews with their stars first;
      texts are untrusted (plain text only, cleaned like descriptions). Not available:
      fans (the content's `fans` field is empty, `fan/data` and `fan/status` are
      "unknown request") and the number of ratings (only the average `score`, which the
      cards already show).
- [ ] **Duplicate versions in the version choice.** Simp1e Cursors (opendesktop.org 1932768)
      has one file per colour scheme and Simp1e-All.tar.xz with all of them again, so
      Install offers 96 versions, each twice. Leave out a version whose cursors are the
      same as another's (compare the images, not the names). The suggestion also picks
      Simp1e-Adw-Dark-Left, a theme drawn for the left hand: prefer one that isn't
      (`Cape.isDrawnLeftHanded`) unless left-handed mode is on.
- [ ] **Menu bar extra** for switching capes quickly.
- [ ] **A cape for light mode and one for dark mode**, switched by the agent when the system
      appearance changes (`AppleInterfaceThemeChangedNotification`). Idea from
      sdmj76/Mousecape-swiftUI (no clear licence: the idea only).
- [ ] **Cursor trails:** a line that follows the pointer and shrinks back into it when it
      stops (MaCursor has one; GPL-3.0, so only the idea).
- [ ] **Library search and sorting** for big libraries.
- [ ] **Hot spot fine-tuning** with the arrow keys in the editor preview.
- [ ] **Show Hot Spots where it can be found.** The library has it only as the crosshair
      button in the toolbar (the same setting as the switch in the gallery preview), which
      is easy to miss. Add it to Settings and as View → Show Hot Spots, so it holds for
      the library, the preview and anywhere else cursors are shown.
- [ ] **Quick Look preview and thumbnail** for `.cape` files in Finder. These are app
      extensions, which SwiftPM cannot build; it would need an Xcode project or a manual
      `.appex` build.

## Low priority

Ideas from other engines, mostly MaCursor's (GPL-3.0: the idea only, our own code). Only
once everything above is done, or a real problem calls for them.

- [ ] **Reset from a stored copy of the system cursors**, not from backups registered in
      the window server ([NOTES.md](NOTES.md#registrations-last-for-the-session)). Once per
      boot (`kern.bootsessionuuid`): reset the core cursors, capture the system cursors at
      scale 16 into a file, and reset and apply from that file. Captures that come back as
      red placeholders fall back to Apple's PDFs in HIServices' `cursors` folder (which
      has no arrow, I-beam or wait cursor). A reset now backs up afresh, but a backup still
      takes whatever is on screen, so cursors another tool changed earlier come back; a
      stored copy of the system's own cursors wouldn't.
- [ ] **Guard against a cursor scale stuck at 16.** Capturing sets the scale to 16 and back;
      if it stops halfway, the scale stays at 16. Treat 16 as "not the user's choice" when
      reading the scale, as MaCursor does.
- [ ] **Keep a backup whose restore failed.** A reset removes every backup it restored. If
      registering the backup fails, the system cursor is lost until logout. sdmj76's engine
      reads the restored cursor back and removes the backup only when frame count and
      frame duration match (no clear licence: the idea only).
- [ ] **Port the engine to Swift**, so the rules that exist twice (CLAUDE.md, "Logic that
      exists twice") exist once. Decided 2026-11-26: only when the benefit is big enough,
      e.g. when the engine needs a larger rework anyway; until then the agreement tests
      keep both sides in step. A shared C target for only the rules was rejected: the
      rules would move from Swift to C, and CapeKit would need wrappers around pointers.

## Housekeeping

- [ ] **Related projects.** Once a month, check the original Mousecape, MaCursor, the
      other related projects and all their forks for work worth taking:
      [FORK-CHECK.md](FORK-CHECK.md).

Standing rule: keep the original licence's non-commercial clause and Alex Zielenski's
notice in every distribution. No paid builds, no donations tied to downloads.
