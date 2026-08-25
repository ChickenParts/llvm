# The canonical resource-header build remains in CMakeListsBase.txt.  Keep the
# retro-X86 MMX implementation headers private but copy and install them beside
# the public mmintrin.h selector.
include("${CMAKE_CURRENT_LIST_DIR}/CMakeListsBase.txt")

set(_retro_x86_mmx_internal_headers
  __mmintrin_sse2.h
  __mmintrin_legacy.h
  __mmintrin_legacy_impl.h
  __mmintrin_ia16.h
  __mmintrin_ia16_impl.h
)

set(_retro_x86_mmx_outputs)
foreach(_header IN LISTS _retro_x86_mmx_internal_headers)
  list(LENGTH out_files _before)
  copy_header_to_output_dir(${CMAKE_CURRENT_SOURCE_DIR} ${_header})
  list(SUBLIST out_files ${_before} -1 _new_outputs)
  list(APPEND _retro_x86_mmx_outputs ${_new_outputs})
endforeach()

# INTERFACE libraries with sources are real build targets in this tree.  These
# copied headers are implementation sources of the resource-header targets,
# not usage requirements to propagate into every consumer.
target_sources(clang-resource-headers PRIVATE ${_retro_x86_mmx_outputs})
target_sources(x86-resource-headers PRIVATE ${_retro_x86_mmx_outputs})

install(
  FILES ${_retro_x86_mmx_internal_headers}
  DESTINATION ${header_install_dir}
  COMPONENT clang-resource-headers)

install(
  FILES ${_retro_x86_mmx_internal_headers}
  DESTINATION ${header_install_dir}
  EXCLUDE_FROM_ALL
  COMPONENT x86-resource-headers)
