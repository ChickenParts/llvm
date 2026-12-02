# Mixed-width CPL3 error-gate runtime probe

Run `ruby run.rb [--bochs] TOOLCHAIN DOS_FLOPPY NEW_OUTPUT`. The runner builds
the probe with Ninja, boots a private copy of the DOS floppy without a display,
and records tool, header, input-image, and source hashes.

The monitor installs one #GP gate and one #NP gate, both targeting the same
`x86_owned_cpl3_exception32_stack16` function. It launches an IA-16 CPL3 client
with a B=1 stack. The client raises #GP with CLI, changes SS to a same-base B=0
descriptor while retaining a nonzero high ESP sentinel, raises #NP by loading a
non-present data selector, switches back to B=1, and raises a second #GP.
The first two exceptions return through the same alias-backed gate. The final
handler transfers to the monitor, which checks stack guards and DOS recovery;
the batch sentinel must then run.

The small `.S` file is test machinery for the client's real LSS transitions
and non-present DS load. The production return path is the existing Clang
attribute and #392 lowering. This probe checks that one fixed B=0 provider
alias can return the captured full client ESP for both B=0 and B=1 client
stacks. It does not change or claim the compiler contract by itself.
