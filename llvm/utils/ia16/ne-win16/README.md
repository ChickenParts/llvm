# Win16 NE import acceptance

Build with this fork's Clang and LLD:

    ruby prepare.rb <llvm-prefix> <new-build-directory>
    ninja -C <new-build-directory>

The probes use `ia16-pc-windows-elf`, selecting Microsoft-compatible Win16 C
register preservation while producing ELF input for the NE linker.
An optional third argument selects a separate LLD executable during feature
qualification. The generated Ninja file tracks both tool executables as inputs.
These freestanding C programs require no external C library or import library.

Copy direct.exe and indirect.exe onto a Windows 95 OSR2 test guest. Each
displays a MessageBox titled "LLVM 295 direct" or "LLVM 295 indirect", with text
"LLVM NE imports work". Dismiss it with OK. Successful completion emits
LLVM-NE295-DIRECT-PASS or LLVM-NE295-INDIRECT-PASS to COM1 and exits through
KERNEL.DOS3CALL. A failed API check emits LLVM-NE295-FAIL.

The startup calls KERNEL.InitTask, KERNEL.WaitEvent and USER.InitApp. Both
programs call documented KERNEL/USER/GDI functions imported by ordinal and
USER.MESSAGEBOX imported by name. The indirect variant loads GetVersion from
a volatile imported far function pointer, ensuring an actual indirect call.
The source uses Pascal far-call prototypes and far data pointers.

The additional `cdecl.exe` program is compiled at `-O1`. It calls the retail
USER `_WSPRINTF` export using a C far-call prototype, verifies the returned
length and complete formatted string, displays "LLVM 297 cdecl", and emits
`LLVM-NE297-CDECL-PASS` after dismissal and normal exit. The name includes its
leading underscore, as recorded in the retail module's export table. All
three programs start after InitTask has written the Windows instance-data
area, and their initial serial BEGIN text must remain intact.

Inspect imports and loader fixups with:

    llvm-readobj --file-headers --sections --relocations direct.exe indirect.exe
    llvm-objdump -r direct.exe indirect.exe

Retain the tool revisions, output hashes, serial results and MessageBox
screenshots when recording acceptance. Run guests headlessly with an owned
QMP connection and private writable media; stop them after qualification.
