cmake_minimum_required(VERSION 3.20)

project(NeXTBootNetworkPeer LANGUAGES NONE)

if(NOT CMAKE_GENERATOR STREQUAL "Ninja")
  message(FATAL_ERROR "This helper test project requires -G Ninja")
endif()

find_program(NEXT_RUBY ruby REQUIRED)

add_custom_target(peer-tests
  COMMAND "${NEXT_RUBY}" "${CMAKE_CURRENT_SOURCE_DIR}/test_peer.rb"
  WORKING_DIRECTORY "${CMAKE_CURRENT_SOURCE_DIR}"
  VERBATIM
  COMMENT "Running NeXT BOOTP/TFTP peer protocol fixtures")
