# iOS: one app, games as plug-in engines

Goal: a new game (Up Your Arsenal next) ships as one small file added to an existing build,
not as a rebuild of the whole IPA.

## What already is plug-in
Disc data. Imports land in `Documents/OpenRAC/data/<game>/` and are read at run time.
`port/ios/engines.json` already keys each importer and ready-file by engine (`rac2/ntsc`, `rac2/ntsc2`).

## What is not
Each game's engine is native code linked into the one executable (`openrac-<id>`, with
`OPENRAC_IOS_GAME` choosing one in `port/cmake/Games.cmake`). iOS runs only code signed together
with the app. SideStore/LiveContainer sign every nested framework at install, so an engine shipped
as a `.dylib` *inside* the app bundle is signed with it; a file dropped into Files is not.

## Plan
1. **Shell + engines.** The executable becomes the shell (launcher, Python importer, SDL, MoltenVK).
   Each game's `main.cpp` + `openrac_<id>_game` is built as `Frameworks/engine-<id>.dylib`
   exporting `openrac_engine_main(argc, argv)`. Play picks the engine by the selected version key
   and `dlopen`s it. Shared libraries (SDL, runtime, renderer) stay in the shell; engines resolve
   them with `-undefined dynamic_lookup`.
2. **Engine manifest.** `engines.json` gains `"library": "engine-rac2-ntsc.dylib"`; `bundle.py`
   takes several targets and the launcher lists every engine present.
3. **Add-an-engine workflow.** CI builds one engine dylib, downloads the latest release IPA,
   unzips it, adds `Frameworks/engine-<id>.dylib`, merges its entry into the bundled engine
   manifest, rezips. You re-sign and reinstall it through SideStore; no full recompile.

## Status
Design only. Step 1 needs a macOS CI build to validate (no local Mac); expect a few iterations.
