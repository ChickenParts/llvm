//===- llvm/Support/DOS/Path.inc - DOS Path Implementation ------*- C++ -*-===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#include <cerrno>
#include <cstdint>
#include <cstdlib>
#include <cstring>
#include <fcntl.h>
#include <new>
#include <stdio.h>
#include <sys/stat.h>
#include <unistd.h>

extern "C" int __llvm_libc_dos_chdir(const char *path);
extern "C" int __llvm_libc_dos_find_first_ex(const char *pattern, void *state,
                                             size_t state_size, char *name,
                                             size_t name_size,
                                             unsigned *attributes,
                                             uint32_t *size, uint16_t *date,
                                             uint16_t *time);
extern "C" int __llvm_libc_dos_find_next_ex(void *state, size_t state_size,
                                            char *name, size_t name_size,
                                            unsigned *attributes,
                                            uint32_t *size, uint16_t *date,
                                            uint16_t *time);
extern "C" int __llvm_libc_dos_find_close_ex(void *state, size_t state_size);
extern "C" int __llvm_libc_dos_mkdir(const char *path);
extern "C" int __llvm_libc_dos_rename(const char *from, const char *to);
extern "C" uint64_t __llvm_libc_dos_path_identity(const char *path);
extern "C" uint64_t __llvm_libc_dos_get_path_identity(int fd);
extern "C" int __llvm_libc_dos_set_readonly(const char *path, int read_only);
extern "C" int __llvm_libc_dos_true_name(const char *path, char *result,
                                         size_t result_size);

using namespace llvm;

