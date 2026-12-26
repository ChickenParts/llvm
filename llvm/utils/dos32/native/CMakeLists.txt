# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

cmake_minimum_required(VERSION 3.20)
project(LLVMNativeDOS32 LANGUAGES C CXX ASM)

if(NOT CMAKE_C_COMPILER_ID STREQUAL "Clang" OR
   NOT CMAKE_CXX_COMPILER_ID STREQUAL "Clang" OR
   NOT CMAKE_ASM_COMPILER_ID STREQUAL "Clang")
  message(FATAL_ERROR "Use ClangDOS32.cmake to select the Clang cross toolchain")
endif()

get_filename_component(repo "${CMAKE_CURRENT_SOURCE_DIR}/../../../.." ABSOLUTE)
set(libc "${repo}/libc")
set(lld "${LLVM_TOOLS_DIR}/ld.lld")
option(DOS32_ENABLE_COOPERATIVE_THREADS
  "Build and install the opt-in native DOS32 cooperative threading SDK." OFF)

find_package(Python3 REQUIRED COMPONENTS Interpreter)
set(hdrgen "${libc}/utils/hdrgen")
file(GLOB hdrgen_sources CONFIGURE_DEPENDS "${hdrgen}/hdrgen/*.py")
set(sdk_headers "${CMAKE_CURRENT_BINARY_DIR}/include")
file(MAKE_DIRECTORY "${sdk_headers}")
configure_file("${libc}/include/__llvm-libc-common.h"
               "${sdk_headers}/__llvm-libc-common.h" COPYONLY)
file(GLOB_RECURSE sdk_header_sources CONFIGURE_DEPENDS
     "${libc}/include/llvm-libc-macros/*.h"
     "${libc}/include/llvm-libc-types/*.h")
foreach(source IN LISTS sdk_header_sources)
  file(RELATIVE_PATH relative "${libc}/include" "${source}")
  get_filename_component(destination_dir "${sdk_headers}/${relative}" DIRECTORY)
  file(MAKE_DIRECTORY "${destination_dir}")
  configure_file("${source}" "${sdk_headers}/${relative}" COPYONLY)
endforeach()
set(dos32_type_overrides "${libc}/include/dos/llvm-libc-types/sigset_t.h")
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  file(GLOB dos32_pthread_types CONFIGURE_DEPENDS
       "${libc}/include/dos/llvm-libc-types/pthread*.h"
       "${libc}/include/dos/llvm-libc-types/__pthread_cleanup_buffer.h")
  list(APPEND dos32_type_overrides ${dos32_pthread_types})
  set(dos32_pthread_macro_header "${sdk_headers}/llvm-libc-macros/pthread-macros.h")
  configure_file("${libc}/include/dos/llvm-libc-macros/pthread-macros.h"
                 "${dos32_pthread_macro_header}" COPYONLY)
  list(APPEND dos32_header_exclusions PATTERN "pthread-macros.h" EXCLUDE)
endif()
foreach(source IN LISTS dos32_type_overrides)
  get_filename_component(header_name "${source}" NAME)
  # Install each override once, even when source timestamps match.
  list(APPEND dos32_header_exclusions PATTERN "${header_name}" EXCLUDE)
  set(destination "${sdk_headers}/llvm-libc-types/${header_name}")
  configure_file("${source}" "${destination}" COPYONLY)
  list(APPEND dos32_type_headers "${destination}")
endforeach()
configure_file("${libc}/include/dos/utime.h" "${sdk_headers}/utime.h" COPYONLY)
configure_file("${libc}/include/dos/signal.h" "${sdk_headers}/signal.h"
               COPYONLY)
configure_file("${libc}/include/dos/dos32/filesystem.h"
               "${sdk_headers}/dos32/filesystem.h" COPYONLY)
configure_file("${libc}/include/dos/dos32/bridge.h"
               "${sdk_headers}/dos32/bridge.h" COPYONLY)
configure_file("${libc}/include/dos/dos32/process.h"
               "${sdk_headers}/dos32/process.h" COPYONLY)

