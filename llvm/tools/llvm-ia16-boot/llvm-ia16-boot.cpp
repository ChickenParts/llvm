//===- llvm-ia16-boot.cpp - Build IA16 BIOS sectors -----------------------===//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//===----------------------------------------------------------------------===//
#include "FATLayout.h"
#include "MBRLayout.h"
#include "llvm/ADT/SmallString.h"
#include "llvm/ADT/SmallVector.h"
#include "llvm/Support/CommandLine.h"
#include "llvm/Support/FileSystem.h"
#include "llvm/Support/JSON.h"
#include "llvm/Support/MemoryBuffer.h"
#include "llvm/Support/Path.h"
#include "llvm/Support/Program.h"
#include "llvm/Support/raw_ostream.h"
#include <array>
#include <string>

using namespace llvm;
using namespace llvm::ia16boot;

namespace {
Error failure(const Twine &Text) {
  return createStringError(inconvertibleErrorCode(), Text);
}
Error writeFile(StringRef Path, StringRef Data) {
  std::error_code EC;
  raw_fd_ostream OS(Path, EC, sys::fs::OF_None);
  if (EC)
    return failure(Twine(Path) + ": " + EC.message());
  OS << Data;
  OS.close();
  if (OS.has_error()) {
    OS.clear_error();
    return failure(Twine("cannot write ") + Path);
  }
  return Error::success();
}
Error writeOutput(StringRef Path, StringRef Data) {
  int FD = -1;
  SmallString<128> Temp;
  if (std::error_code EC =
          sys::fs::createUniqueFile(Path + ".%%%%%%.tmp", FD, Temp))
    return failure(Twine(Path) + ": " + EC.message());
  raw_fd_ostream OS(FD, true);
  OS << Data;
  OS.close();
  if (OS.has_error()) {
    OS.clear_error();
    sys::fs::remove(Temp);
    return failure(Twine("cannot write ") + Path);
  }
  if (std::error_code EC = sys::fs::rename(Temp, Path)) {
    sys::fs::remove(Temp);
    return failure(Twine("cannot replace ") + Path + ": " + EC.message());
  }
  return Error::success();
}
Expected<std::string> canonicalOutputPath(StringRef Path) {
  SmallString<256> Absolute(Path);
  if (std::error_code EC = sys::fs::make_absolute(Absolute))
    return failure(Twine(Path) + ": " + EC.message());
  SmallString<256> Resolved;
  if (!sys::fs::real_path(Absolute, Resolved))
    return std::string(Resolved);
  SmallString<256> Parent(sys::path::parent_path(Absolute));
  if (std::error_code EC = sys::fs::real_path(Parent, Resolved))
    return failure(Twine(Parent) + ": " + EC.message());
  sys::path::append(Resolved, sys::path::filename(Absolute));
  return std::string(Resolved);
}
bool aliases(StringRef A, StringRef B) {
  return A == B || sys::fs::equivalent(A, B);
}
Error run(StringRef Program, ArrayRef<StringRef> Args) {
  std::string Message;
  int Code =
      sys::ExecuteAndWait(Program, Args, std::nullopt, {}, 0, 0, &Message);
  if (Code != 0)
    return failure(Twine(Program) + " failed (" + Twine(Code) +
                   "): " + Message);
  return Error::success();
}
struct TempDir {
  SmallString<128> Path;
  ~TempDir() {
    if (!Path.empty())
      sys::fs::remove_directories(Path);
  }
  std::string file(StringRef Name) const {
    SmallString<128> P(Path);
    sys::path::append(P, Name);
    return std::string(P);
  }
};
std::string sibling(StringRef Exe, StringRef Name) {
  SmallString<128> Path(Exe);
  sys::path::remove_filename(Path);
  sys::path::append(Path, Name);
#ifdef _WIN32
  Path += ".exe";
#endif
  return std::string(Path);
}
struct SectorLayout {
  StringRef Profile;
  std::vector<uint8_t> Prefix;
  std::vector<uint8_t> Tail;
  unsigned CodeLimit;
  json::Object Report;
};
Error buildSector(StringRef Clang, StringRef LLD, StringRef Source,
                  StringRef Output, StringRef ReportPath,
                  SectorLayout &Layout) {
  TempDir Tmp;
  if (std::error_code EC =
          sys::fs::createUniqueDirectory("llvm-ia16-boot", Tmp.Path))
    return failure(Twine("cannot create temporary directory: ") + EC.message());
  std::string Obj = Tmp.file("boot.o"), Script = Tmp.file("boot.ld"),
              Code = Tmp.file("code.bin");
  std::string LinkerScript;
  raw_string_ostream LS(LinkerScript);
  LS << R"(
ENTRY(boot)
__ia16_boot_scratch = 0x600;
__ia16_boot_stack_end = 0x7000;
__entry_scratch = __ia16_boot_scratch;
__stack_end = __ia16_boot_stack_end;
SECTIONS {
)";
  LS << "  . = " << (0x7c00 + Layout.Prefix.size()) << ";\n";
  LS << R"(
  .boot : { KEEP(*(.boot)) KEEP(*(.text.boot)) }
  .text : { *(.text .text.*) *(.rodata .rodata.*) *(.data .data.*) }
  ASSERT(DEFINED(boot), "missing boot entry")
)";
  LS << "  ASSERT(boot == " << (0x7c00 + Layout.Prefix.size())
     << ", \"boot entry must be first; use section .boot\")\n";
  LS << "  ASSERT(. <= " << (0x7c00 + Layout.CodeLimit) << ", \""
     << (Layout.Profile == "mbr" ? "MBR boot code exceeds 440-byte budget"
                                 : "FAT VBR boot code exceeds profile budget")
     << "\")\n";
  LS << R"(
  .bss (NOLOAD) : { *(.bss .bss.*) *(COMMON) }
  ASSERT(SIZEOF(.bss) == 0, "boot sector does not initialize BSS")
  .symtab 0 : { *(.symtab) }
  .shstrtab 0 : { *(.shstrtab) }
  .strtab 0 : { *(.strtab) }
  /DISCARD/ : { *(.comment*) *(.note*) *(.eh_frame*) *(.llvm_addrsig) }
}
)";
  LS.flush();
  if (Error E = writeFile(Script, LinkerScript))
    return E;
  SmallVector<StringRef, 24> CC = {Clang,
                                   "--target=ia16-pc-msdos",
                                   "-march=8086",
                                   "-mmemory-model=tiny",
                                   "-std=gnu23",
                                   "-Oz",
                                   "-ffreestanding",
                                   "-fno-pic",
                                   "-fno-builtin",
                                   "-fno-stack-protector",
                                   "-fno-unwind-tables",
                                   "-fno-asynchronous-unwind-tables",
                                   "-c",
                                   Source,
                                   "-o",
                                   Obj};
  if (Error E = run(Clang, CC))
    return E;
  SmallVector<StringRef, 12> LD = {LLD,
                                   "-m",
                                   "elf_ia16",
                                   "--orphan-handling=error",
                                   "--oformat=binary",
                                   "--no-undefined",
                                   "-T",
                                   Script,
                                   Obj,
                                   "-o",
                                   Code};
  if (Error E = run(LLD, LD))
    return E;
  auto Bytes = MemoryBuffer::getFile(Code, false, false);
  if (!Bytes)
    return failure(Twine("cannot read linked boot code: ") +
                   Bytes.getError().message());
  StringRef Content = (*Bytes)->getBuffer();
  if (Content.size() > Layout.CodeLimit - Layout.Prefix.size())
    return failure("boot code exceeds profile budget");
  std::array<char, 512> Sector{};
  std::copy(Layout.Prefix.begin(), Layout.Prefix.end(), Sector.begin());
  std::copy(Content.begin(), Content.end(),
            Sector.begin() + Layout.Prefix.size());
  std::copy(Layout.Tail.begin(), Layout.Tail.end(),
            Sector.begin() + Layout.CodeLimit);
  Sector[510] = '\x55';
  Sector[511] = char(0xaa);
  Layout.Report["code_bytes"] = int64_t(Content.size());
  std::string Report;
  raw_string_ostream R(Report);
  R << formatv("{0:2}\n", json::Value(std::move(Layout.Report)));
  R.flush();
  if (Error E = writeOutput(ReportPath, Report))
    return E;
  return writeOutput(Output, StringRef(Sector.data(), Sector.size()));
}
} // namespace

