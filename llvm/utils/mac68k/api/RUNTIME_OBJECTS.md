# Generated application-owned Toolbox storage

Most public variables declared by Universal Interfaces are owned by ROM or
System Software and therefore remain ordinary `extern` declarations. A small
number are different: the application must provide their storage even though
historical headers declare them as globals.

`runtime-objects.json` is the machine-readable allowlist for those exceptional
objects. Whole-SDK generation defines an object only when all of the following
are true:

1. the active SDK profile imported a public variable with the configured name;
2. its normalized type matches one of the configured accepted types;
3. the imported type resolves to the configured size and alignment;
4. the section, storage class, and visibility pass generator validation.

A mismatch is reported in `UNSUPPORTED.md`; the generator never guesses a size
or silently emits storage for an unfamiliar declaration.

The initial object is QuickDraw's application-owned `qd` global:

```text
name:       qd
type:       QDGlobals
size:       206 bytes
alignment:  2 bytes
section:    .bss.mac68k.quickdraw
```

Because `toolbox_stubs.s` is already compiled and linked whenever a generated
SDK overlay is selected, this definition works through both `mac68k-clang` and
the native `m68k-apple-classic` final-link path without a second runtime object
or driver-specific special case.