# Generate the public declarations for the entrypoints built below.
function(add_dos32_header name)
  set(output "${sdk_headers}/${name}.h")
  set(spec "${libc}/include/${name}.yaml")
  if(EXISTS "${libc}/include/dos/${name}.yaml")
    set(spec "${libc}/include/dos/${name}.yaml")
  endif()
  set(entrypoints ${ARGN})
  list(TRANSFORM entrypoints PREPEND "--entry-point=")
  add_custom_command(OUTPUT "${output}"
    COMMAND "${CMAKE_COMMAND}" -E env PYTHONDONTWRITEBYTECODE=1
            "${Python3_EXECUTABLE}" "${hdrgen}/main.py"
            --output "${output}" --depfile "${output}.d"
            --write-if-changed "${spec}" ${entrypoints}
    DEPENDS "${spec}" "${hdrgen}/main.py" ${hdrgen_sources}
    DEPFILE "${output}.d"
    VERBATIM)
  get_filename_component(subdirectory "${name}" DIRECTORY)
  install(FILES "${output}" DESTINATION "lib/dos32/include/${subdirectory}")
  set(public_headers ${public_headers} "${output}" PARENT_SCOPE)
endfunction()

set(dos32_string_functions
    memchr memcmp memcpy memmove memset strcat strchr strcmp strcoll strcpy strdup
    strcspn strerror strlen strnlen strncat strncmp strncpy strpbrk strrchr strspn
    strstr strtok strxfrm)
set(dos32_fenv_functions
    feclearexcept fegetenv fegetexceptflag fegetround feholdexcept
    feraiseexcept fesetenv fesetexceptflag fesetround fetestexcept feupdateenv)
set(dos32_ctype_functions isalnum isalpha isblank iscntrl isdigit isgraph
                         islower isprint ispunct isspace isupper isxdigit
                         tolower toupper)
set(dos32_math_functions
    acos asin atan atan2 ceil ceilf cos exp exp2 expm1 fabs fabsf fabsl floor
    floorf fmod frexp ldexp log log10 log1p log2 log2f logb lround modf pow
    rint round sin sqrt sqrtf tan trunc nextafter)
set(dos32_stdio_functions clearerr fclose feof ferror fflush fgetc fgets fopen fprintf
                          fputc fputs fread fseek fseeko ftell ftello fwrite
                          getc getchar perror printf putc putchar puts ungetc
                          vfprintf vprintf)
set(dos32_wchar_functions
    wcslen wcsnlen wctob btowc mbrtowc mbsnrtowcs mbsrtowcs mbsinit mbrlen
    wmemset wcschr wcsncmp wcscmp wcscasecmp wcsncasecmp wcscoll wcspbrk
    wcsrchr wcsspn wcscspn wmemcmp wmemchr wmempcpy wmemcpy wmemmove wcsncpy
    wcscat wcslcat wcsstr wcsncat wcsnrtombs wcsrtombs wcrtomb wcscpy wcsdup
    wcslcpy wcstok wcpcpy wcpncpy wcstol wcstoll wcstoul wcstoull wcstof wcstod
    wcstold wcsxfrm fgetwc fgetws fputwc fputws fwide getwc getwchar putwc
    putwchar ungetwc)
set(dos32_wctype_functions
    iswalpha iswupper iswcntrl iswgraph iswdigit iswlower iswspace iswblank
    iswxdigit iswalnum iswpunct iswprint iswctype wctype towlower towupper)
set(dos32_wchar_sources)
foreach(function IN LISTS dos32_wchar_functions)
  list(APPEND dos32_wchar_sources "${libc}/src/wchar/${function}.cpp")
endforeach()
set(dos32_wctype_sources)
foreach(function IN LISTS dos32_wctype_functions)
  list(APPEND dos32_wctype_sources "${libc}/src/wctype/${function}.cpp")
