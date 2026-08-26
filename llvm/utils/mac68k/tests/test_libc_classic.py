#!/usr/bin/env python3
# ===----------------------------------------------------------------------===
#
# Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
# See https://llvm.org/LICENSE.txt for license information.
# SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#
# ===----------------------------------------------------------------------===

from __future__ import annotations

import json
import pathlib
import shutil
import subprocess
import tempfile
import textwrap
import unittest

REPO = pathlib.Path(__file__).resolve().parents[4]
CLASSIC = REPO / "libc" / "src" / "stdlib" / "classic"
CONFIG = REPO / "libc" / "config" / "classic"
ARCH_CMAKE = REPO / "libc" / "cmake" / "modules" / "LLVMLibCArchitectures.cmake"
OPTION_CMAKE = REPO / "libc" / "cmake" / "modules" / "LLVMLibCCompileOptionRules.cmake"


class ClassicMacLibcTests(unittest.TestCase):
    def test_platform_configuration_is_deliberately_small(self) -> None:
        config = json.loads((CONFIG / "config.json").read_text(encoding="utf-8"))
        self.assertEqual(
            config["threads"]["LIBC_CONF_THREAD_MODE"]["value"],
            "LIBC_THREAD_MODE_SINGLE",
        )
        self.assertFalse(
            config["codegen"]["LIBC_CONF_ENABLE_STRONG_STACK_PROTECTOR"][
                "value"
            ]
        )
        self.assertEqual(
            json.loads((CONFIG / "m68k" / "config.json").read_text()), {}
        )

        entrypoints = (CONFIG / "m68k" / "entrypoints.txt").read_text(
            encoding="utf-8"
        )
        for name in ("malloc", "calloc", "realloc", "free"):
            self.assertIn(f"libc.src.stdlib.classic.{name}", entrypoints)
        self.assertNotIn("libc.src.stdio", entrypoints)
        self.assertNotIn("libc.src.math", entrypoints)

        exit_source = (
            REPO / "libc" / "src" / "__support" / "OSUtil" / "classic"
            / "exit.cpp"
        ).read_text(encoding="utf-8")
        self.assertIn("MacExitToShell", exit_source)
        self.assertIn("(void)status", exit_source)
        system_source = (CLASSIC / "system.cpp").read_text(encoding="utf-8")
        self.assertIn("command == nullptr ? 0 : -1", system_source)

    def test_platform_cmake_and_selection_files_parse(self) -> None:
        cmake = shutil.which("cmake")
        if cmake is None:
            self.skipTest("cmake is unavailable")
        with tempfile.TemporaryDirectory(prefix="mac68k-libc-cmake-") as tmp_name:
            script = pathlib.Path(tmp_name) / "check.cmake"
            script.write_text(
                textwrap.dedent(
                    f"""
                    function(add_entrypoint_object)
                    endfunction()
                    function(add_object_library)
                    endfunction()
                    include("{(CONFIG / 'm68k' / 'headers.txt').as_posix()}")
                    if(NOT TARGET_PUBLIC_HEADERS)
                      message(FATAL_ERROR "no classic public headers")
                    endif()
                    include("{(CONFIG / 'm68k' / 'entrypoints.txt').as_posix()}")
                    if(NOT TARGET_LIBC_ENTRYPOINTS)
                      message(FATAL_ERROR "no classic entrypoints")
                    endif()
                    include("{(CLASSIC / 'CMakeLists.txt').as_posix()}")
                    include("{(REPO / 'libc' / 'src' / '__support' / 'OSUtil' / 'classic' / 'CMakeLists.txt').as_posix()}")
                    """
                ),
                encoding="utf-8",
            )
            subprocess.run([cmake, "-P", str(script)], check=True)

    def test_target_triple_and_static_codegen_plumbing(self) -> None:
        architecture = ARCH_CMAKE.read_text(encoding="utf-8")
        options = OPTION_CMAKE.read_text(encoding="utf-8")
        self.assertIn('target_arch MATCHES "^m68k"', architecture)
        self.assertIn('LIBC_TARGET_ARCHITECTURE_IS_M68K TRUE', architecture)
        self.assertIn('LIBC_TARGET_OS_IS_CLASSIC TRUE', architecture)
        for flag in ("-mcpu=M68000", "-mcmodel=small", "-ffixed-a4", "-ffixed-a5"):
            self.assertIn(flag, architecture)
        self.assertIn('if(LIBC_TARGET_OS_IS_CLASSIC)', options)
        self.assertIn('list(APPEND compile_options "-fno-pic")', options)

        cmake = shutil.which("cmake")
        if cmake is None:
            self.skipTest("cmake is unavailable")
        with tempfile.TemporaryDirectory(prefix="mac68k-libc-triple-") as tmp_name:
            tmp = pathlib.Path(tmp_name)
            compiler = tmp / "fake-clang++"
            compiler.write_text(
                "#!/bin/sh\nprintf '%s\\n' 'clang version test' "
                "'Target: x86_64-unknown-linux-gnu' >&2\n",
                encoding="utf-8",
            )
            compiler.chmod(0o755)
            script = tmp / "check.cmake"
            script.write_text(
                textwrap.dedent(
                    f"""
                    set(CMAKE_CXX_COMPILER "{compiler.as_posix()}")
                    set(LIBC_TARGET_TRIPLE "m68k-apple-classic")
                    set(LIBC_COMPILE_OPTIONS_DEFAULT "")
                    set(LLVM_LIBC_FULL_BUILD ON)
                    set(LIBC_SOURCE_DIR "{(REPO / 'libc').as_posix()}")
                    include("{ARCH_CMAKE.as_posix()}")
                    if(NOT LIBC_TARGET_ARCHITECTURE STREQUAL "m68k")
                      message(FATAL_ERROR "bad architecture")
                    endif()
                    if(NOT LIBC_TARGET_OS STREQUAL "classic")
                      message(FATAL_ERROR "bad operating system")
                    endif()
                    if(NOT LIBC_TARGET_ARCHITECTURE_IS_M68K OR
                       NOT LIBC_TARGET_OS_IS_CLASSIC)
                      message(FATAL_ERROR "target flags missing")
                    endif()
                    list(JOIN LIBC_COMPILE_OPTIONS_DEFAULT " " options)
                    foreach(required IN ITEMS
                        "-mcpu=M68000" "-mcmodel=small"
                        "-ffixed-a4" "-ffixed-a5")
                      string(FIND "${{options}}" "${{required}}" found)
                      if(found EQUAL -1)
                        message(FATAL_ERROR "missing ${{required}}")
                      endif()
                    endforeach()
                    """
                ),
                encoding="utf-8",
            )
            subprocess.run([cmake, "-P", str(script)], check=True)

    def test_allocator_sources_use_memory_manager_ptr_blocks(self) -> None:
        malloc = (CLASSIC / "malloc.cpp").read_text(encoding="utf-8")
        calloc = (CLASSIC / "calloc.cpp").read_text(encoding="utf-8")
        free = (CLASSIC / "free.cpp").read_text(encoding="utf-8")
        realloc = (CLASSIC / "realloc.cpp").read_text(encoding="utf-8")

        self.assertIn("NewPtr(request)", malloc)
        self.assertIn("NewPtrClear(request)", calloc)
        self.assertIn("DisposePtr", free)
        self.assertIn("GetPtrSize", realloc)
        self.assertIn("NewPtr(static_cast<Size>(size))", realloc)
        self.assertLess(realloc.index("NewPtr("), realloc.index("DisposePtr("))
        self.assertNotIn("SetPtrSize", realloc)

    def test_allocator_behavior_with_fake_memory_manager(self) -> None:
        compiler = shutil.which("clang++") or shutil.which("c++")
        if compiler is None:
            self.skipTest("no host C++ compiler")

        with tempfile.TemporaryDirectory(prefix="mac68k-libc-test-") as tmp_name:
            tmp = pathlib.Path(tmp_name)
            self._write_fake_headers(tmp)
            harness = tmp / "harness.cpp"
            harness.write_text(self._harness(), encoding="utf-8")
            output = tmp / "allocator-test"
            command = [
                compiler,
                "-std=c++17",
                "-Wall",
                "-Wextra",
                "-Werror",
                "-Wconversion",
                "-Wno-sign-conversion",
                "-I",
                str(tmp),
                str(CLASSIC / "malloc.cpp"),
                str(CLASSIC / "calloc.cpp"),
                str(CLASSIC / "free.cpp"),
                str(CLASSIC / "realloc.cpp"),
                str(harness),
                "-o",
                str(output),
            ]
            subprocess.run(command, check=True)
            subprocess.run([str(output)], check=True)

    @staticmethod
    def _write_fake_headers(root: pathlib.Path) -> None:
        files = {
            "src/__support/macros/config.h": r'''#ifndef TEST_CONFIG_H
#define TEST_CONFIG_H
#define LIBC_NAMESPACE_DECL mac68k_libc_test
#define LLVM_LIBC_FUNCTION(ReturnType, Name, ArgList) \
  extern "C" ReturnType mac68k_test_##Name ArgList
#endif
''',
            "src/string/memory_utils/inline_memcpy.h": r'''#ifndef TEST_INLINE_MEMCPY_H
#define TEST_INLINE_MEMCPY_H
#include <stddef.h>
namespace LIBC_NAMESPACE_DECL {
inline void inline_memcpy(void *destination, const void *source, size_t count) {
  auto *out = static_cast<unsigned char *>(destination);
  auto *in = static_cast<const unsigned char *>(source);
  for (size_t index = 0; index != count; ++index)
    out[index] = in[index];
}
} // namespace LIBC_NAMESPACE_DECL
#endif
''',
            "src/stdlib/malloc.h": r'''#ifndef TEST_MALLOC_H
#define TEST_MALLOC_H
#include <stddef.h>
#include "src/__support/macros/config.h"
namespace LIBC_NAMESPACE_DECL { void *malloc(size_t); }
#endif
''',
            "src/stdlib/calloc.h": r'''#ifndef TEST_CALLOC_H
#define TEST_CALLOC_H
#include <stddef.h>
#include "src/__support/macros/config.h"
namespace LIBC_NAMESPACE_DECL { void *calloc(size_t, size_t); }
#endif
''',
            "src/stdlib/free.h": r'''#ifndef TEST_FREE_H
#define TEST_FREE_H
#include "src/__support/macros/config.h"
namespace LIBC_NAMESPACE_DECL { void free(void *); }
#endif
''',
            "src/stdlib/realloc.h": r'''#ifndef TEST_REALLOC_H
#define TEST_REALLOC_H
#include <stddef.h>
#include "src/__support/macros/config.h"
namespace LIBC_NAMESPACE_DECL { void *realloc(void *, size_t); }
#endif
''',
            "Memory.h": r'''#ifndef TEST_MEMORY_H
#define TEST_MEMORY_H
#include <stdint.h>
using Size = int32_t;
using Ptr = char *;
extern "C" Ptr NewPtr(Size);
extern "C" Ptr NewPtrClear(Size);
extern "C" void DisposePtr(Ptr);
extern "C" Size GetPtrSize(Ptr);
#endif
''',
        }
        for relative, content in files.items():
            path = root / relative
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(content, encoding="utf-8")

    @staticmethod
    def _harness() -> str:
        return textwrap.dedent(
            r'''
            #include <stddef.h>
            #include <stdint.h>
            #include "Memory.h"

            namespace mac68k_libc_test {
            extern "C" void *mac68k_test_malloc(size_t);
            extern "C" void *mac68k_test_calloc(size_t, size_t);
            extern "C" void mac68k_test_free(void *);
            extern "C" void *mac68k_test_realloc(void *, size_t);
            }

            namespace {
            struct Block {
              Ptr pointer;
              Size size;
              bool live;
            };

            alignas(16) unsigned char arena[4096];
            Block blocks[64] = {};
            size_t arena_offset = 0;
            bool fail_next_allocation = false;

            Block *find_block(Ptr pointer) {
              for (Block &block : blocks)
                if (block.live && block.pointer == pointer)
                  return &block;
              return nullptr;
            }

            Ptr allocate(Size size, bool clear) {
              if (fail_next_allocation) {
                fail_next_allocation = false;
                return nullptr;
              }
              if (size <= 0)
                return nullptr;
              size_t aligned = (arena_offset + 1u) & ~size_t(1u);
              if (aligned + static_cast<size_t>(size) > sizeof(arena))
                return nullptr;
              Block *slot = nullptr;
              for (Block &block : blocks)
                if (!block.live) {
                  slot = &block;
                  break;
                }
              if (slot == nullptr)
                return nullptr;
              Ptr result = reinterpret_cast<Ptr>(arena + aligned);
              arena_offset = aligned + static_cast<size_t>(size);
              slot->pointer = result;
              slot->size = size;
              slot->live = true;
              if (clear)
                for (Size index = 0; index != size; ++index)
                  result[index] = 0;
              else
                for (Size index = 0; index != size; ++index)
                  result[index] = static_cast<char>(0x5a);
              return result;
            }
            } // namespace

            extern "C" Ptr NewPtr(Size size) { return allocate(size, false); }
            extern "C" Ptr NewPtrClear(Size size) { return allocate(size, true); }
            extern "C" void DisposePtr(Ptr pointer) {
              Block *block = find_block(pointer);
              if (block != nullptr)
                block->live = false;
            }
            extern "C" Size GetPtrSize(Ptr pointer) {
              Block *block = find_block(pointer);
              return block == nullptr ? -1 : block->size;
            }

            static int check(bool condition, int code) {
              return condition ? 0 : code;
            }

            int main() {
              using namespace mac68k_libc_test;

              void *zero = mac68k_test_malloc(0);
              if (int error = check(zero != nullptr, 1)) return error;
              if (int error = check(GetPtrSize(static_cast<Ptr>(zero)) == 1, 2)) return error;
              mac68k_test_free(zero);

              auto *data = static_cast<unsigned char *>(mac68k_test_malloc(8));
              if (int error = check(data != nullptr, 3)) return error;
              for (unsigned index = 0; index != 8; ++index)
                data[index] = static_cast<unsigned char>(index + 1);

              auto *grown = static_cast<unsigned char *>(mac68k_test_realloc(data, 16));
              if (int error = check(grown != nullptr, 4)) return error;
              for (unsigned index = 0; index != 8; ++index)
                if (int error = check(grown[index] == index + 1, 5)) return error;
              if (int error = check(find_block(reinterpret_cast<Ptr>(data)) == nullptr, 6)) return error;

              fail_next_allocation = true;
              void *failed = mac68k_test_realloc(grown, 32);
              if (int error = check(failed == nullptr, 7)) return error;
              if (int error = check(find_block(reinterpret_cast<Ptr>(grown)) != nullptr, 8)) return error;
              for (unsigned index = 0; index != 8; ++index)
                if (int error = check(grown[index] == index + 1, 9)) return error;

              void *same = mac68k_test_realloc(grown, 16);
              if (int error = check(same == grown, 10)) return error;

              void *empty = mac68k_test_calloc(4, 4);
              if (int error = check(empty != nullptr, 11)) return error;
              auto *bytes = static_cast<unsigned char *>(empty);
              for (unsigned index = 0; index != 16; ++index)
                if (int error = check(bytes[index] == 0, 12)) return error;

              if (sizeof(size_t) > 4) {
                size_t too_large = static_cast<size_t>(0x80000000ULL);
                if (int error = check(mac68k_test_malloc(too_large) == nullptr, 13)) return error;
                if (int error = check(mac68k_test_calloc(too_large, 2) == nullptr, 14)) return error;
                if (int error = check(mac68k_test_realloc(grown, too_large) == nullptr, 15)) return error;
                if (int error = check(find_block(reinterpret_cast<Ptr>(grown)) != nullptr, 16)) return error;
              }

              void *from_null = mac68k_test_realloc(nullptr, 7);
              if (int error = check(from_null != nullptr, 17)) return error;
              if (int error = check(GetPtrSize(static_cast<Ptr>(from_null)) == 7, 18)) return error;
              if (int error = check(mac68k_test_realloc(from_null, 0) == nullptr, 19)) return error;
              if (int error = check(find_block(static_cast<Ptr>(from_null)) == nullptr, 20)) return error;

              mac68k_test_free(grown);
              mac68k_test_free(empty);
              mac68k_test_free(nullptr);
              return 0;
            }
            '''
        )


if __name__ == "__main__":
    unittest.main()
