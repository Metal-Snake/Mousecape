# Changelog

All notable changes to this project will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [3.9.2] - 2026-12-23

Security and reliability fixes in the cursor engine.

### Security

- A cape can no longer replace Mousecape's backups of the system cursors by naming its
  cursors like them, which made a reset bring back the cape's image until logout.
- Capes with absurd frame counts or frame durations no longer overflow memory in the
  engine or crash the app (which then crashed at every launch), and damaged images or
  values of the wrong type no longer crash the engine. Such cursors are skipped and named;
  a cape without any usable cursor leaves the cursors on screen alone.
- The size limit for images also holds when applying a cape, not only when showing it.

### Fixed

- A reset takes away cursors a cape registered under names of its own, instead of
  reporting that they could not be reset.
- When a reset can't bring back the arrow, the backups of the other cursors are kept.
  They were removed, so later resets couldn't bring those cursors back until logout.
- The app, the background agent and `mousecloak` wait for each other when they change the
  cursors. Applying during a display change could back up a cape as the system's cursors.
- The background agent ignores other users: with fast user switching and left-handed mode,
  another user logging in made it reset your cape and forget it.
- Capturing the current cursors no longer leaks the memory of their images.
- `mousecloak --scale` refuses zero, negative values and `nan`.

## [3.9.1] - 2026-12-20

Completes the MaCursor Gallery of 3.9.0.

### Added

- The MaCursor Gallery sorts by **Newest**: the day each theme was added, taken from the
  history of MaCursor's repository on GitHub, also shown on each theme. The history is
  read once (about ten requests to api.github.com) and kept; later launches ask only for
  newer changes, usually one request.
- Themes added to a catalogue since your last visit carry a **New** mark: on
  opendesktop.org by the date they were added, in the MaCursor Gallery by the themes
  seen before.

## [3.9.0] - 2026-12-20

### Added

- The online gallery has a second catalogue: the **MaCursor Gallery**, about 100
  `.cursor` themes that MaCursor's authors put together, many of them already drawn for
  macOS. Choose it in the menu at the top left of the gallery window; search, Installed,
  More by, Preview and updates work as with opendesktop.org. Each download is checked
  against the gallery's SHA-256 checksum. A cape installed from there says "From MaCursor
  Gallery".
- In left-handed mode, a mirrored animation plays backwards, so a spinning cursor still
  turns the way it was drawn. **Play the animation backwards when mirrored** in the
  editor turns it off for a cursor where backwards looks wrong (`ReverseWhenMirrored`,
  a new optional key the original Mousecape ignores). The library and the gallery
  preview show it the same way.

## [3.8.0] - 2026-12-01

### Added

- Windows packs without an `install.inf` whose files are named in Korean, Japanese,
  Chinese, German or Russian (`일반 선택.ani` for Normal Select) import with the right
  roles: Mousecape knows Windows' own words for them in these languages, also when the
  names come decomposed from an archive.
- A theme's details offer **Choose Versions…**, to install several of its versions side
  by side, and **Preview All…**, when it has more than one file.
- In left-handed mode, the library and the gallery preview show the cursors as macOS
  shows them once applied: mirrored, with their own left-handed images, or unchanged,
  by the same rules as the engine. **Settings → Show cursors as applied** (on by
  default).
- More themes by the same author in the gallery: click the author's name in a theme's
  details, or choose **More by …** in its context menu. Under Installed, the search now
  finds authors too, as it does under All Themes.

### Changed

- The gallery opens with the order chosen last.
- The gallery names its catalogue opendesktop.org instead of pling.com: pling.com sends
  every visitor there, so that is the name people know. Links to a theme's page go to
  opendesktop.org directly, also in capes installed before.
- Settings say that Cursor size is the same setting as Pointer size in System Settings →
  Accessibility → Display.
- History compares the selected state with the one before it (**Previous**, the new
  default), so each save shows what it changed. Any other state can still be picked.