endforeach()
add_dos32_header(assert __assert_fail)
add_dos32_header(ctype ${dos32_ctype_functions})
add_dos32_header(dirent closedir opendir readdir rewinddir seekdir telldir)
add_dos32_header(endian)
add_dos32_header(errno)
add_dos32_header(fcntl open fcntl setmode)
add_dos32_header(io setmode)
add_dos32_header(fenv ${dos32_fenv_functions})
add_dos32_header(inttypes imaxabs imaxdiv strtoimax strtoumax)
add_dos32_header(limits)
add_dos32_header(locale duplocale freelocale localeconv newlocale setlocale
                        uselocale)
add_dos32_header(math ${dos32_math_functions})
add_dos32_header(malloc aligned_alloc calloc free malloc realloc)
add_dos32_header(setjmp longjmp setjmp)
add_dos32_header(stdio ${dos32_stdio_functions} asprintf fdopen fileno freopen
                        pclose popen remove rename setbuf setvbuf snprintf
                        sprintf sscanf vsnprintf vsprintf)
add_dos32_header(stdlib _Exit abort abs aligned_alloc atol atexit atof atoi
                        bsearch calloc div exit free getenv labs ldiv llabs
                        lldiv malloc mbtowc putenv qsort rand realloc realpath
                        setenv srand strtod strtof strtol strtold strtoll strtoul strtoull
                        system unsetenv)
add_dos32_header(string ${dos32_string_functions})
add_dos32_header(strings bcmp strcasecmp strncasecmp)
add_dos32_header(sys/file flock)
add_dos32_header(sys/stat chmod mkdir stat fstat lstat fchmod umask)
add_dos32_header(sys/mman mmap mprotect munmap)
add_dos32_header(poll poll)
add_dos32_header(sys/select select)
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  add_dos32_header(pthread)
endif()
add_dos32_header(sys/types)
add_dos32_header(sys/wait wait waitpid)
add_dos32_header(wchar ${dos32_wchar_functions})
add_dos32_header(wctype ${dos32_wctype_functions})
add_dos32_header(time clock clock_getres clock_gettime difftime gmtime gmtime_r localtime localtime_r mktime
                       nanosleep strftime time timespec_get tzset)
add_dos32_header(sys/time gettimeofday)
add_dos32_header(unistd _exit access chdir chown close dup dup2 execl execle
                        execv execve fdatasync fsync ftruncate getcwd getegid
                        geteuid getgid getlogin getopt getpid getppid getuid
                        isatty lseek pipe pread pwrite read rmdir sleep sysconf
                        truncate unlink write)
add_custom_target(dos32_headers ALL DEPENDS ${public_headers})
include(DOS32Runtimes.cmake)

set(support_headers "${CMAKE_CURRENT_BINARY_DIR}/libc-internal")
configure_file("${libc}/src/stdlib/baremetal/abort_utils.h"
               "${support_headers}/src/stdlib/abort_utils.h" COPYONLY)

add_library(dos32_flags INTERFACE)
target_compile_options(dos32_flags INTERFACE
  -march=i386 -Os -ffreestanding -fno-pic -fno-pie -fno-stack-protector
  -fno-asynchronous-unwind-tables
  $<$<COMPILE_LANGUAGE:CXX>:-fno-exceptions;-fno-rtti>)