namespace llvm {
namespace sys {
namespace fs {

const file_t kInvalidFile = -1;

TimePoint<> basic_file_status::getLastAccessedTime() const {
  return toTimePoint(fs_st_atime, fs_st_atime_nsec);
}

TimePoint<> basic_file_status::getLastModificationTime() const {
  return toTimePoint(fs_st_mtime, fs_st_mtime_nsec);
}

UniqueID file_status::getUniqueID() const {
  // FAT has no stable inode number. Path-based status uses a normalized path
  // hash, and descriptor status reuses the hash recorded when it was opened.
  return UniqueID(fs_st_dev, fs_st_path_hash);
}

uint32_t file_status::getLinkCount() const { return fs_st_nlinks; }

ErrorOr<space_info> disk_space(const Twine &) {
  return make_error_code(errc::function_not_supported);
}

std::error_code current_path(SmallVectorImpl<char> &Result) {
  Result.clear();
  Result.resize_for_overwrite(128);
  for (;;) {
    if (::getcwd(Result.data(), Result.size())) {
      Result.truncate(std::strlen(Result.data()));
      path::native(Result);
      return {};
    }
    if (errno != ERANGE || Result.size() >= 4096) {
      Result.clear();
      return errnoAsErrorCode();
    }
    Result.resize_for_overwrite(Result.size() * 2);
  }
}

std::error_code set_current_path(const Twine &Path) {
  SmallString<128> Storage;
  Path.toVector(Storage);
  path::native(Storage);
  if (__llvm_libc_dos_chdir(Storage.c_str()) < 0)
    return errnoAsErrorCode();
  return {};
}

std::error_code create_directory(const Twine &Path, bool IgnoreExisting,
                                 perms) {
  SmallString<128> Storage;
  Path.toVector(Storage);
  path::native(Storage);
  if (__llvm_libc_dos_mkdir(Storage.c_str()) == 0)
    return {};

  std::error_code EC = errnoAsErrorCode();
  if (IgnoreExisting) {
    file_status Existing;
    if (!status(Storage, Existing) && is_directory(Existing))
      return {};
  }
  return EC;
}

std::error_code create_symlink(const Twine &, const Twine &) {
  return make_error_code(errc::function_not_supported);
}

std::error_code create_link(const Twine &, const Twine &) {
  return make_error_code(errc::function_not_supported);
}

std::error_code create_hard_link(const Twine &, const Twine &) {
  return make_error_code(errc::function_not_supported);
}

static std::error_code normalizedAbsolutePath(StringRef Input,
                                              SmallString<256> &Result) {
  SmallString<256> InputStorage(Input);
  char Canonical[260];
  if (__llvm_libc_dos_true_name(InputStorage.c_str(), Canonical,
                                sizeof(Canonical)) < 0)
    return errnoAsErrorCode();
  Result.assign(Canonical, Canonical + std::strlen(Canonical));
  path::native(Result);
  return {};
}

static file_type typeForMode(mode_t Mode) {
  if (S_ISDIR(Mode))
    return file_type::directory_file;
  if (S_ISREG(Mode))
    return file_type::regular_file;
  if (S_ISCHR(Mode))
    return file_type::character_file;
  return file_type::type_unknown;
}

static std::error_code fillStatus(int StatResult, const struct stat &Status,
                                  uint64_t PathHash, file_status &Result) {
  if (StatResult != 0) {
    std::error_code EC = errnoAsErrorCode();
    Result = file_status(EC == errc::no_such_file_or_directory
                             ? file_type::file_not_found
                             : file_type::status_error);
    return EC;
  }

  perms Permissions = static_cast<perms>(Status.st_mode) & all_perms;
  Result = file_status(typeForMode(Status.st_mode), Permissions, Status.st_dev,
                       Status.st_nlink, Status.st_ino, Status.st_atime, 0,
                       Status.st_mtime, 0, Status.st_uid, Status.st_gid,
                       Status.st_size, PathHash);
  return {};
}

std::error_code status(const Twine &Path, file_status &Result, bool Follow) {
  sandbox::violationIfEnabled();
  SmallString<128> Storage;
  StringRef P = Path.toNullTerminatedStringRef(Storage);
  struct stat StatusBuffer;
  const int StatResult = (Follow ? ::stat : ::lstat)(P.begin(), &StatusBuffer);
  const uint64_t PathHash =
      StatResult == 0 ? __llvm_libc_dos_path_identity(P.begin()) : 0;
  return fillStatus(StatResult, StatusBuffer, PathHash, Result);
}

std::error_code status(int FD, file_status &Result) {
  sandbox::violationIfEnabled();
  struct stat StatusBuffer;
  const int StatResult = ::fstat(FD, &StatusBuffer);
  const uint64_t PathHash =
      StatResult == 0 ? __llvm_libc_dos_get_path_identity(FD) : 0;
  return fillStatus(StatResult, StatusBuffer, PathHash, Result);
}

unsigned getUmask() { return 0; }

std::error_code setPermissions(const Twine &Path, perms Permissions) {
  SmallString<128> Storage;
  StringRef P = Path.toNullTerminatedStringRef(Storage);
  if (__llvm_libc_dos_set_readonly(P.begin(), !(Permissions & all_write)) < 0)
    return errnoAsErrorCode();
  return {};
}

std::error_code setPermissions(int, perms) {
  return make_error_code(errc::function_not_supported);
}

std::error_code setLastAccessAndModificationTime(int, TimePoint<>,
                                                 TimePoint<>) {
  return make_error_code(errc::function_not_supported);
}

std::error_code remove(const Twine &Path, bool IgnoreNonExisting) {
  SmallString<128> Storage;
  StringRef P = Path.toNullTerminatedStringRef(Storage);
  struct stat StatusBuffer;
  if (::lstat(P.begin(), &StatusBuffer) != 0) {
    std::error_code EC = errnoAsErrorCode();
    if (IgnoreNonExisting && EC == errc::no_such_file_or_directory)
      return {};
    return EC;
  }
  if (!S_ISREG(StatusBuffer.st_mode) && !S_ISDIR(StatusBuffer.st_mode))
    return make_error_code(errc::operation_not_permitted);
  if (::remove(P.begin()) != 0) {
    std::error_code EC = errnoAsErrorCode();
    if (IgnoreNonExisting && EC == errc::no_such_file_or_directory)
      return {};
    return EC;
  }
  return {};
}

std::error_code rename(const Twine &From, const Twine &To) {
  bool Same = false;
  std::error_code FromEC = equivalent(From, To, Same);
  if (!FromEC && Same)
    return {};

  file_status ToStatus;
  if (!status(To, ToStatus))
    return make_error_code(errc::file_exists);

  SmallString<128> FromStorage;
  SmallString<128> ToStorage;
  From.toVector(FromStorage);
  To.toVector(ToStorage);
  path::native(FromStorage);
  path::native(ToStorage);
  if (__llvm_libc_dos_rename(FromStorage.c_str(), ToStorage.c_str()) < 0)
    return errnoAsErrorCode();
  return {};
}

std::error_code resize_file(int, uint64_t) {
  return make_error_code(errc::function_not_supported);
}

std::error_code resize_file_sparse(int FD, uint64_t Size) {
  return resize_file(FD, Size);
}

std::error_code access(const Twine &Path, AccessMode Mode) {
  file_status StatusBuffer;
  if (std::error_code EC = status(Path, StatusBuffer))
    return EC;
  if (Mode == AccessMode::Exist)
    return {};
  if (Mode == AccessMode::Write) {
    if ((StatusBuffer.permissions() & all_write) == 0)
      return make_error_code(errc::permission_denied);
    return {};
  }
  if (!is_regular_file(StatusBuffer))
    return make_error_code(errc::permission_denied);
  SmallString<128> PathStorage;
  Path.toVector(PathStorage);
  StringRef Name = path::filename(PathStorage);
  if (Name.ends_with_insensitive(".EXE") || Name.ends_with_insensitive(".COM"))
    return {};
  return make_error_code(errc::permission_denied);
}

bool can_execute(const Twine &Path) {
  return !access(Path, AccessMode::Execute);
}

bool equivalent(file_status A, file_status B) {
  assert(status_known(A) && status_known(B));
  return A.getUniqueID() == B.getUniqueID();
}

std::error_code equivalent(const Twine &A, const Twine &B, bool &Result) {
  sandbox::violationIfEnabled();
  file_status StatusA, StatusB;
  if (std::error_code EC = status(A, StatusA))
    return EC;
  if (std::error_code EC = status(B, StatusB))
    return EC;
  Result = equivalent(StatusA, StatusB);
  return {};
}

std::error_code is_local(const Twine &, bool &Result) {
  Result = true;
  return {};
}

std::error_code is_local(int, bool &Result) {
  Result = true;
  return {};
}

std::error_code mapped_file_region::init(file_t, uint64_t, mapmode,
                                         const char *) {
  assert(Size != 0);
  return make_error_code(errc::function_not_supported);
}

mapped_file_region::mapped_file_region(file_t FD, mapmode MapMode,
                                       size_t Length, uint64_t Offset,
                                       std::error_code &EC, const char *Name)
    : Size(Length), Mode(MapMode) {
  sandbox::violationIfEnabled();
  EC = init(FD, Offset, MapMode, Name);
  if (EC)
    copyFrom(mapped_file_region());
}

void mapped_file_region::unmapImpl() { Mapping = nullptr; }

std::error_code mapped_file_region::sync() const {
  return make_error_code(errc::function_not_supported);
}

void mapped_file_region::dontNeedImpl() {}
void mapped_file_region::willNeedImpl() {}
void mapped_file_region::randomAccessImpl() {}

int mapped_file_region::alignment() { return Process::getPageSizeEstimate(); }

namespace {
// Keep these sizes in sync with the private DOS Support ABI in libc io.h.
constexpr size_t DOS_DIRECTORY_STATE_SIZE = 64;
constexpr size_t DOS_DIRECTORY_NAME_SIZE = 260;

struct DOSDirectoryState {
  alignas(8) uint8_t State[DOS_DIRECTORY_STATE_SIZE];
};
static_assert(sizeof(DOSDirectoryState) == DOS_DIRECTORY_STATE_SIZE);

static file_type directoryEntryType(unsigned Attributes) {
  return Attributes & 0x10 ? file_type::directory_file
                           : file_type::regular_file;
}

static bool isDotEntry(StringRef Name) { return Name == "." || Name == ".."; }

static bool hasTerminatedName(const char *Name) {
  return Name[0] != '\0' &&
         std::memchr(Name, '\0', DOS_DIRECTORY_NAME_SIZE) != nullptr;
}

static std::error_code installDirectoryEntry(detail::DirIterState &It,
                                             const char *Name,
                                             unsigned Attributes) {
  It.CurrentEntry.replace_filename(Name, directoryEntryType(Attributes));
  return {};
}
} // namespace

std::error_code detail::directory_iterator_construct(DirIterState &It,
                                                     StringRef Directory,
                                                     bool FollowSymlinks) {
  sandbox::violationIfEnabled();
  SmallString<128> Pattern(Directory);
  path::append(Pattern, "*.*");
  path::native(Pattern);

  auto *State = new (std::nothrow) DOSDirectoryState{};
  if (!State)
    return make_error_code(errc::not_enough_memory);
  char Name[DOS_DIRECTORY_NAME_SIZE] = {};
  unsigned Attributes = 0;
  const int Result = __llvm_libc_dos_find_first_ex(
      Pattern.c_str(), State->State, sizeof(State->State), Name, sizeof(Name),
      &Attributes, nullptr, nullptr, nullptr);
  if (Result < 0) {
    const std::error_code EC = errnoAsErrorCode();
    __llvm_libc_dos_find_close_ex(State->State, sizeof(State->State));
    delete State;
    return EC;
  }
  if (Result > 0) {
    if (__llvm_libc_dos_find_close_ex(State->State, sizeof(State->State)) < 0) {
      const std::error_code EC = errnoAsErrorCode();
      delete State;
      return EC;
    }
    delete State;
    It.IterationHandle = 0;
    It.CurrentEntry = directory_entry();
    return {};
  }
  if (!hasTerminatedName(Name)) {
    __llvm_libc_dos_find_close_ex(State->State, sizeof(State->State));
    delete State;
    return make_error_code(errc::filename_too_long);
  }

  It.IterationHandle = reinterpret_cast<intptr_t>(State);
  SmallString<128> Base(Directory);
  path::append(Base, ".");
  It.CurrentEntry = directory_entry(Base, FollowSymlinks);
  if (!isDotEntry(Name))
    return installDirectoryEntry(It, Name, Attributes);
  return directory_iterator_increment(It);
}

std::error_code detail::directory_iterator_destruct(DirIterState &It) {
  std::error_code EC;
  if (It.IterationHandle) {
    auto *State = reinterpret_cast<DOSDirectoryState *>(It.IterationHandle);
    if (__llvm_libc_dos_find_close_ex(State->State, sizeof(State->State)) < 0)
      EC = errnoAsErrorCode();
    delete State;
  }
  It.IterationHandle = 0;
  It.CurrentEntry = directory_entry();
  return EC;
}

std::error_code detail::directory_iterator_increment(DirIterState &It) {
  sandbox::violationIfEnabled();
  auto *State = reinterpret_cast<DOSDirectoryState *>(It.IterationHandle);
  if (!State)
    return {};

  char Name[DOS_DIRECTORY_NAME_SIZE] = {};
  unsigned Attributes = 0;
  for (;;) {
    const int Result = __llvm_libc_dos_find_next_ex(
        State->State, sizeof(State->State), Name, sizeof(Name), &Attributes,
        nullptr, nullptr, nullptr);
    if (Result > 0)
      return directory_iterator_destruct(It);
    if (Result < 0) {
      const std::error_code EC = errnoAsErrorCode();
      directory_iterator_destruct(It);
      return EC;
    }
    if (!hasTerminatedName(Name)) {
      directory_iterator_destruct(It);
      return make_error_code(errc::filename_too_long);
    }
    if (!isDotEntry(Name))
      return installDirectoryEntry(It, Name, Attributes);
  }
}

ErrorOr<basic_file_status> directory_entry::status() const {
  file_status StatusBuffer;
  if (std::error_code EC = fs::status(Path, StatusBuffer, FollowSymlinks))
    return EC;
  return StatusBuffer;
}

std::error_code openFile(const Twine &Name, int &ResultFD,
                         CreationDisposition Disp, FileAccess Access,
                         OpenFlags Flags, unsigned) {
  sandbox::violationIfEnabled();
  ResultFD = -1;
  int NativeFlags = 0;
  if (Access == FA_Read)
    NativeFlags |= O_RDONLY;
  else if (Access == FA_Write)
    NativeFlags |= O_WRONLY;
  else if (Access == (FA_Read | FA_Write))
    NativeFlags |= O_RDWR;
  else
    return make_error_code(errc::invalid_argument);

  switch (Disp) {
  case CD_CreateAlways:
    NativeFlags |= O_CREAT | O_TRUNC;
    break;
  case CD_CreateNew:
    NativeFlags |= O_CREAT | O_EXCL;
    break;
  case CD_OpenExisting:
    break;
  case CD_OpenAlways:
    NativeFlags |= O_CREAT;
    break;
  }

  SmallString<128> Storage;
  Name.toVector(Storage);
  path::native(Storage);
  ResultFD = ::open(Storage.c_str(), NativeFlags, 0666);
  if (ResultFD < 0)
    return errnoAsErrorCode();
  if ((Flags & OF_Append) && ::lseek(ResultFD, 0, SEEK_END) < 0) {
    const std::error_code EC = errnoAsErrorCode();
    ::close(ResultFD);
    ResultFD = -1;
    return EC;
  }
  return {};
}

Expected<file_t> openNativeFile(const Twine &Name, CreationDisposition Disp,
                                FileAccess Access, OpenFlags Flags,
                                unsigned Mode) {
  int FD = -1;
  if (std::error_code EC = openFile(Name, FD, Disp, Access, Flags, Mode))
    return errorCodeToError(EC);
  return FD;
}

std::error_code openFileForRead(const Twine &Name, int &ResultFD,
                                OpenFlags Flags,
                                SmallVectorImpl<char> *RealPath) {
  std::error_code EC =
      openFile(Name, ResultFD, CD_OpenExisting, FA_Read, Flags, 0666);
  if (EC || !RealPath)
    return EC;
  RealPath->clear();
  SmallString<256> Resolved;
  if (!real_path(Name, Resolved))
    RealPath->append(Resolved.begin(), Resolved.end());
  return {};
}

Expected<file_t> openNativeFileForRead(const Twine &Name, OpenFlags Flags,
                                       SmallVectorImpl<char> *RealPath) {
  int FD = -1;
  if (std::error_code EC = openFileForRead(Name, FD, Flags, RealPath))
    return errorCodeToError(EC);
  return FD;
}

file_t getStdinHandle() { return 0; }
file_t getStdoutHandle() { return 1; }
file_t getStderrHandle() { return 2; }

Expected<size_t> readNativeFile(file_t FD, MutableArrayRef<char> Buffer) {
  sandbox::violationIfEnabled();
  size_t Size = std::min<size_t>(Buffer.size(), INT32_MAX);
  ssize_t NumRead = ::read(FD, Buffer.data(), Size);
  if (NumRead < 0)
    return errorCodeToError(errnoAsErrorCode());
  return NumRead;
}

Expected<size_t> readNativeFileSlice(file_t FD, MutableArrayRef<char> Buffer,
                                     uint64_t Offset) {
  sandbox::violationIfEnabled();
  if (Offset > INT32_MAX)
    return errorCodeToError(make_error_code(errc::file_too_large));
  if (::lseek(FD, static_cast<off_t>(Offset), SEEK_SET) < 0)
    return errorCodeToError(errnoAsErrorCode());
  return readNativeFile(FD, Buffer);
}

std::error_code tryLockFile(int, std::chrono::milliseconds, LockKind) {
  return make_error_code(errc::function_not_supported);
}

std::error_code lockFile(int, LockKind) {
  return make_error_code(errc::function_not_supported);
}

std::error_code unlockFile(int) {
  return make_error_code(errc::function_not_supported);
}

std::error_code closeFile(file_t &File) {
  file_t ToClose = File;
  File = kInvalidFile;
  return ::close(ToClose) == 0 ? std::error_code() : errnoAsErrorCode();
}

std::error_code remove_directories(const Twine &Path, bool IgnoreErrors) {
  std::error_code EC;
  directory_iterator It(Path, EC, false), End;
  if (EC) {
    if (IgnoreErrors)
      return {};
    return EC;
  }
  while (It != End) {
    directory_entry Entry = *It;
    ErrorOr<basic_file_status> EntryStatus = Entry.status();
    if (!EntryStatus) {
      if (!IgnoreErrors)
        return EntryStatus.getError();
    } else if (is_directory(*EntryStatus)) {
      EC = remove_directories(Entry.path(), IgnoreErrors);
      if (EC && !IgnoreErrors)
        return EC;
    } else {
      EC = remove(Entry.path(), IgnoreErrors);
      if (EC && !IgnoreErrors)
        return EC;
    }
    It.increment(EC);
    if (EC && !IgnoreErrors)
      return EC;
  }
  return remove(Path, IgnoreErrors);
}

std::error_code real_path(const Twine &Path, SmallVectorImpl<char> &Dest,
                          bool) {
  sandbox::violationIfEnabled();
  Dest.clear();
  SmallString<128> Storage;
  StringRef P = Path.toNullTerminatedStringRef(Storage);
  struct stat StatusBuffer;
  if (::stat(P.begin(), &StatusBuffer) != 0)
    return errnoAsErrorCode();
  SmallString<256> Normalized;
  if (std::error_code EC = normalizedAbsolutePath(P, Normalized))
    return EC;
  Dest.append(Normalized.begin(), Normalized.end());
  return {};
}

std::error_code readlink(const Twine &, SmallVectorImpl<char> &Dest) {
  Dest.clear();
  return make_error_code(errc::function_not_supported);
}

void expand_tilde(const Twine &Path, SmallVectorImpl<char> &Dest) {
  Dest.clear();
  Path.toVector(Dest);
}

std::string getMainExecutable(const char *Argv0, void *) {
  if (!Argv0 || !*Argv0)
    return {};
  SmallString<256> Resolved;
  if (!real_path(Argv0, Resolved))
    return std::string(Resolved.begin(), Resolved.end());
  SmallString<256> Normalized;
  if (!normalizedAbsolutePath(Argv0, Normalized))
    return std::string(Normalized.begin(), Normalized.end());
  return Argv0;
}

} // namespace fs

namespace path {

bool home_directory(SmallVectorImpl<char> &Result) {
  Result.clear();
  return false;
}

bool user_config_directory(SmallVectorImpl<char> &Result) {
  Result.clear();
  return false;
}

bool cache_directory(SmallVectorImpl<char> &Result) {
  Result.clear();
  return false;
}

void system_temp_directory(bool, SmallVectorImpl<char> &Result) {
  Result.clear();
  for (const char *Name : {"TMP", "TEMP"}) {
    if (const char *Value = std::getenv(Name)) {
      fs::file_status StatusBuffer;
      if (!fs::status(Value, StatusBuffer) && fs::is_directory(StatusBuffer)) {
        SmallString<256> Absolute;
        if (!fs::normalizedAbsolutePath(Value, Absolute)) {
          Result.append(Absolute.begin(), Absolute.end());
          if (!Result.empty() && !is_separator(Result.back()))
            Result.push_back('\\');
          return;
        }
      }
    }
  }
  if (std::error_code EC = fs::current_path(Result)) {
    consumeError(errorCodeToError(EC));
    Result.push_back('C');
    Result.push_back(':');
    Result.push_back('\\');
  }
  if (!Result.empty() && !is_separator(Result.back()))
    Result.push_back('\\');
}

} // namespace path
} // namespace sys
} // namespace llvm
