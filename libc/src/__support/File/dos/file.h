// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#ifndef LLVM_LIBC_SRC___SUPPORT_FILE_DOS_FILE_H
#define LLVM_LIBC_SRC___SUPPORT_FILE_DOS_FILE_H

#include "hdr/types/off_t.h"
#include "src/__support/File/file.h"
#include "src/__support/File/file_mode.h"
#include "src/__support/macros/config.h"

namespace LIBC_NAMESPACE_DECL {

FileIOResult dos_file_write(File *, const void *, size_t);
FileIOResult dos_file_read(File *, void *, size_t);
ErrorOr<off_t> dos_file_seek(File *, off_t, int);
int dos_file_close(File *);
ErrorOr<File *> create_file_from_fd(int, const char *);

class DOSFile : public File {
  int fd;
  bool owns_fd;
  bool standard_stream;
  bool append;
  bool dynamic_file;

public:
  constexpr DOSFile(int descriptor, uint8_t *buffer, size_t buffer_size,
                    int buffer_mode, bool owns_buffer, FileMode mode,
                    bool owns_descriptor, bool is_standard_stream,
                    bool is_append)
      : File(&dos_file_write, &dos_file_read, &dos_file_seek, &dos_file_close,
             buffer, buffer_size, buffer_mode, owns_buffer, mode),
        fd(descriptor), owns_fd(owns_descriptor),
        standard_stream(is_standard_stream), append(is_append),
        dynamic_file(owns_descriptor) {}

  int get_fd() const { return fd; }
  bool owns_descriptor() const { return owns_fd; }
  bool is_standard_stream() const { return standard_stream; }
  bool is_append() const { return append; }
  bool is_dynamic_file() const { return dynamic_file; }
  int reopen_unlocked(const char *, const char *);
};

} // namespace LIBC_NAMESPACE_DECL

#endif // LLVM_LIBC_SRC___SUPPORT_FILE_DOS_FILE_H
