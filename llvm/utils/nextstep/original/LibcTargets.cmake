# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Explicit C translation-unit subsets from the archived libc-34.1 Makefiles.
# These targets produce separate static component archives for compiler
# acceptance; they do not claim to assemble the complete NeXT libc archive.

set(NEXT_LIBC_ROOT "${NEXT_SOURCE_ROOT}/libc-34.1")
set(NEXT_LIBC_PUBLIC_INCLUDE_DIR "${NEXT_LIBC_ROOT}/usr.include")
set(NEXT_LIBC_COMPILER_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/cc-31.1/include")

function(next_libc_component target_suffix archive_suffix source_directory)
  set(source_paths)
  foreach(source IN LISTS ARGN)
    set(source_path "${NEXT_LIBC_ROOT}/${source_directory}/${source}")
    if(NOT EXISTS "${source_path}")
      message(FATAL_ERROR "Missing archived libc source: ${source_path}")
    endif()
    list(APPEND source_paths "${source_path}")
  endforeach()

  add_library(next_libc_${target_suffix} STATIC EXCLUDE_FROM_ALL ${source_paths})
  set_target_properties(next_libc_${target_suffix} PROPERTIES
    OUTPUT_NAME "next-original-libc-${archive_suffix}"
    ARCHIVE_OUTPUT_DIRECTORY "${CMAKE_BINARY_DIR}/lib")
  target_link_libraries(next_libc_${target_suffix} PRIVATE next_original_policy)
  target_include_directories(next_libc_${target_suffix} PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    "${NEXT_LIBC_COMPILER_INCLUDE_DIR}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
endfunction()

# libc/ansi/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
next_libc_component(ansi ansi libc/ansi
  atexit.c bsearch.c clock.c difftime.c div.c feof.c ferror.c fgetpos.c
  fsetpos.c getc.c isalnum.c isalpha.c iscntrl.c isdigit.c isgraph.c
  islower.c isprint.c ispunct.c isspace.c isupper.c isxdigit.c ldiv.c
  localeconv.c mblen.c mbstowcs.c mbtowc.c putc.c raise.c setlocale.c
  setvbuf.c strcoll.c strerror.c strftime.c strstr.c strtol.c tmpfile.c
  tmpnam.c tolower.c toupper.c va_end.c wcstombs.c wctomb.c)

# libc/gen/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
next_libc_component(gen gen libc/gen
  abort.c alarm.c aliasdb.c atoi.c atol.c cfree.c closedir.c crypt.c ctime.c
  ctime_data.c ctype_.c debug_malloc.c errlst.c errstrings.c execvp.c
  exportent.c fgetpwent.c frexp.c fstab.c getenv.c getgrent.c getlogin.c
  getpass.c getpwent.c getttyent.c getttynam.c getusershell.c getwd.c
  initgroups.c isatty.c malloc.c malloc_server.c mkstemp.c mktemp.c mntent.c
  ndbm.c nlist.c opendir.c perror.c popen.c port_listen.c psignal.c qsort.c
  random.c readdir.c realpath.c regex.c scandir.c seekdir.c setgid.c
  setegid.c setrgid.c setuid.c seteuid.c setruid.c siginterrupt.c siglist.c
  signal.c sigstrings.c sleep.c strcasecmp.c swab.c syslog.c system.c
  telldir.c time.c timezone.c ttyname.c ttyslot.c ualarm.c usleep.c)

# libc/stdio/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
next_libc_component(stdio stdio libc/stdio
  bsd_sprintf.c bsd_vsprintf.c clrerr.c doscan.c exit.c fdopen.c fgetc.c
  filbuf.c findiop.c flsbuf.c fopen.c fprintf.c fputc.c fread.c freopen.c
  fseek.c ftell.c fwrite.c getchar.c getw.c iob.c printf.c putchar.c putw.c
  rew.c scanf.c setbuf.c setbuffer.c sprintf.c strout.c ungetc.c vfprintf.c
  vprintf.c vsprintf.c fgets.c fputs.c gets.c puts.c)

# libc/next/gen/Makefile C subset; its CFLAGS also has -I../.., which is the
# libc source directory. The Makefile's SFILES are intentionally outside this
# target and remain unbuilt pending the assembly preprocessing gate below.
next_libc_component(next_gen next-gen libc/next/gen
  atof.c disktab.c ecvt.c isinf.c isnan.c setjmperr.c getmachhead.c
  getsecbyname.c getsegbyname.c get_end.c gmon.c modf.c fabs.c ldexp.c)
target_include_directories(next_libc_next_gen PRIVATE "${NEXT_LIBC_ROOT}/libc")

# libc/next/stdio/Makefile contains this single C source and no assembly.
next_libc_component(next_stdio next-stdio libc/next/stdio doprnt.c)

# libc/next/ansi/Makefile C subset; its original include flags are -I../..
# and -I../../sys, in addition to the public usr.include directory.
next_libc_component(next_ansi next-ansi libc/next/ansi strtod.c)
target_include_directories(next_libc_next_ansi PRIVATE
  "${NEXT_LIBC_ROOT}/libc"
  "${NEXT_LIBC_ROOT}/libc/next/sys")

# libc/next/sys/Makefile C subset only. The original Makefile has four C
# files and a separate large SFILES list; preserving all CFILES here keeps
# source failures visible without claiming the syscall assembly is accepted.
next_libc_component(next_sys next-sys-c libc/next/sys
  sigvec.c sigcatch.c errno.c gettimeofday.c)

# The archived next/sys .s.o rule first preprocesses with the target C
# compiler, CFLAGS/COPTS and -DASSEMBLER, then invokes the target assembler:
#   $(CC) -MD -E $(CFLAGS) $(COPTS) -DASSEMBLER $< >x.s
#   $(AS) x.s -o $@
# CMake's ordinary ASM rule would assemble these .s files without that CPP
# pass. Keep them out until a dedicated output-only preprocess + llvm-mc rule
# reproduces this sequence and has its own verified target ABI gate.
