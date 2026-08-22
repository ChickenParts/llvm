#!/usr/bin/env python3
# Follow-up push triggers the newly-added one-shot workflow.
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

cmake = ROOT / "llvm/test/CMakeLists.txt"
text = cmake.read_text()
old = """add_custom_target(llvm-test-depends DEPENDS ${LLVM_TEST_DEPENDS} UnitTests)
set_target_properties(llvm-test-depends PROPERTIES FOLDER \"LLVM/Tests\")
"""
new = """# Acceptance and downstream test drivers sometimes need the complete lit
# tool dependency set without building unit-test executables. Keep this target
# separate from llvm-test-depends: the latter intentionally includes UnitTests.
add_custom_target(llvm-test-depends-no-unit-tests DEPENDS ${LLVM_TEST_DEPENDS})
set_target_properties(llvm-test-depends-no-unit-tests PROPERTIES
  FOLDER \"LLVM/Tests\")

add_custom_target(llvm-test-depends DEPENDS ${LLVM_TEST_DEPENDS} UnitTests)
set_target_properties(llvm-test-depends PROPERTIES FOLDER \"LLVM/Tests\")
"""
if text.count(old) != 1:
    raise SystemExit(
        f"llvm/test/CMakeLists.txt: expected one dependency target block, "
        f"found {text.count(old)}"
    )
cmake.write_text(text.replace(old, new, 1))

runner = ROOT / "llvm/utils/ia16/run-acceptance.py"
text = runner.read_text()
start = text.index("BUILD_TARGETS = (\n")
end = text.index("\n)\n", start) + 3
replacement = """BUILD_TARGETS = (
    \"llvm-test-depends-no-unit-tests\",
    \"clang\",
    \"ld.lld\",
)
"""
runner.write_text(text[:start] + replacement + text[end:])

print("IA-16 acceptance now builds all lit tools without UnitTests")
