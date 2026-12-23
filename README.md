Mousecape
===

A free cursor manager for macOS, built on the private, nonintrusive CoreGraphics APIs
that macOS itself uses to register the system cursors.

This is a modernized fork of
[Alex Zielenski's Mousecape](https://github.com/alexzielenski/Mousecape): the original
cursor engine is kept and fixed where it broke on current macOS, the app around it is
rewritten in SwiftUI.

Website: <https://metal-snake.github.io/Mousecape/>

- macOS 14 Sonoma or later, Apple silicon only; tested on macOS 15.6 and 27.0.1
  ([TESTING.md](TESTING.md))
- Builds with the Xcode Command Line Tools alone (no Xcode project)
- No third-party dependencies; no network access except the online gallery of cursor
  themes (opendesktop.org and the MaCursor Gallery), and only while its window is open

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/library-dark.png">
  <img alt="The library: capes in the sidebar, the applied cape's cursors on the right, with a note that two animations are reduced when applied" src="docs/screenshots/library-light.png">
</picture>

<sub>The screenshots show [Bibata Modern Classic](https://github.com/ful1e5/Bibata_Cursor)
by ful1e5 (GPL-3.0), imported from its Linux release, next to the Svanslös example cape.</sub>

> **Work in progress.** Everything below works and is tested, but expect rough edges.
> [CHANGELOG.md](CHANGELOG.md) lists the changes per version, [CHANGES.md](CHANGES.md)
> every difference from the original, [TESTING.md](TESTING.md)
> what has been tested and [TODO.md](TODO.md) what is still open.
> [NOTES.md](NOTES.md) collects what is known about how macOS handles cursors.

## Installing

With [Homebrew](https://brew.sh):

```
brew tap metal-snake/tap
brew trust metal-snake/tap      # Homebrew 7 or later asks for this once
brew install --cask mousecape
```

This also puts `mousecloak`, the command line tool, on your path, and removes the
quarantine flag that would make macOS block the app (the `xattr` step below).
`brew upgrade --cask mousecape` updates it. An upgrade stops the background agent; if it
is turned on, it starts again at the next login or when you open Mousecape.

Or by hand: download `Mousecape-<version>.zip` from the
[releases](https://github.com/Metal-Snake/Mousecape/releases), unzip it, move
Mousecape.app to Applications, and run once in Terminal:

```
xattr -cr /Applications/Mousecape.app
```

The app is signed with a self-signed certificate, not notarized by Apple, so macOS blocks
it until then. There are no automatic updates (Homebrew updates when you ask it to);
[CHANGELOG.md](CHANGELOG.md) says what each version changes.

## How it works

Mousecape registers your cursors with the window server, the same way macOS registers its
own. macOS forgets them when you log out, so a small background agent
(`mousecloak --listen`) applies your cape again at login, on user switches and when
displays change. Turn it on in **Settings → Apply cape at login**.

**Settings** also hold the **Cursor size** (the same setting as the pointer size in
System Settings → Accessibility) and **Left-handed** mode, which mirrors the pointers.
In left-handed mode, the library and the gallery preview show the cursors mirrored as
macOS shows them; **Show cursors as applied** turns that off.

## Capes

A set of cursors is called a cape. Each cape holds many cursors, each at several scales:
the Arrow may come at 1x, 2x, 5x and 10x, the Wait cursor at 1x and 2x.

An example cape is included: [Examples/com.maxrudberg.svanslosbluehazard.cape](Examples/com.maxrudberg.svanslosbluehazard.cape),
a remake of [Max Rudberg's](http://maxrudberg.com/) Svanslös cursors, made by Max himself.
Your library lives in `~/Library/Application Support/Mousecape/capes`, the same folder
the original app used.

### Importing

Double-click a file, drop it on the window or use **File → Import…** (⌘O). Mousecape
reads:

- **Capes** (`.cape`), from this fork or the original app
- **Windows cursor themes**: a theme folder, its `install.inf`, or `.cur`/`.ani` files.
  Without an `install.inf`, the file names say which cursor is which, in English, Korean,
  Japanese, Chinese, German or Russian.
- **Linux cursor themes** (Xcursor, as used by GNOME, KDE and others): a theme folder or
  Xcursor files
- **MaCursor themes** (`.cursor`)
- **MightyMouse** files (`.MightyMouse`)

Themes can also come as archives (`.zip`, `.7z`, `.rar`, `.tar.gz`, `.tar.xz`, …); they
are unpacked with the system's own tools. When an archive holds several versions of a
theme (Regular, Large, Extra-Large), Mousecape asks which ones to import and shows how
they differ. Converted cursors are sized to match macOS and lose their empty margins.
Importing a cape that is already in your library asks whether to replace it or keep
both.

[EXAMPLES.md](EXAMPLES.md) lists places to find capes and cursor themes.

### Cursor themes online

**File → Browse Cursor Themes Online…** (⇧⌘O, or the globe in the toolbar) shows the
cursor themes on [opendesktop.org](https://www.opendesktop.org), the catalogue behind
gnome-look.org and store.kde.org, about 1,200 of them. Search them and sort them by
downloads, date added, last change, rating or name; each theme shows the value you sort
by, and the gallery keeps the order you chose. ⌘F jumps to the search field on macOS 15
and later. Double-click a theme to install it; click it for its previews, description,
files, rating and licence. Click the author's name there, or choose **More by …** in a
theme's context menu, to see all themes by that author; the x next to the name at the
top shows everyone's again. Themes added to a catalogue since your last visit carry a
**New** mark.

The menu at the top left switches to a second catalogue, the
[MaCursor Gallery](https://github.com/writronic/MaCursor/releases/tag/gallery): about 100
themes in MaCursor's `.cursor` format, many of them already drawn for macOS. It has no
downloads or ratings, so it sorts by **Newest** (the day a theme was added to MaCursor's
repository, taken from its history on GitHub) or by **Name**; search, **Installed**,
**More by …**, **Preview…** and updates work as above. Most of its themes are converted
from themes by others and name no licence: check the original theme's before you share
or change one.

The pictures on opendesktop.org don't always show the cursors. **Preview…** (in a theme's
context menu, or next to each file in its details) downloads the theme and shows every
cursor as Mousecape would install it, animated, without adding anything to your library.
With several versions, a menu switches between them; **Install** takes the one shown.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/gallery-overview-dark.png">
  <img alt="The gallery of cursor themes online: a search for Bibata shows a grid of themes with previews, authors, downloads and licences; one is marked Update Available" src="docs/screenshots/gallery-overview-light.png">
</picture>

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/gallery-detail-dark.png">
  <img alt="The details of Bibata Modern Classic: its previews, author, downloads and licence, a note that it is in the library and has an update, and its files, the installed one with Install Again" src="docs/screenshots/gallery-detail-light.png">
</picture>

Many themes come in several versions: a Linux and a Windows file, or one archive with a
Regular, a Large and an Extra-Large version. Mousecape then downloads them all and asks
which ones you want; **Choose Versions…** in the details does the same. Tick more than
one to install them side by side, each as a cape of its own; versions with the same name
get what tells them apart added to it. For each version the choice shows a few cursors at
their real size, how many cursors it has, how large and how sharp they are and which are
animated, with what differs in bold. It suggests the version with the most cursors, then
the sharpest, then the one closest to the regular size. A cape remembers its version, so
an update brings the same one.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/gallery-choice-dark.png">
  <img alt="Which version of Bibata Modern Classic: the Linux theme, suggested and installed, with 37 cursors and a 24 × 24 pt arrow, then the Extra-Large and Large Windows versions with 28 cursors and larger arrows, each with five sample cursors at their real size; the Linux and the Large version are ticked, and the button reads Install 2 Versions" src="docs/screenshots/gallery-choice-light.png">
</picture>

Themes you installed from here are marked **Installed**, with a link to the cape in your
library. When the author uploads a new version, the mark says **Update Available**:
double-click the theme to see, cursor by cursor, what the update changes before you take
it. **Installed** at the top shows only these themes. An update keeps the cape's name
and place; its previous state stays in the cape's history. A cape installed from here
remembers where it came from (its page shows "From opendesktop.org" or "From MaCursor
Gallery"), also when you copy
it to another Mac or give it away. Most are Linux themes, which Mousecape converts on
import like any other. The themes are made by others: check a theme's licence before you
share or change it.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/gallery-update-dark.png">
  <img alt="Update Bibata Modern Classic: the Arrow's hot spot changes and the Crosshair and Crosshair 2 cursors are added; Cancel and Update buttons" src="docs/screenshots/gallery-update-light.png">
</picture>

<sub>The gallery screenshots show Bibata themes by Kaiz (ful1e5) and others from
opendesktop.org, under GPL-3.0 and CC0. For the update, the installed copy was changed
by hand so that there is something to compare.</sub>

Mousecape goes online only while this window is open. It asks the catalogue's public API
at api.pling.com (pling.com is the same catalogue, and this is the API KDE uses for "Get
New Stuff") for the list and the files, sends no data about you, and keeps no cookies.
Downloads must come over HTTPS, are limited in size and checked against their checksum,
and are imported as untrusted like any other file. Themes that the catalogue keeps out
of apps are not shown. The MaCursor Gallery is one index file in a GitHub release
(`gallery.json` in writronic/MaCursor); Mousecape reads it, takes only plain file names
from it and builds every link itself, and checks each theme against the index's SHA-256
checksum. The dates come from the repository's history through GitHub's public API
(api.github.com): about ten requests the first time, then one per launch, as only newer
changes are asked for. GitHub allows 60 requests an hour without an account; if they run
out, the themes show without dates until the next launch.

### Applying and checking

Select a cape and click **Apply** (⌘↩), or double-click it. **Cape → Reset to Default
Cursors** (⇧⌘R) brings the macOS cursors back. When Mousecape starts, it applies the cape
marked as applied again, in case the cursors on screen have changed since. A cape with
problems gets a badge in the sidebar, and its page says what happens to which cursor: an
animation with more frames than Mousecape can apply (usually 256) is reduced; a cursor
whose images don't fit is flagged. Click a line to open that cursor in the editor.

Reset brings back the cursors that were on screen before Mousecape applied a cape, which
are normally the macOS cursors. If another cursor tool had changed them before, reset
brings back that tool's cursors. Log out and in again to get the macOS cursors.

## Making and editing capes

**File → New Cape** (⌘N) opens the editor; **Cape → Edit…** (⌘E) edits an existing one.
Add cursors with **+**, then drop a PNG into each scale well (1x, 2x, 5x, 10x). The first
image sets the cursor's size; click the large preview to set the hot spot, where the click
lands. macOS uses images at any density, so images from other tools at 3x or 4x stay in
the cape; the editor lists them under the wells. The editor shows the same warnings as the
library, per cursor and under Cape Details. **Edit → Undo** (⌘Z) takes back edits in the
editor one step at a time, and shows the cursor it changed; in the library it puts a cape
moved to the Trash back.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/editor-dark.png">
  <img alt="The cape editor: the cursor list on the left, the Wait cursor with its size, hot spot, frames and one image well per scale on the right" src="docs/screenshots/editor-light.png">
</picture>

### Animated cursors

An animated cursor is one image with all frames stacked vertically, first frame at the
top. Mousecape walks down the image one frame at a time, each frame the cursor's size.

Mousecape applies up to 256 frames, fewer for very large images. macOS's own call for
cursors takes only 24; Mousecape goes past it (tested on macOS 15 and 27) and, if that
ever fails on a new macOS version, reduces longer animations to 24 frames as before.
**Choose…** next to the frame count picks which frames to keep (every n-th, spread
evenly, the first ones, or your own pick), with the original and the result playing side
by side. Animations imported from Windows or Linux whose frames last differently long
keep each frame's duration; they are picked **By Time** when applied, so the timing
stays.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/frames-dark.png">
  <img alt="Choose Frames: the original and the result side by side, presets above a filmstrip of all 54 frames, every third one kept" src="docs/screenshots/frames-light.png">
</picture>

### Left-handed mode

By default, left-handed mode mirrors the pointers (arrow, hands, busy and the like) and
leaves the rest. A cape drawn for the left hand already, with an arrow that points to the
top right, is left as it is, since mirroring would make it right-handed again. Each
cursor can say otherwise under **Left-handed mode** in the editor: **Mirror**, **Don't
Mirror**, or **Own Images**, its own left-handed artwork with its own hot spot, for where
a mirrored image looks wrong.

A mirrored animation plays backwards, so a spinning cursor still turns the way it was
drawn; **Play the animation backwards when mirrored** turns that off for a cursor where
backwards looks wrong. The **Left-handed** switch under the preview shows the result.
These settings are saved in the cape, so they travel with it.

### History

Every cape keeps the state it came into the library with and the states a save replaced:
the last 20, or as many as you set under **Settings → History**, either by number (1 to
100 per cape) or by disk space (10 MB to 1 GB per cape). Older states go to the Trash;
a lower limit applies to all capes at once, and the newest saved state always stays.
The limit counts each cape's saved states on their own, without the original; below it,
Settings shows the cape closest to the limit and the space all histories take.

**Cape → History…** (⌘Y) lists the states and shows what each save changed: a state is
compared with the one before it (**Previous**) by default, or with any other you pick,
cursor by cursor and side by side. Any state can be restored, and restoring keeps the
current state too. Edited capes are marked with a pencil, and **Revert to Original…**
brings back the imported version. Importing a cape again (or replacing it with another
version of its theme) makes the import its new original; the states before it stay in
the history. The history lives in `~/Library/Application Support/Mousecape/Versions`.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/screenshots/history-dark.png">
  <img alt="The history of a cape: its original and current state, and what changed between them: the Wait cursor went from 54 to 18 frames" src="docs/screenshots/history-light.png">
</picture>

## Command line

The app bundle contains `mousecloak`, the command line front end of the engine:

```
Mousecape.app/Contents/MacOS/mousecloak --help
mousecloak --apply my.cape            # apply a cape
mousecloak --reset                    # back to the macOS cursors
mousecloak --scale 2                  # set the cursor scale
mousecloak --create folder/ --name "My Cape" --hot-spot 4,4   # build a cape from <cursor identifier>/<images>
mousecloak --export my.cape -o folder/   # write a cape's images as PNG files
mousecloak --dump current.cape        # save the cursors on screen as a cape
mousecloak --convert old.MightyMouse -o new.cape
mousecloak --list                     # what is registered, and the backups (for bug reports)
```

`--create` takes a folder with one folder per cursor, named by its identifier
(`com.apple.coregraphics.Arrow`), holding one image per scale. The smallest image counts as
1x and gives the cursor's size; a sheet as tall as a multiple of its width holds that many
square frames. A `cursor.plist` in a cursor's folder can set `HotSpotX`, `HotSpotY`,
`PointsWide`, `PointsHigh`, `FrameCount` and `FrameDuration`. Whatever stays open is asked
in a terminal and left at its default in a script; `mousecloak --help` lists the options.

## Building

```
swift test                       # cape format, importers, editing, history, engine agreement
Scripts/build-app.sh             # → dist/Mousecape.app
Scripts/build-app.sh --zip       # → also dist/Mousecape.app.zip
```

`build-app.sh` signs with a "Mousecape Code Signing" certificate from your keychain when
there is one (`Scripts/make-signing-certificate.sh` creates it), so every build keeps the
same identity; otherwise it signs ad-hoc. The version comes from the newest release in
[CHANGELOG.md](CHANGELOG.md), the build number from the number of commits.

To release, move the `[Unreleased]` entries in CHANGELOG.md into a new version section,
commit, and run `Scripts/release.sh`. It tests, builds, tags `vX.Y.Z`, pushes and creates
the GitHub release with that section as its notes.

`Scripts/cursor-size-probe.swift` measures the size at which macOS draws cursors, and
`Examples/ArrowS-Test.cape` shows whether a macOS version uses `ArrowS`. Both are for
testing new macOS versions (see [TESTING.md](TESTING.md)).

### Layout

| Path | What |
|---|---|
| `Sources/MousecloakCore` | The original cursor engine (Objective-C, manual retain/release) |
| `Sources/mousecloak` | Command line tool and background agent |
| `Sources/LoginAgentKit` | The background agent's launch agent file, shared by the app and the command line tool |
| `Sources/CapeKit` | The cape format, cursor images, editing, the Windows and Xcursor importers, the opendesktop.org catalogue and the MaCursor Gallery (pure Swift) |
| `Sources/Mousecape` | The SwiftUI app: library, history, editor, theme import, online gallery |
| `Tests` | Swift Testing suites, and `TestSupport` with the file builders they share |
| `Resources` | Info.plist, app icon |
| `Scripts` | Building, signing, releasing, the cursor size probe |
| `Examples` | The Svanslös cape and the ArrowS test cape |

### Safety

Capes and themes come from anywhere, so Mousecape treats them as untrusted: identifiers
that would leave the library folder are refused, image sizes and animation lengths are
bounded before decoding, and links in archives may not point outside the theme. See
**Hardening** in [CHANGES.md](CHANGES.md).

## Credits

- [Alex Zielenski](https://github.com/alexzielenski/Mousecape) wrote Mousecape and its
  cursor engine, which this fork still uses.
- [Max Rudberg](http://maxrudberg.com/) made the Svanslös example cape.
- [Mousecape-swiftUI](https://github.com/sdmj76/Mousecape-swiftUI) (sdmj76) had the idea
  of restoring the cursor size after display changes on macOS 27. Its licence forbids
  reusing its code, so none was taken.
- [Cursie](https://github.com/kwd421/macOS_Cursie) (kwd421) suggested asking the window server
  for its cursor names, choosing frames by time and reading localised file names in
  Windows themes. No code was taken.
- [macOS27-Cursors](https://github.com/Juwan-Hwang/macOS27-Cursors) (Juwan-Hwang) mapped
  the cursor identifiers to Apple's resource names, which Mousecape now shows. Its cape
  of Apple's own cursors isn't included.
- [MaCursor](https://github.com/writronic/MaCursor) (writronic): Mousecape reads its
  `.cursor` themes. The format was worked out from its files; MaCursor is GPL-3.0, so no
  code was taken.

## LICENSE

Alex Zielenski: "I worked very hard researching the private methods used in Mousecape and
creating this app. Please respect me and my work by not using any of the information
provided here for commercial purposes."

Copyright (c) 2013-2014, Alex Zielenski
All rights reserved.

Redistribution and use in source and binary forms, with or without modification, are permitted provided that the following conditions are met:

* Redistributions of source code must retain the above copyright notice, this list of conditions and the following disclaimer.
* Redistributions in binary form must reproduce the above copyright notice, this list of conditions and the following disclaimer in the documentation and/or other materials provided with the distribution.
* Any redistribution, use, or modification is done solely for personal benefit and not for any commercial purpose or for monetary gain

THIS SOFTWARE IS PROVIDED BY THE COPYRIGHT HOLDERS AND CONTRIBUTORS "AS IS" AND ANY EXPRESS OR IMPLIED WARRANTIES, INCLUDING, BUT NOT LIMITED TO, THE IMPLIED WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE ARE DISCLAIMED. IN NO EVENT SHALL THE COPYRIGHT HOLDER OR CONTRIBUTORS BE LIABLE FOR ANY DIRECT, INDIRECT, INCIDENTAL, SPECIAL, EXEMPLARY, OR CONSEQUENTIAL DAMAGES (INCLUDING, BUT NOT LIMITED TO, PROCUREMENT OF SUBSTITUTE GOODS OR SERVICES; LOSS OF USE, DATA, OR PROFITS; OR BUSINESS INTERRUPTION) HOWEVER CAUSED AND ON ANY THEORY OF LIABILITY, WHETHER IN CONTRACT, STRICT LIABILITY, OR TORT (INCLUDING NEGLIGENCE OR OTHERWISE) ARISING IN ANY WAY OUT OF THE USE OF THIS SOFTWARE, EVEN IF ADVISED OF THE POSSIBILITY OF SUCH DAMAGE.
