// -*- C++ -*-
//===----------------------------------------------------------------------===//
//
// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// See https://llvm.org/LICENSE.txt for license information.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
//
//===----------------------------------------------------------------------===//

#ifndef _LIBCPP___THREAD_SUPPORT_DOS32_H
#define _LIBCPP___THREAD_SUPPORT_DOS32_H

#include <__config>
#ifdef _LIBCPP_CXX03_LANG
#  include <__cxx03/__chrono/convert_to_timespec.h>
#  include <__cxx03/__chrono/duration.h>
#else
#  include <__chrono/convert_to_timespec.h>
#  include <__chrono/duration.h>
#endif
#include <cerrno>
#include <ctime>
#include <dos32/thread_runtime.h>

#ifndef _LIBCPP_HAS_NO_PRAGMA_SYSTEM_HEADER
#  pragma GCC system_header
#endif

_LIBCPP_BEGIN_NAMESPACE_STD

typedef ::timespec __libcpp_timespec_t _LIBCPP_NODEBUG;

inline _LIBCPP_HIDE_FROM_ABI int __libcpp_dos32_error(int __status) {
  switch (__status) {
  case DOS32_THREAD_OK:
    return 0;
  case DOS32_THREAD_NO_MEMORY:
    return ENOMEM;
  case DOS32_THREAD_NO_SLOT:
    return EAGAIN;
  case DOS32_THREAD_DEADLOCK:
    return EDEADLK;
  case DOS32_THREAD_PERMISSION:
    return EPERM;
  case DOS32_THREAD_BUSY:
    return EBUSY;
  case DOS32_THREAD_TIMEOUT:
    return ETIMEDOUT;
  case DOS32_THREAD_NO_KEY:
    return ENOSPC;
  case DOS32_THREAD_TIME_ERROR:
    return EIO;
  default:
    return EINVAL;
  }
}

//
// Mutex
//
typedef dos32_mutex_t __libcpp_mutex_t;
#define _LIBCPP_MUTEX_INITIALIZER { 0, 0 }