int main(int Argc, char **Argv) {
  if (Argc == 2 && StringRef(Argv[1]) == "--help") {
    outs()
        << "usage: llvm-ia16-boot {mbr|fat-vbr} --layout FILE [--from VOLUME] "
           "[--clang PATH] [--lld PATH] [--report FILE] SOURCE -o SECTOR\n";
    return 0;
  }
  if (Argc < 2 ||
      (StringRef(Argv[1]) != "mbr" && StringRef(Argv[1]) != "fat-vbr")) {
    errs()
        << "usage: llvm-ia16-boot {mbr|fat-vbr} --layout FILE [--from VOLUME] "
           "[--clang PATH] [--lld PATH] [--report FILE] SOURCE -o SECTOR\n";
    return 1;
  }
  StringRef Mode(Argv[1]);
  std::string LayoutPath, Source, Output, Clang, LLD, Report, From;
  for (int I = 2; I < Argc; ++I) {
    StringRef A(Argv[I]);
    if (A == "--layout" || A == "--clang" || A == "--lld" || A == "--report" ||
        A == "--from" || A == "-o") {
      if (++I == Argc) {
        errs() << "error: missing value for " << A << '\n';
        return 1;
      }
      std::string *Dest = A == "--layout"   ? &LayoutPath
                          : A == "--clang"  ? &Clang
                          : A == "--lld"    ? &LLD
                          : A == "--report" ? &Report
                          : A == "--from"   ? &From
                                            : &Output;
      if (!Dest->empty()) {
        errs() << "error: duplicate option " << A << '\n';
        return 1;
      }
      *Dest = Argv[I];
    } else if (A.starts_with("-") || !Source.empty()) {
      errs() << "error: unexpected argument " << A << '\n';
      return 1;
    } else
      Source = A.str();
  }
  if (LayoutPath.empty() || Source.empty() || Output.empty()) {
    errs() << "error: --layout, source and -o are required\n";
    return 1;
  }
  if (Mode == "mbr" && !From.empty()) {
    errs() << "error: --from is supported only for fat-vbr\n";
    return 1;
  }
  if (Report.empty())
    Report = Output + ".json";
  auto OutputPath = canonicalOutputPath(Output);
  if (!OutputPath) {
    logAllUnhandledErrors(OutputPath.takeError(), errs(), "error: ");
    return 1;
  }
  auto ReportName = canonicalOutputPath(Report);
  if (!ReportName) {
    logAllUnhandledErrors(ReportName.takeError(), errs(), "error: ");
    return 1;
  }
  if (aliases(*OutputPath, Source) || aliases(*OutputPath, LayoutPath) ||
      aliases(*ReportName, *OutputPath) || aliases(*ReportName, Source) ||
      aliases(*ReportName, LayoutPath) ||
      (!From.empty() &&
       (aliases(*OutputPath, From) || aliases(*ReportName, From)))) {
    errs() << "error: output and inputs must be distinct\n";
    return 1;
  }
  std::string Exe =
      sys::fs::getMainExecutable(Argv[0], reinterpret_cast<void *>(&sibling));
  if (Clang.empty())
    Clang = sibling(Exe, "clang");
  if (LLD.empty())
    LLD = sibling(Exe, "ld.lld");
  auto ClangPath = sys::findProgramByName(Clang);
  if (!ClangPath) {
    errs() << "error: cannot find " << Clang << ": "
           << ClangPath.getError().message() << '\n';
    return 1;
  }
  Clang = *ClangPath;
  auto LLDPath = sys::findProgramByName(LLD);
  if (!LLDPath) {
    errs() << "error: cannot find " << LLD << ": "
           << LLDPath.getError().message() << '\n';
    return 1;
  }
  LLD = *LLDPath;
  auto Buffer = MemoryBuffer::getFile(LayoutPath);
  if (!Buffer) {
    errs() << "error: " << LayoutPath << ": " << Buffer.getError().message()
           << '\n';
    return 1;
  }
  auto Parsed = json::parse((*Buffer)->getBuffer());
  if (!Parsed) {
    logAllUnhandledErrors(Parsed.takeError(), errs(), "error: ");
    return 1;
  }
  auto *Object = Parsed->getAsObject();
  if (!Object) {
    errs() << "error: layout must be an object\n";
    return 1;
  }
  SectorLayout Sector{Mode, {}, {}, 0, {}};
  if (Mode == "mbr") {
    auto Layout = parseMBRLayout(*Object);
    if (!Layout) {
      logAllUnhandledErrors(Layout.takeError(), errs(), "error: ");
      return 1;
    }
    Sector.Tail.assign(Layout->Tail.begin(), Layout->Tail.end());
    Sector.CodeLimit = 440;
    Sector.Report = std::move(Layout->Report);
  } else {
    std::optional<uint64_t> VolumeBytes;
    std::unique_ptr<MemoryBuffer> VolumeSector;
    if (!From.empty()) {
      uint64_t Size = 0;
      if (std::error_code EC = sys::fs::file_size(From, Size)) {
        errs() << "error: " << From << ": " << EC.message() << '\n';
        return 1;
      }
      if (Size < 512) {
        errs() << "error: volume image is shorter than 512 bytes\n";
        return 1;
      }
      auto Slice = MemoryBuffer::getFileSlice(From, 512, 0);
      if (!Slice) {
        errs() << "error: " << From << ": " << Slice.getError().message()
               << '\n';
        return 1;
      }
      VolumeSector = std::move(*Slice);
      VolumeBytes = Size;
    }
    ArrayRef<uint8_t> Imported;
    if (VolumeSector)
      Imported = ArrayRef<uint8_t>(
          reinterpret_cast<const uint8_t *>(VolumeSector->getBufferStart()),
          512);
    auto Layout = parseFATVBRLayout(*Object, Imported, VolumeBytes);
    if (!Layout) {
      logAllUnhandledErrors(Layout.takeError(), errs(), "error: ");
      return 1;
    }
    Sector.Prefix = std::move(Layout->Prefix);
    Sector.CodeLimit = 510;
    Sector.Report = std::move(Layout->Report);
  }
  if (Error E = buildSector(Clang, LLD, Source, Output, Report, Sector)) {
    logAllUnhandledErrors(std::move(E), errs(), "error: ");
    return 1;
  }
  return 0;
}