add_library(dos32_runtime STATIC
  "${libc}/src/__support/CPP/new.cpp"
  "${libc}/src/__support/OSUtil/baremetal/exit.cpp"
  "${libc}/src/__support/OSUtil/baremetal/io.cpp"
  "${libc}/src/__support/StringUtil/error_to_string.cpp"
  "${libc}/src/__support/File/dos/file.cpp"
  "${libc}/src/__support/freelist.cpp"
  "${libc}/src/__support/freelist_heap.cpp"
  "${libc}/src/__support/freetrie.cpp"
  "${libc}/src/assert/generic/__assert_fail.cpp"
  "${libc}/src/compiler/generic/__stack_chk_fail.cpp"
  "${libc}/src/errno/libc_errno.cpp"
  "${libc}/src/errno/program_invocation_name.cpp"
  "${libc}/src/errno/program_invocation_short_name.cpp"
  "${libc}/src/setjmp/x86_64/longjmp.cpp"
  "${libc}/src/setjmp/x86_64/setjmp.cpp"
  "${libc}/src/stdio/snprintf.cpp"
  "${libc}/src/stdio/snprintf_modular.cpp"
  "${libc}/src/stdio/sprintf.cpp"
  "${libc}/src/stdio/sprintf_modular.cpp"
  "${libc}/src/stdio/asprintf.cpp"
  "${libc}/src/stdio/dos/printf_modular.cpp"
  "${libc}/src/stdio/dos/fdopen.cpp"
  "${libc}/src/stdio/dos/popen.cpp"
  "${libc}/src/stdio/generic/freopen.cpp"
  "${libc}/src/stdio/sscanf.cpp"
  "${libc}/src/stdio/setbuf.cpp"
  "${libc}/src/stdio/setvbuf.cpp"
  "${libc}/src/stdio/vsnprintf.cpp"
  "${libc}/src/stdio/vsprintf.cpp"
  "${libc}/src/stdio/vsprintf_modular.cpp"
  "${libc}/src/locale/locale.cpp"
  "${libc}/src/locale/localeconv.cpp"
  "${libc}/src/locale/duplocale.cpp"
  "${libc}/src/locale/freelocale.cpp"
  "${libc}/src/locale/newlocale.cpp"
  "${libc}/src/locale/setlocale.cpp"
  "${libc}/src/locale/uselocale.cpp"
  "${libc}/src/stdlib/_Exit.cpp"
  "${libc}/src/stdlib/abort.cpp"
  "${libc}/src/stdlib/abs.cpp"
  "${libc}/src/stdlib/atol.cpp"
  "${libc}/src/stdlib/atof.cpp"
  "${libc}/src/stdlib/atoi.cpp"
  "${libc}/src/stdlib/atexit.cpp"
  "${libc}/src/stdlib/bsearch.cpp"
  "${libc}/src/stdlib/div.cpp"
  "${libc}/src/stdlib/environ_internal.cpp"
  "${libc}/src/stdlib/exit.cpp"
  "${libc}/src/stdlib/getenv.cpp"
  "${libc}/src/stdlib/putenv.cpp"
  "${libc}/src/stdlib/setenv.cpp"
  "${libc}/src/stdlib/unsetenv.cpp"
  "${libc}/src/stdlib/dos/process.cpp"
  "${libc}/src/stdlib/dos/rand.cpp"
  "${libc}/src/stdlib/dos/realpath.cpp"
  "${libc}/src/stdlib/labs.cpp"
  "${libc}/src/stdlib/ldiv.cpp"
  "${libc}/src/stdlib/llabs.cpp"
  "${libc}/src/stdlib/lldiv.cpp"
  "${libc}/src/stdlib/mbtowc.cpp"
  "${libc}/src/__support/wchar/mbrtowc.cpp"
  "${libc}/src/stdlib/baremetal/aligned_alloc.cpp"
  "${libc}/src/stdlib/baremetal/calloc.cpp"
  "${libc}/src/stdlib/baremetal/free.cpp"
  "${libc}/src/stdlib/baremetal/malloc.cpp"
  "${libc}/src/stdlib/qsort.cpp"
  "${libc}/src/stdlib/baremetal/realloc.cpp"
  "${libc}/src/stdlib/strtod.cpp"
  "${libc}/src/stdlib/strtof.cpp"
  "${libc}/src/stdlib/strtol.cpp"
  "${libc}/src/stdlib/strtold.cpp"
  "${libc}/src/stdlib/strtoll.cpp"
  "${libc}/src/stdlib/strtoul.cpp"
  "${libc}/src/stdlib/strtoull.cpp"
  "${libc}/src/strings/bcmp.cpp"
  "${libc}/src/strings/strcasecmp.cpp"
  "${libc}/src/strings/strncasecmp.cpp"
  "${libc}/src/time/difftime.cpp"
  "${libc}/src/time/mktime.cpp"
  "${libc}/src/time/gmtime.cpp"
  "${libc}/src/time/gmtime_r.cpp"
  "${libc}/src/time/localtime.cpp"
  "${libc}/src/time/localtime_r.cpp"
  "${libc}/src/time/strftime.cpp"
  "${libc}/src/time/time.cpp"
  "${libc}/src/time/time_utils.cpp"
  "${libc}/src/__support/time/dos/clock_gettime.cpp"
  "${libc}/src/time/dos/clock.cpp"
  "${libc}/src/time/dos/clock_getres.cpp"
  "${libc}/src/time/dos/clock_gettime.cpp"
  "${libc}/src/time/dos/timespec_get.cpp"
  "${libc}/src/sys/time/gettimeofday.cpp"
  "${libc}/src/time/dos/tzset.cpp"
  ${dos32_wchar_sources}
  ${dos32_wctype_sources}
  "${libc}/src/dirent/dos/dirent.cpp"
  "${libc}/src/sys/file/dos/flock.cpp"
  "${libc}/src/sys/stat/dos/fchmod.cpp"
  "${libc}/src/sys/stat/dos/mkdir.cpp"
  "${libc}/src/sys/mman/dos/mman.cpp"
  "${libc}/startup/dos/mman.S"
  "${libc}/startup/dos/page_size.S"
  "${libc}/src/sys/select/dos/select.cpp"
  "${libc}/src/poll/dos/poll.cpp"
  "${libc}/src/fcntl/dos/fcntl.cpp"
  "${libc}/src/__support/OSUtil/dos/pipe_runtime.cpp"
  "${libc}/src/unistd/_exit.cpp"
  "${libc}/src/unistd/dos/access.cpp"
  "${libc}/src/unistd/dos/chdir.cpp"
  "${libc}/src/unistd/dos/getpid.cpp"
  "${libc}/src/unistd/dos/identity.cpp"
  "${libc}/src/unistd/dos/getlogin.cpp"
  "${libc}/src/unistd/dos/chown.cpp"
  "${libc}/src/sys/stat/dos/chmod.cpp"
  "${libc}/src/sys/stat/dos/umask.cpp"
  "${libc}/src/signal/dos/kill.cpp"
  "${libc}/src/unistd/dos/rmdir.cpp"
  "${libc}/src/unistd/dos/sleep.cpp"
  "${libc}/src/unistd/dos/sysconf.cpp"
  "${libc}/src/unistd/environ.cpp"
  "${libc}/src/unistd/getopt.cpp"
  "${libc}/startup/baremetal/fini.cpp"
  "${libc}/startup/baremetal/init.cpp"
  "${libc}/startup/dos/start.cpp"
  "${libc}/startup/dos/signal.S"
  "${libc}/src/signal/dos/signal.cpp"
  "${libc}/src/__support/OSUtil/dos/io.cpp"
  "${libc}/src/__support/OSUtil/dos/mouse_callback.cpp"
  "${libc}/startup/dos/mouse_callback.S"
  "${libc}/src/__support/OSUtil/dos/stdio.cpp")