- When the versions of a theme differ only in colour or shape, Which Version no longer
  says they look the same to Mousecape, but asks to compare the cursors shown.
- "Which Version" and "Update" sheets can be resized too, like the other sheets, and remember
  their size.

### Fixed

- After moving a cape to the Trash, the library selects the cape that took its place (or
  the one before, when it was the last), not the first in the list.
- "HiDPI" in the library and the gallery preview now means that the cape has images
  sharp on Retina displays (the arrow at 2x or more). Before, every converted theme was
  called HiDPI, also old ones with small images only. Converting and saving set the
  cape's HiDPI key from the images, and the editor shows it as a fact instead of a
  switch that changed nothing. `mousecloak --create` also takes it from the images,
  unless `--hidpi` or `--no-hidpi` says otherwise.
- Installing "Geared" from the gallery downloaded its files and then never finished, while
  the app's memory ran full: a frame that is held for 23 days, as some themes do to play
  once and stop, was expanded into billions of frames. Such a frame now lasts 2 seconds,
  so the animation pauses before it starts again.
- When opendesktop.org answers that it gets too many requests (error 429), Mousecape
  waits and asks again up to three times, and otherwise says so in words.
- The gallery shows all files of a theme, not only the first 20 ("Simp1e Cursors" has 49).
- An archive shows up to 64 versions instead of 16 ("Simp1e-All" holds about 48).
- A search typed right after opening the gallery, while the first page was still
  loading, could show "No Results" for a search that has some.
- Theme names written in quotes in `index.theme` (as in Simp1e) no longer keep the quotes.

## [3.7.0] - 2026-11-28

### Added

- Preview a gallery theme before installing it: **Preview…** in a theme's context menu,
  or next to each file in its details, downloads and converts the theme and shows every
  cursor as it would be installed, animated, without saving anything. With several
  versions, a menu switches between them; Install takes the one shown.

## [3.6.0] - 2026-11-28

### Added

- A click next to an open sheet closes it, as Close or Cancel would: the details of a
  gallery theme, Which Version, Update, History, and the editor and Choose Frames as long
  as nothing in them was changed. With changes the sheet stays open.

### Changed

- The details of a gallery theme can be resized; the sheet remembers its size.
- A hot spot on the right or bottom edge of a cursor no longer shows a warning. Mousecape
  still moves it one point in when applying; only a hot spot beyond the edges is flagged.

### Fixed

- Animations whose frames last differently long (such as Open Hand in the Miku cape) no
  longer turn into 256 tiny frames that play far too slowly. Picking frames by time now
  makes no frame shorter than one refresh of a 60 Hz display, so such a loop becomes a
  few dozen frames and keeps its speed, in Choose Frames and when applied.
- The editor, History and Choose Frames can no longer be dragged smaller than their
  minimum size, down to nothing.
- Resizable sheets open at the size last used right away, instead of opening at their
  smallest width and then jumping to it.

## [3.5.0] - 2026-11-25

### Added

- Install and update with Homebrew: `brew install --cask metal-snake/tap/mousecape`
  (after `brew trust metal-snake/tap` on Homebrew 7). The cask also links `mousecloak`
  and removes the quarantine flag.
- `mousecloak --repair-agent` sets up the background agent again when it is turned on in
  Settings but missing or outdated. The Homebrew cask runs it after every install.

### Changed

- Imported Windows and Linux cursors keep the highest density their files hold: a
  Windows cursor with 128-pixel images gets 4x besides 1x and 2x, a Linux theme from 24
  to 96 pixels 4x too. An enlarged cursor stays sharp instead of macOS scaling up the 2x
  images. Large and Extra-Large versions of a Windows theme stay versions of their own:
  they draw a larger cursor, not the same one in more pixels.
- The background agent runs from a copy of `mousecloak` in
  `~/Library/Application Support/Mousecape/Agent`, not from inside the app, so the Finder
  can move or delete Mousecape while the agent is on. Mousecape keeps the copy up to date
  when it opens; once no copy of the app is left, the agent removes itself at the next
  login.

