// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <cerrno>
#include <random>
#include <system_error>

int main() {
  if (std::generic_category().message(EINVAL) != "Invalid argument")
    return 20;
  try {
    std::random_device device;
    (void)device();
  } catch (const std::system_error &error) {
    return error.code() == std::errc::function_not_supported ? 37 : 21;
  }
  return 22;
}