foreach(name IN LISTS dos32_string_functions)
  target_sources(dos32_runtime PRIVATE "${libc}/src/string/${name}.cpp")
endforeach()
foreach(name IN LISTS dos32_fenv_functions)
  target_sources(dos32_runtime PRIVATE "${libc}/src/fenv/${name}.cpp")
endforeach()
foreach(name IN LISTS dos32_ctype_functions)
  target_sources(dos32_runtime PRIVATE "${libc}/src/ctype/${name}.cpp")
endforeach()
foreach(name IN LISTS dos32_stdio_functions)
  if(name STREQUAL "fflush")
    target_sources(dos32_runtime PRIVATE
      "${libc}/src/stdio/fflush.cpp"
      "${libc}/src/stdio/generic/fflush_internal.cpp")
  else()
    target_sources(dos32_runtime PRIVATE "${libc}/src/stdio/generic/${name}.cpp")
  endif()
endforeach()
foreach(name IN LISTS dos32_math_functions)
  target_sources(dos32_runtime PRIVATE "${libc}/src/math/generic/${name}.cpp")
endforeach()
foreach(name IN ITEMS imaxabs imaxdiv strtoimax strtoumax)
  target_sources(dos32_runtime PRIVATE "${libc}/src/inttypes/${name}.cpp")
