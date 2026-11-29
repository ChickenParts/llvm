# DOS32 realpath

`realpath` returns an existing, drive-qualified DOS path with `/` separators.
It accepts absolute, drive-relative and current-drive-rooted names, and queries
per-drive current directories without changing the active drive. It checks each
component before processing `..`, including directory requirements for trailing
separators. DOS filesystems in this SDK do not provide symbolic links.

The DOS truename provider limits paths to 259 bytes plus a terminator. Longer
inputs or results fail rather than truncate. A null output buffer allocates an
exact-sized result that the caller must free; otherwise the caller supplies a
buffer large enough for the canonical name. DOS devices and provider results
without a drive-qualified path are not represented as ordinary filesystem paths.
