# Fork check

Last check: 2026-12-20

Once a month, the projects related to this fork are checked for work worth taking: the
original Mousecape and MaCursor with all their forks - forks of forks too, so
Mousecape-swiftUI and its forks are part of the original's - plus Cursie and
macOS27-Cursors. What is watched is set in `Scripts/fork-check.conf`;
`Scripts/fork-check.sh` is generic and comes from the `fork-check` skill (replace it with
a newer copy from there, keep the conf). A SessionStart hook in Claude Code
(`Scripts/fork-check.sh hook`, set up in the user's own settings) reminds when the date
above is more than a month old.

## How to check

1. `Scripts/fork-check.sh changed` lists every branch that is new or moved since
   `Scripts/fork-heads.tsv` (repository, branch, old head or `new`). It takes about two
   minutes. `Scripts/fork-check.sh upstream` lists the pull requests and issues of the
   original, Mousecape-swiftUI and MaCursor opened or updated since the last check.
2. For each, read the new commits: `gh api repos/<owner>/<repo>/compare/<old>...<new>`,
   or, for a new fork, `repos/alexzielenski/Mousecape/compare/master...<owner>:<branch>`.
   Most new forks have no commits of their own. Never build or run fork code without
   asking.
3. Worth taking: fixes to the engine (apply, backup, reset, capture, the agent), findings
   about how macOS handles cursors, new cursor names on new macOS versions, importers,
   and hardening against broken files. Not: Xcode project or build changes, Intel builds,
   Sparkle, UI rewrites.
4. Licences: forks of the original are under its licence, so code may be taken with the
   source named. MaCursor is GPL-3.0 and Mousecape-swiftUI has no clear licence: ideas
   only, our own code.
5. Write the findings as TODO.md items (naming the source), update "State" below, set
   "Last check", then `Scripts/fork-check.sh snapshot`, and commit all three files.

## State

As of 2026-12-20 (the first check that also follows forks of forks):

- **alexzielenski/Mousecape** (the original): no commits after `184f87b`.
- **Forks of the original:** these have commits of their own:
  - SnowGlow-aww: macOS 26/27 fixes, faster apply, bug fixes, Windows import. Its branches
    were rewritten (new hashes, same commits); its findings are in TODO.md (MightyMouse
    bounds, global unregister, backups, display changes, dumps, `--create`).
  - wayou/Mousecape-TahoeSupport (new): sets the cursor scale again after waking from
    sleep and checks it every 2 s, and tints capes with the system's pointer colours. Both
    in TODO.md.
  - SkillzNoLogic/Mousecape-modern (new): a SwiftUI rewrite with `.ani` import and an
    "Explore" gallery from cursors-4u.com (TODO.md, gallery sources). It plays long
    animations itself, frame by frame, and finds the cursor on screen by a hot spot moved
    by 1/1024 point; our long animations work without that.
  - AdamWawrzynkowskiGF/Mousecape-TahoeSupport and its forks (architaktus, Aintor,
    Xinaction, emiliaartificer1, hudianlao48, orion1vi and others): the arrow and I-beam
    registered under every name that `CGSCursorNameForSystemCursor` gives, including
    `ArrowCtx` and `IBeamXOR`, which can hold other artwork. Nothing to take.
  - Alex-Simedrea (`ArrowS`/`IBeamS`, long animations), saltjsx (a capture fallback),
    doctorllll (Windows import), chornthorn (SwiftUI port): nothing new for us.
  - Synaptic-Code, YanYangheng (new): UI, a bundled theme, a menu bar; nothing for us.
  - The rest have no commits of their own or only change build settings, signing or CI.
- **sdmj76/Mousecape-swiftUI** (no clear licence: ideas only), v1.3.0 and v1.3.1: canvas
  padding on a MacBook Neo, confirmed on a `Mac17,5` (TODO.md, known issues); restores
  checked before their backups are removed (TODO.md, low priority); the pointer hidden
  while applying and resetting (TODO.md); cursor shadows, binary plist capes, a HEIC to
  PNG fallback, apply progress. Its issue #27 (Windows Busy and Working swapped) doesn't
  affect us: we map Busy to the wait cursor and Working in Background to cursor 4. Forks:
  CX330-YCH (long animations through SkyLight's IPC, now also on macOS 15; merged into
  sdmj76); wiggly-sheets (new: light/dark capes, MaCursor and Windows import, an engine
  ported to Swift, a reset from the core cursors instead of backups, and "the window
  server resets a scale below 0.5 to 1x", in NOTES.md); franklintra, LingXiFox and the
  forks of isandrel and MoriMeina: nothing of their own.
- **kwd421/macOS_Cursie**, **Juwan-Hwang/macOS27-Cursors:** no new commits.
- **writronic/MaCursor** (GPL-3.0): v3.0.0 adds a new main window, a cursor highlight,
  particles, a magnifier and a Theme Gallery (`gallery.json` in its release `gallery`,
  `.cursor` files with checksums; TODO.md, gallery sources). Issue #52 (cursors blurry
  when enlarged on 4K) is about low-resolution theme artwork.
- **Forks of MaCursor:** EKIKOUKA (README only), playagain96 and XDanfr (M3E themes,
  which MaCursor itself now ships) and gulzxeric (PR #47 and its test branch) have commits
  of their own; the new forks (LuckyQ7, appbuilding2) have none.