endforeach()
target_compile_features(dos32_runtime PRIVATE cxx_std_17)
target_compile_definitions(dos32_runtime PRIVATE
  LIBC_FULL_BUILD LIBC_COPT_PUBLIC_PACKAGING LIBC_NAMESPACE=__llvm_libc
  LIBC_TARGET_OS_IS_DOS32 LIBC_COPT_SUPPORT_ENVIRON
  LIBC_CONF_DEFAULT_LOCALE="C"
  # The i386 SDK uses x87. Clinger's fast path requires arithmetic at the
  # destination precision, which x87 intermediate values need not have.
  LIBC_COPT_STRTOFLOAT_DISABLE_CLINGER_FAST_PATH
  LIBC_ERRNO_MODE=LIBC_ERRNO_MODE_SHARED
  LIBC_THREAD_MODE=LIBC_THREAD_MODE_SINGLE)
add_dependencies(dos32_runtime dos32_headers)
target_include_directories(dos32_runtime PRIVATE "${libc}" "${support_headers}"
                                                "${sdk_headers}" "${libc}/include")
target_link_libraries(dos32_runtime PRIVATE dos32_flags)
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  target_compile_definitions(dos32_runtime PRIVATE
    LIBC_TARGET_DOS32_COOPERATIVE_THREADS)
endif()

add_library(dos32_crt OBJECT "${libc}/startup/dos/start.S")
target_link_libraries(dos32_crt PRIVATE dos32_flags)
add_library(dos32_debug_crt OBJECT "${libc}/startup/dos/start.S")
target_link_libraries(dos32_debug_crt PRIVATE dos32_flags)
target_compile_definitions(dos32_debug_crt PRIVATE LLVM_LIBC_DOS32_DEBUG_START)
add_library(dos32_loader OBJECT "${libc}/startup/dos/loader.S")
target_link_libraries(dos32_loader PRIVATE dos32_flags)
set(script "${CMAKE_CURRENT_SOURCE_DIR}/payload.ld")

function(add_dos32_image target name)
  add_library(${target}_objects OBJECT ${ARGN})
  add_dependencies(${target}_objects dos32_headers)
  target_include_directories(${target}_objects PRIVATE "${sdk_headers}"
                                                       "${libc}/include")
  target_link_libraries(${target}_objects PRIVATE dos32_flags)
  target_compile_definitions(${target}_objects PRIVATE __MSDOS__)
  set(image "${CMAKE_CURRENT_BINARY_DIR}/${name}")
  set(map "${CMAKE_CURRENT_BINARY_DIR}/${target}.map")
  add_custom_command(OUTPUT "${image}"
    BYPRODUCTS "${map}"
    COMMAND "${lld}" -m elf_i386 --oformat=binary --eh-frame-hdr -T "${script}"
            -Map "${map}" -o "${image}"
            $<TARGET_OBJECTS:dos32_loader>
            $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:${target}_objects>
            "$<TARGET_FILE:dos32_runtime>" "${dos32_builtins}"
    DEPENDS dos32_runtime dos32_loader dos32_crt ${target}_objects "${script}"
            dos32_compiler_rt "${dos32_builtins}"
            $<TARGET_OBJECTS:dos32_loader>
            $<TARGET_OBJECTS:dos32_crt> $<TARGET_OBJECTS:${target}_objects> "${lld}"
    COMMAND_EXPAND_LISTS
    VERBATIM)
  add_custom_target(${target} ALL DEPENDS "${image}")
endfunction()

add_dos32_image(dos32_native NATIVE.EXE probe.c malloc_header_probe.c
                pipe_poll_probe.c)
