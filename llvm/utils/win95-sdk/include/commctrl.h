// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* commctrl.h — Common Controls API definitions
 *
 * Shared header for Chicago Win32 applications.
 * Provides COMCTL32.DLL types, constants, and function prototypes.
 *
 * Covers: ImageList, ListView, TreeView, Toolbar, StatusBar,
 * TabControl, ProgressBar, Tooltip, UpDown.
 */

#ifndef _COMMCTRL_H
#define _COMMCTRL_H

#include <windef.h>
#include <winuser.h>
#ifdef __cplusplus
extern "C" {
#endif
#include <prsht.h>   /* PSPCB_*, PSNRET_INVALID_NOCHANGEPAGE (the Win95 SDK includes prsht.h here) */

/* =====================================================================
 * HIMAGELIST — opaque handle to image list
 * ===================================================================== */

typedef HANDLE HIMAGELIST;

/* =====================================================================
 * InitCommonControlsEx class registration flags
 * ===================================================================== */

#define ICC_LISTVIEW_CLASSES  0x0001
#define ICC_TREEVIEW_CLASSES  0x0002
#define ICC_BAR_CLASSES       0x0004
#define ICC_TAB_CLASSES       0x0008
#define ICC_UPDOWN_CLASS      0x0010
#define ICC_PROGRESS_CLASS    0x0020
#define ICC_HOTKEY_CLASS      0x0040
#define ICC_ANIMATE_CLASS     0x0080
#define ICC_WIN95_CLASSES     0x00FF
#define ICC_DATE_CLASSES      0x0100
#define ICC_USEREX_CLASSES    0x0200
#define ICC_COOL_CLASSES      0x0400

typedef struct {
    DWORD dwSize;
    DWORD dwICC;
} INITCOMMONCONTROLSEX;

/* =====================================================================
 * ImageList creation flags (ILC_*)
 * ===================================================================== */

#define ILC_COLOR    0x0000
#define ILC_COLOR4   0x0004
#define ILC_COLOR8   0x0008
#define ILC_COLOR16  0x0010
#define ILC_COLOR24  0x0018
#define ILC_COLOR32  0x0020
#define ILC_MASK     0x0001

/* ImageList draw flags (ILD_*) */
#define ILD_NORMAL      0x0000
#define ILD_TRANSPARENT 0x0001
#define ILD_BLEND25     0x0002
#define ILD_BLEND50     0x0004
#define ILD_MASK        0x0010
#define ILD_IMAGE       0x0020
#define ILD_SELECTED    ILD_BLEND50
#define ILD_FOCUS       ILD_BLEND25
#define ILD_OVERLAYMASK 0x0F00                     /* bits 8..11 of the style: which overlay (1..4) is drawn on the image */
#define INDEXTOOVERLAYMASK(i)   ((i) << 8)

/* CLR_NONE — transparent background */
#define CLR_NONE        0xFFFFFFFFL
#define CLR_DEFAULT     0xFF000000L

/* ImageList_Copy flags (ILCF_*) */
#define ILCF_MOVE       0x00000000
#define ILCF_SWAP       0x00000001

/* IMAGEINFO — describes one image's backing bitmap + rectangle, filled by
 * ImageList_GetImageInfo. */
typedef struct _IMAGEINFO {
    HBITMAP hbmImage;
    HBITMAP hbmMask;
    int     Unused1;
    int     Unused2;
    RECT    rcImage;
} IMAGEINFO, *LPIMAGEINFO;

/* IMAGELISTDRAWPARAMS — parameter block for ImageList_DrawIndirect. */
typedef struct _IMAGELISTDRAWPARAMS {
    DWORD      cbSize;
    HIMAGELIST himl;
    int        i;
    HDC        hdcDst;
    int        x;
    int        y;
    int        cx;
    int        cy;
    int        xBitmap;
    int        yBitmap;
    COLORREF   rgbBk;
    COLORREF   rgbFg;
    UINT       fStyle;
    DWORD      dwRop;
    DWORD      fState;
    DWORD      Frame;
    COLORREF   crEffect;
} IMAGELISTDRAWPARAMS, *LPIMAGELISTDRAWPARAMS;

/* HRESULT + the COM error codes used by the OLE-flavoured ImageList exports
 * (CoCreateInstance / QueryInterface / WriteEx).  Guarded so a future
 * windows.h/objbase.h does not double-define them. */
#ifndef _HRESULT_DEFINED
#define _HRESULT_DEFINED
typedef LONG HRESULT;
#endif
#ifndef S_OK
#define S_OK           ((HRESULT)0x00000000L)
#endif
#ifndef E_NOTIMPL
#define E_NOTIMPL      ((HRESULT)0x80004001L)
#endif
#ifndef E_NOINTERFACE
#define E_NOINTERFACE  ((HRESULT)0x80004002L)
#endif
#ifndef E_FAIL
#define E_FAIL         ((HRESULT)0x80004005L)
#endif

/* =====================================================================
 * Notification structures
 * ===================================================================== */

typedef struct tagNMHDR {
    HWND  hwndFrom;
    UINT  idFrom;
    UINT  code;
} NMHDR;

typedef NMHDR *LPNMHDR;

/* Common notification codes (NM_*) */
#define NM_FIRST       0
#define NM_OUTOFMEMORY (NM_FIRST - 1)
#define NM_CLICK       (NM_FIRST - 2)
#define NM_DBLCLK      (NM_FIRST - 3)
#define NM_RETURN      (NM_FIRST - 4)
#define NM_RCLICK      (NM_FIRST - 5)
#define NM_RDBLCLK     (NM_FIRST - 6)
#define NM_SETFOCUS    (NM_FIRST - 7)
#define NM_KILLFOCUS   (NM_FIRST - 8)
#define NM_CUSTOMDRAW  (NM_FIRST - 12)

/* NMCUSTOMDRAW — Custom drawing notification structure */
#define CDDS_PREPAINT    0x00000001
#define CDDS_POSTPAINT   0x00000002
#define CDDS_PREERASE    0x00000003
#define CDDS_POSTERASE   0x00000004
#define CDDS_ITEM        0x00010000
#define CDDS_ITEMPREPAINT    (CDDS_ITEM | CDDS_PREPAINT)
#define CDDS_ITEMPOSTPAINT   (CDDS_ITEM | CDDS_POSTPAINT)

#define CDRF_DODEFAULT       0x00000000
#define CDRF_NEWFONT         0x00000002
#define CDRF_SKIPDEFAULT     0x00000004
#define CDRF_NOTIFYPOSTPAINT 0x00000010
#define CDRF_NOTIFYITEMDRAW  0x00000020

typedef struct tagNMCUSTOMDRAWINFO {
    NMHDR  hdr;
    DWORD  dwDrawStage;
    HDC    hdc;
    RECT   rc;
    DWORD  dwItemSpec;
    UINT   uItemState;
    LPARAM lItemlParam;
} NMCUSTOMDRAW, *LPNMCUSTOMDRAW;

/* =====================================================================
 * ListView (SysListView32)
 * ===================================================================== */

/* Window class name */
#define WC_LISTVIEWA    "SysListView32"
#define WC_LISTVIEW     WC_LISTVIEWA

/* ListView styles (LVS_*) */
#define LVS_ICON          0x0000
#define LVS_REPORT        0x0001
#define LVS_SMALLICON     0x0002
#define LVS_LIST          0x0003
#define LVS_TYPEMASK      0x0003
#define LVS_SINGLESEL     0x0004
#define LVS_SHOWSELALWAYS 0x0008
#define LVS_SORTASCENDING  0x0010
#define LVS_SORTDESCENDING 0x0020
#define LVS_SHAREIMAGELISTS 0x0040
#define LVS_NOLABELWRAP    0x0080
#define LVS_AUTOARRANGE    0x0100
#define LVS_EDITLABELS     0x0200
#define LVS_NOSCROLL       0x2000
#define LVS_ALIGNTOP       0x0000
#define LVS_ALIGNLEFT      0x0800
#define LVS_NOSORTHEADER   0x8000

/* ListView extended styles (LVS_EX_*) */
#define LVS_EX_GRIDLINES       0x00000001
#define LVS_EX_SUBITEMIMAGES   0x00000002
#define LVS_EX_CHECKBOXES     0x00000004
#define LVS_EX_TRACKSELECT    0x00000008
#define LVS_EX_HEADERDRAGDROP 0x00000010
#define LVS_EX_FULLROWSELECT  0x00000020

/* ListView messages (LVM_*) */
#define LVM_FIRST                0x1000
#define LVM_SETBKCOLOR          (LVM_FIRST + 1)
#define LVM_GETIMAGELIST        (LVM_FIRST + 2)
#define LVM_SETIMAGELIST        (LVM_FIRST + 3)
#define LVM_GETITEMCOUNT        (LVM_FIRST + 4)
#define LVM_GETITEMA            (LVM_FIRST + 5)
#define LVM_SETITEMA            (LVM_FIRST + 6)
#define LVM_INSERTITEMA         (LVM_FIRST + 7)
#define LVM_DELETEITEM          (LVM_FIRST + 8)
#define LVM_DELETEALLITEMS      (LVM_FIRST + 9)
#define LVM_GETCALLBACKMASK     (LVM_FIRST + 10)
#define LVM_SETCALLBACKMASK     (LVM_FIRST + 11)
#define LVM_GETNEXTITEM         (LVM_FIRST + 12)
#define LVM_FINDITEMA           (LVM_FIRST + 13)
#define LVM_GETITEMRECT         (LVM_FIRST + 14)
#define LVM_SETITEMPOSITION     (LVM_FIRST + 15)
#define LVM_GETITEMPOSITION     (LVM_FIRST + 16)
#define LVM_GETSTRINGWIDTHA     (LVM_FIRST + 17)
#define LVM_HITTEST             (LVM_FIRST + 18)
#define LVM_ENSUREVISIBLE       (LVM_FIRST + 19)
#define LVM_SCROLL              (LVM_FIRST + 20)
#define LVM_REDRAWITEMS         (LVM_FIRST + 21)
#define LVM_ARRANGE             (LVM_FIRST + 22)
#define LVM_EDITLABELA          (LVM_FIRST + 23)
#define LVM_GETEDITCONTROL      (LVM_FIRST + 24)
#define LVM_GETCOLUMNA          (LVM_FIRST + 25)
#define LVM_SETCOLUMNA          (LVM_FIRST + 26)
#define LVM_INSERTCOLUMNA       (LVM_FIRST + 27)
#define LVM_DELETECOLUMN        (LVM_FIRST + 28)
#define LVM_GETCOLUMNWIDTH      (LVM_FIRST + 29)
#define LVM_SETCOLUMNWIDTH      (LVM_FIRST + 30)
#define LVM_CREATEDRAGIMAGE     (LVM_FIRST + 33)
#define LVM_GETVIEWRECT         (LVM_FIRST + 34)
#define LVM_GETTEXTCOLOR        (LVM_FIRST + 35)
#define LVM_SETTEXTCOLOR        (LVM_FIRST + 36)
#define LVM_GETTEXTBKCOLOR      (LVM_FIRST + 37)
#define LVM_SETTEXTBKCOLOR      (LVM_FIRST + 38)
/* Chicago's ListView accepts an HBITMAP-backed background image (Win98-
 * era message, used by its desktop DefView for wallpaper rendering). */
#define LVM_SETBKIMAGEA         (LVM_FIRST + 138)
#define LVM_GETTOPINDEX         (LVM_FIRST + 39)
#define LVM_GETCOUNTPERPAGE     (LVM_FIRST + 40)
#define LVM_GETORIGIN           (LVM_FIRST + 41)
#define LVM_UPDATE              (LVM_FIRST + 42)
#define LVM_SETITEMSTATE        (LVM_FIRST + 43)
#define LVM_GETITEMSTATE        (LVM_FIRST + 44)
#define LVM_GETITEMTEXTA        (LVM_FIRST + 45)
#define LVM_SETITEMTEXTA        (LVM_FIRST + 46)
#define LVM_SORTITEMS           (LVM_FIRST + 48)
#define LVM_SETITEMPOSITION32   (LVM_FIRST + 49)
#define LVM_GETSELECTEDCOUNT    (LVM_FIRST + 50)
#define LVM_GETITEMSPACING      (LVM_FIRST + 51)
#define LVM_GETISEARCHSTRINGA   (LVM_FIRST + 52)
#define LVM_SETICONSPACING      (LVM_FIRST + 53)
#define LVM_SETEXTENDEDLISTVIEWSTYLE (LVM_FIRST + 54)
#define LVM_GETEXTENDEDLISTVIEWSTYLE (LVM_FIRST + 55)
#define LVM_GETSUBITEMRECT      (LVM_FIRST + 56)
#define LVM_SUBITEMHITTEST      (LVM_FIRST + 57)
#define LVM_SETCOLUMNORDERARRAY (LVM_FIRST + 58)
#define LVM_GETCOLUMNORDERARRAY (LVM_FIRST + 59)
#define LVM_SETHOTITEM          (LVM_FIRST + 60)
#define LVM_GETHOTITEM          (LVM_FIRST + 61)
#define LVM_SETHOTCURSOR        (LVM_FIRST + 62)
#define LVM_GETHOTCURSOR        (LVM_FIRST + 63)
#define LVM_APPROXIMATEVIEWRECT (LVM_FIRST + 64)

/* ANSI aliases */
#define LVM_GETITEM      LVM_GETITEMA
#define LVM_SETITEM      LVM_SETITEMA
#define LVM_INSERTITEM   LVM_INSERTITEMA
#define LVM_INSERTCOLUMN LVM_INSERTCOLUMNA
#define LVM_SETITEMTEXT  LVM_SETITEMTEXTA
#define LVM_GETITEMTEXT  LVM_GETITEMTEXTA

/* Image list type selectors for LVM_SETIMAGELIST */
#define LVSIL_NORMAL    0
#define LVSIL_SMALL     1
#define LVSIL_STATE     2

/* GetNextItem flags (LVNI_*) */
#define LVNI_ALL        0x0000
#define LVNI_FOCUSED    0x0001
#define LVNI_SELECTED   0x0002
#define LVNI_CUT        0x0004
#define LVNI_DROPHILITED 0x0008
#define LVNI_ABOVE      0x0100
#define LVNI_BELOW      0x0200
#define LVNI_TOLEFT     0x0400
#define LVNI_TORIGHT    0x0800

/* ListView item mask flags (LVIF_*) */
#define LVIF_TEXT       0x0001
#define LVIF_IMAGE      0x0002
#define LVIF_PARAM      0x0004
#define LVIF_STATE      0x0008
#define LVIF_INDENT     0x0010
#define LVIF_NORECOMPUTE 0x0800

/* ListView item states (LVIS_*) */
#define LVIS_FOCUSED      0x0001
#define LVIS_SELECTED     0x0002
#define LVIS_CUT          0x0004
#define LVIS_DROPHILITED  0x0008
#define LVIS_OVERLAYMASK  0x0F00
#define LVIS_STATEIMAGEMASK 0xF000

/* Arrange styles for LVM_ARRANGE */
#define LVA_DEFAULT     0x0000
#define LVA_ALIGNLEFT   0x0001
#define LVA_ALIGNTOP    0x0002
#define LVA_SNAPTOGRID  0x0005

/* Hit test flags (LVHT_*) */
#define LVHT_NOWHERE       0x0001
#define LVHT_ONITEMICON    0x0002
#define LVHT_ONITEMLABEL   0x0004
#define LVHT_ONITEMSTATEICON 0x0008
#define LVHT_ONITEM        (LVHT_ONITEMICON | LVHT_ONITEMLABEL | LVHT_ONITEMSTATEICON)
#define LVHT_ABOVE         0x0008
#define LVHT_BELOW         0x0010
#define LVHT_TORIGHT       0x0020
#define LVHT_TOLEFT        0x0040

/* LVITEMA — ListView item structure */
typedef struct {
    UINT  mask;
    int   iItem;
    int   iSubItem;
    UINT  state;
    UINT  stateMask;
    LPSTR pszText;
    int   cchTextMax;
    int   iImage;
    LPARAM lParam;
    int   iIndent;      /* LVIF_INDENT (IE3+) */
} LVITEMA, *LPLVITEMA;

#define LVITEM  LVITEMA
#define LPLVITEM LPLVITEMA

/* Column format flags */
#define LVCFMT_LEFT   0x0000
#define LVCFMT_RIGHT  0x0001
#define LVCFMT_CENTER 0x0002

/* Column mask flags */
#define LVCF_FMT      0x0001
#define LVCF_WIDTH    0x0002
#define LVCF_TEXT     0x0004
#define LVCF_SUBITEM  0x0008

/* LVCOLUMNA — ListView column structure */
typedef struct {
    UINT  mask;
    int   fmt;
    int   cx;
    LPSTR pszText;
    int   cchTextMax;
    int   iSubItem;
} LVCOLUMNA, *LPLVCOLUMNA;

#define LVCOLUMN  LVCOLUMNA
#define LPLVCOLUMN LPLVCOLUMNA

/* LVHITTESTINFO */
typedef struct {
    POINT pt;
    UINT  flags;
    int   iItem;
    int   iSubItem;
} LVHITTESTINFO, *LPLVHITTESTINFO;

/* LVFINDINFOA flags — was missing from this shared header (only a private
 * copy existed in comctl32_listview.c); shell32/view/defview.c (Task 16
 * fix-round) needs LVFI_PARAM to map a dv->items index back to whichever
 * row currently displays it, post-sort. */
#define LVFI_PARAM      0x0001
#define LVFI_STRING     0x0002
#define LVFI_PARTIAL    0x0008
#define LVFI_WRAP       0x0020
#define LVFI_NEARESTXY  0x0040

/* LVFINDINFOA */
typedef struct {
    UINT  flags;
    LPCSTR psz;
    LPARAM lParam;
    POINT  pt;
    UINT   vkDirection;
} LVFINDINFOA, *LPLVFINDINFOA;

#define LVFINDINFO  LVFINDINFOA

/* ListView notification codes (LVN_*) */
#define LVN_FIRST        (0U - 100U)
#define LVN_ITEMCHANGING (LVN_FIRST - 0)
#define LVN_ITEMCHANGED  (LVN_FIRST - 1)
#define LVN_KEYDOWN      (LVN_FIRST - 55)
#pragma pack(push, 1)
typedef struct tagLVKEYDOWN {   /* byte-packed, as in the SDK */
    NMHDR hdr;
    WORD  wVKey;
    UINT  flags;
} NMLVKEYDOWN, LV_KEYDOWN;
#pragma pack(pop)
#define LVN_INSERTITEM   (LVN_FIRST - 2)
#define LVN_DELETEITEM   (LVN_FIRST - 3)
#define LVN_DELETEALLITEMS (LVN_FIRST - 4)
#define LVN_BEGINLABELEDITA (LVN_FIRST - 5)
#define LVN_ENDLABELEDITA (LVN_FIRST - 6)
#define LVN_COLUMNCLICK  (LVN_FIRST - 8)
#define LVN_BEGINDRAGA   (LVN_FIRST - 9)
#define LVN_BEGINDRAGW   (LVN_FIRST - 49)
#define LVN_BEGINRDRAGA  (LVN_FIRST - 11)
#define LVN_ODCACHEHINT  (LVN_FIRST - 13)
#define LVN_ODFINDITEM   (LVN_FIRST - 52)
#define LVN_ITEMACTIVATE (LVN_FIRST - 14)
#define LVN_GETDISPINFOA (LVN_FIRST - 50)
#define LVN_SETDISPINFOA (LVN_FIRST - 51)

/* NMLISTVIEW — notification structure for ListView */
typedef struct {
    NMHDR  hdr;
    int    iItem;
    int    iSubItem;
    UINT   uNewState;
    UINT   uOldState;
    UINT   uChanged;
    POINT  ptAction;
    LPARAM lParam;
} NMLISTVIEW, *LPNMLISTVIEW;

/* NMLVDISPINFOA — LVN_GETDISPINFO/LVN_SETDISPINFO/LVN_BEGINLABELEDIT/
 * LVN_ENDLABELEDIT's own notification shape: an embedded LVITEM rather than
 * NMLISTVIEW's flatter iItem/iSubItem/... fields. For LVN_ENDLABELEDIT,
 * item.pszText is the text the user typed (or NULL if they cancelled) and
 * item.iItem is the row; the control reads the WM_NOTIFY return value back
 * to decide whether to commit it — see api/comctl32/comctl32_listview.c's
 * WM_COMMAND/EN_KILLFOCUS handling (Task 16) for the implementation this
 * struct is shared with. */
typedef struct tagLVDISPINFOA {
    NMHDR   hdr;
    LVITEMA item;
} NMLVDISPINFOA, *LPNMLVDISPINFOA;

#define NMLVDISPINFO   NMLVDISPINFOA
#define LPNMLVDISPINFO LPNMLVDISPINFOA

/* =====================================================================
 * TreeView (SysTreeView32)
 * ===================================================================== */

#define WC_TREEVIEWA   "SysTreeView32"
#define WC_TREEVIEW    WC_TREEVIEWA

typedef HANDLE HTREEITEM;

#define TVI_ROOT  ((HTREEITEM)(ULONG_PTR)-0x10000)
#define TVI_FIRST ((HTREEITEM)(ULONG_PTR)-0x0FFFF)
#define TVI_LAST  ((HTREEITEM)(ULONG_PTR)-0x0FFFE)
#define TVI_SORT  ((HTREEITEM)(ULONG_PTR)-0x0FFFD)

/* TreeView styles */
#define TVS_HASBUTTONS    0x0001
#define TVS_HASLINES      0x0002
#define TVS_LINESATROOT   0x0004
#define TVS_EDITLABELS    0x0008
#define TVS_DISABLEDRAGDROP 0x0010
#define TVS_SHOWSELALWAYS 0x0020

/* TreeView messages */
#define TVM_FIRST         0x1100
#define TVM_INSERTITEMA   (TVM_FIRST + 0)
#define TVM_DELETEITEM    (TVM_FIRST + 1)
#define TVM_EXPAND        (TVM_FIRST + 2)
#define TVM_GETITEMRECT   (TVM_FIRST + 4)
#define TVM_GETCOUNT      (TVM_FIRST + 5)
#define TVM_GETINDENT     (TVM_FIRST + 6)
#define TVM_SETINDENT     (TVM_FIRST + 7)
#define TVM_GETIMAGELIST  (TVM_FIRST + 8)
#define TVM_SETIMAGELIST  (TVM_FIRST + 9)

/* Published Win95 TreeView image-list selectors (COMCTL32 v4.70).
 * The control's implementation has these internally; applications need
 * them from the shared header too. Tree icons use TVSIL_NORMAL = 0. */
#define TVSIL_NORMAL      0
#define TVSIL_STATE       2
#define TVM_GETNEXTITEM   (TVM_FIRST + 10)
#define TVM_SELECTITEM    (TVM_FIRST + 11)
#define TVM_GETITEMA      (TVM_FIRST + 12)
#define TVM_SETITEMA      (TVM_FIRST + 13)
#define TVM_SORTCHILDREN  (TVM_FIRST + 19)
#define TVM_ENSUREVISIBLE (TVM_FIRST + 20)
#define TVM_HITTEST       (TVM_FIRST + 17)

/* TVINSERTSTRUCTA — insertion parameter */
typedef struct {
    HTREEITEM hParent;
    HTREEITEM hInsertAfter;
    /* TVITEMA follows inline */
    UINT   mask;
    HTREEITEM hItem;
    UINT   state;
    UINT   stateMask;
    LPSTR  pszText;
    int    cchTextMax;
    int    iImage;
    int    iSelectedImage;
    int    cChildren;
    LPARAM lParam;
} TVINSERTSTRUCTA, *LPTVINSERTSTRUCT;

#define TVINSERTSTRUCT TVINSERTSTRUCTA

/* TreeView item mask flags */
#define TVIF_TEXT    0x0001
#define TVIF_IMAGE   0x0002
#define TVIF_PARAM   0x0004
#define TVIF_STATE   0x0008
#define TVIF_HANDLE  0x0010
#define TVIF_SELECTEDIMAGE 0x0020
#define TVIF_CHILDREN 0x0040

/* TreeView expand action codes */
#define TVE_COLLAPSE 0x0001
#define TVE_EXPAND   0x0002
#define TVE_TOGGLE   0x0003

/* TreeView GetNextItem relationship codes */
#define TVGN_ROOT    0x0000
#define TVGN_NEXT    0x0001
#define TVGN_CHILD   0x0004
#define TVGN_CARET   0x0009

/* TreeView notification codes (sent via WM_NOTIFY) */
#define TVN_FIRST       ((UINT)-400)
#define TVN_SELCHANGINGA (TVN_FIRST - 1)
#define TVN_SELCHANGING  TVN_SELCHANGINGA
#define TVN_SELCHANGEDA  (TVN_FIRST - 2)
#define TVN_SELCHANGED   TVN_SELCHANGEDA
#define TVN_GETDISPINFOA (TVN_FIRST - 3)
#define TVN_SETDISPINFOA (TVN_FIRST - 4)
#define TVN_ITEMEXPANDINGA (TVN_FIRST - 5)
#define TVN_ITEMEXPANDING  TVN_ITEMEXPANDINGA
#define TVN_ITEMEXPANDEDA (TVN_FIRST - 6)
#define TVN_ITEMEXPANDED  TVN_ITEMEXPANDEDA
#define TVN_BEGINDRAGA   (TVN_FIRST - 7)
#define TVN_BEGINDRAG    TVN_BEGINDRAGA
#define TVN_BEGINRDRAGA  (TVN_FIRST - 8)
#define TVN_BEGINRDRAG   TVN_BEGINRDRAGA
#define TVN_DELETEITEMA  (TVN_FIRST - 9)
#define TVN_DELETEITEM   TVN_DELETEITEMA
#define TVN_BEGINLABELEDITA (TVN_FIRST - 10)
#define TVN_BEGINLABELEDIT  TVN_BEGINLABELEDITA
#define TVN_ENDLABELEDITA (TVN_FIRST - 11)
#define TVN_ENDLABELEDIT  TVN_ENDLABELEDITA

/* TreeView action codes for TVN_SELCHANGED */
#define TVC_UNKNOWN      0x0000
#define TVC_BYMOUSE      0x0001
#define TVC_BYKEYBOARD   0x0002

/* TreeView item state flags */
#define TVIS_SELECTED    0x0002
#define TVIS_CUT         0x0004
#define TVIS_DROPHILITED 0x0008
#define TVIS_BOLD        0x0010
#define TVIS_EXPANDED    0x0020
#define TVIS_OVERLAYMASK 0x0F00
#define TVIS_STATEIMAGEMASK 0xF000

/* Standalone TVITEMA (Win32 API version) */
typedef struct tagTVITEMA {
    UINT      mask;
    HTREEITEM hItem;
    UINT      state;
    UINT      stateMask;
    LPSTR     pszText;
    int       cchTextMax;
    int       iImage;
    int       iSelectedImage;
    int       cChildren;
    LPARAM    lParam;
} TVITEMA, *LPTVITEMA;

#define TVITEM TVITEMA

/* NMTREEVIEW — TreeView notification structure */
typedef struct tagNMTREEVIEWA {
    NMHDR    hdr;
    UINT     action;
    TVITEMA  itemOld;
    TVITEMA  itemNew;
    POINT    ptDrag;
} NMTREEVIEWA, *LPNMTREEVIEWA;

#define NMTREEVIEW NMTREEVIEWA

/* Convenience macros */
#define TreeView_InsertItem(hwnd, lpis) \
    ((HTREEITEM)SendMessageA((hwnd), TVM_INSERTITEMA, 0, (LONG)(ULONG_PTR)(lpis)))
#define TreeView_Expand(hwnd, hItem, code) \
    SendMessageA((hwnd), TVM_EXPAND, (UINT)(code), (LONG)(ULONG_PTR)(hItem))
#define TreeView_SelectItem(hwnd, hItem) \
    SendMessageA((hwnd), TVM_SELECTITEM, TVGN_CARET, (LONG)(ULONG_PTR)(hItem))
#define TreeView_GetCount(hwnd) \
    ((UINT)SendMessageA((hwnd), TVM_GETCOUNT, 0, 0))
#define TreeView_GetNextItem(hwnd, hItem, code) \
    ((HTREEITEM)(ULONG_PTR)SendMessageA((hwnd), TVM_GETNEXTITEM, (UINT)(code), (LONG)(ULONG_PTR)(hItem)))
#define TreeView_GetChild(hwnd, hItem) \
    TreeView_GetNextItem(hwnd, hItem, TVGN_CHILD)
#define TreeView_GetNextSibling(hwnd, hItem) \
    TreeView_GetNextItem(hwnd, hItem, TVGN_NEXT)
#define TreeView_GetRoot(hwnd) \
    TreeView_GetNextItem(hwnd, NULL, TVGN_ROOT)
#define TreeView_GetSelection(hwnd) \
    TreeView_GetNextItem(hwnd, NULL, TVGN_CARET)
#define TreeView_GetItem(hwnd, pitem) \
    (BOOL)SendMessageA((hwnd), TVM_GETITEMA, 0, (LONG)(ULONG_PTR)(pitem))

/* =====================================================================
 * Toolbar (ToolbarWindow32)
 * ===================================================================== */

#define TOOLBARCLASSNAMEA "ToolbarWindow32"
#define TOOLBARCLASSNAME  TOOLBARCLASSNAMEA

/* Toolbar messages */
#define TB_ENABLEBUTTON    (0x0400 + 1)
#define TB_CHECKBUTTON     (0x0400 + 2)
#define TB_PRESSBUTTON     (0x0400 + 3)
#define TB_HIDEBUTTON      (0x0400 + 4)
#define TB_BUTTONSTRUCTSIZE (0x0400 + 30)
#define TB_ADDBUTTONS      (0x0400 + 20)
#define TB_INSERTBUTTON    (0x0400 + 21)
#define TB_DELETEBUTTON    (0x0400 + 22)
#define TB_SETBUTTONSIZE   (0x0400 + 31)

/* Toolbar button styles */
#define TBSTYLE_BUTTON   0x0000
#define TBSTYLE_SEP      0x0001
#define TBSTYLE_CHECK    0x0002
#define TBSTYLE_GROUP    0x0004
#define TBSTYLE_DROPDOWN 0x0008

/* TBBUTTON */
typedef struct {
    int    iBitmap;
    int    idCommand;
    BYTE   fsState;
    BYTE   fsStyle;
    BYTE   bReserved[2];
    DWORD  dwData;
    int    iString;
} TBBUTTON, *LPTBBUTTON;

/* Toolbar button states */
#define TBSTATE_CHECKED    0x01
#define TBSTATE_PRESSED    0x02
#define TBSTATE_ENABLED    0x04
#define TBSTATE_HIDDEN     0x08
#define TBSTATE_INDETERMINATE 0x10
#define TBSTATE_WRAP       0x20

/* Additional toolbar messages */
#define TB_GETSTATE        (0x0400 + 18)
#define TB_GETITEMRECT     (0x0400 + 29)
#define TB_SETBITMAPSIZE   (0x0400 + 32)
#define TB_AUTOSIZE        (0x0400 + 33)
#define TB_GETBUTTON       (0x0400 + 23)
#define TB_BUTTONCOUNT     (0x0400 + 24)
#define TB_COMMANDTOINDEX  (0x0400 + 25)
#define TB_GETBUTTONINFOA  (0x0400 + 65)

/* Toolbar notification codes */
#define TBN_FIRST          ((UINT)-700)
#define TBN_GETBUTTONINFOA (TBN_FIRST - 0)
#define TBN_BEGINDRAG      (TBN_FIRST - 1)
#define TBN_ENDDRAG        (TBN_FIRST - 2)
#define TBN_BEGINADJUST    (TBN_FIRST - 3)
#define TBN_ENDADJUST      (TBN_FIRST - 4)
#define TBN_DROPDOWN       (TBN_FIRST - 10)

/* NMTOOLBAR — Toolbar notification structure */
typedef struct tagNMTOOLBARA {
    NMHDR    hdr;
    int      iItem;
    TBBUTTON tbButton;
    int      cchText;
    LPSTR    pszText;
} NMTOOLBARA, *LPNMTOOLBARA;

#define NMTOOLBAR NMTOOLBARA

/* =====================================================================
 * StatusBar (msctls_statusbar32)
 * ===================================================================== */

#define STATUSCLASSNAMEA "msctls_statusbar32"
#define STATUSCLASSNAME  STATUSCLASSNAMEA

#define SB_SETTEXTA   (0x0400 + 1)
#define SB_GETTEXTA   (0x0400 + 2)
#define SB_SETPARTS   (0x0400 + 4)
#define SB_GETPARTS   (0x0400 + 6)
#define SB_SIMPLE     (0x0400 + 9)

/* =====================================================================
 * TabControl (SysTabControl32)
 * ===================================================================== */

#define WC_TABCONTROLA "SysTabControl32"
#define WC_TABCONTROL  WC_TABCONTROLA

#define TCM_FIRST         0x1300
#define TCM_INSERTITEMA   (TCM_FIRST + 7)
#define TCM_DELETEITEM    (TCM_FIRST + 8)
#define TCM_DELETEALLITEMS (TCM_FIRST + 9)
#define TCM_GETITEMCOUNT  (TCM_FIRST + 4)
#define TCM_GETCURSEL     (TCM_FIRST + 11)
#define TCM_SETCURSEL     (TCM_FIRST + 12)
#define TCM_HITTEST       (TCM_FIRST + 13)

#define TCN_FIRST        (0U - 550U)
#define TCN_SELCHANGE    (TCN_FIRST - 1)
#define TCN_SELCHANGING  (TCN_FIRST - 2)

typedef struct {
    UINT  mask;
    UINT  dwState;
    UINT  dwStateMask;
    LPSTR pszText;
    int   cchTextMax;
    int   iImage;
    LPARAM lParam;
} TCITEMA, *LPTCITEMA;

#define TCITEM TCITEMA

#define TCIF_TEXT   0x0001
#define TCIF_IMAGE  0x0002
#define TCIF_PARAM  0x0008

/* =====================================================================
 * ProgressBar (msctls_progress32)
 * ===================================================================== */

#define PROGRESS_CLASSA "msctls_progress32"
#define PROGRESS_CLASS  PROGRESS_CLASSA

#define PBM_SETRANGE   (0x0400 + 1)
#define PBM_SETPOS     (0x0400 + 2)
#define PBM_DELTAPOS   (0x0400 + 3)
#define PBM_SETSTEP    (0x0400 + 4)
#define PBM_STEPIT     (0x0400 + 5)
#define PBM_SETRANGE32 (0x0400 + 6)

/* =====================================================================
 * Tooltip (tooltips_class32)
 * ===================================================================== */

#define TOOLTIPS_CLASSA "tooltips_class32"
#define TOOLTIPS_CLASS  TOOLTIPS_CLASSA

#define TTM_ADDTOOLA  (0x0400 + 4)
#define TTM_DELTOOL   (0x0400 + 5)
#define TTM_ACTIVATE  (0x0400 + 1)
#define TTM_GETTOOLCOUNT (0x0400 + 13)
#define TTM_SETTIPBKCOLOR (0x0400 + 19)
#define TTM_SETTIPTEXTCOLOR (0x0400 + 20)

/* =====================================================================
 * Up-Down control (msctls_updown32)
 * ===================================================================== */

#define UPDOWN_CLASSA "msctls_updown32"
#define UPDOWN_CLASS  UPDOWN_CLASSA

#define UDM_SETRANGE  (0x0400 + 101)
#define UDM_GETRANGE  (0x0400 + 102)
#define UDM_SETPOS    (0x0400 + 103)
#define UDM_GETPOS    (0x0400 + 104)
#define UDM_SETBUDDY  (0x0400 + 105)
#define UDM_GETBUDDY  (0x0400 + 106)

#define UDS_WRAP         0x0001
#define UDS_SETBUDDYINT  0x0002
#define UDS_ALIGNRIGHT   0x0004
#define UDS_ALIGNLEFT    0x0008
#define UDS_AUTOBUDDY    0x0010
#define UDS_ARROWKEYS    0x0020
#define UDS_HORZ         0x0040

/* Up-Down notification codes */
#define UDN_FIRST        ((UINT)-721)
#define UDN_DELTAPOS     (UDN_FIRST - 1)

/* NMUPDOWN — Up-Down notification structure */
typedef struct _NM_UPDOWN {
    NMHDR  hdr;
    int    iPos;
    int    iDelta;
} NMUPDOWN, *LPNMUPDOWN;

/* =====================================================================
 * ListView convenience macros
 * ===================================================================== */

#define ListView_InsertItem(hwnd, pitem) \
    (int)SendMessageA((hwnd), LVM_INSERTITEMA, 0, (LONG)(ULONG_PTR)(const LVITEMA *)(pitem))
#define ListView_InsertColumn(hwnd, i, pcol) \
    (int)SendMessageA((hwnd), LVM_INSERTCOLUMNA, (UINT)(int)(i), (LONG)(ULONG_PTR)(const LVCOLUMNA *)(pcol))
#define ListView_SetImageList(hwnd, himl, itype) \
    (HIMAGELIST)SendMessageA((hwnd), LVM_SETIMAGELIST, (UINT)(int)(itype), (LONG)(ULONG_PTR)(HIMAGELIST)(himl))
#define ListView_GetItemCount(hwnd) \
    (int)SendMessageA((hwnd), LVM_GETITEMCOUNT, 0, 0)
#define ListView_DeleteAllItems(hwnd) \
    (BOOL)SendMessageA((hwnd), LVM_DELETEALLITEMS, 0, 0)

/* =====================================================================
 * Header control (SysHeader32)
 * ===================================================================== */

#define WC_HEADERA      "SysHeader32"
#define WC_HEADER       WC_HEADERA

#define HDM_FIRST       (0x1200)
#define HDM_GETITEMCOUNT (HDM_FIRST + 0)
#define HDM_INSERTITEMA  (HDM_FIRST + 1)
#define HDM_DELETEITEM   (HDM_FIRST + 2)
#define HDM_GETITEMA     (HDM_FIRST + 3)
#define HDM_SETITEMA     (HDM_FIRST + 4)
#define HDM_LAYOUT       (HDM_FIRST + 5)

#define HDF_LEFT      0x0000
#define HDF_RIGHT     0x0001
#define HDF_CENTER    0x0002
#define HDF_STRING    0x4000
#define HDF_OWNERDRAW 0x8000

#define HDI_WIDTH     0x0001
#define HDI_TEXT      0x0002
#define HDI_FORMAT    0x0004
#define HDI_LPARAM    0x0008

#define HDS_BUTTONS   0x0002

typedef struct {
    UINT    mask;
    int     cxy;
    LPSTR   pszText;
    HBITMAP hbm;
    int     cchTextMax;
    int     fmt;
    LPARAM  lParam;
} HDITEMA, *LPHDITEMA;

/* Header notification codes */
#define HDN_FIRST          ((UINT)-300)
#define HDN_ITEMCHANGINGA  (HDN_FIRST - 0)
#define HDN_ITEMCHANGINGA_V (HDN_FIRST - 0)
#define HDN_ITEMCHANGEDA   (HDN_FIRST - 1)
#define HDN_ITEMCHANGED    HDN_ITEMCHANGEDA
#define HDN_ITEMCLICKA     (HDN_FIRST - 2)
#define HDN_ITEMCLICK      HDN_ITEMCLICKA
#define HDN_ITEMDBLCLICKA  (HDN_FIRST - 3)
#define HDN_DIVIDERDBLCLICKA (HDN_FIRST - 5)
#define HDN_BEGINTRACKCA   (HDN_FIRST - 6)
#define HDN_BEGINTRACK     HDN_BEGINTRACKCA
#define HDN_ENDTRACKA      (HDN_FIRST - 7)
#define HDN_ENDTRACK       HDN_ENDTRACKA
#define HDN_TRACKA         (HDN_FIRST - 8)
#define HDN_TRACK          HDN_TRACKA

/* NMHEADER — Header notification structure */
typedef struct tagNMHEADERA {
    NMHDR     hdr;
    int       iItem;
    int       iButton;
    HDITEMA  *pitem;
} NMHEADERA, *LPNMHEADERA;

#define NMHEADER NMHEADERA

/* =====================================================================
 * Trackbar / Slider (msctls_trackbar32)
 * ===================================================================== */

#define TRACKBAR_CLASSA "msctls_trackbar32"
#define TRACKBAR_CLASS  TRACKBAR_CLASSA

#define TBM_GETPOS       (0x0400)
#define TBM_GETRANGEMIN  (0x0400 + 1)
#define TBM_GETRANGEMAX  (0x0400 + 2)
#define TBM_SETPOS       (0x0400 + 5)
#define TBM_SETRANGE     (0x0400 + 6)
#define TBM_SETRANGEMIN  (0x0400 + 7)
#define TBM_SETRANGEMAX  (0x0400 + 8)
#define TBM_SETTICFREQ   (0x0400 + 20)
#define TBM_SETPAGESIZE  (0x0400 + 21)
#define TBM_SETLINESIZE  (0x0400 + 23)

#define TBS_AUTOTICKS   0x0001
#define TBS_VERT        0x0002
#define TBS_TOP         0x0004
#define TBS_LEFT        0x0004
#define TBS_BOTH        0x0008
#define TBS_NOTICKS     0x0010

/* =====================================================================
 * Animate control (SysAnimate32)
 * ===================================================================== */

#define ANIMATE_CLASSA "SysAnimate32"
#define ANIMATE_CLASSW L"SysAnimate32"
#define ANIMATE_CLASS  ANIMATE_CLASSA

#define ACM_OPENA     (0x0400 + 100)
#define ACM_OPENW     (0x0400 + 103)
#define ACM_PLAY      (0x0400 + 101)
#define ACM_STOP      (0x0400 + 102)
#define ACM_OPEN      ACM_OPENA
#define ACM_ISPLAYING (0x0400 + 104)

#define ACS_CENTER      0x0001
#define ACS_TRANSPARENT 0x0002
#define ACS_AUTOPLAY    0x0004

/* Animate notifications (WM_COMMAND HIWORD) */
#define ACN_START       1
#define ACN_STOP        2

/* =====================================================================
 * Function declarations (COMCTL32.DLL exports)
 * ===================================================================== */

/* Initialization */
void        WINAPI InitCommonControls(void);
BOOL        WINAPI InitCommonControlsEx(const INITCOMMONCONTROLSEX *picce);

/* ImageList */
HIMAGELIST  WINAPI ImageList_Create(int cx, int cy, UINT flags, int cInitial, int cGrow);
int         WINAPI ImageList_Add(HIMAGELIST himl, HBITMAP hbmImage, HBITMAP hbmMask);
int         WINAPI ImageList_AddMasked(HIMAGELIST himl, HBITMAP hbmImage, COLORREF crMask);
int         WINAPI ImageList_ReplaceIcon(HIMAGELIST himl, int i, HICON hicon);
BOOL        WINAPI ImageList_Remove(HIMAGELIST himl, int i);
int         WINAPI ImageList_GetImageCount(HIMAGELIST himl);
BOOL        WINAPI ImageList_GetIconSize(HIMAGELIST himl, int *cx, int *cy);
BOOL        WINAPI ImageList_SetIconSize(HIMAGELIST himl, int cx, int cy);
COLORREF    WINAPI ImageList_SetBkColor(HIMAGELIST himl, COLORREF clrBk);
COLORREF    WINAPI ImageList_GetBkColor(HIMAGELIST himl);
HICON       WINAPI ImageList_GetIcon(HIMAGELIST himl, int i, UINT flags);
BOOL        WINAPI ImageList_SetOverlayImage(HIMAGELIST himl, int iImage, int iOverlay);
BOOL        WINAPI ImageList_Draw(HIMAGELIST himl, int i, HDC hdcDst, int x, int y, UINT fStyle);
BOOL        WINAPI ImageList_DrawEx(HIMAGELIST himl, int i, HDC hdcDst, int x, int y, int dx, int dy, COLORREF rgbBk, COLORREF rgbFg, UINT fStyle);
BOOL        WINAPI ImageList_Replace(HIMAGELIST himl, int i, HBITMAP hbmImage, HBITMAP hbmMask);
int         WINAPI ImageList_AddIcon(HIMAGELIST himl, HICON hicon);
BOOL        WINAPI ImageList_SetImageCount(HIMAGELIST himl, UINT uNewCount);
BOOL        WINAPI ImageList_BeginDrag(HIMAGELIST himlTrack, int iTrack, int dxHotspot, int dyHotspot);
void        WINAPI ImageList_EndDrag(void);
BOOL        WINAPI ImageList_DragMove(int x, int y);
BOOL        WINAPI ImageList_DragEnter(HWND hwndLock, int x, int y);
BOOL        WINAPI ImageList_DragLeave(HWND hwndLock);
BOOL        WINAPI ImageList_DragShowNolock(BOOL fShow);
HIMAGELIST  WINAPI ImageList_GetDragImage(POINT *ppt, POINT *pptHotspot);
HIMAGELIST  WINAPI ImageList_Merge(HIMAGELIST himl1, int i1, HIMAGELIST himl2, int i2, int dx, int dy);
HIMAGELIST  WINAPI ImageList_Duplicate(HIMAGELIST himl);
BOOL        WINAPI ImageList_Destroy(HIMAGELIST himl);
DWORD       WINAPI ImageList_GetFlags(HIMAGELIST himl);
BOOL        WINAPI ImageList_GetImageInfo(HIMAGELIST himl, int i, IMAGEINFO *pImageInfo);
BOOL        WINAPI ImageList_Copy(HIMAGELIST himlDst, int iDst, HIMAGELIST himlSrc, int iSrc, UINT uFlags);
BOOL        WINAPI ImageList_DrawIndirect(IMAGELISTDRAWPARAMS *pimldp);
BOOL        WINAPI ImageList_SetDragCursorImage(HIMAGELIST himlDrag, int iDrag, int dxHotspot, int dyHotspot);
HIMAGELIST  WINAPI ImageList_Read(void *pstm);
BOOL        WINAPI ImageList_Write(HIMAGELIST himl, void *pstm);
HRESULT     WINAPI ImageList_WriteEx(HIMAGELIST himl, DWORD dwFlags, void *pstm);
HRESULT     WINAPI ImageList_CoCreateInstance(const void *rclsid, const void *punkOuter, const void *riid, void **ppv);
HRESULT     WINAPI HIMAGELIST_QueryInterface(HIMAGELIST himl, const void *riid, void **ppv);
HIMAGELIST  WINAPI ImageList_LoadImageW(HINSTANCE hi, const void *lpbmp, int cx, int cGrow, COLORREF crMask, UINT uType, UINT uFlags);

#define ImageList_RemoveAll(himl) ImageList_Remove(himl, -1)
#define ImageList_ExtractIcon(hi, himl, i) ImageList_GetIcon(himl, i, 0)

/* Convenience creation functions */
HWND        WINAPI CreateToolbarEx(HWND hwnd, DWORD ws, UINT wID, int nBitmaps, HANDLE hBMInst, UINT wBMID, TBBUTTON *lpButtons, int iNumButtons, int dxButton, int dyButton, int dxBitmap, int dyBitmap, UINT uStructSize);
HWND        WINAPI CreateStatusWindowA(LONG style, LPCSTR lpszText, HWND hwndParent, UINT wID);
HWND        WINAPI CreateUpDownControl(DWORD dwStyle, int x, int y, int cx, int cy, HWND hParent, int nID, HANDLE hInst, HWND hBuddy, int nUpper, int nLower, int nPos);

#define CreateStatusWindow CreateStatusWindowA

/* Property sheet */
typedef struct _PROPSHEETPAGEA *LPPROPSHEETPAGEA;
typedef const struct _PROPSHEETPAGEA *LPCPROPSHEETPAGEA;
typedef void *HPROPSHEETPAGE;

typedef UINT (CALLBACK *LPFNPSPCALLBACKA)(HWND hwnd, UINT uMsg, LPPROPSHEETPAGEA ppsp);

#define PSP_DEFAULT    0x00000000
#define PSP_DLGINDIRECT  0x00000001
#define PSP_USEHICON   0x00000002
#define PSP_USEICONID  0x00000004
#define PSP_USETITLE   0x00000008
#define PSP_USEREFPARENT 0x00000040
#define PSP_USECALLBACK  0x00000080

typedef struct _PROPSHEETPAGEA {
    DWORD              dwSize;
    DWORD              dwFlags;
    HANDLE             hInstance;
    union {
        LPCSTR         pszTemplate;
        void          *pResource;
    };
    union {
        HICON          hIcon;
        LPCSTR         pszIcon;
    };
    LPCSTR             pszTitle;
    DLGPROC            pfnDlgProc;
    LPARAM             lParam;
    LPFNPSPCALLBACKA   pfnCallback;
    UINT              *pcRefParent;
} PROPSHEETPAGEA, *LPPROPSHEETPAGEA_REAL;

typedef struct _PROPSHEETHEADERA {
    DWORD    dwSize;
    DWORD    dwFlags;
    HWND     hwndParent;
    HANDLE   hInstance;
    union {
        HICON    hIcon;
        LPCSTR   pszIcon;
    };
    LPCSTR   pszCaption;
    UINT     nPages;
    union {
        UINT     nStartPage;
        LPCSTR   pStartPage;
    };
    union {
        LPCPROPSHEETPAGEA ppsp;
        HPROPSHEETPAGE   *phpage;
    };
    void    *pfnCallback;
} PROPSHEETHEADERA, *LPPROPSHEETHEADERA;
typedef const PROPSHEETHEADERA *LPCPROPSHEETHEADERA;

#define PSH_DEFAULT        0x00000000
#define PSH_PROPTITLE      0x00000001
#define PSH_USEHICON       0x00000002
#define PSH_USEICONID      0x00000004
#define PSH_PROPSHEETPAGE  0x00000008
#define PSH_WIZARD         0x00000020
#define PSH_USEPSTARTPAGE  0x00000040
#define PSH_NOAPPLYNOW     0x00000080
#define PSH_USECALLBACK    0x00000100
#define PSH_MODELESS       0x00000400

/* wizard: notifications a page answers (0 = go on, -1 = stay, else a template id to jump to) */
#ifndef PSM_CHANGED
#define PSM_CHANGED        (0x0400 + 104)
#endif
#ifndef PSNRET_NOERROR
#define PSNRET_NOERROR    0
#endif
#ifndef PSN_FIRST
#define PSN_FIRST          (-200)
#define PSN_SETACTIVE      (PSN_FIRST - 0)
#define PSN_KILLACTIVE     (PSN_FIRST - 1)
#define PSN_APPLY          (PSN_FIRST - 2)
#define PSN_RESET          (PSN_FIRST - 3)
#define PSN_WIZBACK        (PSN_FIRST - 6)
#define PSN_WIZNEXT        (PSN_FIRST - 7)
#define PSN_WIZFINISH      (PSN_FIRST - 8)
#define PSN_QUERYCANCEL    (PSN_FIRST - 9)
#endif
#define PSM_SETWIZBUTTONS  (WM_USER + 112)
#define PSM_PRESSBUTTON    (WM_USER + 113)
#define PSWIZB_BACK        0x00000001
#define PSWIZB_NEXT        0x00000002
#define PSWIZB_FINISH      0x00000004
#define PSWIZB_DISABLEDFINISH 0x00000008
#define PropSheet_SetWizButtons(hDlg, dwFlags) PostMessageA(hDlg, PSM_SETWIZBUTTONS, 0, (LPARAM)(dwFlags))

HPROPSHEETPAGE WINAPI CreatePropertySheetPageA(LPCPROPSHEETPAGEA lppsp);
BOOL        WINAPI DestroyPropertySheetPage(HPROPSHEETPAGE hPSPage);
int         WINAPI PropertySheetA(LPCPROPSHEETHEADERA lppsph);

#define CreatePropertySheetPage CreatePropertySheetPageA
#define PropertySheet PropertySheetA

/* Utility functions */
void        WINAPI GetEffectiveClientRect(HWND hWnd, RECT *lprc, const int *lpInfo);
void        WINAPI MenuHelp(UINT uMsg, WPARAM wParam, LPARAM lParam, HANDLE hMainMenu, HANDLE hInst, HWND hwndStatus, UINT *lpwIDs);
BOOL        WINAPI ShowHideMenuCtl(HWND hWnd, UINT uFlags, int *lpInfo);

/* Drag list */
BOOL        WINAPI MakeDragList(HWND hLB);
void        WINAPI DrawInsert(HWND handParent, HWND hLB, int nItem);
int         WINAPI LBItemFromPt(HWND hLB, POINT pt, BOOL bAutoScroll);

/* Flat scrollbar (IE4+) */
BOOL        WINAPI FlatSB_EnableScrollBar(HWND hwnd, int wSBFlags, UINT wArrows);
BOOL        WINAPI FlatSB_ShowScrollBar(HWND hwnd, int code, BOOL fShow);
int         WINAPI FlatSB_SetScrollProp(HWND hwnd, UINT index, int newValue, BOOL fRedraw);
BOOL        WINAPI InitializeFlatSB(HWND hwnd);
void        WINAPI UninitializeFlatSB(HWND hwnd);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* _COMMCTRL_H */
