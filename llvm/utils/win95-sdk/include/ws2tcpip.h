// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
#ifndef __WIN95_SDK_WS2TCPIP_H
#define __WIN95_SDK_WS2TCPIP_H
#include <stddef.h>
#include <winsock2.h>
#define NI_MAXHOST 1025
#define NI_MAXSERV 32
struct in6_addr {
  union {
    UCHAR Byte[16];
    USHORT Word[8];
  } u;
};
#define s6_addr u.Byte
struct sockaddr_in6 {
  SHORT sin6_family;
  USHORT sin6_port;
  ULONG sin6_flowinfo;
  struct in6_addr sin6_addr;
  ULONG sin6_scope_id;
};
struct addrinfo {
  int ai_flags, ai_family, ai_socktype, ai_protocol;
  size_t ai_addrlen;
  char *ai_canonname;
  struct sockaddr *ai_addr;
  struct addrinfo *ai_next;
};
#endif
