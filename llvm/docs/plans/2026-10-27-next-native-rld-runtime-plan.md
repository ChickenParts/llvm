# Native original RLD acceptance plan

The next user continuation authorizes proceeding with the previously proposed
narrow, default-off GNU zero-ifdef mode. Compiler and archive changes remain
isolated until feature qualification; original consumer sources stay unchanged.

## Compiler and archive gates

- Test exactly a sole unexpanded `0` in `#ifdef`/`#ifndef`, explicitly enabled
  in GNU89 C/Objective-C. Keep other numbers, macro definitions, `defined(0)`,
  elif directives, extra operands and other language modes strict. Check
  callbacks, nesting and repeated includes.
- Build the sixteen original `-DRLD` sources and genuine ld_vers.c in archived
  order at O0/O1. Scope the new mode to symbols.c. No old profiling pool,
  source rewrites, conversion diagnostic demotions or fabricated symbols.
- Check source/recipe/header pins, symbol names/kinds, actual producing tools,
  argv/dependencies, canonical archive/index and version stamp. Exercise
  mutation, output guards and missing-output recovery.
- Add only the qualified archive to the actual three-import WindowServer
  baseline and record real transitive failures. Do not suppress link errors.

## Independent runtime fixture

Keep the earlier SDK-backed fixture unchanged. A separate source-linked caller
exports a helper for a raw M68k object module's external callback relocation.
It loads its own executable as base, loads the module, resolves its entry and
requires call result 42. It also checks missing-name lookup clears the address,
missing-file load fails with memory error-stream output, and subsequent valid
load works. Request unload with deallocation, require the symbol to disappear,
check empty unload fails, then repeat the full cycle.

Compile the new caller and unchanged existing callback module through Ninja.
Link with qualified native RLD and matching source-built startup/runtime;
exclude SDK fixed-VM RLD imports. Capture inputs, receipts, tool hashes and
ordered extraction. An unload success return is a bounded API result, not
proof of complete VM reclamation or broad relocation coverage.

Use one headless disposable child of the pinned source-kernel image, explicit
QMP/PID ownership, phase markers and process status. A crash or absent marker
is not a pass. Stop the owned guest and extraction export and verify cleanup
against host-visible processes. Static server, native RLD fixture, sound
playback, WindowServer and desktop remain separate acceptance gates.