typedef dos32_recursive_mutex_t __libcpp_recursive_mutex_t;

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_recursive_mutex_init(__libcpp_recursive_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_recursive_mutex_init(__mutex));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_recursive_mutex_lock(__libcpp_recursive_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_recursive_mutex_lock(__mutex));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI bool
__libcpp_recursive_mutex_trylock(__libcpp_recursive_mutex_t* __mutex) {
  return dos32_recursive_mutex_trylock(__mutex) == DOS32_THREAD_OK;
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_recursive_mutex_unlock(__libcpp_recursive_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_recursive_mutex_unlock(__mutex));
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_recursive_mutex_destroy(__libcpp_recursive_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_recursive_mutex_destroy(__mutex));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_mutex_lock(__libcpp_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_mutex_lock(__mutex));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI bool
__libcpp_mutex_trylock(__libcpp_mutex_t* __mutex) {
  return dos32_mutex_trylock(__mutex) == DOS32_THREAD_OK;
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_mutex_unlock(__libcpp_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_mutex_unlock(__mutex));
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_mutex_destroy(__libcpp_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_mutex_destroy(__mutex));
}

//
// Condition Variable
//
using __libcpp_condvar_t = dos32_condition_t;
#define _LIBCPP_CONDVAR_INITIALIZER { 0 }

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_condvar_signal(__libcpp_condvar_t* __condition) {
  return __libcpp_dos32_error(dos32_condition_signal(__condition));
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_condvar_broadcast(__libcpp_condvar_t* __condition) {
  return __libcpp_dos32_error(dos32_condition_broadcast(__condition));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_condvar_wait(__libcpp_condvar_t* __condition,
                      __libcpp_mutex_t* __mutex) {
  return __libcpp_dos32_error(dos32_condition_wait(__condition, __mutex));
}

_LIBCPP_NO_THREAD_SAFETY_ANALYSIS inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_condvar_timedwait(__libcpp_condvar_t* __condition,
                           __libcpp_mutex_t* __mutex,
                           __libcpp_timespec_t* __deadline) {
  if (__deadline->tv_sec < 0 || __deadline->tv_nsec < 0)
    return EINVAL;
  uint64_t __seconds = static_cast<uint64_t>(__deadline->tv_sec);
  uint64_t __nanoseconds = static_cast<uint64_t>(__deadline->tv_nsec);
  uint64_t __absolute_time =
      __seconds > (UINT64_MAX - __nanoseconds) / 1000000000ULL
          ? UINT64_MAX
          : __seconds * 1000000000ULL + __nanoseconds;
  return __libcpp_dos32_error(
      dos32_condition_timedwait(__condition, __mutex, __absolute_time));
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_condvar_destroy(__libcpp_condvar_t* __condition) {
  return __libcpp_dos32_error(dos32_condition_destroy(__condition));
}

//
// Execute once
//
typedef dos32_once_t __libcpp_exec_once_flag;
#define _LIBCPP_EXEC_ONCE_INITIALIZER { 0 }

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_execute_once(__libcpp_exec_once_flag* __flag,
                      void (*__init_routine)()) {
  static dos32_mutex_t __mutex = _LIBCPP_MUTEX_INITIALIZER;
  static dos32_condition_t __condition = _LIBCPP_CONDVAR_INITIALIZER;
  int __error = dos32_mutex_lock(&__mutex);
  if (__error != DOS32_THREAD_OK)
    return __libcpp_dos32_error(__error);
  while (__flag->state == 1) {
    __error = dos32_condition_wait(&__condition, &__mutex);
    if (__error != DOS32_THREAD_OK) {
      dos32_mutex_unlock(&__mutex);
      return __libcpp_dos32_error(__error);
    }
  }
  if (__flag->state == 2) {
    dos32_mutex_unlock(&__mutex);
    return 0;
  }
  __flag->state = 1;
  dos32_mutex_unlock(&__mutex);

#if defined(_LIBCPP_HAS_EXCEPTIONS)
#  if _LIBCPP_HAS_EXCEPTIONS
#    define _LIBCPP_DOS32_HAS_EXCEPTIONS 1
#  endif
#elif !defined(_LIBCPP_HAS_NO_EXCEPTIONS)
#  define _LIBCPP_DOS32_HAS_EXCEPTIONS 1
#endif

#if defined(_LIBCPP_DOS32_HAS_EXCEPTIONS)
  try {
    __init_routine();
  } catch (...) {
    dos32_mutex_lock(&__mutex);
    __flag->state = 0;
    dos32_condition_broadcast(&__condition);
    dos32_mutex_unlock(&__mutex);
    throw;
  }
#else
  __init_routine();
#endif

#undef _LIBCPP_DOS32_HAS_EXCEPTIONS

  __error = dos32_mutex_lock(&__mutex);
  if (__error != DOS32_THREAD_OK)
    return __libcpp_dos32_error(__error);
  __flag->state = 2;
  dos32_condition_broadcast(&__condition);
  dos32_mutex_unlock(&__mutex);
  return 0;
}

//
// Thread id and thread
//
typedef dos32_thread_t __libcpp_thread_id;

inline _LIBCPP_HIDE_FROM_ABI bool
__libcpp_thread_id_equal(__libcpp_thread_id __lhs,
                         __libcpp_thread_id __rhs) {
  return __lhs == __rhs;
}

inline _LIBCPP_HIDE_FROM_ABI bool
__libcpp_thread_id_less(__libcpp_thread_id __lhs,
                        __libcpp_thread_id __rhs) {
  return __lhs < __rhs;
}

typedef dos32_thread_t __libcpp_thread_t;
#define _LIBCPP_NULL_THREAD 0U

inline _LIBCPP_HIDE_FROM_ABI bool
__libcpp_thread_isnull(const __libcpp_thread_t* __native_thread) {
  return *__native_thread == _LIBCPP_NULL_THREAD;
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_thread_create(__libcpp_thread_t* __native_thread,
                       void* (*__function)(void*), void* __argument) {
  return __libcpp_dos32_error(
      dos32_thread_create(__native_thread, __function, __argument, 0));
}

inline _LIBCPP_HIDE_FROM_ABI __libcpp_thread_id
__libcpp_thread_get_current_id() {
  return dos32_thread_self();
}

inline _LIBCPP_HIDE_FROM_ABI __libcpp_thread_id
__libcpp_thread_get_id(const __libcpp_thread_t* __native_thread) {
  return *__native_thread;
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_thread_join(__libcpp_thread_t* __native_thread) {
  int __error = dos32_thread_join(*__native_thread, nullptr);
  if (__error == DOS32_THREAD_OK)
    *__native_thread = _LIBCPP_NULL_THREAD;
  return __libcpp_dos32_error(__error);
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_thread_detach(__libcpp_thread_t* __native_thread) {
  int __error = dos32_thread_detach(*__native_thread);
  if (__error == DOS32_THREAD_OK)
    *__native_thread = _LIBCPP_NULL_THREAD;
  return __libcpp_dos32_error(__error);
}

inline _LIBCPP_HIDE_FROM_ABI void __libcpp_thread_yield() {
  dos32_thread_yield();
}

inline _LIBCPP_HIDE_FROM_ABI void
__libcpp_thread_sleep_for(const chrono::nanoseconds& __duration) {
  if (__duration.count() > 0)
    dos32_thread_sleep_for(static_cast<uint64_t>(__duration.count()));
}

//
// Thread local storage
//
#define _LIBCPP_TLS_DESTRUCTOR_CC /* nothing */
typedef dos32_tls_key_t __libcpp_tls_key;

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_tls_create(__libcpp_tls_key* __key,
                    void (*__at_exit)(void*)) {
  return __libcpp_dos32_error(
      dos32_tls_create(__key, __at_exit));
}

inline _LIBCPP_HIDE_FROM_ABI void* __libcpp_tls_get(__libcpp_tls_key __key) {
  return dos32_tls_get(__key);
}

inline _LIBCPP_HIDE_FROM_ABI int
__libcpp_tls_set(__libcpp_tls_key __key, void* __value) {
  return __libcpp_dos32_error(dos32_tls_set(__key, __value));
}

_LIBCPP_END_NAMESPACE_STD

#endif // _LIBCPP___THREAD_SUPPORT_DOS32_H
