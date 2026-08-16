//==--- DiagnosticDriverKinds.td - libdriver diagnostics ------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

include "clang/Basic/DiagnosticDriverKindsBase.td"

let Component = "Driver" in {
def warn_drv_option_valid_for_c_objc_only : Warning<
  "command-line option '%0' is valid for C/ObjC but not for C++">,
  InGroup<UnusedCommandLineArgument>;
}