add_dos32_image(dos32_ruby_basics RUBYAPI.EXE ruby_api_probe.c)
add_dos32_image(dos32_child CHILD.EXE child.c)
add_dos32_image(dos32_mmap MMAP.EXE mmap_probe.c)
add_dos32_image(dos32_cruby_sdk CRUBYSDK.EXE cruby_sdk_probe.c)
add_dos32_image(dos32_identity IDENTITY.EXE ruby_identity_probe.c)
add_dos32_image(dos32_popen POPNTEST.EXE popen_probe.c)
add_dos32_image(dos32_dirent DIRENT.EXE dirent_probe.c)
add_dos32_image(dos32_bridge BRIDGE.EXE bridge_probe.c)
add_dos32_image(dos32_truncate TRUNCATE.EXE truncate_probe.c)
add_dos32_image(dos32_rand RANDTEST.EXE rand_probe.c)
add_dependencies(dos32_native dos32_child)

if(DOS32_ENABLE_COOPERATIVE_THREADS)
  add_library(dos32_thread_runtime STATIC
    threads/emutls/thread_local_runtime.cpp
    threads/thread_runtime.c
    threads/pthread/pthread.cpp
    threads/context_i386.S)
  set_target_properties(dos32_thread_runtime PROPERTIES
    OUTPUT_NAME DOS32THREADS)
  target_include_directories(dos32_thread_runtime PRIVATE
    "${sdk_headers}"
    "${CMAKE_CURRENT_SOURCE_DIR}/threads/include")
  target_compile_definitions(dos32_thread_runtime PRIVATE
    LIBC_TARGET_OS_IS_DOS32)
  target_link_libraries(dos32_thread_runtime PRIVATE dos32_flags)
  add_dependencies(dos32_thread_runtime dos32_headers)
  install(FILES "${CMAKE_CURRENT_SOURCE_DIR}/threads/include/dos32/thread_runtime.h"
          DESTINATION lib/dos32/include/dos32)
endif()

# Install with the compiler resource directory as CMAKE_INSTALL_PREFIX.
install(TARGETS dos32_runtime ARCHIVE DESTINATION lib/dos32)
install(FILES "$<TARGET_FILE:dos32_runtime>" DESTINATION lib/dos32 RENAME DOS32.A)
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  install(FILES "$<TARGET_FILE:dos32_thread_runtime>"
          DESTINATION lib/dos32/threaded RENAME DOS32THREADS.A)
  install(FILES "$<TARGET_FILE:dos32_thread_runtime>"
          DESTINATION lib/dos32 RENAME PTHREAD.A)
  install(FILES "$<TARGET_FILE:dos32_thread_runtime>"
          DESTINATION lib/dos32 RENAME libpthread.a)
endif()
install(FILES $<TARGET_OBJECTS:dos32_crt> DESTINATION lib/dos32 RENAME crt0.o)
install(FILES $<TARGET_OBJECTS:dos32_debug_crt> DESTINATION lib/dos32 RENAME dbgcrt.o)
install(FILES $<TARGET_OBJECTS:dos32_loader> DESTINATION lib/dos32 RENAME loader.o)
install(FILES "${script}" DESTINATION lib/dos32 RENAME dos32.ld)
install(FILES "${libc}/include/__llvm-libc-common.h"
        DESTINATION lib/dos32/include)
install(FILES "${libc}/include/dos/utime.h" DESTINATION lib/dos32/include)
install(FILES "${libc}/include/dos/signal.h"
        DESTINATION lib/dos32/include)
install(FILES "${libc}/include/dos/dos32/filesystem.h"
        DESTINATION lib/dos32/include/dos32)
install(FILES "${libc}/include/dos/dos32/bridge.h"
        DESTINATION lib/dos32/include/dos32)
install(FILES "${libc}/include/dos/dos32/process.h"
        DESTINATION lib/dos32/include/dos32)
install(DIRECTORY "${libc}/include/llvm-libc-macros"
                  "${libc}/include/llvm-libc-types"
        DESTINATION lib/dos32/include FILES_MATCHING PATTERN "*.h"
        ${dos32_header_exclusions})
install(FILES ${dos32_type_headers}
        DESTINATION lib/dos32/include/llvm-libc-types)
if(DOS32_ENABLE_COOPERATIVE_THREADS)
  install(FILES "${dos32_pthread_macro_header}"
          DESTINATION lib/dos32/include/llvm-libc-macros)
endif()
