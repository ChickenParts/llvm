#!/usr/bin/env python3
from pathlib import Path

ROOT = Path.cwd()


def read(path: str) -> str:
    return (ROOT / path).read_text()


def write(path: str, text: str) -> None:
    text = "\n".join(line.rstrip() for line in text.splitlines()) + "\n"
    (ROOT / path).write_text(text)


def remove(path: str) -> None:
    p = ROOT / path
    if p.exists():
        p.unlink()


def replace_once(text: str, old: str, new: str, name: str) -> str:
    count = text.count(old)
    if count != 1:
        raise RuntimeError(f"{name}: expected one match, found {count}")
    return text.replace(old, new, 1)


def fold_parse_pragma() -> None:
    source = read("clang/lib/Parse/ParsePragma.inc")
    source = replace_once(
        source,
        '''  GCCScalarStorageOrderHandler =
      std::make_unique<PragmaGCCScalarStorageOrderHandler>();
  PP.AddPragmaHandler("GCC", GCCScalarStorageOrderHandler.get());
''',
        '''  // GCC's scalar_storage_order pragma is a C-family extension. Register
  // the canonical top-level spelling and retain the historical GCC namespace
  // as a compatibility alias, but leave both unknown in C++ like GCC does.
  if (!getLangOpts().CPlusPlus) {
    GCCScalarStorageOrderHandler =
        std::make_unique<PragmaGCCScalarStorageOrderHandler>();
    PP.AddPragmaHandler(GCCScalarStorageOrderHandler.get());
    PP.AddPragmaHandler("GCC", GCCScalarStorageOrderHandler.get());
  }
''',
        "ParsePragma registration",
    )
    source = replace_once(
        source,
        '''  PP.RemovePragmaHandler("GCC", GCCScalarStorageOrderHandler.get());
  GCCScalarStorageOrderHandler.reset();
''',
        '''  if (GCCScalarStorageOrderHandler) {
    PP.RemovePragmaHandler(GCCScalarStorageOrderHandler.get());
    PP.RemovePragmaHandler("GCC", GCCScalarStorageOrderHandler.get());
    GCCScalarStorageOrderHandler.reset();
  }
''',
        "ParsePragma reset",
    )
    write("clang/lib/Parse/ParsePragma.cpp", source)
    remove("clang/lib/Parse/ParsePragma.inc")


def fold_parsed_attr() -> None:
    source = read("clang/lib/Sema/ParsedAttr.inc")
    source = replace_once(
        source,
        '#include "clang/AST/ASTContext.h"\n',
        '#include "clang/AST/ASTContext.h"\n#include "clang/AST/Decl.h"\n',
        "ParsedAttr include",
    )
    source = replace_once(
        source,
        '''bool ParsedAttr::diagnoseAppertainsTo(Sema &S, const Decl *D) const {
  return getInfo().diagAppertainsToDecl(S, *this, D);
}
''',
        '''bool ParsedAttr::diagnoseAppertainsTo(Sema &S, const Decl *D) const {
  // A scalar_storage_order typedef is an independent view of an underlying
  // record. Permit that specific subject without broadening any other
  // attribute's generated subject rules.
  if (getKind() == AT_ScalarStorageOrder)
    if (const auto *TD = dyn_cast<TypedefNameDecl>(D))
      if (TD->getUnderlyingType()->isRecordType())
        return true;
  return getInfo().diagAppertainsToDecl(S, *this, D);
}
''',
        "ParsedAttr subject check",
    )
    write("clang/lib/Sema/ParsedAttr.cpp", source)
    remove("clang/lib/Sema/ParsedAttr.inc")


def fold_driver() -> None:
    source = read("clang/lib/Driver/ToolChains/Clang.inc")
    source = replace_once(
        source,
        '''  Args.AddLastArg(CmdArgs, options::OPT_fstrict_flex_arrays_EQ);

  Args.AddLastArg(CmdArgs, options::OPT_pthread);
''',
        '''  Args.AddLastArg(CmdArgs, options::OPT_fstrict_flex_arrays_EQ);

  if (Arg *A = Args.getLastArg(options::OPT_fsso_struct_EQ)) {
    if (types::isCXX(InputType)) {
      D.Diag(diag::warn_drv_option_valid_for_c_objc_only)
          << A->getAsString(Args);
      A->claim();
    } else {
      Args.AddLastArg(CmdArgs, options::OPT_fsso_struct_EQ);
    }
  }

  Args.AddLastArg(CmdArgs, options::OPT_pthread);
''',
        "Clang driver forwarding",
    )
    write("clang/lib/Driver/ToolChains/Clang.cpp", source)
    remove("clang/lib/Driver/ToolChains/Clang.inc")


def main() -> None:
    fold_parse_pragma()
    fold_parsed_attr()
    fold_driver()


if __name__ == "__main__":
    main()
