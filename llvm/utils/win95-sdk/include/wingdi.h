// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* wingdi.h — Windows GDI API definitions
 *
 * Shared header for Chicago Win32 applications.
 * Provides GDI32.DLL types, constants, and function prototypes.
 */

#ifndef _WINGDI_H
#define _WINGDI_H

#include <windef.h>
#ifdef __cplusplus
extern "C" {
#endif

/* =====================================================================
 * GDI handle types (aliases — HGDIOBJ is the generic base)
 * ===================================================================== */

typedef HANDLE HGDIOBJ;

/* CLR_INVALID */
#define CLR_INVALID 0xFFFFFFFF

/* =====================================================================
 * Pen styles
 * ===================================================================== */

#define PS_SOLID         0
#define PS_DASH          1
#define PS_DOT           2
#define PS_DASHDOT       3
#define PS_DASHDOTDOT    4
#define PS_NULL          5
#define PS_INSIDEFRAME   6

/* =====================================================================
 * Brush styles
 * ===================================================================== */

#define BS_SOLID    0
#define BS_NULL     1
#define BS_HOLLOW   BS_NULL
#define BS_HATCHED  2
#define BS_PATTERN  3

/* SetBoundsRect / GetBoundsRect bound-accumulation flags */
#define DCB_RESET       0x0001
#define DCB_ACCUMULATE  0x0002
#define DCB_DIRTY       DCB_ACCUMULATE
#define DCB_SET         (DCB_RESET | DCB_ACCUMULATE)
#define DCB_ENABLE      0x0004
#define DCB_DISABLE     0x0008

/* Hatch styles */
#define HS_HORIZONTAL  0
#define HS_VERTICAL    1
#define HS_FDIAGONAL   2
#define HS_BDIAGONAL   3
#define HS_CROSS       4
#define HS_DIAGCROSS   5

/* =====================================================================
 * Stock objects
 * ===================================================================== */

#define WHITE_BRUSH         0
#define LTGRAY_BRUSH        1
#define GRAY_BRUSH          2
#define DKGRAY_BRUSH        3
#define BLACK_BRUSH         4
#define NULL_BRUSH          5
#define HOLLOW_BRUSH        5
#define WHITE_PEN           6
#define BLACK_PEN           7
#define NULL_PEN            8
#define OEM_FIXED_FONT      10
#define ANSI_FIXED_FONT     11
#define ANSI_VAR_FONT       12
#define SYSTEM_FONT         13
#define DEVICE_DEFAULT_FONT 14
#define DEFAULT_PALETTE     15
#define SYSTEM_FIXED_FONT   16
#define DEFAULT_GUI_FONT    17
#define STOCK_LAST          17

/* =====================================================================
 * Background modes (SetBkMode)
 * ===================================================================== */

#define TRANSPARENT  1
#define OPAQUE       2

/* =====================================================================
 * Text alignment
 * ===================================================================== */

#define TA_NOUPDATECP 0x0000
#define TA_UPDATECP   0x0001
#define TA_LEFT       0x0000
#define TA_RIGHT      0x0002
#define TA_CENTER     0x0006
#define TA_TOP        0x0000
#define TA_BOTTOM     0x0008
#define TA_BASELINE   0x0018

/* =====================================================================
 * Raster operations
 * ===================================================================== */

/* Binary raster ops (SetROP2) */
#define R2_BLACK         1
#define R2_NOTMERGEPEN   2
#define R2_MASKNOTPEN    3
#define R2_NOTCOPYPEN    4
#define R2_MASKPENNOT    5
#define R2_NOT           6
#define R2_XORPEN        7
#define R2_NOTMASKPEN    8
#define R2_MASKPEN       9
#define R2_NOTXORPEN     10
#define R2_NOP           11
#define R2_MERGENOTPEN   12
#define R2_COPYPEN       13
#define R2_MERGEPENNOT   14
#define R2_MERGEPEN      15
#define R2_WHITE         16

/* Ternary raster ops (BitBlt etc.) */
#define SRCCOPY       0x00CC0020
#define SRCPAINT      0x00EE0086
#define SRCAND        0x008800C6
#define SRCINVERT     0x00660046
#define NOTSRCCOPY    0x00330008
#define PATCOPY       0x00F00021
#define PATINVERT     0x005A0049
#define DSTINVERT     0x00550009
#define BLACKNESS     0x00000042
#define WHITENESS     0x00FF0062

/* =====================================================================
 * Palette types
 * ===================================================================== */

typedef struct tagPALETTEENTRY {
    BYTE peRed;
    BYTE peGreen;
    BYTE peBlue;
    BYTE peFlags;
} PALETTEENTRY, *LPPALETTEENTRY;

typedef struct tagLOGPALETTE {
    WORD         palVersion;
    WORD         palNumEntries;
    PALETTEENTRY palPalEntry[1]; /* variable-length array */
} LOGPALETTE, *LPLOGPALETTE;

/* PALETTEENTRY flags */
#define PC_RESERVED   0x01
#define PC_EXPLICIT   0x02
#define PC_NOCOLLAPSE 0x04

/* COLORREF palette macros */
#define PALETTEINDEX(i)    ((COLORREF)(0x01000000 | (WORD)(i)))
#define PALETTERGB(r,g,b)  (0x02000000 | RGB(r,g,b))

/* GetSystemPaletteUse return values */
#define SYSPAL_STATIC     1
#define SYSPAL_NOSTATIC   2
#define SYSPAL_NOSTATIC256 3

/* =====================================================================
 * GetDeviceCaps constants
 * ===================================================================== */

#define DRIVERVERSION 0
#define TECHNOLOGY    2
#define HORZSIZE      4
#define VERTSIZE      6
#define HORZRES       8
#define VERTRES       10
#define BITSPIXEL     12
#define PLANES        14
#define NUMBRUSHES    16
#define NUMPENS       18
#define NUMMARKERS    20
#define NUMFONTS      22
#define NUMCOLORS     24
#define PDEVICESIZE   26
#define CURVECAPS     28
#define LINECAPS      30
#define POLYGONALCAPS 32
#define TEXTCAPS      34
#define CLIPCAPS      36
#define RASTERCAPS    38
#define ASPECTX       40
#define ASPECTY       42
#define ASPECTXY      44
#define SIZEPALETTE   104
#define NUMRESERVED   106
#define COLORRES      108
#define LOGPIXELSX    88
#define LOGPIXELSY    90
#define VREFRESH      116
#define DESKTOPVERTRES 117
#define DESKTOPHORZRES 118

/* TECHNOLOGY values */
#define DT_RASDISPLAY 1
#define DT_RASPRINTER 2
#define DT_PLOTTER    0

/* RASTERCAPS bits */
#define RC_BITBLT       0x0001
#define RC_BANDING      0x0002
#define RC_SCALING      0x0004
#define RC_BITMAP64     0x0008
#define RC_DI_BITMAP    0x0080
#define RC_PALETTE      0x0100
#define RC_DIBTODEV     0x0200
#define RC_STRETCHBLT   0x0800
#define RC_STRETCHDIB   0x2000

/* =====================================================================
 * DrawText flags
 * ===================================================================== */

#define DT_TOP         0x00000000
#define DT_LEFT        0x00000000
#define DT_CENTER      0x00000001
#define DT_RIGHT       0x00000002
#define DT_VCENTER     0x00000004
#define DT_BOTTOM      0x00000008
#define DT_WORDBREAK   0x00000010
#define DT_SINGLELINE  0x00000020
#define DT_EXPANDTABS  0x00000040
#define DT_TABSTOP     0x00000080
#define DT_NOCLIP      0x00000100
#define DT_EXTERNALLEADING 0x00000200
#define DT_CALCRECT    0x00000400
#define DT_NOPREFIX    0x00000800
#define DT_INTERNAL    0x00001000
#define DT_EDITCONTROL 0x00002000
#define DT_PATH_ELLIPSIS  0x00004000
#define DT_END_ELLIPSIS   0x00008000
#define DT_MODIFYSTRING   0x00010000
#define DT_WORD_ELLIPSIS  0x00040000
#define DT_HIDEPREFIX     0x00100000

/* =====================================================================
 * Structures
 * ===================================================================== */

typedef struct tagTEXTMETRICA {
    LONG   tmHeight;
    LONG   tmAscent;
    LONG   tmDescent;
    LONG   tmInternalLeading;
    LONG   tmExternalLeading;
    LONG   tmAveCharWidth;
    LONG   tmMaxCharWidth;
    LONG   tmWeight;
    LONG   tmOverhang;
    LONG   tmDigitizedAspectX;
    LONG   tmDigitizedAspectY;
    BYTE   tmFirstChar;
    BYTE   tmLastChar;
    BYTE   tmDefaultChar;
    BYTE   tmBreakChar;
    BYTE   tmItalic;
    BYTE   tmUnderlined;
    BYTE   tmStruckOut;
    BYTE   tmPitchAndFamily;
    BYTE   tmCharSet;
} TEXTMETRICA, *LPTEXTMETRICA;

#define LF_FACESIZE  32

typedef struct tagLOGFONTA {
    LONG   lfHeight;
    LONG   lfWidth;
    LONG   lfEscapement;
    LONG   lfOrientation;
    LONG   lfWeight;
    BYTE   lfItalic;
    BYTE   lfUnderline;
    BYTE   lfStrikeOut;
    BYTE   lfCharSet;
    BYTE   lfOutPrecision;
    BYTE   lfClipPrecision;
    BYTE   lfQuality;
    BYTE   lfPitchAndFamily;
    char   lfFaceName[LF_FACESIZE];
} LOGFONTA, *LPLOGFONTA;

/* Font weight constants */
#define FW_DONTCARE      0
#define FW_THIN          100
#define FW_EXTRALIGHT    200
#define FW_LIGHT         300
#define FW_NORMAL        400
#define FW_MEDIUM        500
#define FW_SEMIBOLD      600
#define FW_BOLD          700
#define FW_EXTRABOLD     800
#define FW_HEAVY         900

/* Charset constants */
#define ANSI_CHARSET         0
#define DEFAULT_CHARSET      1
#define SYMBOL_CHARSET       2
#define OEM_CHARSET        255

/* OutPrecision */
#define OUT_DEFAULT_PRECIS   0
#define OUT_TT_PRECIS        4
#define OUT_TT_ONLY_PRECIS   7

/* ClipPrecision */
#define CLIP_DEFAULT_PRECIS  0

/* Quality */
#define DEFAULT_QUALITY      0
#define DRAFT_QUALITY        1
#define PROOF_QUALITY        2
#define ANTIALIASED_QUALITY  4

/* Pitch */
#define DEFAULT_PITCH        0
#define FIXED_PITCH          1
#define VARIABLE_PITCH       2

/* Family */
#define FF_DONTCARE    (0 << 4)
#define FF_ROMAN       (1 << 4)
#define FF_SWISS       (2 << 4)
#define FF_MODERN      (3 << 4)
#define FF_SCRIPT      (4 << 4)
#define FF_DECORATIVE  (5 << 4)

/* LOGPEN structure */
typedef struct tagLOGPEN {
    UINT   lopnStyle;
    POINT  lopnWidth;
    COLORREF lopnColor;
} LOGPEN, *LPLOGPEN;

/* LOGBRUSH structure */
typedef struct tagLOGBRUSH {
    UINT     lbStyle;
    COLORREF lbColor;
    LONG     lbHatch;
} LOGBRUSH, *LPLOGBRUSH;

/* BITMAP -- GetObjectA's 24-byte Win32 DDB descriptor (no ownership of bmBits).
 * bmBits is usually NULL for a device-dependent bitmap. */
typedef struct tagBITMAP {
    LONG bmType;
    LONG bmWidth;
    LONG bmHeight;
    LONG bmWidthBytes;
    WORD bmPlanes;
    WORD bmBitsPixel;
    LPVOID bmBits;
} BITMAP, *LPBITMAP;

/* Older in-tree name for the same layout (GetObject on HBITMAP). */
typedef BITMAP BITMAP_OBJ;

/* RGBQUAD — DIB color table entry */
typedef struct tagRGBQUAD {
    BYTE rgbBlue;
    BYTE rgbGreen;
    BYTE rgbRed;
    BYTE rgbReserved;
} RGBQUAD, *LPRGBQUAD;

/* BITMAPINFOHEADER */
typedef struct tagBITMAPINFOHEADER {
    DWORD biSize;
    LONG  biWidth;
    LONG  biHeight;
    WORD  biPlanes;
    WORD  biBitCount;
    DWORD biCompression;
    DWORD biSizeImage;
    LONG  biXPelsPerMeter;
    LONG  biYPelsPerMeter;
    DWORD biClrUsed;
    DWORD biClrImportant;
} BITMAPINFOHEADER, *LPBITMAPINFOHEADER;

/* BITMAPINFO */
typedef struct tagBITMAPINFO {
    BITMAPINFOHEADER bmiHeader;
    RGBQUAD          bmiColors[1];
} BITMAPINFO, *LPBITMAPINFO;

/* BITMAPFILEHEADER */
#pragma pack(push, 2)
typedef struct tagBITMAPFILEHEADER {
    WORD  bfType;
    DWORD bfSize;
    WORD  bfReserved1;
    WORD  bfReserved2;
    DWORD bfOffBits;
} BITMAPFILEHEADER, *LPBITMAPFILEHEADER;
#pragma pack(pop)

/* BI_* compression constants */
#define BI_RGB        0
#define BI_RLE8       1
#define BI_RLE4       2
#define BI_BITFIELDS  3

/* DIB color table usage */
#define DIB_RGB_COLORS  0
#define DIB_PAL_COLORS  1

/* Mapping modes */
#define MM_TEXT        1
#define MM_LOMETRIC    2
#define MM_HIMETRIC    3
#define MM_LOENGLISH   4
#define MM_HIENGLISH   5
#define MM_TWIPS       6
#define MM_ISOTROPIC   7
#define MM_ANISOTROPIC 8

/* StretchBlt modes */
#define BLACKONWHITE   1
#define WHITEONBLACK   2
#define COLORONCOLOR   3
#define HALFTONE       4
#define STRETCH_ANDSCANS    BLACKONWHITE
#define STRETCH_ORSCANS     WHITEONBLACK
#define STRETCH_DELETESCANS COLORONCOLOR
#define STRETCH_HALFTONE    HALFTONE

/* OBJ_* type constants */
#define OBJ_PEN         1
#define OBJ_BRUSH       2
#define OBJ_DC          3
#define OBJ_METADC      4
#define OBJ_PAL         5
#define OBJ_FONT        6
#define OBJ_BITMAP      7
#define OBJ_REGION      8
#define OBJ_METAFILE    9
#define OBJ_MEMDC       10
#define OBJ_EXTPEN      11
#define OBJ_ENHMETADC   12
#define OBJ_ENHMETAFILE 13
#define OBJ_COLORSPACE  14

/* Region combine modes */
#define RGN_AND   1
#define RGN_OR    2
#define RGN_XOR   3
#define RGN_DIFF  4
#define RGN_COPY  5

#define ERROR         0
#define NULLREGION    1
#define SIMPLEREGION  2
#define COMPLEXREGION 3

/* =====================================================================
 * Function declarations
 * ===================================================================== */

/* DC management */
HDC     WINAPI CreateDCA(LPCSTR lpszDriver, LPCSTR lpszDevice,
                          LPCSTR lpszOutput, const void *lpInitData);
HDC     WINAPI CreateCompatibleDC(HDC hdc);
BOOL    WINAPI DeleteDC(HDC hdc);
HGDIOBJ WINAPI SelectObject(HDC hdc, HGDIOBJ h);
HGDIOBJ WINAPI GetStockObject(int i);

/* Object management */
HPEN    WINAPI CreatePen(int iStyle, int cWidth, COLORREF color);
HBRUSH  WINAPI CreateSolidBrush(COLORREF color);
HBRUSH  WINAPI CreateHatchBrush(int iHatch, COLORREF color);
HBITMAP WINAPI CreateBitmap(int nWidth, int nHeight, UINT nPlanes,
                             UINT nBitCount, const void *lpBits);
HBITMAP WINAPI CreateCompatibleBitmap(HDC hdc, int cx, int cy);
BOOL    WINAPI DeleteObject(HGDIOBJ ho);

/* DC state */
COLORREF WINAPI SetTextColor(HDC hdc, COLORREF color);
COLORREF WINAPI GetTextColor(HDC hdc);
COLORREF WINAPI SetBkColor(HDC hdc, COLORREF color);
int     WINAPI SetBkMode(HDC hdc, int mode);
int     WINAPI SetROP2(HDC hdc, int rop2);
BOOL    WINAPI MoveToEx(HDC hdc, int x, int y, LPPOINT lppt);
BOOL    WINAPI GetCurrentPositionEx(HDC hdc, LPPOINT lppt);
UINT    WINAPI SetBoundsRect(HDC hdc, const RECT *lprect, UINT flags);
UINT    WINAPI GetBoundsRect(HDC hdc, LPRECT lprect, UINT flags);
int     WINAPI GetDeviceCaps(HDC hdc, int index);
UINT    WINAPI SetTextAlign(HDC hdc, UINT align);

/* Drawing */
COLORREF WINAPI SetPixel(HDC hdc, int x, int y, COLORREF color);
COLORREF WINAPI GetPixel(HDC hdc, int x, int y);
BOOL    WINAPI LineTo(HDC hdc, int x, int y);
BOOL    WINAPI Rectangle(HDC hdc, int left, int top, int right, int bottom);
BOOL    WINAPI Ellipse(HDC hdc, int left, int top, int right, int bottom);
BOOL    WINAPI RoundRect(HDC hdc, int left, int top, int right, int bottom,
                          int width, int height);
BOOL    WINAPI Polyline(HDC hdc, const POINT *apt, int cpt);
BOOL    WINAPI Polygon(HDC hdc, const POINT *apt, int cpt);
BOOL    WINAPI PolyPolyline(HDC hdc, const POINT *apt, const DWORD *asz, DWORD csz);
BOOL    WINAPI PolyPolygon(HDC hdc, const POINT *apt, const INT *asz, int csz);
BOOL    WINAPI BeginPath(HDC hdc);
BOOL    WINAPI EndPath(HDC hdc);
BOOL    WINAPI CloseFigure(HDC hdc);
BOOL    WINAPI AbortPath(HDC hdc);
BOOL    WINAPI StrokeAndFillPath(HDC hdc);
BOOL    WINAPI FillPath(HDC hdc);
BOOL    WINAPI StrokePath(HDC hdc);
BOOL    WINAPI AngleArc(HDC hdc, int x, int y, DWORD r, float StartAngle, float SweepAngle);

/* Text */
BOOL    WINAPI TextOutA(HDC hdc, int x, int y, LPCSTR lpString, int c);
BOOL    WINAPI GetTextMetricsA(HDC hdc, LPTEXTMETRICA lptm);
BOOL    WINAPI GetTextExtentPoint32A(HDC hdc, LPCSTR lpString, int c,
                                      LPSIZE psizl);

/* BitBlt */
BOOL    WINAPI BitBlt(HDC hdc, int x, int y, int cx, int cy,
                       HDC hdcSrc, int x1, int y1, DWORD rop);
BOOL    WINAPI StretchBlt(HDC hdcDest, int xDest, int yDest, int wDest, int hDest,
                           HDC hdcSrc, int xSrc, int ySrc, int wSrc, int hSrc,
                           DWORD rop);
BOOL    WINAPI PatBlt(HDC hdc, int x, int y, int cx, int cy, DWORD rop);
int     WINAPI GetObjectA(HGDIOBJ h, int c, LPVOID pv);
int     WINAPI GetObjectW(HGDIOBJ h, int c, LPVOID pv);

/* Region functions */
HRGN    WINAPI CreateRectRgn(int x1, int y1, int x2, int y2);
BOOL    WINAPI SetRectRgn(HRGN hrgn, int x1, int y1, int x2, int y2);
int     WINAPI CombineRgn(HRGN hrgnDest, HRGN hrgnSrc1, HRGN hrgnSrc2, int iCombineMode);
int     WINAPI OffsetRgn(HRGN hrgn, int x, int y);
int     WINAPI GetRgnBox(HRGN hrgn, LPRECT lprc);
BOOL    WINAPI PtInRegion(HRGN hrgn, int x, int y);
int     WINAPI SelectClipRgn(HDC hdc, HRGN hrgn);

/* Font creation and enumeration */
HFONT   WINAPI CreateFontIndirectA(const LOGFONTA *lplf);
HFONT   WINAPI CreateFontA(int cHeight, int cWidth, int cEscapement,
                             int cOrientation, int cWeight, DWORD bItalic,
                             DWORD bUnderline, DWORD bStrikeOut, DWORD iCharSet,
                             DWORD iOutPrecision, DWORD iClipPrecision,
                             DWORD iQuality, DWORD iPitchAndFamily,
                             LPCSTR pszFaceName);
int     WINAPI AddFontResourceA(LPCSTR lpszFilename);
int     WINAPI RemoveFontResourceA(LPCSTR lpszFilename);

/* Clipping */
int     WINAPI IntersectClipRect(HDC hdc, int left, int top, int right, int bottom);
int     WINAPI GetClipBox(HDC hdc, LPRECT lprc);

/* DC save/restore */
int     WINAPI SaveDC(HDC hdc);
BOOL    WINAPI RestoreDC(HDC hdc, int nSavedDC);

/* Additional text APIs */
BOOL    WINAPI GetCharWidth32A(HDC hdc, UINT iFirst, UINT iLast, int *lpBuffer);
COLORREF WINAPI GetBkColor(HDC hdc);
int     WINAPI GetBkMode(HDC hdc);
int     WINAPI GetTextFaceA(HDC hdc, int c, LPSTR lpName);
BOOL    WINAPI ExtTextOutA(HDC hdc, int x, int y, UINT options, const RECT *lprect,
                            LPCSTR lpString, UINT c, const INT *lpDx);
UINT    WINAPI GetTextAlign(HDC hdc);

/* =====================================================================
 * M8e — Missing GDI32 APIs
 * ===================================================================== */

/* DIB operations */
HBITMAP WINAPI CreateDIBSection(HDC hdc, const BITMAPINFO *lpbmi, UINT usage,
                                 void **ppvBits, HANDLE hSection, DWORD offset);
int     WINAPI StretchDIBits(HDC hdc, int xDest, int yDest, int DestWidth, int DestHeight,
                              int xSrc, int ySrc, int SrcWidth, int SrcHeight,
                              const void *lpBits, const BITMAPINFO *lpbmi,
                              UINT iUsage, DWORD rop);
int     WINAPI SetDIBitsToDevice(HDC hdc, int xDest, int yDest, DWORD w, DWORD h,
                                  int xSrc, int ySrc, UINT StartScan, UINT cLines,
                                  const void *lpvBits, const BITMAPINFO *lpbmi, UINT ColorUse);
int     WINAPI GetDIBits(HDC hdc, HBITMAP hbm, UINT start, UINT cLines,
                          LPVOID lpvBits, LPBITMAPINFO lpbmi, UINT usage);
int     WINAPI SetDIBits(HDC hdc, HBITMAP hbm, UINT start, UINT cLines,
                          const void *lpBits, const BITMAPINFO *lpbmi, UINT ColorUse);

/* Mapping modes */
int     WINAPI SetMapMode(HDC hdc, int iMode);
int     WINAPI GetMapMode(HDC hdc);
BOOL    WINAPI SetViewportOrgEx(HDC hdc, int x, int y, LPPOINT lppt);
BOOL    WINAPI GetViewportOrgEx(HDC hdc, LPPOINT lppt);
BOOL    WINAPI SetViewportExtEx(HDC hdc, int x, int y, LPSIZE lpsz);
BOOL    WINAPI GetViewportExtEx(HDC hdc, LPSIZE lpsz);
BOOL    WINAPI SetWindowOrgEx(HDC hdc, int x, int y, LPPOINT lppt);
BOOL    WINAPI GetWindowOrgEx(HDC hdc, LPPOINT lppt);
BOOL    WINAPI SetWindowExtEx(HDC hdc, int x, int y, LPSIZE lpsz);
BOOL    WINAPI GetWindowExtEx(HDC hdc, LPSIZE lpsz);
BOOL    WINAPI LPtoDP(HDC hdc, LPPOINT lppt, int c);
BOOL    WINAPI DPtoLP(HDC hdc, LPPOINT lppt, int c);

/* Arc primitives */
BOOL    WINAPI Arc(HDC hdc, int x1, int y1, int x2, int y2,
                    int x3, int y3, int x4, int y4);
BOOL    WINAPI Pie(HDC hdc, int left, int top, int right, int bottom,
                    int xr1, int yr1, int xr2, int yr2);
BOOL    WINAPI Chord(HDC hdc, int x1, int y1, int x2, int y2,
                      int x3, int y3, int x4, int y4);

/* Flood fill */
BOOL    WINAPI FloodFill(HDC hdc, int x, int y, COLORREF color);
BOOL    WINAPI ExtFloodFill(HDC hdc, int x, int y, COLORREF color, UINT fuFillType);
#define FLOODFILLBORDER  0
#define FLOODFILLSURFACE 1

/* Brush creation */
HBRUSH  WINAPI CreateBrushIndirect(const LOGBRUSH *plbrush);
HBRUSH  WINAPI CreatePatternBrush(HBITMAP hbm);
BOOL    WINAPI SetBrushOrgEx(HDC hdc, int x, int y, LPPOINT lppt);

/* Stretch mode */
int     WINAPI SetStretchBltMode(HDC hdc, int mode);
int     WINAPI GetStretchBltMode(HDC hdc);

/* Font */
BOOL    WINAPI GetCharABCWidthsA(HDC hdc, UINT wFirst, UINT wLast, void *lpABC);

/* Misc */
BOOL    WINAPI GdiFlush(void);
HRGN    WINAPI CreateRectRgnIndirect(const RECT *lprect);
HRGN    WINAPI CreateEllipticRgn(int x1, int y1, int x2, int y2);
BOOL    WINAPI FillRgn(HDC hdc, HRGN hrgn, HBRUSH hbr);
BOOL    WINAPI EqualRgn(HRGN hrgn1, HRGN hrgn2);
DWORD   WINAPI GetObjectType(HGDIOBJ h);
COLORREF WINAPI GetNearestColor(HDC hdc, COLORREF color);
BOOL    WINAPI SetPixelV(HDC hdc, int x, int y, COLORREF color);
HPEN    WINAPI CreatePenIndirect(const LOGPEN *plpen);

/* =====================================================================
 * M9a — Palette APIs
 * ===================================================================== */

/* =====================================================================
 * M9b: DEVMODE — Display device mode settings
 * ===================================================================== */

/* DEVMODEA.dmFields bit flags */
#define DM_BITSPERPEL       0x00040000L
#define DM_PELSWIDTH        0x00080000L
#define DM_PELSHEIGHT       0x00100000L
#define DM_DISPLAYFLAGS     0x00200000L
#define DM_DISPLAYFREQUENCY 0x00400000L

typedef struct {
    char  dmDeviceName[32];
    WORD  dmSpecVersion;
    WORD  dmDriverVersion;
    WORD  dmSize;
    WORD  dmDriverExtra;
    DWORD dmFields;
    /* Printer/display union — 44 bytes at offset 44.
     * Real Win95 uses a union here; we lay out the printer fields
     * so that the struct size and field offsets match the SDK. */
    short dmOrientation;
    short dmPaperSize;
    short dmPaperLength;
    short dmPaperWidth;
    short dmScale;
    short dmCopies;
    short dmDefaultSource;
    short dmPrintQuality;
    short dmColor;
    short dmDuplex;
    short dmYResolution;
    short dmTTOption;
    short dmCollate;
    char  dmFormName[32];
    WORD  dmLogPixels;
    DWORD dmBitsPerPel;
    DWORD dmPelsWidth;
    DWORD dmPelsHeight;
    DWORD dmDisplayFlags;
    DWORD dmDisplayFrequency;
} DEVMODEA, *PDEVMODEA, *LPDEVMODEA;

HPALETTE WINAPI CreatePalette(const LOGPALETTE *plpal);
HPALETTE WINAPI SelectPalette(HDC hdc, HPALETTE hPal, BOOL bForceBkgd);
UINT     WINAPI RealizePalette(HDC hdc);
UINT     WINAPI GetPaletteEntries(HPALETTE hpal, UINT iStart, UINT cEntries,
                                   LPPALETTEENTRY ppe);
UINT     WINAPI SetPaletteEntries(HPALETTE hpal, UINT iStart, UINT cEntries,
                                   const PALETTEENTRY *ppe);
UINT     WINAPI GetNearestPaletteIndex(HPALETTE hpal, COLORREF color);
BOOL     WINAPI AnimatePalette(HPALETTE hPal, UINT iStartIndex,
                                UINT cEntries, const PALETTEENTRY *ppe);
BOOL     WINAPI ResizePalette(HPALETTE hpal, UINT n);
UINT     WINAPI GetSystemPaletteEntries(HDC hdc, UINT iStart, UINT cEntries,
                                         LPPALETTEENTRY ppe);
UINT     WINAPI GetSystemPaletteUse(HDC hdc);


/* font enumeration (SDK) */
typedef int (CALLBACK *FONTENUMPROCA)(const LOGFONTA *lplf, const TEXTMETRICA *lptm, DWORD dwType, LPARAM lpData);
int WINAPI EnumFontFamiliesA(HDC hdc, LPCSTR lpszFamily, FONTENUMPROCA lpEnumFontFamProc, LPARAM lParam);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* _WINGDI_H */
