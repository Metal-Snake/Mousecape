# TODO

Open work, known issues and ideas for this fork. [CHANGES.md](CHANGES.md) records what is
already done, [TESTING.md](TESTING.md) what has been tested and what still needs a test on
a real Mac.

## Known issues

- [ ] **Blocking work on the main thread.**
  - Applying runs there, so a large cape can freeze the UI for a moment. SnowGlow-aww
    decodes each cursor's images on all cores into premultiplied BGRA, the window
    server's own layout, before registering them in order: 0.40 s → 0.16 s for 52 cursors.
  - A library reload parses every cape fully (often several MB each). It happens only
    when the folder changed, but a big library still stalls. Load the metadata first and
    the images on demand.

- [ ] **"HiDPI" doesn't say whether a cape has sharp images.** It is only the cape's
      `HiDPI` key: every converted theme gets it (`Cape.converted`), as do new capes and
      `mousecloak --create` by default, and the engine never reads it. So an old theme
      with only small images shows as HiDPI in the library and the gallery preview
      (seen with pling.com theme 999224). Show "HiDPI" only when the arrow (or the first
      cursor) has images at 2x or more, as `CapeSummary.sharpestScale` already works
      out; set the key from the images when converting; and drop the editor's "Includes
      HiDPI images" switch, or make it show the fact rather than set it.

- [ ] **The gallery shows at most 20 files of a theme.** `PlingTheme.init(entry:)` reads
      `downloadlink1` to `downloadlink20` only; Simp1e Cursors (pling.com 1932768) has 49,
      so its details stop at Simp1e-Gruvbox-Dark-Left. Read them until the numbers run
      out, with a high bound against a hostile catalogue. Then check what Install on the
      card does with so many: it downloads every installable file and asks which version,
      here about 49 files and more versions than the choice sheet is made for. Perhaps
      Install should open the details when a theme has many files.

- [ ] **Custom cursors fall back to the system's on a MacBook Neo** (`Mac17,5`, macOS 26),
      reported to MaCursor (issue #30, fixed by PR #47). The custom cursor shows only near
      the screen edges, during screen recording, or at a large pointer size. MaCursor's
      fix pads every frame with transparent space to the right and bottom, to at least
      96 × 96 points at 1x, keeping artwork, hot spot and timing; on by default, only on
      that model. Not checked here: no MacBook Neo at hand, and unknown whether macOS 27
      still does it. GPL-3.0, so only the idea. Our padding would go in the engine at
      apply time, not into the cape.

- [ ] **Incompatible Cursor formats** check why cursors like https://www.opendesktop.org/p/999810 and https://www.opendesktop.org/p/999267 don't work and if a new importer can be written.

- [ ] **After Deleting a Cape the top one is selected instead of the next one** 

## Build and release

Apple silicon only, on purpose. Apple's support for Intel Macs ends soon, and fewer of
them are in use every year, so this version puts no more work into the old architecture:
there is no x86_64 build.

- [ ] **CI.** A GitHub Actions workflow running `swift test` and `Scripts/build-app.sh` on
      a macOS runner.

## Features and ideas

- [ ] **Changes in History should compare to the previous one** 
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
- [ ] **Localised file names in Windows packs.** Without an `install.inf`, roles are
      guessed from English file names only. Packs from Korea, Japan or China often use
      names like `일반선택.ani` (Normal Select). Add keywords in more languages.
- [ ] **Theme import follow-ups.**
      - Windows packs with colour variants in one folder (`normal-select_black.cur`,
        `…_white.cur`): the first by name wins. Detect the variants and ask.
      - Xcursor themes that `Inherits=` another theme for missing cursors: the inherited
        theme isn't there on a Mac, so those cursors stay macOS's. Could fall back to a
        theme in the same archive.
      - KDE's SVG cursors (`cursors_scalable/`, Plasma 6): sharp at every scale. Only
        worth it once themes ship them without Xcursor files.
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
- [ ] **Gallery follow-ups.** More sources than pling.com. Mark themes imported by hand
  too (only gallery installs are known now; names alone are too vague, as with Bibata's
  20 variants).
- [ ] **More by this author in the gallery.** "by Kaiz" in a theme's details becomes a
      link, and a card's context menu gets "More by Kaiz": the gallery then shows only
      that author's themes, with the name and an x to clear it at the top; order and
      search still apply. pling.com's API filters exactly with `user=<personid>` (checked:
      `user=Kaiz` gives his 42 themes, `search=Kaiz` 43, one of them by someone else).
      Under Installed, the search should match the author too: it compares only the name
      now (`CursorGallery.loadInstalled`), so "corvian" finds nothing there.
- [ ] **Menu bar extra** for switching capes quickly.
- [ ] **A cape for light mode and one for dark mode**, switched by the agent when the system
      appearance changes (`AppleInterfaceThemeChangedNotification`). Idea from
      sdmj76/Mousecape-swiftUI (no clear licence: the idea only).
- [ ] **Cursor trails:** a line that follows the pointer and shrinks back into it when it
      stops (MaCursor has one; GPL-3.0, so only the idea).
- [ ] **Accessibility pointer size.** Mousecape's size and the system's pointer size
      (System Settings → Accessibility → Display → Pointer size) are the same setting
      underneath. Say so in Settings, or drop Mousecape's own slider.
- [ ] **Library search and sorting** for big libraries.
- [ ] **Hot spot fine-tuning** with the arrow keys in the editor preview.
- [ ] **Show Hot Spots where it can be found.** The library has it only as the crosshair
      button in the toolbar (the same setting as the switch in the gallery preview), which
      is easy to miss. Add it to Settings and as View → Show Hot Spots, so it holds for
      the library, the preview and anywhere else cursors are shown.
- [ ] **Show cursors in the library as they are applied.** In left-handed mode most
      pointers are mirrored; the library shows them unmirrored. A setting (on by default
      while left-handed mode is on?) shows each cursor's left-handed look: mirrored, own
      images or unchanged, as the engine would register it. `CapeCursor.leftHanded(inLeftHandedCape:)`
      already gives that look; the editor's Left-handed preview uses it. The gallery
      preview should follow the same setting.
- [ ] **Quick Look preview and thumbnail** for `.cape` files in Finder. These are app
      extensions, which SwiftPM cannot build; it would need an Xcode project or a manual
      `.appex` build.

## Low priority

Ideas from MaCursor's engine (GPL-3.0: the idea only, our own code). Only once everything
above is done, or a real problem calls for them.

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
- [ ] **Port the engine to Swift**, so the rules that exist twice (CLAUDE.md, "Logic that
      exists twice") exist once. Decided 2026-11-26: only when the benefit is big enough,
      e.g. when the engine needs a larger rework anyway; until then the agreement tests
      keep both sides in step. A shared C target for just the rules was rejected: the
      rules would move from Swift to C, and CapeKit would need wrappers around pointers.

## Housekeeping

- [ ] **Related projects.** Once a month, check the original Mousecape, MaCursor, the
      other related projects and all their forks for work worth taking:
      [FORK-CHECK.md](FORK-CHECK.md).

Standing rule: keep the original licence's non-commercial clause and Alex Zielenski's
notice in every distribution. No paid builds, no donations tied to downloads.
