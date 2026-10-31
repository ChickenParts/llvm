# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
# Original generator translation units only; execution needs a guest.
option(NEXT_ENABLE_APPKIT_GENERATORS "Compile original AppKit generator sources" OFF)
if(NOT NEXT_ENABLE_APPKIT_GENERATORS)
  return()
endif()
set(NEXT_APPKIT_DPS_ROOT "${NEXT_SOURCE_ROOT}/../NeXTDPS" CACHE PATH "Original NeXTDPS archive")
if(NOT IS_DIRECTORY "${NEXT_APPKIT_DPS_ROOT}/pswrap-117.0.2")
  message(FATAL_ERROR "NEXT_APPKIT_DPS_ROOT must contain pswrap-117.0.2")
endif()
file(REAL_PATH "${NEXT_APPKIT_DPS_ROOT}" appkit_dps_real)
file(REAL_PATH "${CMAKE_BINARY_DIR}" appkit_build_real)
cmake_path(IS_PREFIX appkit_dps_real "${appkit_build_real}" NORMALIZE dps_contains_build)
cmake_path(IS_PREFIX appkit_build_real "${appkit_dps_real}" NORMALIZE build_contains_dps)
if(dps_contains_build OR build_contains_dps)
  message(FATAL_ERROR "AppKit generator build overlaps the read-only DPS archive")
endif()
if(NOT NEXT_OPTIMIZATION_LEVEL STREQUAL "0")
  message(FATAL_ERROR "Initial AppKit generator objects use O0")
