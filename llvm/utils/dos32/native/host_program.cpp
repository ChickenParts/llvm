// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include "llvm/Support/Program.h"
#include <cstdio>
#include <string>

int main() {
  auto path = llvm::sys::findProgramByName("CHILD");
  if (!path)
    return 4;
  const llvm::StringRef arguments[] = {*path, "child arguments", "",
                                       R"(C:\two words\)", "literal\"quote"};
  bool failed = true;
  std::string error;
  if (llvm::sys::ExecuteAndWait(*path, arguments, std::nullopt, {}, 0, 0,
                                &error, &failed) != 37 ||
      failed || !error.empty())
    return 7;

  const std::string accepted(125, 'a'), refused(126, 'a');
  const llvm::StringRef fits[] = {accepted}, too_long[] = {refused};
  if (!llvm::sys::commandLineFitsWithinSystemLimits(*path, fits) ||
      llvm::sys::commandLineFitsWithinSystemLimits(*path, too_long))
    return 8;
  if (llvm::sys::ExecuteAndWait("NOSUCH.EXE", {}, std::nullopt, {}, 0, 0,
                                &error, &failed) != -1 ||
      !failed || error.empty())
    return 9;
  if (llvm::sys::writeFileWithEncoding("RESPONSE.TXT", "-o CHILD.EXE\n"))
    return 10;
  return std::puts("LLVM DOS Program backend OK") < 0 ? 1 : 37;
}
