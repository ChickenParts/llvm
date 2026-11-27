// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception

#include <dos32/thread_runtime.h>

#include <stddef.h>
#include <stdint.h>
#include <stdlib.h>
#include <string.h>

namespace {

typedef unsigned int CompilerWord __attribute__((mode(word)));

struct EmutlsControl {
  CompilerWord Size;
  CompilerWord Alignment;
  union {
    uintptr_t Index;
    void *Address;
  } Object;
  void *Value;
};

typedef void (*ThreadDestructor)(void *);

struct DestructorRecord {
  ThreadDestructor Function;
  void *Object;
  DestructorRecord *Next;
};

struct ThreadStorage {
  size_t ObjectCount;
  void **Objects;
  DestructorRecord *Destructors;
};

static_assert(sizeof(CompilerWord) == sizeof(void *),
              "emutls control words must match the target pointer size");
static_assert(sizeof(uintptr_t) == sizeof(void *),
              "DOS32 emutls requires 32-bit pointers");

dos32_tls_key_t StorageKey;
bool StorageKeyCreated;
uintptr_t NextObjectIndex;

void destroy_thread_storage(void *Value);

void ensure_storage_key() {
  if (StorageKeyCreated)
    return;
  if (dos32_tls_create(&StorageKey, destroy_thread_storage) != DOS32_THREAD_OK)
    abort();
  StorageKeyCreated = true;
}

ThreadStorage *get_thread_storage() {
  ensure_storage_key();
  ThreadStorage *Storage =
      static_cast<ThreadStorage *>(dos32_tls_get(StorageKey));
  if (Storage)
    return Storage;

  Storage = static_cast<ThreadStorage *>(malloc(sizeof(ThreadStorage)));
  if (!Storage)
    abort();
  Storage->ObjectCount = 0;
  Storage->Objects = nullptr;
  Storage->Destructors = nullptr;
  if (dos32_tls_set(StorageKey, Storage) != DOS32_THREAD_OK) {
    free(Storage);
    abort();
  }
  return Storage;
}

uintptr_t get_object_index(EmutlsControl *Control) {
  // DOS32 tasks are cooperatively scheduled. No task switch occurs inside
  // this load/assign sequence, so the shared emutls control index is stable.
  uintptr_t Index = Control->Object.Index;
  if (Index)
    return Index;
  if (NextObjectIndex == static_cast<uintptr_t>(-1))
    abort();
  Index = ++NextObjectIndex;
  Control->Object.Index = Index;
  return Index;
}

void ensure_object_capacity(ThreadStorage *Storage, uintptr_t Index) {
  if (Index <= Storage->ObjectCount)
    return;

  size_t NewCount = Storage->ObjectCount ? Storage->ObjectCount : 16;
  while (NewCount < Index) {
    if (NewCount > static_cast<size_t>(-1) / 2)
      abort();
    NewCount *= 2;
  }
  if (NewCount > static_cast<size_t>(-1) / sizeof(void *))
    abort();

  void **NewObjects = static_cast<void **>(
      realloc(Storage->Objects, NewCount * sizeof(void *)));
  if (!NewObjects)
    abort();
  memset(NewObjects + Storage->ObjectCount, 0,
         (NewCount - Storage->ObjectCount) * sizeof(void *));
  Storage->Objects = NewObjects;
  Storage->ObjectCount = NewCount;
}

void *allocate_object(const EmutlsControl *Control) {
  size_t Size = Control->Size;
  size_t Alignment = Control->Alignment;
  if (Alignment < sizeof(void *))
    Alignment = sizeof(void *);
  if ((Alignment & (Alignment - 1)) != 0)
    abort();

  size_t Extra = Alignment - 1;
  if (Extra > static_cast<size_t>(-1) - sizeof(void *))
    abort();
  Extra += sizeof(void *);
  if (Size > static_cast<size_t>(-1) - Extra)
    abort();

  char *Raw = static_cast<char *>(malloc(Extra + Size));
  if (!Raw)
    abort();
  uintptr_t Base = (reinterpret_cast<uintptr_t>(Raw) + Extra) &
                   ~static_cast<uintptr_t>(Alignment - 1);
  void *Object = reinterpret_cast<void *>(Base);
  static_cast<void **>(Object)[-1] = Raw;
  if (Control->Value)
    memcpy(Object, Control->Value, Size);
  else
    memset(Object, 0, Size);
  return Object;
}

void free_object(void *Object) {
  free(static_cast<void **>(Object)[-1]);
}

void destroy_thread_storage(void *Value) {
  if (!Value)
    return;

  ThreadStorage *Storage = static_cast<ThreadStorage *>(Value);
  // The thread runtime clears the key before invoking its destructor. Restore
  // it so TLS accesses made by C++ destructors keep using this thread's objects.
  if (dos32_tls_set(StorageKey, Storage) != DOS32_THREAD_OK)
    abort();

  while (Storage->Destructors) {
    DestructorRecord *Record = Storage->Destructors;
    Storage->Destructors = Record->Next;
    Record->Function(Record->Object);
    free(Record);
  }

  for (size_t Index = 0; Index != Storage->ObjectCount; ++Index)
    if (Storage->Objects[Index])
      free_object(Storage->Objects[Index]);
  free(Storage->Objects);

  // Clearing the key prevents another destructor iteration from seeing freed
  // storage; C++ destructors above still saw it through dos32_tls_get.
  if (dos32_tls_set(StorageKey, nullptr) != DOS32_THREAD_OK)
    abort();
  free(Storage);
}

} // namespace

extern "C" void *__emutls_get_address(void *OpaqueControl) {
  EmutlsControl *Control = static_cast<EmutlsControl *>(OpaqueControl);
  ThreadStorage *Storage = get_thread_storage();
  uintptr_t Index = get_object_index(Control);
  ensure_object_capacity(Storage, Index);

  void *&Object = Storage->Objects[Index - 1];
  if (!Object)
    Object = allocate_object(Control);
  return Object;
}

extern "C" int __cxa_thread_atexit(ThreadDestructor Function, void *Object,
                                    void *Dso) noexcept {
  (void)Dso;
  if (!Function)
    return -1;

  ThreadStorage *Storage = get_thread_storage();
  DestructorRecord *Record =
      static_cast<DestructorRecord *>(malloc(sizeof(DestructorRecord)));
  if (!Record)
    return -1;
  Record->Function = Function;
  Record->Object = Object;
  Record->Next = Storage->Destructors;
  Storage->Destructors = Record;
  return 0;
}

extern "C" int __cxa_thread_atexit_impl(ThreadDestructor Function,
                                         void *Object, void *Dso) noexcept {
  return __cxa_thread_atexit(Function, Object, Dso);
}