endif()
find_program(NEXT_APPKIT_AWK awk REQUIRED)
set(generator_dir "${CMAKE_BINARY_DIR}/appkit-generators")
set(lex_dir "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/lex")
set(yacc_dir "${NEXT_SOURCE_ROOT}/sgcmds-18/usr.bin/yacc")
set(pswrap_dir "${NEXT_APPKIT_DPS_ROOT}/pswrap-117.0.2")
set(generator_check "${CMAKE_CURRENT_LIST_DIR}/check-appkit-generator-inputs.rb")
set(generator_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-generator-inputs.json")
set(generator_compile "${CMAKE_CURRENT_LIST_DIR}/compile-libm-provider.rb")
set(generator_sysnames "${CMAKE_CURRENT_LIST_DIR}/generate-appkit-sysnames.rb")
set(generator_receipts "${CMAKE_CURRENT_LIST_DIR}/check-appkit-receipts.rb")
add_custom_target(nextstep-original-appkit-receipts-test
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-appkit-receipts.rb" VERBATIM)
add_custom_target(nextstep-original-appkit-output-guard-test
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/test-appkit-output-guard.rb"
    "${CMAKE_CURRENT_LIST_DIR}" "${CMAKE_CURRENT_LIST_DIR}/NeXTSTEPToolchain.cmake"
    "${NEXT_SOURCE_ROOT}" "${NEXT_SYSROOT}" "${NEXT_TOOLCHAIN}" VERBATIM)
add_custom_target(nextstep-original-appkit-generator-inputs
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_LIST_DIR}/guard-appkit-output.rb" "${generator_dir}"
  COMMAND "${NEXT_RUBY}" "${generator_check}" "${NEXT_SOURCE_ROOT}" "${NEXT_APPKIT_DPS_ROOT}" "${generator_manifest}" VERBATIM)
set(sysnames "${generator_dir}/sysnames_gen.c")
add_custom_command(OUTPUT "${sysnames}" "${sysnames}.provenance.json" "${sysnames}.provenance.json.sha256"
  COMMAND "${CMAKE_COMMAND}" -E make_directory "${generator_dir}"
  COMMAND "${CMAKE_COMMAND}" -E rm -f "${sysnames}" "${sysnames}.provenance.json" "${sysnames}.provenance.json.sha256"
  COMMAND "${NEXT_RUBY}" "${generator_sysnames}" "${NEXT_APPKIT_AWK}" "${pswrap_dir}/sysnames2c.awk" "${pswrap_dir}/systemnames.ps" "${sysnames}"
  COMMAND "${NEXT_RUBY}" "${generator_receipts}" --seal "${sysnames}"
  DEPENDS "${generator_sysnames}" "${generator_receipts}" "${NEXT_APPKIT_AWK}" "${pswrap_dir}/sysnames2c.awk" "${pswrap_dir}/systemnames.ps" nextstep-original-appkit-generator-inputs VERBATIM)
function(appkit_generator_object group name)
  set(source "${${group}_dir}/${name}.c")
  set(object "${generator_dir}/${group}-${name}.o")
  set(extra)
  if(group STREQUAL "pswrap")
    list(APPEND extra -Dos_unix -Dos_mach "-DFRIENDSFILE=\"<dpsclient/dpsfriends.h>\"")
    if(name STREQUAL "main")
      list(APPEND extra -fgnu-block-scope-static-function-decl)
    endif()
  else()
    list(APPEND extra -DNeXT_MOD -D__STRICT_BSD__)
    if(group STREQUAL "yacc")
      list(APPEND extra -DWORD32)
    endif()
  endif()
  if((group STREQUAL "lex" AND name STREQUAL "sub1") OR
     (group STREQUAL "yacc" AND name STREQUAL "y1") OR
     (group STREQUAL "pswrap" AND name MATCHES "^(psw|pswfile|pswsemantics)$"))
    list(APPEND extra -Wno-error=int-conversion)
  endif()
  set(deps "${source}" "${NEXT_CLANG}" "${generator_compile}" nextstep-original-appkit-generator-inputs)
  if(group STREQUAL "pswrap" AND name STREQUAL "systemnames")
    list(APPEND deps "${sysnames}" "${sysnames}.provenance.json")
  endif()
  add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
    COMMAND "${CMAKE_COMMAND}" -E make_directory "${generator_dir}"
    COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
    COMMAND "${NEXT_RUBY}" "${generator_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
      --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" "-I${${group}_dir}" "-I${generator_dir}"
      ${extra} $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
      -MD -MF "${object}.d" -c "${source}" -o "${object}"
    COMMAND "${NEXT_RUBY}" "${generator_receipts}" --seal "${object}"
    DEPENDS ${deps} "${generator_receipts}" DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
  set(${group}_objects ${${group}_objects} "${object}" PARENT_SCOPE)
endfunction()
foreach(name y1 y2 y3 y4)
  appkit_generator_object(yacc "${name}")
endforeach()
foreach(name header lmain sub1 sub2)
  appkit_generator_object(lex "${name}")
endforeach()
foreach(name main pswdict pswfile yyerror systemnames psw pswstring pswsemantics)
  appkit_generator_object(pswrap "${name}")
endforeach()
add_custom_target(nextstep-original-appkit-yacc-objects
  COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check ${yacc_objects} DEPENDS ${yacc_objects} VERBATIM)
add_custom_target(nextstep-original-appkit-lex-objects
  COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check ${lex_objects} DEPENDS ${lex_objects} VERBATIM)
add_custom_target(nextstep-original-appkit-pswrap-objects
  COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check ${pswrap_objects} "${sysnames}" DEPENDS ${pswrap_objects} VERBATIM)

# Bootstrap outputs were produced by the original guest yacc and vers_string.
# The parser is also compared with the source-built yacc in the guest before
# subsequent generated outputs can be accepted.
set(NEXT_APPKIT_BOOTSTRAP_DIR "" CACHE PATH "Guest yacc and vers_string bootstrap results")
if(NEXT_APPKIT_BOOTSTRAP_DIR)
  set(bootstrap_check "${CMAKE_CURRENT_LIST_DIR}/check-appkit-bootstrap.rb")
  set(bootstrap_manifest "${CMAKE_CURRENT_LIST_DIR}/appkit-bootstrap-inputs.json")
  set(generator_link "${CMAKE_CURRENT_LIST_DIR}/link-appkit-generator.rb")
  add_custom_target(nextstep-original-appkit-bootstrap-inputs
    COMMAND "${NEXT_RUBY}" "${bootstrap_check}" "${NEXT_APPKIT_BOOTSTRAP_DIR}" "${bootstrap_manifest}"
    DEPENDS nextstep-original-appkit-generator-inputs VERBATIM)
  foreach(item lex-parser lex-vers yacc-vers)
    set(source "${NEXT_APPKIT_BOOTSTRAP_DIR}/${item}.c")
    set(object "${generator_dir}/${item}.o")
    set(extra)
    if(item STREQUAL "lex-parser")
      list(APPEND extra -DNeXT_MOD -D__STRICT_BSD__ -Wno-error=int-conversion "-I${lex_dir}")
    endif()
    add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${CMAKE_COMMAND}" -E make_directory "${generator_dir}"
      COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${generator_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
        --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" ${extra}
        $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
        -MD -MF "${object}.d" -c "${source}" -o "${object}"
      COMMAND "${NEXT_RUBY}" "${generator_receipts}" --seal "${object}"
      DEPENDS "${source}" "${NEXT_CLANG}" "${generator_compile}" "${generator_receipts}" nextstep-original-appkit-bootstrap-inputs
      DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
  endforeach()
  list(APPEND lex_objects "${generator_dir}/lex-parser.o" "${generator_dir}/lex-vers.o")
  list(APPEND yacc_objects "${generator_dir}/yacc-vers.o")
  foreach(tool lex yacc)
    set(executable "${generator_dir}/${tool}")
    add_custom_command(OUTPUT "${executable}" "${executable}.provenance.json" "${executable}.provenance.json.sha256"
      COMMAND "${CMAKE_COMMAND}" -E rm -f "${executable}" "${executable}.provenance.json" "${executable}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${generator_link}" "${executable}" "${NEXT_CLANG}" "${NEXT_LINKER}" "${NEXT_SYSROOT}" "${NEXT_BUILTINS_ARCHIVE}" ${${tool}_objects}
      DEPENDS ${${tool}_objects} "${generator_link}" "${generator_receipts}" "${NEXT_CLANG}" "${NEXT_LINKER}" "${NEXT_BUILTINS_ARCHIVE}" nextstep-original-appkit-bootstrap-inputs VERBATIM)
    add_custom_target(nextstep-original-appkit-${tool}
      COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check ${${tool}_objects} "${executable}"
      DEPENDS "${executable}" VERBATIM)
  endforeach()

  set(NEXT_APPKIT_GENERATED_DIR "" CACHE PATH "Guest source-built generator results")
  set(NEXT_APPKIT_GENERATED_TAR "" CACHE FILEPATH "Guest generator results tar")
  set(NEXT_APPKIT_GENERATED_RECEIPT "" CACHE FILEPATH "Guest extraction receipt")
  if(NEXT_APPKIT_GENERATED_DIR AND NEXT_APPKIT_GENERATED_TAR AND NEXT_APPKIT_GENERATED_RECEIPT)
    set(stage "${CMAKE_CURRENT_LIST_DIR}/stage-appkit-generated.rb")
    set(generated_dir "${generator_dir}/guest")
    set(recipe_inputs "${lex_dir}/parser.y" "${lex_dir}/ncform" "${lex_dir}/nrform"
      "${yacc_dir}/yaccpar" "${pswrap_dir}/lexer.l" "${pswrap_dir}/pswparser.y")
    foreach(pair lexer.c:lexer.c pswparser.c:pswparser.c pswparser.h:y.tab.h)
      string(REPLACE ":" ";" parts "${pair}")
      list(GET parts 0 input)
      list(GET parts 1 name)
      set(source "${NEXT_APPKIT_GENERATED_DIR}/${input}")
      set(output "${generated_dir}/${name}")
      add_custom_command(OUTPUT "${output}" "${output}.provenance.json" "${output}.provenance.json.sha256"
        COMMAND "${NEXT_RUBY}" "${stage}" "${output}" "${source}" "${generator_dir}/lex" "${generator_dir}/yacc"
          "${NEXT_APPKIT_GENERATED_TAR}" "${NEXT_APPKIT_GENERATED_RECEIPT}" ${recipe_inputs}
        DEPENDS "${source}" "${stage}" "${generator_receipts}" "${NEXT_APPKIT_GENERATED_TAR}" "${NEXT_APPKIT_GENERATED_RECEIPT}"
          "${generator_dir}/lex" "${generator_dir}/yacc" ${recipe_inputs}
          nextstep-original-appkit-lex nextstep-original-appkit-yacc VERBATIM)
      list(APPEND staged "${output}")
    endforeach()
    foreach(name lexer pswparser)
      set(source "${generated_dir}/${name}.c")
      set(object "${generator_dir}/pswrap-${name}.o")
      add_custom_command(OUTPUT "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
        COMMAND "${CMAKE_COMMAND}" -E rm -f "${object}" "${object}.provenance.json" "${object}.provenance.json.sha256"
        COMMAND "${NEXT_RUBY}" "${generator_compile}" "${object}.provenance.json" "${object}" "${NEXT_CLANG}"
          --target=m68k-next-nextstep "--sysroot=${NEXT_SYSROOT}" "-I${pswrap_dir}" "-I${generated_dir}"
          -Dos_unix -Dos_mach -Wno-error=int-conversion $<TARGET_PROPERTY:next_original_common_policy,INTERFACE_COMPILE_OPTIONS>
          -MD -MF "${object}.d" -c "${source}" -o "${object}"
        COMMAND "${NEXT_RUBY}" "${generator_receipts}" --seal "${object}"
        DEPENDS ${staged} "${NEXT_CLANG}" "${generator_compile}" "${generator_receipts}"
        DEPFILE "${object}.d" COMMAND_EXPAND_LISTS VERBATIM)
      list(APPEND pswrap_objects "${object}")
    endforeach()
    set(executable "${generator_dir}/pswrap")
    add_custom_command(OUTPUT "${executable}" "${executable}.provenance.json" "${executable}.provenance.json.sha256"
      COMMAND "${CMAKE_COMMAND}" -E rm -f "${executable}" "${executable}.provenance.json" "${executable}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${generator_link}" "${executable}" "${NEXT_CLANG}" "${NEXT_LINKER}" "${NEXT_SYSROOT}" "${NEXT_BUILTINS_ARCHIVE}" ${pswrap_objects}
      DEPENDS ${pswrap_objects} "${generator_link}" "${generator_receipts}" "${NEXT_CLANG}" "${NEXT_LINKER}" "${NEXT_BUILTINS_ARCHIVE}" VERBATIM)
    add_custom_target(nextstep-original-appkit-pswrap
      COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check ${staged} ${pswrap_objects} "${sysnames}" "${executable}"
      DEPENDS "${executable}" VERBATIM)
    set(guest_tar "${generator_dir}/appkit-pswrap-input.tar")
    set(package "${CMAKE_CURRENT_LIST_DIR}/package-appkit-pswrap.rb")
    set(runner "${CMAKE_CURRENT_LIST_DIR}/run-appkit-pswrap-guest.sh")
    set(wrap_inputs)
    foreach(name publicWraps.psw textWraps.psw graphicOps.pswm privateWraps.pswm image.pswm imageWraps.pswm packagesWraps.pswm wsMemoryWraps.pswm)
      list(APPEND wrap_inputs "${NEXT_SOURCE_ROOT}/appkit-105.2/${name}")
    endforeach()
    add_custom_command(OUTPUT "${guest_tar}" "${guest_tar}.provenance.json" "${guest_tar}.provenance.json.sha256"
      COMMAND "${NEXT_RUBY}" "${package}" "${guest_tar}" "${executable}" "${NEXT_SOURCE_ROOT}/appkit-105.2" "${runner}"
      DEPENDS ${wrap_inputs} "${package}" "${runner}" "${executable}" nextstep-original-appkit-pswrap VERBATIM)
    add_custom_target(nextstep-original-appkit-pswrap-guest-payload
      COMMAND "${NEXT_RUBY}" "${generator_receipts}" --check "${guest_tar}"
      DEPENDS "${guest_tar}" VERBATIM)
  endif()
endif()
if(TARGET nextstep-original-appkit-pswrap)
  add_custom_target(nextstep-original-appkit-generators
    COMMAND "${CMAKE_COMMAND}" -E echo "Built source generators; pswrap guest execution is required to qualify AppKit wraps."
    DEPENDS nextstep-original-appkit-pswrap VERBATIM)
else()
  add_custom_target(nextstep-original-appkit-generators
    COMMAND "${CMAKE_COMMAND}" -E echo "Set the guest bootstrap and generated result inputs to build the source generators."
    COMMAND "${CMAKE_COMMAND}" -E false
    DEPENDS nextstep-original-appkit-yacc-objects nextstep-original-appkit-lex-objects nextstep-original-appkit-pswrap-objects VERBATIM)
endif()