### Fixed

- Cursors whose hot spot lies on their right or bottom edge apply. macOS refuses them, so
  Mousecape moves the hot spot one point in; themes such as Katana lost a dozen cursors to
  this. The library and the editor point such hot spots out.
- When macOS rejects some cursors of a cape, the message names them.
- Left-handed mode no longer flags the resize cursors (such as Resize Northwest) as not
  mirrored like the arrow: their direction is their meaning, so they stay as they are.
- The history's comparison shows changes to a cursor's left-handed setting, its
  left-handed images and their hot spot. Before, a version that only changed these said
  there were no differences.
- The background agent stays on when its launch agent file disappears, as on every
  Homebrew upgrade: Mousecape keeps the setting itself and sets the agent up again when
  it opens. Before, a missing file turned the setting off.

## [3.4.0] - 2026-11-25

### Added

- Animations with more than 24 frames apply with all their frames, up to 256 (fewer for
  very large images). macOS's registration call refuses more than 24 frames, though the
  window server shows more; Mousecape now goes past that check. It first tests the way
  past it once and falls back to reducing to 24 frames, as before, when anything looks
  different. Frames with their own durations keep their timing exactly more often.

## [3.3.0] - 2026-11-23

### Added

- The online gallery sorts by last change too (Recently Updated), and shows the date of
  the last change on each theme then.

### Changed

- Left-handed mode no longer mirrors capes drawn for the left hand back to the right. A
  cape whose arrow points to the top right (its hot spot is in the right part of the
  upper half) stays as it is; a cursor set to Mirror in the editor is still mirrored. The
  editor's Automatic then reads "Don't Mirror" and says why.
- The online gallery shows on each theme the value it is sorted by: the date the theme
  was added to pling.com for Newest, its rating out of 10 for Highest Rated, and the
  downloads otherwise. The details show the rating and the date added too.
- Installed themes in the gallery, sorted by Newest, follow the date added, as the
  catalogue does, rather than the date of their last change.

- Animated cursor previews show each frame's own duration when a cursor has them
  (`FrameDurations`, e.g. from Windows `.ani` files); before, every frame showed equally
  long.

### Fixed

- The app no longer uses CPU while it shows animated cursors. Each animated preview made
  SwiftUI draw the window again for every frame, even while the window was hidden: about
  5 % CPU as long as a cape with animated cursors was selected. Core Animation now plays
  the previews.

## [3.2.0] - 2026-11-21

### Added

- Settings → History sets how much history each cape keeps: a number of saved states
  (1 to 100, 20 as before) or the disk space they may take (10 MB to 1 GB). The limit
  is per cape and the original doesn't count. Below it, the settings show the fullest
  history against the limit (the most states, or the largest by space, and which cape)
  and what all histories take together. A lower limit applies to all capes at once
  (older states go to the Trash).
- `mousecloak --create` takes the cape's details as options (`--name`, `--author`,
  `--identifier`, `--cape-version`, `--hidpi`/`--no-hidpi`) and defaults for all cursors
  (`--hot-spot`, `--frame-duration`). It reads each cursor's size and frames from its
  images, and a `cursor.plist` in a cursor's folder can set them. It asks only about what
  the images leave open, and only in a terminal, so it can run in a script.
- Undo and Redo in the editor (⌘Z, ⇧⌘Z). Quick edits of one field, like typing a name,
  are one step. Undo shows the cursor it changed, and brings back a removed cursor.
- A gallery of the cursor themes on pling.com (gnome-look.org), under File → Browse
  Cursor Themes Online… (⇧⌘O): search (⌘F on macOS 15 and later), sort, previews,
  licences, and installing with a double-click. Themes installed from the gallery are
  marked as such, and as "Update Available" when the author uploads a new version. A
  comparison shows what an update changes, cursor by cursor, before it is saved; the
  previous state stays in the cape's history. A cape from the gallery keeps its source
  (page, file and checksum) in an optional `Source` key of the cape file, so it travels
  with the file; the cape's page links to it. The app goes online only while the gallery
  is open.
