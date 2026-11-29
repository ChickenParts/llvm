# DOS32 directory iteration design

## Goal

Provide a native `dirent.h` implementation that lets unmodified CRuby 4.0.10
compile its `dir.c` for `i386-pc-msdos`, along with the `chdir`, `mkdir`, and
`rmdir` calls used directly by that source.

## Architecture

The native DOS SDK will define a private per-`DIR` object containing a
canonical absolute directory path, caller-owned DOS search state, the current
`struct dirent` storage, and a logical entry position. `opendir` validates the
path through the existing `stat` path and records its canonical form (`getcwd`
resolves `.`). It starts the DOS LFN/DTA search and caches the first result so
search errors surface at open; later `readdir` calls continue through the
existing find-next helper. Both helpers fall back to the legacy DTA path when
LFN search is unavailable. `closedir` releases the helper state even when
iteration stops early.
`rewinddir`, `telldir`, and `seekdir` use a logical entry count; seeking replays
the search from its pinned path.

Public entrypoints will preserve POSIX return conventions: `opendir` reports
missing paths and non-directories as errors, `readdir` distinguishes end of
search from DOS errors, and early close releases active LFN search handles.
The public `struct dirent` remains the SDK's standard layout and reports entry
names from the selected DOS search provider.

`mkdir` and `chdir` will wrap the existing DOS path helpers. `chdir` will
select a drive-qualified target drive as POSIX callers expect. `rmdir` will
use a directory-only DOS remove call, including the legacy fallback, so it
cannot remove regular files.

## Scope

CRuby probes `dirfd` and `fdopendir` conditionally. DOS search streams do not
have directory file descriptors, so this feature implements the iteration and
cursor functions directly used by `dir.c`. The staged qualification detected
`HAVE_DIRENT_H`, `HAVE_SEEKDIR`, and `HAVE_TELLDIR`, and compiled `dir.o`; it
did not select `dirfd`, `fdopendir`, `openat`, or `fstatat`.

## Acceptance

- Compile the unchanged CRuby `dir.c` with the staged native SDK headers.
- Build a Clang-driver native DOS guest that interleaves two directory streams,
  observes the DOS provider's `.` and `..` entries, distinguishes EOF from
  open/read errors, tests close/rewind/tell/seek, and verifies DOS search
  cleanup.
- Run that guest on headless MS-DOS 6.22 with CWSDPMI both without an LFN
  provider and with the pinned DOSLFN provider.
- Verify directory creation/removal, preservation of a regular file by
  `rmdir`, and drive-qualified `chdir`/`getcwd` consistency.
