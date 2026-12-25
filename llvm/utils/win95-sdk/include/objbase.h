// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* objbase.h — the COM ABI, defined once.
 *
 * Before this header, `GUID`/`REFIID`/`REFCLSID` were typedef'd inside
 * ole32.c and IMalloc inside shell32.h, so the two DLLs agreed only by
 * coincidence.  They are now required to agree, because a PIDL allocated by
 * one is freed by the other.
 *
 * Layouts and slot orders are the published Win32 SDK ABI, transcribed by
 * hand.  No Wine source was read.  Method calling convention is __stdcall
 * with `this` as the first stack argument; REFIID is a pointer, matching the
 * C (not C++) binding this tree already uses.
 */
#ifndef CHICAGO_OBJBASE_H
#define CHICAGO_OBJBASE_H

#include <windef.h>
#ifdef __cplusplus
extern "C" {
#endif

typedef GUID IID;
typedef GUID CLSID;
typedef const GUID *REFGUID;
typedef const GUID *REFIID;
typedef const GUID *REFCLSID;

#ifndef _HRESULT_DEFINED
#define _HRESULT_DEFINED
typedef LONG HRESULT;
#endif

#define S_OK                     ((HRESULT)0x00000000L)
#define S_FALSE                  ((HRESULT)0x00000001L)
#define E_NOTIMPL                ((HRESULT)0x80004001L)
#define E_NOINTERFACE            ((HRESULT)0x80004002L)
#define E_POINTER                ((HRESULT)0x80004003L)
#define E_ABORT                  ((HRESULT)0x80004004L)
#define E_FAIL                   ((HRESULT)0x80004005L)
#define E_UNEXPECTED             ((HRESULT)0x8000FFFFL)
#define E_ACCESSDENIED           ((HRESULT)0x80070005L)
#define E_HANDLE                 ((HRESULT)0x80070006L)
#define E_OUTOFMEMORY            ((HRESULT)0x8007000EL)
#define E_INVALIDARG             ((HRESULT)0x80070057L)

#define REGDB_E_CLASSNOTREG      ((HRESULT)0x80040154L)
#define REGDB_E_READREGDB        ((HRESULT)0x80040150L)
#define CLASS_E_CLASSNOTAVAILABLE ((HRESULT)0x80040111L)
#define CLASS_E_NOAGGREGATION    ((HRESULT)0x80040110L)
#define CO_E_CLASSSTRING         ((HRESULT)0x800401F3L)
#define CO_E_DLLNOTFOUND         ((HRESULT)0x800401F8L)

/* OLE data-transfer error codes (Task 20b — IDataObject, shlobj.h). Published
 * values, same family as the codes above. */
#define DV_E_FORMATETC            ((HRESULT)0x80040064L)
#define OLE_E_ADVISENOTSUPPORTED  ((HRESULT)0x80040003L)

#define SUCCEEDED(hr) ((HRESULT)(hr) >= 0)

/* CLSCTX */
#define CLSCTX_INPROC_SERVER     0x1
#define CLSCTX_INPROC_HANDLER    0x2
#define CLSCTX_LOCAL_SERVER      0x4
#define CLSCTX_ALL               (CLSCTX_INPROC_SERVER | CLSCTX_INPROC_HANDLER | CLSCTX_LOCAL_SERVER)

/* CoRegisterClassObject flags */
#define REGCLS_SINGLEUSE         0
#define REGCLS_MULTIPLEUSE       1
#define REGCLS_MULTI_SEPARATE    2

/* --- IUnknown -------------------------------------------------------- */
typedef struct IUnknown IUnknown;
typedef struct IUnknownVtbl {
    HRESULT (__stdcall *QueryInterface)(IUnknown *, REFIID, void **);
    ULONG   (__stdcall *AddRef)(IUnknown *);
    ULONG   (__stdcall *Release)(IUnknown *);
} IUnknownVtbl;
struct IUnknown { const IUnknownVtbl *lpVtbl; };
typedef IUnknown *LPUNKNOWN;

/* --- IClassFactory --------------------------------------------------- */
typedef struct IClassFactory IClassFactory;
typedef struct IClassFactoryVtbl {
    HRESULT (__stdcall *QueryInterface)(IClassFactory *, REFIID, void **);
    ULONG   (__stdcall *AddRef)(IClassFactory *);
    ULONG   (__stdcall *Release)(IClassFactory *);
    HRESULT (__stdcall *CreateInstance)(IClassFactory *, IUnknown *, REFIID, void **);
    HRESULT (__stdcall *LockServer)(IClassFactory *, BOOL);
} IClassFactoryVtbl;
struct IClassFactory { const IClassFactoryVtbl *lpVtbl; };

/* --- IMalloc --------------------------------------------------------- */
typedef struct IMalloc IMalloc;
typedef struct IMallocVtbl {
    HRESULT (__stdcall *QueryInterface)(IMalloc *, REFIID, void **);
    ULONG   (__stdcall *AddRef)(IMalloc *);
    ULONG   (__stdcall *Release)(IMalloc *);
    void *  (__stdcall *Alloc)(IMalloc *, DWORD cb);
    void *  (__stdcall *Realloc)(IMalloc *, void *pv, DWORD cb);
    void    (__stdcall *Free)(IMalloc *, void *pv);
    DWORD   (__stdcall *GetSize)(IMalloc *, void *pv);
    int     (__stdcall *DidAlloc)(IMalloc *, void *pv);
    void    (__stdcall *HeapMinimize)(IMalloc *);
} IMallocVtbl;
struct IMalloc { const IMallocVtbl *lpVtbl; };

/* Well-known IIDs, defined in api/ole32/activation/guid_str.c. */
extern const GUID IID_IUnknown;
extern const GUID IID_IClassFactory;
extern const GUID IID_IMalloc;

void * WINAPI CoTaskMemAlloc(DWORD cb);
void * WINAPI CoTaskMemRealloc(void *pv, DWORD cb);
void   WINAPI CoTaskMemFree(void *pv);
HRESULT WINAPI CoGetMalloc(DWORD dwMemContext, IMalloc **ppMalloc);
HRESULT WINAPI CoInitialize(LPVOID reserved);
void WINAPI CoUninitialize(void);
HRESULT WINAPI CLSIDFromString(LPCWSTR text, CLSID *clsid);
INT WINAPI StringFromGUID2(REFGUID guid, LPWSTR text, INT capacity);
HRESULT WINAPI CoCreateGuid(GUID *guid);

/* Activation (see api/ole32/activation/). Declared here so no caller of
 * these needs an implicit-declaration escape hatch. */
HRESULT WINAPI CoCreateInstance(REFCLSID rclsid, IUnknown *pUnkOuter,
                                DWORD dwClsContext, REFIID riid, void **ppv);
HRESULT WINAPI CoGetClassObject(REFCLSID rclsid, DWORD dwClsContext,
                                void *pvReserved, REFIID riid, void **ppv);
HRESULT WINAPI CoRegisterClassObject(REFCLSID rclsid, IUnknown *pUnk,
                                     DWORD dwClsContext, DWORD flags,
                                     DWORD *lpdwRegister);
HRESULT WINAPI CoRevokeClassObject(DWORD dwRegister);

/* A file-static GUID constant, spelled the way the SDK spells it. */
#define DEFINE_GUID_STATIC(name, l, w1, w2, b1, b2, b3, b4, b5, b6, b7, b8) \
    static const GUID name = { l, w1, w2, { b1, b2, b3, b4, b5, b6, b7, b8 } }

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* CHICAGO_OBJBASE_H */