- When a theme comes in several versions (a Linux and a Windows file, or one archive with
  a Regular, a Large and an Extra-Large version), Mousecape asks which one to install or
  import. It shows how they differ: a few cursors of each at their real size, and the
  number of cursors, size, sharpness and animation, with what differs in bold. It
  suggests the version with the most cursors, then the sharpest, then the regular size.
  Several versions can be installed at once, each as a cape of its own; versions of the
  same name get what tells them apart added to their name and identifier, and versions
  already in the library are replaced after one question for all of them. A cape from
  the gallery remembers which version it is (`Variant` in its `Source`), so an update
  takes the same one.
- Undo of Move to Trash in the library: the cape comes back with its history, and is
  applied again if it was applied.

### Changed

- Importing a cape again, or replacing it with another version of its theme, keeps its
  history: the import becomes the cape's new original, and its earlier original and
  current state stay as saved states that History can restore. Before, the history was
  moved to the Trash.
- Finder's Get Info and the About window show the build number with the version, such
  as "3.1.0 (404)". The copyright names the fork's years up to the current one.

### Fixed

- An archive with several themes no longer imports simply the first one by name: for
  Bibata's Windows zip that was the Extra-Large version.
- `mousecloak --create` without `-o` writes `<folder>.cape` next to the folder. It tried to
  write the cape over the folder's parent folder and failed.
- A reset removes the backups it brought back, so the next apply backs up the cursors on
  screen anew. Before, the first backup of a login session was the one every reset
  brought back until logout.
- On macOS 27, `ArrowS` and `IBeamS` get a backup of their own even when the original
  Mousecape backed up the arrow earlier in the session. A reset then brings back the
  system's variants instead of a copy of the arrow.
- After an update, the login agent runs the new version as soon as the app is started,
  even when the new version took the old one's place. Before, the old agent kept running
  until the next login in that case.

## [3.1.0] - 2026-11-14

### Added

- Import of MaCursor themes (`.cursor`): open them, drop them on the window, or use
  File → Import.
- The editor shows images at densities other than 1x, 2x, 5x and 10x (such as 3x), and
  lets you remove them.
- Applying a cape also gives core cursors 0 and 1, the arrow and the I-beam by number,
  the cape's arrow and I-beam, mirrored like them in left-handed mode, unless the cape
  has its own. Capes that do have them show them as "Arrow (Core)" and "I-Beam (Core)".

### Changed

- Images at any pixel density count as valid. macOS shows the smallest image dense
  enough for the screen, including 3x, 4x and fractional densities, so capes with such
  images are no longer marked as broken. Only frames that don't fit the image height
  are.
- Importing a MaCursor theme leaves out core cursors 0 and 1 when they are exact copies
  of its arrow and I-beam.

### Fixed

- The sidebar scrolls to a cape the app selects, after an import for example, instead of
  leaving it outside the visible part of the list.
- `mousecloak --export` writes real PNG files. Images stored as TIFF, as in captured
  cursors, were written into `.png` files unchanged.
- Importing several capes or themes that are already in the library asks about each, one
  after the other. Before, the first question stopped the rest of a `.cape` import, and
  further themes were added as copies without asking.
- Cursor tiles show a spinner while their images load, and a sign for images that can't
  be read, instead of an empty square.
- The login agent applies the cape once per display change. It applied it for every
  display, before and after each change.
