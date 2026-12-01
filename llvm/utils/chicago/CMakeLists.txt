cmake_minimum_required(VERSION 3.20)
project(LLVMChicagoBootstrap LANGUAGES C)

if(NOT MINGW OR NOT CMAKE_SIZEOF_VOID_P EQUAL 4 OR
   NOT CMAKE_C_COMPILER_ID STREQUAL "Clang")
  message(FATAL_ERROR "This runtime requires Clang targeting 32-bit GNU Windows")
endif()

add_library(chicago-msvcrt STATIC
  locale-adapter.c
  locale-multibyte.c
  mingw-snprintf.c
  msvcrt.c
  startup.c
  stdio-offsets.c
  thread-tls.c)
set_target_properties(chicago-msvcrt PROPERTIES
  C_STANDARD 23
  C_STANDARD_REQUIRED YES)
target_compile_options(chicago-msvcrt PRIVATE
  -march=i386 -mno-sse -mno-sse2 -ffreestanding -fno-stack-protector
  -fno-asynchronous-unwind-tables)
