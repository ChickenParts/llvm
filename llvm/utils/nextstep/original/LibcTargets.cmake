# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Explicit C translation-unit subsets from the archived libc-34.1 Makefiles.
# These targets produce separate static component archives for compiler
# acceptance; they do not claim to assemble the complete NeXT libc archive.

set(NEXT_LIBC_ROOT "${NEXT_SOURCE_ROOT}/libc-34.1")
set(NEXT_LIBC_PUBLIC_INCLUDE_DIR "${NEXT_LIBC_ROOT}/usr.include")
set(NEXT_LIBC_COMPILER_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/cc-31.1/include")
set(NEXT_LIBC_STATIC_ADAPTER_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-static-compat")
set(NEXT_LIBC_STATIC_ADAPTER_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-static.rb")
set(NEXT_LIBC_STATIC_ADAPTER_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-static-adapter.rb")
set(NEXT_LIBC_STATIC_ADAPTER_INPUTS
  "${NEXT_LIBC_ROOT}/libc/ANSI_TEST.c"
  "${NEXT_LIBC_ROOT}/libc/compat-sys5/strtok.c"
  "${NEXT_LIBC_ROOT}/libc/net/getnetent.c"
  "${NEXT_LIBC_ROOT}/libc/net/ruserpass.c"
  "${NEXT_LIBC_ROOT}/libc/rpc/get_myaddress.c"
  "${NEXT_LIBC_ROOT}/libc/rpc/mcast_args.c"
  "${NEXT_LIBC_ROOT}/libc/rpc/svc_simple.c"
  "${NEXT_LIBC_ROOT}/libc/yp/yp_bind.c"
  "${NEXT_LIBC_ROOT}/libc/yp/yp_master.c"
  "${NEXT_LIBC_ROOT}/libc/next/gen/gmon.c"
  "${NEXT_LIBC_ROOT}/libc/gnu/fixdfsi.c"
  "${NEXT_LIBC_ROOT}/libc/gnu/fixunsdfsi.c"
  "${NEXT_SYSROOT}/usr/include/mach/time_stamp.h"
  "${NEXT_SYSROOT}/usr/include/mach/machine/vm_types.h"
  "${NEXT_SYSROOT}/usr/include/mach/machine/boolean.h"
  "${NEXT_SYSROOT}/usr/include/mach/machine/kern_return.h"
  "${NEXT_SYSROOT}/usr/include/mach/machine.h"
  "${NEXT_SYSROOT}/usr/include/mach/vm_prot.h"
  "${NEXT_SYSROOT}/usr/include/mach/machine/thread_status.h"
  "${NEXT_SYSROOT}/usr/include/bsd/dev/disk.h"
  "${NEXT_SYSROOT}/usr/include/mach/mach_types.h"
  "${NEXT_SYSROOT}/usr/include/mach/mach_interface.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/libc.h"
  "${NEXT_LIBC_STATIC_ADAPTER_HELPER}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_STATIC_ADAPTER_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_ADAPTER_HELPER}"
    --libc-root "${NEXT_LIBC_ROOT}/libc"
    --public-include-dir "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    --output-dir "${NEXT_LIBC_STATIC_ADAPTER_DIR}"
  RESULT_VARIABLE NEXT_LIBC_STATIC_ADAPTER_RESULT)
if(NOT NEXT_LIBC_STATIC_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage original libc compatibility inputs")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/inputs.json"
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/.prepare-libc-static-fingerprint")

set(NEXT_LIBC_ANSI_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/ansi")
set(NEXT_LIBC_ANSI_ADAPTER_DIR "${CMAKE_BINARY_DIR}/libc-34.1-ansi-compat")
set(NEXT_LIBC_ANSI_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-ansi.rb")
set(NEXT_LIBC_ANSI_CONFIGURE_INPUTS
  "${NEXT_LIBC_ANSI_SOURCE_DIR}/localeconv.c"
  "${NEXT_LIBC_ANSI_SOURCE_DIR}/strftime.c"
  "${NEXT_LIBC_ANSI_SOURCE_DIR}/strftimeprivate.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/libc.h"
  "${NEXT_SYSROOT}/usr/include/mach/time_stamp.h"
  "${NEXT_LIBC_ANSI_ADAPTER_HELPER}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_ANSI_CONFIGURE_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_ANSI_ADAPTER_HELPER}"
    --source-dir "${NEXT_LIBC_ANSI_SOURCE_DIR}"
    --libc-header "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/libc.h"
    --sysroot "${NEXT_SYSROOT}"
    --work-dir "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_ANSI_ADAPTER_DIR}"
  RESULT_VARIABLE NEXT_LIBC_ANSI_ADAPTER_RESULT)
if(NOT NEXT_LIBC_ANSI_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage original libc/ansi compatibility inputs")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_ANSI_ADAPTER_DIR}/localeconv.c"
  "${NEXT_LIBC_ANSI_ADAPTER_DIR}/strftime.c"
  "${NEXT_LIBC_ANSI_ADAPTER_DIR}/inputs.json"
  "${NEXT_LIBC_ANSI_ADAPTER_DIR}/.prepare-libc-ansi-fingerprint")

set(NEXT_LIBC_STDIO_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/stdio")
set(NEXT_LIBC_STDIO_ADAPTER_DIR "${CMAKE_BINARY_DIR}/libc-34.1-stdio-compat")
set(NEXT_LIBC_STDIO_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-stdio.rb")
set(NEXT_LIBC_STDIO_CONFIGURE_INPUTS
  "${NEXT_LIBC_STDIO_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_STDIO_SOURCE_DIR}/exit.c"
  "${NEXT_LIBC_STDIO_SOURCE_DIR}/fread.c"
  "${NEXT_LIBC_STDIO_SOURCE_DIR}/fwrite.c"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/stdio.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/stdlib.h"
  "${NEXT_LIBC_STDIO_ADAPTER_HELPER}")
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_STDIO_CONFIGURE_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STDIO_ADAPTER_HELPER}"
    --source-dir "${NEXT_LIBC_STDIO_SOURCE_DIR}"
    --public-include-dir "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    --work-dir "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_STDIO_ADAPTER_DIR}"
  RESULT_VARIABLE NEXT_LIBC_STDIO_ADAPTER_RESULT)
if(NOT NEXT_LIBC_STDIO_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage original libc/stdio compatibility inputs")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_STDIO_ADAPTER_DIR}/exit.c"
  "${NEXT_LIBC_STDIO_ADAPTER_DIR}/fread.c"
  "${NEXT_LIBC_STDIO_ADAPTER_DIR}/fwrite.c"
  "${NEXT_LIBC_STDIO_ADAPTER_DIR}/inputs.json"
  "${NEXT_LIBC_STDIO_ADAPTER_DIR}/.prepare-libc-stdio-fingerprint")

set(NEXT_LIBC_INET_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/inet")
set(NEXT_LIBC_INET_CFILES
  inet_addr.c inet_network.c inet_netof.c inet_ntoa.c inet_lnaof.c inet_makeaddr.c)
set(NEXT_LIBC_INET_ARCHIVE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-inet-archive.rb")
set(NEXT_LIBC_INET_LINK_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-inet-link.rb")
set(NEXT_LIBC_INET_ARCHIVE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-inet-archive.rb")
set(NEXT_LIBC_INET_CONFIGURE_INPUTS
  "${NEXT_LIBC_INET_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_INET_ARCHIVE_CHECKER}"
  "${NEXT_LIBC_INET_LINK_CHECKER}"
  "${NEXT_LIBC_INET_ARCHIVE_TEST}"
  "${CMAKE_CURRENT_LIST_DIR}/libc-inet-smoke.c")
foreach(source IN LISTS NEXT_LIBC_INET_CFILES)
  list(APPEND NEXT_LIBC_INET_CONFIGURE_INPUTS
    "${NEXT_LIBC_INET_SOURCE_DIR}/${source}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_INET_CONFIGURE_INPUTS})

set(NEXT_LIBC_NS_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/ns")
set(NEXT_LIBC_NS_CFILES ns_addr.c ns_ntoa.c)
set(NEXT_LIBC_NS_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/../NeXTMach/mk-108.1")
set(NEXT_LIBC_NS_ARCHIVE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ns-des-archive.rb")
set(NEXT_LIBC_NS_DES_LINK_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ns-des-link.rb")
set(NEXT_LIBC_NS_DES_LINK_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-ns-des-link.rb")
set(NEXT_LIBC_NS_DES_ARCHIVE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-ns-des-archive.rb")
set(NEXT_LIBC_NS_CONFIGURE_INPUTS
  "${NEXT_LIBC_NS_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_NS_INCLUDE_DIR}/netns/ns.h"
  "${NEXT_LIBC_NS_ARCHIVE_CHECKER}"
  "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
  "${NEXT_LIBC_NS_DES_LINK_TEST}"
  "${NEXT_LIBC_NS_DES_ARCHIVE_TEST}"
  "${CMAKE_CURRENT_LIST_DIR}/libc-ns-smoke.c")
foreach(source IN LISTS NEXT_LIBC_NS_CFILES)
  list(APPEND NEXT_LIBC_NS_CONFIGURE_INPUTS
    "${NEXT_LIBC_NS_SOURCE_DIR}/${source}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_NS_CONFIGURE_INPUTS})

set(NEXT_LIBC_DES_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/des")
set(NEXT_LIBC_DES_CFILES des_crypt.c des_soft.c)
set(NEXT_LIBC_DES_ARCHIVE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-ns-des-archive.rb")
set(NEXT_LIBC_DES_ADAPTER_DIR "${CMAKE_BINARY_DIR}/libc-34.1-des-compat")
set(NEXT_LIBC_DES_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-des.rb")
set(NEXT_LIBC_DES_ADAPTER_TEST "${CMAKE_CURRENT_LIST_DIR}/test-libc-des-adapter.rb")
set(NEXT_LIBC_DES_CONFIGURE_INPUTS
  "${NEXT_LIBC_DES_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_DES_SOURCE_DIR}/des.h"
  "${NEXT_LIBC_DES_SOURCE_DIR}/softdes.h"
  "${NEXT_LIBC_DES_SOURCE_DIR}/des_crypt.h"
  "${NEXT_LIBC_DES_SOURCE_DIR}/softdesdata.c"
  "${NEXT_LIBC_DES_ARCHIVE_CHECKER}"
  "${NEXT_LIBC_DES_ADAPTER_HELPER}"
  "${NEXT_LIBC_DES_ADAPTER_TEST}"
  "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
  "${NEXT_LIBC_NS_DES_LINK_TEST}"
  "${NEXT_LIBC_NS_DES_ARCHIVE_TEST}"
  "${CMAKE_CURRENT_LIST_DIR}/libc-des-smoke.c")
foreach(source IN LISTS NEXT_LIBC_DES_CFILES)
  list(APPEND NEXT_LIBC_DES_CONFIGURE_INPUTS
    "${NEXT_LIBC_DES_SOURCE_DIR}/${source}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_DES_CONFIGURE_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_DES_ADAPTER_HELPER}"
    --source-dir "${NEXT_LIBC_DES_SOURCE_DIR}"
    --work-dir "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_DES_ADAPTER_DIR}"
  RESULT_VARIABLE NEXT_LIBC_DES_ADAPTER_RESULT)
if(NOT NEXT_LIBC_DES_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage the guarded original libc/DES adapter")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_DES_ADAPTER_DIR}/des_soft.c"
  "${NEXT_LIBC_DES_ADAPTER_DIR}/inputs.json"
  "${NEXT_LIBC_DES_ADAPTER_DIR}/.prepare-libc-des-fingerprint")

set(NEXT_LIBC_GEN_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/gen")
set(NEXT_LIBC_GEN_ADAPTER_DIR "${CMAKE_BINARY_DIR}/libc-34.1-gen-compat")
set(NEXT_LIBC_GEN_ADAPTER_HELPER "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-gen.rb")
set(NEXT_LIBC_GEN_ARCHIVE_CHECKER "${CMAKE_CURRENT_LIST_DIR}/check-libc-gen-archive.rb")
set(NEXT_LIBC_GEN_CFILES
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
set(NEXT_LIBC_GEN_CONFIGURE_INPUTS
  "${NEXT_LIBC_GEN_SOURCE_DIR}/Makefile"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/libc.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/stdlib.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/signal.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/sgtty.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/zone.h"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}/cthreads.h"
  "${NEXT_SYSROOT}/usr/include/ansi/stdlib.h"
  "${NEXT_SYSROOT}/usr/include/bsd/sys/signal.h"
  "${NEXT_SYSROOT}/usr/include/bsd/sys/syslog.h"
  "${NEXT_SYSROOT}/usr/include/bsd/sys/time.h"
  "${NEXT_SYSROOT}/usr/include/mach/cthreads.h"
  "${NEXT_LIBC_GEN_ADAPTER_HELPER}"
  "${NEXT_LIBC_GEN_ARCHIVE_CHECKER}")
foreach(source IN LISTS NEXT_LIBC_GEN_CFILES)
  list(APPEND NEXT_LIBC_GEN_CONFIGURE_INPUTS
    "${NEXT_LIBC_GEN_SOURCE_DIR}/${source}")
endforeach()
foreach(sdk_header IN ITEMS
    mach/mach.h mach/mach_error.h mach/time_stamp.h mach/mach_types.h
    mach/thread_switch.h mach/mach_interface.h mach/mach_host.h mach/mach_init.h
    mach/message.h mach/boolean.h mach/mig_errors.h mach/msg_type.h
    mach/std_types.h mach/machine.h mach/machine/vm_types.h
    mach/machine/boolean.h mach/machine/kern_return.h mach/kern_return.h
    mach/port.h mach/cthreads.h mach-o/loader.h)
  list(APPEND NEXT_LIBC_GEN_CONFIGURE_INPUTS
    "${NEXT_SYSROOT}/usr/include/${sdk_header}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_GEN_CONFIGURE_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GEN_ADAPTER_HELPER}"
    --source-dir "${NEXT_LIBC_GEN_SOURCE_DIR}"
    --public-include-dir "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    --sysroot "${NEXT_SYSROOT}"
    --work-dir "${CMAKE_BINARY_DIR}"
    --output-dir "${NEXT_LIBC_GEN_ADAPTER_DIR}"
    --cmake-file "${CMAKE_CURRENT_LIST_FILE}"
  RESULT_VARIABLE NEXT_LIBC_GEN_ADAPTER_RESULT)
if(NOT NEXT_LIBC_GEN_ADAPTER_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not stage original libc/gen compatibility inputs")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_GEN_ADAPTER_DIR}/inputs.json"
  "${NEXT_LIBC_GEN_ADAPTER_DIR}/.prepare-libc-gen-fingerprint")

set(NEXT_LIBC_MACH_INCLUDE_DIR "${NEXT_SOURCE_ROOT}/../NeXTMach/mk-108.1")
set(NEXT_LIBC_GENERATED_DIR "${CMAKE_BINARY_DIR}/libc-34.1-generated")
set(NEXT_LIBC_GENERATED_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-generated.rb")
set(NEXT_LIBC_GENERATED_INPUT_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-generated-inputs.txt")
set(NEXT_LIBC_GENERATED_OUTPUT_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-generated-output-sha256.txt")
set(NEXT_LIBC_GENERATED_RECIPE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-generated-recipes.txt")
set(NEXT_LIBC_GENERATED_RECIPE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-generated-recipe.rb")
set(NEXT_LIBC_GENERATED_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-generated.rb")
set(NEXT_LIBC_MIG_TARGET_LAYOUT_SOURCE
  "${CMAKE_CURRENT_LIST_DIR}/mig-target-layout.c")
find_program(NEXT_LIBC_HOST_CC NAMES cc REQUIRED)
find_program(NEXT_LIBC_HOST_CPP NAMES cpp REQUIRED)
set(NEXT_LIBC_GENERATED_CONFIGURE_INPUTS
  "${NEXT_LIBC_GENERATED_HELPER}"
  "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
  "${NEXT_LIBC_GENERATED_OUTPUT_MANIFEST}"
  "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
  "${NEXT_LIBC_GENERATED_RECIPE_CHECKER}"
  "${NEXT_LIBC_GENERATED_TEST}"
  "${NEXT_LIBC_MIG_TARGET_LAYOUT_SOURCE}"
  "${NEXT_LIBC_ROOT}/libc/netinfo/Makefile"
  "${NEXT_LIBC_ROOT}/libc/mach/Makefile"
  "${NEXT_LIBC_ROOT}/usr.include/Makefile")
file(STRINGS "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
  NEXT_LIBC_GENERATED_PINNED_INPUTS)
foreach(entry IN LISTS NEXT_LIBC_GENERATED_PINNED_INPUTS)
  if(entry STREQUAL "" OR entry MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" fields "${entry}")
  list(LENGTH fields field_count)
  if(NOT field_count EQUAL 3)
    message(FATAL_ERROR "Invalid original generated libc input pin: ${entry}")
  endif()
  list(GET fields 0 input_root)
  list(GET fields 1 input_relative)
  if(input_root STREQUAL "source")
    set(input_path "${NEXT_SOURCE_ROOT}/${input_relative}")
  elseif(input_root STREQUAL "mach")
    set(input_path "${NEXT_LIBC_MACH_INCLUDE_DIR}/${input_relative}")
  elseif(input_root STREQUAL "sdk")
    set(input_path "${NEXT_SYSROOT}/${input_relative}")
  else()
    message(FATAL_ERROR "Unknown original generated libc input root: ${input_root}")
  endif()
  list(APPEND NEXT_LIBC_GENERATED_CONFIGURE_INPUTS "${input_path}")
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_GENERATED_CONFIGURE_INPUTS})
execute_process(
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
    --sysroot "${NEXT_SYSROOT}"
    --output-dir "${NEXT_LIBC_GENERATED_DIR}"
    --host-cc "${NEXT_LIBC_HOST_CC}"
    --cpp "${NEXT_LIBC_HOST_CPP}"
  RESULT_VARIABLE NEXT_LIBC_GENERATED_RESULT)
if(NOT NEXT_LIBC_GENERATED_RESULT EQUAL 0)
  message(FATAL_ERROR "Could not generate the original libc NetInfo and Mach interfaces")
endif()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  "${NEXT_LIBC_GENERATED_DIR}/generated/receipt.json"
  "${NEXT_LIBC_GENERATED_DIR}/.prepare-libc-generated-fingerprint")

set(NEXT_LIBC_NETINFO_CFILES
  ni_prot_xdr.c ni_prot_clnt.c nb_prot_xdr.c _lu_types_xdr.c lookupUser.c
  ni_glue.c ni_util.c ni_error.c ni_useful.c ni_pwdomain.c ni_data.c
  old_printerdb.c lu_utils.c getent_pw.c getent_gr.c getent_h.c getent_s.c
  getent_r.c getent_n.c getent_p.c getent_mnt.c getent_prdb.c
  getent_alias.c getent_netgr.c getent_bootp.c getent_bprms.c putpwpasswd.c)
set(NEXT_LIBC_NETINFO_GENERATED_CFILES
  ni_prot_xdr.c ni_prot_clnt.c nb_prot_xdr.c _lu_types_xdr.c lookupUser.c)
set(NEXT_LIBC_MACH_CFILES
  exc_u.c mach_u.c mach_host_u.c exc_server.c netname_u.c bootstrap_u.c
  mach_error.c mach_init.c mach_data.c exception.c exc_catcher.c msg.c
  sbrk.c slot_name.c ts_convert.c compat.c)
set(NEXT_LIBC_MACH_GENERATED_CFILES
  exc_u.c mach_u.c mach_host_u.c exc_server.c netname_u.c bootstrap_u.c)

function(next_libc_component target_suffix archive_suffix source_directory)
  set(source_paths)
  string(REGEX REPLACE "^libc/" "" adapter_relative_directory
    "${source_directory}")
  foreach(source IN LISTS ARGN)
    if(target_suffix STREQUAL "ansi" AND source STREQUAL "localeconv.c")
      set(source_path "${NEXT_LIBC_ANSI_ADAPTER_DIR}/localeconv.c")
    elseif(target_suffix STREQUAL "ansi" AND source STREQUAL "strftime.c")
      set(source_path "${NEXT_LIBC_ANSI_ADAPTER_DIR}/strftime.c")
    elseif(target_suffix STREQUAL "stdio" AND
        (source STREQUAL "exit.c" OR source STREQUAL "fread.c" OR
         source STREQUAL "fwrite.c"))
      set(source_path "${NEXT_LIBC_STDIO_ADAPTER_DIR}/${source}")
    elseif(target_suffix STREQUAL "des" AND source STREQUAL "des_soft.c")
      set(source_path "${NEXT_LIBC_DES_ADAPTER_DIR}/${source}")
    elseif(target_suffix STREQUAL "gen")
      set(source_path "${NEXT_LIBC_GEN_ADAPTER_DIR}/${source}")
    elseif(target_suffix STREQUAL "netinfo" AND
        source IN_LIST NEXT_LIBC_NETINFO_GENERATED_CFILES)
      set(source_path "${NEXT_LIBC_GENERATED_DIR}/generated/netinfo/${source}")
    elseif(target_suffix STREQUAL "mach" AND
        source IN_LIST NEXT_LIBC_MACH_GENERATED_CFILES)
      set(source_path "${NEXT_LIBC_GENERATED_DIR}/generated/mach/${source}")
    else()
      set(source_path "${NEXT_LIBC_ROOT}/${source_directory}/${source}")
      if(EXISTS "${NEXT_LIBC_STATIC_ADAPTER_DIR}/${adapter_relative_directory}/${source}")
        set(source_path
          "${NEXT_LIBC_STATIC_ADAPTER_DIR}/${adapter_relative_directory}/${source}")
      endif()
    endif()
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
  target_include_directories(next_libc_${target_suffix} BEFORE PRIVATE
    "${NEXT_LIBC_ROOT}/${source_directory}"
    "${NEXT_LIBC_STATIC_ADAPTER_DIR}")
  target_include_directories(next_libc_${target_suffix} PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    "${NEXT_LIBC_COMPILER_INCLUDE_DIR}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
endfunction()

set(NEXT_LIBC_C_RECIPE_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-c-recipes.txt")
set(NEXT_LIBC_C_RECIPE_CHECKER
  "${CMAKE_CURRENT_LIST_DIR}/check-libc-static-recipe.rb")
set(NEXT_LIBC_C_RECIPE_TEST
  "${CMAKE_CURRENT_LIST_DIR}/test-libc-static-recipes.rb")

function(next_libc_c_recipe target_suffix group)
  string(JOIN " " cmake_cfiles ${ARGN})
  set(makefile "${NEXT_LIBC_ROOT}/libc/${group}/Makefile")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${makefile}" "${NEXT_LIBC_C_RECIPE_MANIFEST}"
    "${NEXT_LIBC_C_RECIPE_CHECKER}")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_C_RECIPE_CHECKER}"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_C_RECIPE_MANIFEST}"
      --group "${group}"
      --cmake-cfiles "${cmake_cfiles}"
    RESULT_VARIABLE recipe_result)
  if(NOT recipe_result EQUAL 0)
    message(FATAL_ERROR "Original libc/${group} C recipe does not match its pinned Makefile")
  endif()

  add_custom_command(TARGET next_libc_${target_suffix} POST_BUILD
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_C_RECIPE_CHECKER}"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_C_RECIPE_MANIFEST}"
      --group "${group}"
      --cmake-cfiles "${cmake_cfiles}"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --archive "$<TARGET_FILE:next_libc_${target_suffix}>"
    VERBATIM)
  set_property(TARGET next_libc_${target_suffix} APPEND PROPERTY LINK_DEPENDS
    "${makefile}" "${NEXT_LIBC_C_RECIPE_MANIFEST}"
    "${NEXT_LIBC_C_RECIPE_CHECKER}")
endfunction()

function(next_libc_generated_c_recipe target_suffix group)
  string(JOIN " " cmake_cfiles ${ARGN})
  set(makefile "${NEXT_LIBC_ROOT}/libc/${group}/Makefile")
  set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
    "${makefile}" "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
    "${NEXT_LIBC_GENERATED_RECIPE_CHECKER}")
  execute_process(
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_RECIPE_CHECKER}"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
      --group "${group}"
      --cmake-cfiles "${cmake_cfiles}"
    RESULT_VARIABLE recipe_result)
  if(NOT recipe_result EQUAL 0)
    message(FATAL_ERROR "Original libc/${group} generated C recipe does not match its pinned Makefile")
  endif()

  add_custom_command(TARGET next_libc_${target_suffix} POST_BUILD
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_RECIPE_CHECKER}"
      --libc-root "${NEXT_LIBC_ROOT}/libc"
      --manifest "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
      --group "${group}"
      --cmake-cfiles "${cmake_cfiles}"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --archive "$<TARGET_FILE:next_libc_${target_suffix}>"
    VERBATIM)
  set_property(TARGET next_libc_${target_suffix} APPEND PROPERTY LINK_DEPENDS
    "${makefile}" "${NEXT_LIBC_GENERATED_RECIPE_MANIFEST}"
    "${NEXT_LIBC_GENERATED_RECIPE_CHECKER}")
endfunction()

# libc/ansi/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
next_libc_component(ansi ansi libc/ansi
  atexit.c bsearch.c clock.c difftime.c div.c feof.c ferror.c fgetpos.c
  fsetpos.c getc.c isalnum.c isalpha.c iscntrl.c isdigit.c isgraph.c
  islower.c isprint.c ispunct.c isspace.c isupper.c isxdigit.c ldiv.c
  localeconv.c mblen.c mbstowcs.c mbtowc.c putc.c raise.c setlocale.c
  setvbuf.c strcoll.c strerror.c strftime.c strstr.c strtol.c tmpfile.c
  tmpnam.c tolower.c toupper.c va_end.c wcstombs.c wctomb.c)

# Keep the smoke caller as an explicit consumer of the original ANSI archive.
# Function-pointer references prevent builtin/runtime substitution, and the
# link-map checker proves which archive supplied each tested function. Use the
# SDK import archive explicitly with -nodefaultlibs so the normal crt0 remains
# while compiler-rt and the original runtime imports are controlled inputs.
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_ansi_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-ansi-smoke.c")
  target_include_directories(next_libc_ansi_smoke PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}")
  target_link_options(next_libc_ansi_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_ansi_smoke.map")
  target_link_libraries(next_libc_ansi_smoke PRIVATE
    next_libc_ansi next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set(NEXT_LIBC_ANSI_LINK_MAP "${CMAKE_BINARY_DIR}/next_libc_ansi_smoke.map")
  set_property(TARGET next_libc_ansi_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${CMAKE_CURRENT_LIST_DIR}/check-libc-ansi-link.rb"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_ansi_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_ansi_smoke>"
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-libc-ansi-link.rb"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --binary "$<TARGET_FILE:next_libc_ansi_smoke>"
      --map "${NEXT_LIBC_ANSI_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libc_ansi>"
      --makefile "${NEXT_LIBC_ANSI_SOURCE_DIR}/Makefile"
    VERBATIM)
  add_custom_target(nextstep-original-libc-ansi
    DEPENDS next_libc_ansi next_libc_ansi_smoke)
else()
  message(STATUS
    "The libc/ansi guest target needs -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a")
  add_custom_target(nextstep-original-libc-ansi
    COMMAND "${NEXT_RUBY}" -e
      "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
    VERBATIM)
endif()

# libc/gen/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
# Keep its explicit CFILES list tied to the original Makefile by the guarded
# adapter. Compilation uses staged source copies and byte-identical SDK aliases.
next_libc_component(gen gen libc/gen ${NEXT_LIBC_GEN_CFILES})
target_include_directories(next_libc_gen BEFORE PRIVATE
  "${NEXT_LIBC_GEN_ADAPTER_DIR}/include"
  "${NEXT_LIBC_GEN_SOURCE_DIR}")
add_custom_command(TARGET next_libc_gen POST_BUILD
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GEN_ARCHIVE_CHECKER}"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --archive "$<TARGET_FILE:next_libc_gen>"
    --makefile "${NEXT_LIBC_GEN_SOURCE_DIR}/Makefile"
    --receipt "${NEXT_LIBC_GEN_ADAPTER_DIR}/inputs.json"
  VERBATIM)
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_gen_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-gen-smoke.c")
  target_include_directories(next_libc_gen_smoke PRIVATE
    "${NEXT_LIBC_GEN_ADAPTER_DIR}/include"
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}")
  target_link_options(next_libc_gen_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_gen_smoke.map")
  target_link_libraries(next_libc_gen_smoke PRIVATE
    next_libc_gen next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set_property(TARGET next_libc_gen_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${CMAKE_CURRENT_LIST_DIR}/check-libc-gen-link.rb"
    "${NEXT_LIBC_GEN_SOURCE_DIR}/Makefile"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_gen_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_gen_smoke>"
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-libc-gen-link.rb"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --binary "$<TARGET_FILE:next_libc_gen_smoke>"
      --map "${CMAKE_BINARY_DIR}/next_libc_gen_smoke.map"
      --archive "$<TARGET_FILE:next_libc_gen>"
      --makefile "${NEXT_LIBC_GEN_SOURCE_DIR}/Makefile"
      --fixture "${CMAKE_CURRENT_LIST_DIR}/libc-gen-smoke.c"
    VERBATIM)
  add_custom_target(nextstep-original-libc-gen
    DEPENDS next_libc_gen next_libc_gen_smoke)
else()
  # The archive remains useful for compile acceptance without an SDK runtime.
  add_custom_target(nextstep-original-libc-gen DEPENDS next_libc_gen)
endif()

# libc/stdio/Makefile: CDEFS is empty; CFLAGS adds -I../../../usr.include.
next_libc_component(stdio stdio libc/stdio
  bsd_sprintf.c bsd_vsprintf.c clrerr.c doscan.c exit.c fdopen.c fgetc.c
  filbuf.c findiop.c flsbuf.c fopen.c fprintf.c fputc.c fread.c freopen.c
  fseek.c ftell.c fwrite.c getchar.c getw.c iob.c printf.c putchar.c putw.c
  rew.c scanf.c setbuf.c setbuffer.c sprintf.c strout.c ungetc.c vfprintf.c
  vprintf.c vsprintf.c fgets.c fputs.c gets.c puts.c)

# libc/inet/Makefile's CFILES order is pinned by the archive checker and test.
next_libc_component(inet inet libc/inet ${NEXT_LIBC_INET_CFILES})
add_custom_command(TARGET next_libc_inet POST_BUILD
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_INET_ARCHIVE_CHECKER}"
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --archive "$<TARGET_FILE:next_libc_inet>"
    --makefile "${NEXT_LIBC_INET_SOURCE_DIR}/Makefile"
  VERBATIM)

# Keep the two small original network/name-service groups independent. The
# Xerox NS header belongs to the matching NeXT Mach source tree, while DES
# includes its original table data from des_soft.c rather than archiving it as
# another C translation unit.
next_libc_component(ns ns libc/ns ${NEXT_LIBC_NS_CFILES})
target_include_directories(next_libc_ns PRIVATE "${NEXT_LIBC_NS_INCLUDE_DIR}")
add_custom_command(TARGET next_libc_ns POST_BUILD
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NS_ARCHIVE_CHECKER}"
    --group ns
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --archive "$<TARGET_FILE:next_libc_ns>"
    --makefile "${NEXT_LIBC_NS_SOURCE_DIR}/Makefile"
  VERBATIM)

next_libc_component(des des libc/des ${NEXT_LIBC_DES_CFILES})
target_include_directories(next_libc_des PRIVATE
  "${NEXT_LIBC_DES_SOURCE_DIR}" "${NEXT_LIBC_ROOT}/libc")
add_custom_command(TARGET next_libc_des POST_BUILD
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_DES_ARCHIVE_CHECKER}"
    --group des
    --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --archive "$<TARGET_FILE:next_libc_des>"
    --makefile "${NEXT_LIBC_DES_SOURCE_DIR}/Makefile"
  VERBATIM)

add_custom_target(nextstep-test-libc-ns-des-archives
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NS_DES_ARCHIVE_TEST}"
    --checker "${NEXT_LIBC_NS_ARCHIVE_CHECKER}"
  DEPENDS "${NEXT_LIBC_NS_ARCHIVE_CHECKER}"
    "${NEXT_LIBC_NS_DES_ARCHIVE_TEST}"
  VERBATIM)

add_custom_target(nextstep-test-libc-des-adapter
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_DES_ADAPTER_TEST}"
    --source-dir "${NEXT_LIBC_DES_SOURCE_DIR}"
    --work-root "${CMAKE_BINARY_DIR}"
    --helper "${NEXT_LIBC_DES_ADAPTER_HELPER}"
  DEPENDS "${NEXT_LIBC_DES_ADAPTER_HELPER}" "${NEXT_LIBC_DES_ADAPTER_TEST}"
    "${NEXT_LIBC_DES_SOURCE_DIR}/des_soft.c"
    "${NEXT_LIBC_DES_SOURCE_DIR}/Makefile"
  VERBATIM)

# Each fixture links its component archive before the unmodified SDK import
# archive and compiler-rt, with implicit libraries disabled and crt0 retained.
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_ns_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-ns-smoke.c")
  target_include_directories(next_libc_ns_smoke PRIVATE
    "${NEXT_LIBC_NS_INCLUDE_DIR}"
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
  target_link_options(next_libc_ns_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_ns_smoke.map")
  target_link_libraries(next_libc_ns_smoke PRIVATE
    next_libc_ns next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set(NEXT_LIBC_NS_LINK_MAP "${CMAKE_BINARY_DIR}/next_libc_ns_smoke.map")
  set_property(TARGET next_libc_ns_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
    "${NEXT_LIBC_NS_SOURCE_DIR}/Makefile"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_ns_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_ns_smoke>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
      --group ns
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --binary "$<TARGET_FILE:next_libc_ns_smoke>"
      --map "${NEXT_LIBC_NS_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libc_ns>"
    VERBATIM)
  add_custom_target(nextstep-original-libc-ns
    DEPENDS next_libc_ns next_libc_ns_smoke)

  add_executable(next_libc_des_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-des-smoke.c")
  target_include_directories(next_libc_des_smoke PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
  target_link_options(next_libc_des_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_des_smoke.map")
  target_link_libraries(next_libc_des_smoke PRIVATE
    next_libc_des next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set(NEXT_LIBC_DES_LINK_MAP "${CMAKE_BINARY_DIR}/next_libc_des_smoke.map")
  set_property(TARGET next_libc_des_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
    "${NEXT_LIBC_DES_SOURCE_DIR}/Makefile"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_des_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_des_smoke>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
      --group des
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --binary "$<TARGET_FILE:next_libc_des_smoke>"
      --map "${NEXT_LIBC_DES_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libc_des>"
    VERBATIM)
  add_custom_target(nextstep-original-libc-des
    DEPENDS next_libc_des next_libc_des_smoke)

  add_custom_target(nextstep-test-libc-ns-des-links
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_NS_DES_LINK_TEST}"
      --checker "${NEXT_LIBC_NS_DES_LINK_CHECKER}"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ns-binary "$<TARGET_FILE:next_libc_ns_smoke>"
      --ns-map "${NEXT_LIBC_NS_LINK_MAP}"
      --ns-archive "$<TARGET_FILE:next_libc_ns>"
      --des-binary "$<TARGET_FILE:next_libc_des_smoke>"
      --des-map "${NEXT_LIBC_DES_LINK_MAP}"
      --des-archive "$<TARGET_FILE:next_libc_des>"
    DEPENDS next_libc_ns_smoke next_libc_des_smoke
      "${NEXT_LIBC_NS_DES_LINK_CHECKER}" "${NEXT_LIBC_NS_DES_LINK_TEST}"
    VERBATIM)
else()
  add_custom_target(nextstep-original-libc-ns DEPENDS next_libc_ns)
  add_custom_target(nextstep-original-libc-des DEPENDS next_libc_des)
endif()

add_custom_target(nextstep-test-libc-inet-archive
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_INET_ARCHIVE_TEST}"
    --checker "${NEXT_LIBC_INET_ARCHIVE_CHECKER}"
  DEPENDS "${NEXT_LIBC_INET_ARCHIVE_CHECKER}"
    "${NEXT_LIBC_INET_ARCHIVE_TEST}"
  VERBATIM)

# Exercise the original parse/format and classful host-part routines while
# attributing all six referenced definitions to this exact source archive.
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_inet_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-inet-smoke.c")
  target_include_directories(next_libc_inet_smoke PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    "${NEXT_SYSROOT}/usr/include"
    "${NEXT_SYSROOT}/usr/include/ansi"
    "${NEXT_SYSROOT}/usr/include/bsd"
    "${NEXT_SYSROOT}/usr/include/defaults")
  target_link_options(next_libc_inet_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_inet_smoke.map")
  target_link_libraries(next_libc_inet_smoke PRIVATE
    next_libc_inet next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set(NEXT_LIBC_INET_LINK_MAP "${CMAKE_BINARY_DIR}/next_libc_inet_smoke.map")
  set_property(TARGET next_libc_inet_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${NEXT_LIBC_INET_LINK_CHECKER}"
    "${NEXT_LIBC_INET_SOURCE_DIR}/Makefile"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_inet_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_inet_smoke>"
    COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_INET_LINK_CHECKER}"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --binary "$<TARGET_FILE:next_libc_inet_smoke>"
      --map "${NEXT_LIBC_INET_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libc_inet>"
    VERBATIM)
  add_custom_target(nextstep-original-libc-inet
    DEPENDS next_libc_inet next_libc_inet_smoke)
else()
  add_custom_target(nextstep-original-libc-inet DEPENDS next_libc_inet)
endif()

# The original stdio fixture drives enough bytes through the local buffered
# stream implementation to exercise both archived fread/fwrite pointer paths.
# Keep the SDK import archive and compiler-rt explicit while preserving crt0.
if(NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL)
  add_executable(next_libc_stdio_smoke EXCLUDE_FROM_ALL
    "${CMAKE_CURRENT_LIST_DIR}/libc-stdio-smoke.c")
  target_include_directories(next_libc_stdio_smoke PRIVATE
    "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}")
  target_link_options(next_libc_stdio_smoke PRIVATE -nodefaultlibs
    "-Wl,-map,${CMAKE_BINARY_DIR}/next_libc_stdio_smoke.map")
  target_link_libraries(next_libc_stdio_smoke PRIVATE
    next_libc_stdio next_original_policy
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  set(NEXT_LIBC_STDIO_LINK_MAP "${CMAKE_BINARY_DIR}/next_libc_stdio_smoke.map")
  set_property(TARGET next_libc_stdio_smoke APPEND PROPERTY LINK_DEPENDS
    "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
    "${CMAKE_CURRENT_LIST_DIR}/check-libc-stdio-link.rb"
    "${NEXT_LIBC_STDIO_SOURCE_DIR}/Makefile"
    "${NEXT_LIBC_ANSI_SYSTEM_ARCHIVE_REAL}" "${NEXT_BUILTINS_ARCHIVE}")
  add_custom_command(TARGET next_libc_stdio_smoke POST_BUILD
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/../check-static.rb"
      --allow-fvmlib "$<TARGET_FILE:next_libc_stdio_smoke>"
    COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/check-libc-stdio-link.rb"
      --nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
      --ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
      --binary "$<TARGET_FILE:next_libc_stdio_smoke>"
      --map "${NEXT_LIBC_STDIO_LINK_MAP}"
      --archive "$<TARGET_FILE:next_libc_stdio>"
      --makefile "${NEXT_LIBC_STDIO_SOURCE_DIR}/Makefile"
    VERBATIM)
  add_custom_target(nextstep-original-libc-stdio
    DEPENDS next_libc_stdio next_libc_stdio_smoke)
else()
  message(STATUS
    "The libc/stdio guest target needs -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a")
  add_custom_target(nextstep-original-libc-stdio
    COMMAND "${NEXT_RUBY}" -e
      "abort('Configure with -DNEXT_LIBC_ANSI_SYSTEM_ARCHIVE=/path/to/sdk/usr/lib/libsys_s.a')"
    VERBATIM)
endif()

# libc/next/gen/Makefile C subset; its CFLAGS also has -I../.., which is the
# libc source directory. This component does not include any assembly units.
next_libc_component(next_gen next-gen libc/next/gen
  atof.c disktab.c ecvt.c isinf.c isnan.c setjmperr.c getmachhead.c
  getsecbyname.c getsegbyname.c get_end.c gmon.c modf.c fabs.c ldexp.c)
target_include_directories(next_libc_next_gen BEFORE PRIVATE
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/next-gen-headers")
target_include_directories(next_libc_next_gen PRIVATE "${NEXT_LIBC_ROOT}/libc")

# libc/next/stdio/Makefile contains this single C source and no assembly.
next_libc_component(next_stdio next-stdio libc/next/stdio doprnt.c)

# libc/next/ansi/Makefile C subset; its original include flags are -I../..
# and -I../../sys, in addition to the public usr.include directory.
next_libc_component(next_ansi next-ansi libc/next/ansi strtod.c)
target_include_directories(next_libc_next_ansi PRIVATE
  "${NEXT_LIBC_ROOT}/libc"
  "${NEXT_LIBC_ROOT}/libc/next/sys")

# libc/next/sys/Makefile C subset only. The separate compile-only check below
# covers four C units and does not add assembly to this component archive.
next_libc_component(next_sys next-sys-c libc/next/sys
  sigvec.c sigcatch.c errno.c gettimeofday.c)

# The remaining non-generated C recipes in libc-34.1. Keep their source order
# in step with the archived CFILES assignments; the recipe gate added by the
# static-libc overlay checks each assignment against the checked-in manifest.
set(NEXT_LIBC_NET_CFILES
  ether_addr.c gethostent.c getnetent.c getnetgrent.c getprotoent.c
  getrpcport.c getservent.c innetgr.c res_hostlook.c rcmd.c rexec.c
  ruserpass.c res_comp.c res_debug.c res_init.c res_mkquery.c res_query.c
  res_send.c res_data.c)
next_libc_component(net net libc/net ${NEXT_LIBC_NET_CFILES})
next_libc_c_recipe(net net ${NEXT_LIBC_NET_CFILES})
target_compile_definitions(next_libc_net PRIVATE RESDEBUG)

set(NEXT_LIBC_COMPAT_41_CFILES
  ftime.c gtty.c nice.c pause.c rand.c stty.c tell.c times.c utime.c
  vlimit.c vtimes.c getpw.c)
next_libc_component(compat_41 compat-4.1 libc/compat-4.1
  ${NEXT_LIBC_COMPAT_41_CFILES})
next_libc_c_recipe(compat_41 compat-4.1 ${NEXT_LIBC_COMPAT_41_CFILES})

set(NEXT_LIBC_COMPAT_SYS5_CFILES
  getopt.c getopt_data.c memccpy.c strcatn.c strchr.c strcmpn.c strcpyn.c
  strcspn.c strpbrk.c strrchr.c strspn.c strtok.c rstrtok.c lockf.c)
next_libc_component(compat_sys5 compat-sys5 libc/compat-sys5
  ${NEXT_LIBC_COMPAT_SYS5_CFILES})
next_libc_c_recipe(compat_sys5 compat-sys5 ${NEXT_LIBC_COMPAT_SYS5_CFILES})

set(NEXT_LIBC_GNU_CFILES
  adddi3.c subdi3.c muldi3.c divdi3.c moddi3.c udivdi3.c umoddi3.c negdi2.c
  anddi3.c iordi3.c xordi3.c lshrdi3.c lshldi3.c ashldi3.c ashrdi3.c
  one_cmpldi2.c bdiv.c cmpdi2.c ucmpdi2.c fixunsdfdi.c fixdfdi.c
  floatdidf.c fixunsdfsi.c eprintf.c builtin_New.c builtin_del.c fixdfsi.c)
set(NEXT_LIBC_GNU_SOURCE_DIR "${NEXT_LIBC_ROOT}/libc/gnu")
next_libc_component(gnu gnu libc/gnu ${NEXT_LIBC_GNU_CFILES})
next_libc_c_recipe(gnu gnu ${NEXT_LIBC_GNU_CFILES})
# These historical helper routines use 68881 inline assembly while retaining
# the NeXT soft-float calling convention used by their C callers.
set_source_files_properties(
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/gnu/fixdfsi.c"
  "${NEXT_LIBC_STATIC_ADAPTER_DIR}/gnu/fixunsdfsi.c"
  PROPERTIES COMPILE_OPTIONS "-m68881")

set(NEXT_LIBC_RPC_CFILES
  auth_none.c auth_unix.c authdes_prot.c authunix_prot.c bindresvport.c
  clnt_generic.c clnt_perror.c clnt_raw.c clnt_simple.c clnt_tcp.c clnt_udp.c
  rpc_dtablesz.c get_myaddress.c getrpcent.c getrpcport.c key_call.c
  key_prot.c mcast_args.c netname.c openchild.c pmap_clnt.c pmap_getmaps.c
  pmap_getport.c pmap_prot.c pmap_prot2.c pmap_rmt.c rpc_prot.c
  rpc_comdata.c rpc_callmsg.c rtime.c svc.c svc_auth.c svc_auth_unix.c
  svc_raw.c svc_run.c svc_simple.c svc_tcp.c svc_udp.c svcauth_des.c xdr.c
  xdr_array.c xdr_float.c xdr_mem.c xdr_rec.c xdr_reference.c xdr_stdio.c)
next_libc_component(rpc rpc libc/rpc ${NEXT_LIBC_RPC_CFILES})
next_libc_c_recipe(rpc rpc ${NEXT_LIBC_RPC_CFILES})
target_include_directories(next_libc_rpc BEFORE PRIVATE "${NEXT_LIBC_ROOT}")

set(NEXT_LIBC_YP_CFILES
  ypprot_err.c yp_bind.c yperr_string.c yp_data.c yp_enum.c yp_match.c ypxdr.c
  yp_all.c yp_master.c yp_order.c ypv1_xdr.c ypmaint_xdr.c)
next_libc_component(yp yp libc/yp ${NEXT_LIBC_YP_CFILES})
next_libc_c_recipe(yp yp ${NEXT_LIBC_YP_CFILES})

set(NEXT_LIBC_INTERNAT_CFILES
  NXCType.c NXIsAlNum.c NXIsAlpha.c NXIsAscii.c NXIsCntrl.c NXIsDigit.c
  NXIsGraph.c NXIsLower.c NXIsPrint.c NXIsPunct.c NXIsSpace.c NXIsUpper.c
  NXIsXDigit.c NXToAscii.c NXToLower.c NXToUpper.c _NXToLower.c _NXToUpper.c)
next_libc_component(internat internat libc/internat
  ${NEXT_LIBC_INTERNAT_CFILES})
next_libc_c_recipe(internat internat ${NEXT_LIBC_INTERNAT_CFILES})

next_libc_component(netinfo netinfo libc/netinfo ${NEXT_LIBC_NETINFO_CFILES})
target_include_directories(next_libc_netinfo BEFORE PRIVATE
  "${NEXT_LIBC_GENERATED_DIR}/generated/target-include"
  "${NEXT_LIBC_GENERATED_DIR}/generated/netinfo"
  "${NEXT_LIBC_GEN_ADAPTER_DIR}/include"
  "${NEXT_LIBC_MACH_INCLUDE_DIR}")
target_include_directories(next_libc_netinfo PRIVATE "${NEXT_LIBC_ROOT}/libc")
target_compile_options(next_libc_netinfo PRIVATE -Wall)
next_libc_generated_c_recipe(netinfo netinfo ${NEXT_LIBC_NETINFO_CFILES})

next_libc_component(mach mach libc/mach ${NEXT_LIBC_MACH_CFILES})
target_include_directories(next_libc_mach BEFORE PRIVATE
  "${NEXT_LIBC_GENERATED_DIR}/generated/target-include"
  "${NEXT_LIBC_GENERATED_DIR}/generated/mach"
  "${NEXT_LIBC_GEN_ADAPTER_DIR}/include"
  "${NEXT_LIBC_MACH_INCLUDE_DIR}")
target_compile_options(next_libc_mach PRIVATE
  -include "${NEXT_LIBC_GENERATED_DIR}/generated/target-include/nextstep/mach_subtype_compat.h")
target_include_directories(next_libc_mach PRIVATE "${NEXT_LIBC_ROOT}/libc")
next_libc_generated_c_recipe(mach mach ${NEXT_LIBC_MACH_CFILES})

# Compile the archived OOL task_threads reply layout as 32-bit M68k and check
# its generated msg_size literal in the provenance test below.
add_library(next_original_libc_mig_target_layout OBJECT EXCLUDE_FROM_ALL
  "${NEXT_LIBC_MIG_TARGET_LAYOUT_SOURCE}")
target_link_libraries(next_original_libc_mig_target_layout PRIVATE
  next_original_policy)
target_compile_options(next_original_libc_mig_target_layout PRIVATE
  -Wno-extra-tokens)
target_include_directories(next_original_libc_mig_target_layout BEFORE PRIVATE
  "${NEXT_LIBC_GENERATED_DIR}/generated/mach"
  "${NEXT_LIBC_MACH_INCLUDE_DIR}"
  "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
  "${NEXT_LIBC_ROOT}"
  "${NEXT_SYSROOT}/usr/include")

add_custom_target(nextstep-original-libc-netinfo DEPENDS next_libc_netinfo)
add_custom_target(nextstep-original-libc-mach DEPENDS next_libc_mach)
add_custom_target(nextstep-test-original-libc-generated
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_GENERATED_TEST}"
    --output-dir "${NEXT_LIBC_GENERATED_DIR}"
    --manifest "${NEXT_LIBC_GENERATED_OUTPUT_MANIFEST}"
    --input-manifest "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
    --mach-root "${NEXT_LIBC_MACH_INCLUDE_DIR}"
  DEPENDS next_libc_netinfo next_libc_mach
    next_original_libc_mig_target_layout
    "${NEXT_LIBC_GENERATED_DIR}/generated/receipt.json"
    "${NEXT_LIBC_GENERATED_DIR}/.prepare-libc-generated-fingerprint"
    "${NEXT_LIBC_GENERATED_OUTPUT_MANIFEST}"
    "${NEXT_LIBC_GENERATED_INPUT_MANIFEST}"
    "${NEXT_LIBC_GENERATED_TEST}"
  VERBATIM)

add_custom_target(nextstep-test-original-libc-static-recipes
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_C_RECIPE_TEST}"
    --checker "${NEXT_LIBC_C_RECIPE_CHECKER}"
  DEPENDS "${NEXT_LIBC_C_RECIPE_MANIFEST}"
    "${NEXT_LIBC_C_RECIPE_CHECKER}" "${NEXT_LIBC_C_RECIPE_TEST}"
  VERBATIM)

add_custom_target(nextstep-test-original-libc-static-adapters
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_STATIC_ADAPTER_TEST}"
    --helper "${NEXT_LIBC_STATIC_ADAPTER_HELPER}"
    --libc-root "${NEXT_LIBC_ROOT}/libc"
    --public-include-dir "${NEXT_LIBC_PUBLIC_INCLUDE_DIR}"
    --output-dir "${NEXT_LIBC_STATIC_ADAPTER_DIR}"
  DEPENDS ${NEXT_LIBC_STATIC_ADAPTER_INPUTS}
    "${NEXT_LIBC_STATIC_ADAPTER_TEST}"
    "${NEXT_LIBC_STATIC_ADAPTER_DIR}/inputs.json"
    "${NEXT_LIBC_STATIC_ADAPTER_DIR}/.prepare-libc-static-fingerprint"
  VERBATIM)

set(NEXT_LIBC_EXTRA_ASM_HELPER
  "${CMAKE_CURRENT_LIST_DIR}/prepare-libc-extra-asm.rb")
set(NEXT_LIBC_EXTRA_ASM_MANIFEST
  "${CMAKE_CURRENT_LIST_DIR}/libc-static-extra-asm-manifest.txt")
set(NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR
  "${CMAKE_BINARY_DIR}/libc-34.1-extra-asm")
set(NEXT_LIBC_EXTRA_ASM_RECEIPT
  "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/receipt.json")
set(NEXT_LIBC_EXTRA_ASM_INPUTS
  "${NEXT_LIBC_EXTRA_ASM_HELPER}"
  "${NEXT_LIBC_EXTRA_ASM_MANIFEST}"
  "${NEXT_LIBC_ROOT}/libc/next/sys/cframe.h"
  "${NEXT_LIBC_ROOT}/libc/next/sys/SYS.h"
  "${NEXT_LIBC_ROOT}/libc/next/sys/syscall.h"
  "${NEXT_SOURCE_ROOT}/cc-31.1/cc/config/tm-next.h"
  "${NEXT_SYSROOT}/usr/include/mach/m68k/syscall_sw.h")
set(NEXT_LIBC_EXTRA_ASM_BYPRODUCTS)
file(STRINGS "${NEXT_LIBC_EXTRA_ASM_MANIFEST}" NEXT_LIBC_EXTRA_ASM_ENTRIES)
set(NEXT_LIBC_EXTRA_ASM_SOURCE_GROUPS)
foreach(entry IN LISTS NEXT_LIBC_EXTRA_ASM_ENTRIES)
  if(entry STREQUAL "" OR entry MATCHES "^#")
    continue()
  endif()
  string(REPLACE "|" ";" entry_fields "${entry}")
  list(LENGTH entry_fields entry_field_count)
  if(NOT entry_field_count EQUAL 2)
    message(FATAL_ERROR "Invalid original libc assembly manifest entry: ${entry}")
  endif()
  list(GET entry_fields 0 group)
  list(GET entry_fields 1 source)
  if(NOT group MATCHES "^[A-Za-z0-9_./-]+$" OR
      NOT source MATCHES "^[A-Za-z0-9_]+\\.s$")
    message(FATAL_ERROR "Invalid original libc assembly manifest entry: ${entry}")
  endif()
  if(NOT group IN_LIST NEXT_LIBC_EXTRA_ASM_SOURCE_GROUPS)
    list(APPEND NEXT_LIBC_EXTRA_ASM_SOURCE_GROUPS "${group}")
    list(APPEND NEXT_LIBC_EXTRA_ASM_INPUTS
      "${NEXT_LIBC_ROOT}/libc/${group}/Makefile")
  endif()
  set(source_path "${NEXT_LIBC_ROOT}/libc/${group}/${source}")
  if(NOT EXISTS "${source_path}")
    message(FATAL_ERROR "Missing original libc assembly source: ${source_path}")
  endif()
  list(APPEND NEXT_LIBC_EXTRA_ASM_INPUTS "${source_path}")
endforeach()
foreach(profile STD PROF)
  foreach(group IN LISTS NEXT_LIBC_EXTRA_ASM_SOURCE_GROUPS)
    string(REPLACE "/" "-" archive_group "${group}")
    list(APPEND NEXT_LIBC_EXTRA_ASM_BYPRODUCTS
      "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/${profile}/libc-${archive_group}-asm.a")
  endforeach()
endforeach()
set_property(DIRECTORY APPEND PROPERTY CMAKE_CONFIGURE_DEPENDS
  ${NEXT_LIBC_EXTRA_ASM_INPUTS})
add_custom_command(OUTPUT "${NEXT_LIBC_EXTRA_ASM_RECEIPT}"
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_EXTRA_ASM_HELPER}"
    --source-root "${NEXT_SOURCE_ROOT}"
    --sysroot "${NEXT_SYSROOT}"
    --clang "${NEXT_CLANG}"
    --llvm-mc "${NEXT_TOOLCHAIN}/bin/llvm-mc"
    --llvm-objdump "${NEXT_TOOLCHAIN}/bin/llvm-objdump"
    --llvm-nm "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    --llvm-ar "${NEXT_TOOLCHAIN}/bin/llvm-ar"
    --manifest "${NEXT_LIBC_EXTRA_ASM_MANIFEST}"
    --output-dir "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}"
  DEPENDS ${NEXT_LIBC_EXTRA_ASM_INPUTS}
    "${NEXT_CLANG}" "${NEXT_TOOLCHAIN}/bin/llvm-mc"
    "${NEXT_TOOLCHAIN}/bin/llvm-objdump" "${NEXT_TOOLCHAIN}/bin/llvm-nm"
    "${NEXT_TOOLCHAIN}/bin/llvm-ar"
  DEPFILE "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/dependencies.d"
  BYPRODUCTS ${NEXT_LIBC_EXTRA_ASM_BYPRODUCTS}
  COMMENT "Building original libc/next assembly missing from the syscall subset"
  VERBATIM)
add_custom_target(nextstep-original-libc-extra-asm
  DEPENDS "${NEXT_LIBC_EXTRA_ASM_RECEIPT}")
add_custom_target(nextstep-test-original-libc-extra-asm
  COMMAND "${NEXT_RUBY}" "${NEXT_LIBC_EXTRA_ASM_HELPER}" --self-test
  DEPENDS "${NEXT_LIBC_EXTRA_ASM_HELPER}" "${NEXT_LIBC_EXTRA_ASM_MANIFEST}"
  VERBATIM)
foreach(group IN LISTS NEXT_LIBC_EXTRA_ASM_SOURCE_GROUPS)
  string(REPLACE "/" "_" target_group "${group}")
  string(REPLACE "/" "-" archive_group "${group}")
  add_custom_target(next_libc_${target_group}_asm
    DEPENDS "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/STD/libc-${archive_group}-asm.a")
  add_custom_target(next_libc_${target_group}_prof_asm
    DEPENDS "${NEXT_LIBC_EXTRA_ASM_OUTPUT_DIR}/profiles/PROF/libc-${archive_group}-asm.a")
endforeach()

# Complete original syscall assembly archives and bounded STD guest fixture.
include("${CMAKE_CURRENT_LIST_DIR}/SyscallTargets.cmake")

# Original libc/next/csu startup objects and the explicit ld64.lld -r gate.
include("${CMAKE_CURRENT_LIST_DIR}/CsuTargets.cmake")