- `mousecloak --create` keeps every cursor of the folder (it stored them all under the
  cape's identifier, so one was left), and the HiDPI answer is no longer skipped.
- A cancelled cursor capture puts back the cursor size and shows the cursor again.

### Security

- Importing a MightyMouse file checks every value in it. A broken or hostile file could
  make Mousecape read past the end of its image data, or crash it with values of the
  wrong type; such cursors are now left out, and files with a broken structure are
  refused. Images over the size limit are refused too, as for every other import.
- `mousecloak` no longer writes one byte past its input buffer when it asks for cape
  details on the command line.

## [3.0.0] - 2026-11-10

The first release of this fork, after the original's last release (build 1813). The cursor
engine is the original; the app around it is new. [CHANGES.md](CHANGES.md) describes every
difference from the original in detail.

### Added

- A new SwiftUI app. The library animates every cursor of a cape, with an optional hot
  spot overlay, and marks capes with problems: which cursors macOS will reduce or
  reject, and why. Each problem opens its cursor in the editor.
- A new cape editor: cape details, adding and removing cursors, hot spot by click, frame
  count and duration, and one image well per scale (1x, 2x, 5x, 10x).
- Choose Frames: pick which frames of a long animation to keep (every n-th, spread
  evenly, the first ones, by time, or by hand), with the original and the result side by
  side.
- History for every cape: compare any two states, restore any of them, or revert to the
  imported original.
- Left-handed mode per cursor: Mirror, Don't Mirror, or Own Images with their own hot
  spot. Saved in the cape, so it travels with it.
- Left-handed mode mirrors the macOS cursors too when no cape is applied.
- Import of Windows cursor themes (`.cur`, `.ani`, `install.inf`) and Linux Xcursor themes,
  from folders or archives (`.zip`, `.7z`, `.rar`, `.tar.gz`, `.tar.xz`, …). Imported
  cursors lose their empty margins.
- Animations whose frames last differently long keep their timing when applied.
- `mousecloak --list` shows what the window server has registered, for bug reports.

### Changed

- Requires macOS 14 Sonoma or later on Apple silicon.
- New bundle identifier `io.github.metal-snake.Mousecape`. The library folder, the cape
  format and the settings of the original carry over.
- The login helper is replaced by a launch agent, turned on in Settings → Apply cape at
  login. It re-applies the cape at login, on user switches and when displays change.
- Cursor names follow Apple's own names for the cursor resources.
- Importing a cape whose identifier is taken asks whether to replace the existing one.
- Saving keeps keys of a cape that Mousecape doesn't know.
- `mousecloak` exits with an error status when a command fails.

### Removed

- Automatic updates (Sparkle). Download new versions from the GitHub releases.
- Intel (x86_64) builds.
- Undo in the editor and for deleting capes, for now.
- The setting that made a double click edit a cape instead of applying it.

### Fixed

- Capes with animations of more than 24 frames apply; the animation is reduced instead
  of the whole apply stopping.
- A cursor that fails no longer stops the rest of the cape from applying.
- Reset brings back the Wait cursor and reports cursors it could not restore.
- Capes show on macOS 27, and reset works there (`ArrowS` and `IBeamS`).
- Captured cursors can be applied.
- Left-handed mode mirrors Zoom Out.
- Capes saved under another file name are restored at login.
- The login agent no longer resets the cursor size to 1x, and restores the chosen size
  after display changes on macOS 27.

### Security

- Capes and themes are treated as untrusted: identifiers that would leave the library
  folder are refused, image sizes and animation lengths are checked before decoding, and
  links in themes that point outside the theme are ignored.

[unreleased]: https://github.com/Metal-Snake/Mousecape/compare/v3.9.2...HEAD
[3.9.2]: https://github.com/Metal-Snake/Mousecape/compare/v3.9.1...v3.9.2
[3.9.1]: https://github.com/Metal-Snake/Mousecape/compare/v3.9.0...v3.9.1
[3.9.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.8.0...v3.9.0
[3.8.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.7.0...v3.8.0
[3.7.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.6.0...v3.7.0
[3.6.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.5.0...v3.6.0
[3.5.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.4.0...v3.5.0
[3.4.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.3.0...v3.4.0
[3.3.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.2.0...v3.3.0
[3.2.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.1.0...v3.2.0
[3.1.0]: https://github.com/Metal-Snake/Mousecape/compare/v3.0.0...v3.1.0
[3.0.0]: https://github.com/Metal-Snake/Mousecape/releases/tag/v3.0.0
