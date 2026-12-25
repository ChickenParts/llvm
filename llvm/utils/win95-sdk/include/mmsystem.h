// Part of the LLVM Project, under the Apache License v2.0 with LLVM Exceptions.
// SPDX-License-Identifier: Apache-2.0 WITH LLVM-exception
// Portions adapted from Chicago, copyright (c) 2025-2026 Bryce Lanham, et al.
// See LICENSE-Chicago.txt for the NCSA license of those portions.

/* mmsystem.h — Multimedia API definitions
 *
 * Shared header for Chicago Win32 applications.
 * Provides WINMM.DLL types, constants, and function prototypes.
 */

#ifndef _MMSYSTEM_H
#define _MMSYSTEM_H

#include <windef.h>
#ifdef __cplusplus
extern "C" {
#endif

/* Win32 pointer-width types (32-bit) */
#ifndef DWORD_PTR
typedef DWORD DWORD_PTR;
#endif

typedef HANDLE HWAVEOUT;
typedef UINT   MMRESULT;
typedef UINT   MCIDEVICEID;

/* MMRESULT codes */
#define MMSYSERR_NOERROR     0
#define MMSYSERR_ERROR       1

/* MCI messages */
#define MCI_SET              0x080D
#define MCI_WHERE            0x0843
#define MCI_SET_TIME_FORMAT  0x00000400L
#define MCI_FORMAT_MILLISECONDS 0
#define MCI_OPEN             0x0803
#define MCI_CLOSE            0x0804
#define MCI_PLAY             0x0806
#define MCI_SEEK             0x0807
#define MCI_STOP             0x0808
#define MCI_PAUSE            0x0809
#define MCI_INFO             0x080A
#define MCI_GETDEVCAPS       0x080B
#define MCI_STATUS           0x0814
#define MCI_RESUME           0x0855

/* MCI flags */
#define MCI_NOTIFY           0x00000001L
#define MCI_WAIT             0x00000002L
#define MCI_FROM             0x00000004L
#define MCI_TO               0x00000008L

/* MCI_OPEN flags */
#define MCI_OPEN_SHAREABLE   0x00000100L
#define MCI_OPEN_ELEMENT     0x00000200L
#define MCI_OPEN_ALIAS       0x00000400L
#define MCI_OPEN_ELEMENT_ID  0x00000800L
#define MCI_OPEN_TYPE_ID     0x00001000L
#define MCI_OPEN_TYPE        0x00002000L

/* MCI device types (subset) */
#define MCI_DEVTYPE_VCR                 513
#define MCI_DEVTYPE_VIDEODISC           514
#define MCI_DEVTYPE_OVERLAY             515
#define MCI_DEVTYPE_CD_AUDIO            516
#define MCI_DEVTYPE_DAT                 517
#define MCI_DEVTYPE_SCANNER             518
#define MCI_DEVTYPE_ANIMATION           519
#define MCI_DEVTYPE_DIGITAL_VIDEO       520
#define MCI_DEVTYPE_OTHER               521
#define MCI_DEVTYPE_WAVEFORM_AUDIO      522
#define MCI_DEVTYPE_SEQUENCER           523

#define MCI_DEVTYPE_FIRST               MCI_DEVTYPE_VCR
#define MCI_DEVTYPE_LAST                MCI_DEVTYPE_SEQUENCER

/* String aliases commonly used with MCI_OPEN_TYPE */
#define MCI_DEVTYPE_WAVEAUDIO           MCI_DEVTYPE_WAVEFORM_AUDIO
#define MCI_DEVTYPE_AVIVIDEO            MCI_DEVTYPE_DIGITAL_VIDEO

/* MCI_SET flags and time formats */
#define MCI_FORMAT_FRAMES       3

/* MCI_SEEK flags */
#define MCI_SEEK_TO_START    0x00000100L
#define MCI_SEEK_TO_END      0x00000200L

/* MCI_STATUS flags/items */
#define MCI_STATUS_ITEM      0x00000100L
#define MCI_STATUS_START     0x00000200L
#define MCI_STATUS_LENGTH    0x00000001L
#define MCI_STATUS_POSITION  0x00000002L
#define MCI_STATUS_NUMBER_OF_TRACKS 0x00000003L
#define MCI_STATUS_MODE      0x00000004L
#define MCI_STATUS_MEDIA_PRESENT 0x00000005L
#define MCI_STATUS_TIME_FORMAT 0x00000006L
#define MCI_STATUS_READY     0x00000007L

/* MCI mode values */
#define MCI_MODE_NOT_READY   0x0000020CL
#define MCI_MODE_STOP        0x0000020DL
#define MCI_MODE_PLAY        0x0000020EL
#define MCI_MODE_RECORD      0x0000020FL
#define MCI_MODE_SEEK        0x00000210L
#define MCI_MODE_PAUSE       0x00000211L
#define MCI_MODE_OPEN        0x00000212L

/* MM_MCINOTIFY message and status values */
#define MM_MCINOTIFY         0x03B9
#define MCI_NOTIFY_SUCCESSFUL 0x0001
#define MCI_NOTIFY_SUPERSEDED 0x0002
#define MCI_NOTIFY_ABORTED    0x0004
#define MCI_NOTIFY_FAILURE    0x0008

/* Selected MCIERR values */
#define MCIERR_BASE                  256
#define MCIERR_INVALID_DEVICE_ID     (MCIERR_BASE + 1)
#define MCIERR_UNRECOGNIZED_KEYWORD  (MCIERR_BASE + 3)
#define MCIERR_UNRECOGNIZED_COMMAND  (MCIERR_BASE + 5)
#define MCIERR_HARDWARE              (MCIERR_BASE + 6)
#define MCIERR_INVALID_DEVICE_NAME   (MCIERR_BASE + 7)
#define MCIERR_OUT_OF_MEMORY         (MCIERR_BASE + 8)
#define MCIERR_DEVICE_OPEN           (MCIERR_BASE + 9)
#define MCIERR_CANNOT_LOAD_DRIVER    (MCIERR_BASE + 10)
#define MCIERR_MISSING_COMMAND_STRING (MCIERR_BASE + 11)
#define MCIERR_PARAM_OVERFLOW        (MCIERR_BASE + 12)
#define MCIERR_MISSING_STRING_ARGUMENT (MCIERR_BASE + 13)
#define MCIERR_BAD_INTEGER           (MCIERR_BASE + 14)
#define MCIERR_PARSER_INTERNAL       (MCIERR_BASE + 15)
#define MCIERR_DRIVER_INTERNAL       (MCIERR_BASE + 16)
#define MCIERR_MISSING_PARAMETER     (MCIERR_BASE + 17)
#define MCIERR_UNSUPPORTED_FUNCTION  (MCIERR_BASE + 18)
#define MCIERR_FILE_NOT_FOUND        (MCIERR_BASE + 19)
#define MCIERR_DEVICE_NOT_READY      (MCIERR_BASE + 20)
#define MCIERR_INTERNAL              (MCIERR_BASE + 21)
#define MCIERR_DRIVER                (MCIERR_BASE + 22)
#define MCIERR_CANNOT_USE_ALL        (MCIERR_BASE + 23)
#define MCIERR_MULTIPLE              (MCIERR_BASE + 24)
#define MCIERR_EXTENSION_NOT_FOUND   (MCIERR_BASE + 25)
#define MCIERR_OUTOFRANGE            (MCIERR_BASE + 26)
#define MCIERR_FLAGS_NOT_COMPATIBLE  (MCIERR_BASE + 28)
#define MCIERR_FILE_NOT_SAVED        (MCIERR_BASE + 30)
#define MCIERR_DEVICE_TYPE_REQUIRED  (MCIERR_BASE + 31)
#define MCIERR_DEVICE_LOCKED         (MCIERR_BASE + 32)
#define MCIERR_DUPLICATE_ALIAS       (MCIERR_BASE + 33)
#define MCIERR_BAD_CONSTANT          (MCIERR_BASE + 34)
#define MCIERR_MUST_USE_SHAREABLE    (MCIERR_BASE + 35)
#define MCIERR_MISSING_DEVICE_NAME   (MCIERR_BASE + 36)
#define MCIERR_BAD_TIME_FORMAT       (MCIERR_BASE + 37)
#define MCIERR_NO_CLOSING_QUOTE      (MCIERR_BASE + 38)
#define MCIERR_DUPLICATE_FLAGS       (MCIERR_BASE + 39)
#define MCIERR_INVALID_FILE          (MCIERR_BASE + 40)

#pragma pack(push, 1)
typedef struct {
    DWORD_PTR   dwCallback;
    MCIDEVICEID wDeviceID;
    LPCSTR      lpstrDeviceType;
    LPCSTR      lpstrElementName;
    LPCSTR      lpstrAlias;
} MCI_OPEN_PARMSA, *LPMCI_OPEN_PARMSA;

typedef struct {
    DWORD_PTR dwCallback;
    DWORD     dwFrom;
    DWORD     dwTo;
} MCI_PLAY_PARMS, *LPMCI_PLAY_PARMS;

typedef struct {
    DWORD_PTR dwCallback;
    DWORD     dwTo;
} MCI_SEEK_PARMS, *LPMCI_SEEK_PARMS;

typedef struct {
    DWORD_PTR dwCallback;
    DWORD dwTimeFormat;
    DWORD dwAudio;
} MCI_SET_PARMS, *LPMCI_SET_PARMS;

typedef struct {
    DWORD_PTR dwCallback;
    DWORD_PTR dwReturn;
    DWORD     dwItem;
    DWORD     dwTrack;
} MCI_STATUS_PARMS, *LPMCI_STATUS_PARMS;

typedef struct {
    DWORD_PTR dwCallback;
    LPSTR     lpstrReturn;
    DWORD     dwRetSize;
} MCI_INFO_PARMSA, *LPMCI_INFO_PARMSA;

typedef struct {
    DWORD_PTR dwCallback;
    DWORD     dwReturn;
    DWORD     dwItem;
} MCI_GETDEVCAPS_PARMS, *LPMCI_GETDEVCAPS_PARMS;

typedef struct {
    DWORD_PTR dwCallback;
} MCI_GENERIC_PARMS, *LPMCI_GENERIC_PARMS;
#pragma pack(pop)

/* WAVEFORMATEX */
#define WAVE_FORMAT_PCM 1

#pragma pack(push, 1)
typedef struct {
    WORD  wFormatTag;
    WORD  nChannels;
    DWORD nSamplesPerSec;
    DWORD nAvgBytesPerSec;
    WORD  nBlockAlign;
    WORD  wBitsPerSample;
    WORD  cbSize;
} WAVEFORMATEX, *LPWAVEFORMATEX;
#pragma pack(pop)

/* WAVEOUTCAPSA */
typedef struct {
    WORD  wMid;
    WORD  wPid;
    DWORD vDriverVersion;
    char  szPname[32];
    DWORD dwFormats;
    WORD  wChannels;
    WORD  wReserved1;
    DWORD dwSupport;
} WAVEOUTCAPSA, *LPWAVEOUTCAPSA;

/* WAVEHDR */
#define WHDR_DONE       0x00000001
#define WHDR_PREPARED   0x00000002
#define WHDR_INQUEUE    0x00000010

typedef struct wavehdr_tag {
    void  *lpData;
    DWORD  dwBufferLength;
    DWORD  dwBytesRecorded;
    DWORD  dwUser;
    DWORD  dwFlags;
    DWORD  dwLoops;
    struct wavehdr_tag *lpNext;
    DWORD  reserved;
} WAVEHDR, *LPWAVEHDR;

/* Callback constants */
#define CALLBACK_NULL     0x00000000
#define CALLBACK_WINDOW   0x00010000
#define CALLBACK_FUNCTION 0x00030000
#define WAVE_ALLOWSYNC    0x00000002

/* PlaySound / sndPlaySound flags */
#define SND_SYNC        0x0000
#define SND_ASYNC       0x0001
#define SND_NODEFAULT   0x0002
#define SND_MEMORY      0x0004
#define SND_LOOP        0x0008
#define SND_NOSTOP      0x0010
#define SND_PURGE       0x0040
#define SND_FILENAME    0x00020000

/* =====================================================================
 * MIDI types and constants
 * ===================================================================== */

typedef HANDLE HMIDIOUT;
typedef HMIDIOUT *LPHMIDIOUT;
typedef HANDLE HMIDIIN;

/* MIDIOUTCAPSA */
typedef struct {
    WORD  wMid;
    WORD  wPid;
    DWORD vDriverVersion;
    char  szPname[32];
    WORD  wTechnology;
    WORD  wVoices;
    WORD  wNotes;
    WORD  wChannelMask;
    DWORD dwSupport;
} MIDIOUTCAPSA, *LPMIDIOUTCAPSA;

/* MIDI technology types */
#define MOD_MIDIPORT    1
#define MOD_SYNTH       2
#define MOD_SQSYNTH     3
#define MOD_FMSYNTH     4
#define MOD_MAPPER      5

/* MIDI mapper device ID */
#define MIDI_MAPPER     ((UINT)-1)

/* MIDI error codes */
#define MIDIERR_BASE            64
#define MIDIERR_UNPREPARED      (MIDIERR_BASE + 0)
#define MIDIERR_STILLPLAYING    (MIDIERR_BASE + 1)
#define MIDIERR_NOMAP           (MIDIERR_BASE + 2)
#define MIDIERR_NOTREADY        (MIDIERR_BASE + 3)
#define MIDIERR_NODEVICE        (MIDIERR_BASE + 4)
#define MIDIERR_INVALIDSETUP    (MIDIERR_BASE + 5)

/* MIDI callback messages */
#define MOM_OPEN    0x3C7
#define MOM_CLOSE   0x3C8
#define MOM_DONE    0x3C9

/* MCI string interface */
DWORD     WINAPI mciSendStringA(LPCSTR lpszCommand, LPSTR lpszReturnString,
                                UINT cchReturn, HANDLE hwndCallback);
BOOL      WINAPI mciGetErrorStringA(DWORD fdwError, LPSTR lpszErrorText, UINT cchErrorText);

/* Function declarations */
UINT      WINAPI waveOutGetNumDevs(void);
MMRESULT  WINAPI waveOutGetDevCapsA(UINT uDeviceID, LPWAVEOUTCAPSA lpCaps, UINT cbCaps);
MMRESULT  WINAPI waveOutOpen(HWAVEOUT *phwo, UINT uDeviceID, LPWAVEFORMATEX lpFormat,
                              DWORD dwCallback, DWORD dwInstance, DWORD fdwOpen);
MMRESULT  WINAPI waveOutClose(HWAVEOUT hwo);
MMRESULT  WINAPI waveOutPrepareHeader(HWAVEOUT hwo, LPWAVEHDR lpWaveHdr, UINT cbWaveHdr);
MMRESULT  WINAPI waveOutWrite(HWAVEOUT hwo, LPWAVEHDR lpWaveHdr, UINT cbWaveHdr);
MMRESULT  WINAPI waveOutReset(HWAVEOUT hwo);
BOOL      WINAPI PlaySoundA(LPCSTR pszSound, HMODULE hmod, DWORD fdwSound);
BOOL      WINAPI sndPlaySoundA(LPCSTR pszSound, UINT fuSound);
DWORD     WINAPI timeGetTime(void);
UINT      WINAPI timeSetEvent(UINT uDelay, UINT uResolution,
                               void *lpTimeProc, DWORD dwUser, UINT fuEvent);
MMRESULT  WINAPI timeKillEvent(UINT uTimerID);
MMRESULT  WINAPI timeBeginPeriod(UINT uPeriod);
MMRESULT  WINAPI timeEndPeriod(UINT uPeriod);
MMRESULT  WINAPI timeGetDevCaps(void *ptc, UINT cbtc);
DWORD     WINAPI mciSendCommandA(MCIDEVICEID wDeviceID, UINT uMsg, DWORD dwParam1, DWORD dwParam2);

/* midiOut functions */
UINT      WINAPI midiOutGetNumDevs(void);
MMRESULT  WINAPI midiOutGetDevCapsA(UINT uDeviceID, LPMIDIOUTCAPSA lpCaps, UINT cbCaps);
MMRESULT  WINAPI midiOutOpen(LPHMIDIOUT phmo, UINT uDeviceID,
                              DWORD dwCallback, DWORD dwInstance, DWORD fdwOpen);
MMRESULT  WINAPI midiOutShortMsg(HMIDIOUT hmo, DWORD dwMsg);
MMRESULT  WINAPI midiOutClose(HMIDIOUT hmo);
MMRESULT  WINAPI midiOutReset(HMIDIOUT hmo);

/* ---- Audio mixer (the Win32 mixer API; the SDK's unnamed unions are C11 anonymous unions here: mixerOpen with CALLBACK_WINDOW, line / control queries, details) ---- */
typedef HANDLE HMIXER;
typedef HMIXER *LPHMIXER;
typedef HANDLE HMIXEROBJ;

#define MIXER_SHORT_NAME_CHARS   16
#define MIXER_LONG_NAME_CHARS    64

#define MM_MIXM_LINE_CHANGE      0x3D0     /* to a CALLBACK_WINDOW: wParam = HMIXER, lParam = line id */
#define MM_MIXM_CONTROL_CHANGE   0x3D1     /* to a CALLBACK_WINDOW: wParam = HMIXER, lParam = control id */

#define MIXER_OBJECTF_HANDLE     0x80000000L
#define MIXER_OBJECTF_MIXER      0x00000000L
#define MIXER_OBJECTF_HMIXER     (MIXER_OBJECTF_HANDLE | MIXER_OBJECTF_MIXER)

#define MIXER_GETLINEINFOF_DESTINATION     0x00000000L
#define MIXER_GETLINEINFOF_SOURCE          0x00000001L
#define MIXER_GETLINEINFOF_LINEID          0x00000002L
#define MIXER_GETLINEINFOF_COMPONENTTYPE   0x00000003L
#define MIXER_GETLINEINFOF_TARGETTYPE      0x00000004L

#define MIXER_GETLINECONTROLSF_ALL         0x00000000L
#define MIXER_GETLINECONTROLSF_ONEBYID     0x00000001L
#define MIXER_GETLINECONTROLSF_ONEBYTYPE   0x00000002L

#define MIXER_GETCONTROLDETAILSF_VALUE     0x00000000L
#define MIXER_GETCONTROLDETAILSF_LISTTEXT  0x00000001L
#define MIXER_SETCONTROLDETAILSF_VALUE     0x00000000L

#define MIXERLINE_COMPONENTTYPE_DST_FIRST     0x00000000L
#define MIXERLINE_COMPONENTTYPE_DST_SPEAKERS  (MIXERLINE_COMPONENTTYPE_DST_FIRST + 4)

#define MIXERCONTROL_CT_CLASS_SWITCH       0x20000000L
#define MIXERCONTROL_CT_SC_SWITCH_BOOLEAN  0x00000000L
#define MIXERCONTROL_CT_UNITS_BOOLEAN      0x00010000L
#define MIXERCONTROL_CONTROLTYPE_BOOLEAN   (MIXERCONTROL_CT_CLASS_SWITCH | MIXERCONTROL_CT_SC_SWITCH_BOOLEAN | MIXERCONTROL_CT_UNITS_BOOLEAN)
#define MIXERCONTROL_CONTROLTYPE_MUTE      (MIXERCONTROL_CONTROLTYPE_BOOLEAN + 2)

typedef struct tagMIXERCAPSA {
    WORD  wMid;
    WORD  wPid;
    DWORD vDriverVersion;
    char  szPname[32];
    DWORD fdwSupport;
    DWORD cDestinations;
} MIXERCAPSA, *LPMIXERCAPSA;

typedef struct tagMIXERLINEA {
    DWORD cbStruct;
    DWORD dwDestination;
    DWORD dwSource;
    DWORD dwLineID;
    DWORD fdwLine;
    DWORD dwUser;
    DWORD dwComponentType;
    DWORD cChannels;
    DWORD cConnections;
    DWORD cControls;
    char  szShortName[MIXER_SHORT_NAME_CHARS];
    char  szName[MIXER_LONG_NAME_CHARS];
    struct {
        DWORD dwType;
        DWORD dwDeviceID;
        WORD  wMid;
        WORD  wPid;
        DWORD vDriverVersion;
        char  szPname[32];
    } Target;
} MIXERLINEA, *LPMIXERLINEA;

typedef struct tagMIXERCONTROLA {
    DWORD cbStruct;
    DWORD dwControlID;
    DWORD dwControlType;
    DWORD fdwControl;
    DWORD cMultipleItems;
    char  szShortName[MIXER_SHORT_NAME_CHARS];
    char  szName[MIXER_LONG_NAME_CHARS];
    union {
        struct { LONG lMinimum, lMaximum; };
        struct { DWORD dwMinimum, dwMaximum; };
        DWORD dwReserved[6];
    } Bounds;
    union {
        DWORD cSteps;
        DWORD cbCustomData;
        DWORD dwReserved[6];
    } Metrics;
} MIXERCONTROLA, *LPMIXERCONTROLA;

typedef struct tagMIXERLINECONTROLSA {
    DWORD cbStruct;
    DWORD dwLineID;
    union {
        DWORD dwControlID;      /* MIXER_GETLINECONTROLSF_ONEBYID */
        DWORD dwControlType;    /* MIXER_GETLINECONTROLSF_ONEBYTYPE */
    };
    DWORD cControls;
    DWORD cbmxctrl;
    LPMIXERCONTROLA pamxctrl;
} MIXERLINECONTROLSA, *LPMIXERLINECONTROLSA;

typedef struct tMIXERCONTROLDETAILS {
    DWORD cbStruct;
    DWORD dwControlID;
    DWORD cChannels;
    union {
        HWND  hwndOwner;
        DWORD cMultipleItems;
    };
    DWORD cbDetails;
    void *paDetails;
} MIXERCONTROLDETAILS, *LPMIXERCONTROLDETAILS;

typedef struct tMIXERCONTROLDETAILS_BOOLEAN {
    LONG fValue;
} MIXERCONTROLDETAILS_BOOLEAN, *LPMIXERCONTROLDETAILS_BOOLEAN;

UINT      WINAPI mixerGetNumDevs(void);
MMRESULT  WINAPI mixerGetDevCapsA(UINT uMxId, LPMIXERCAPSA pmxcaps, UINT cbmxcaps);
MMRESULT  WINAPI mixerOpen(LPHMIXER phmx, UINT uMxId, DWORD dwCallback, DWORD dwInstance, DWORD fdwOpen);
MMRESULT  WINAPI mixerClose(HMIXER hmx);
MMRESULT  WINAPI mixerGetLineInfoA(HMIXEROBJ hmxobj, LPMIXERLINEA pmxl, DWORD fdwInfo);
MMRESULT  WINAPI mixerGetLineControlsA(HMIXEROBJ hmxobj, LPMIXERLINECONTROLSA pmxlc, DWORD fdwControls);
MMRESULT  WINAPI mixerGetControlDetailsA(HMIXEROBJ hmxobj, LPMIXERCONTROLDETAILS pmxcd, DWORD fdwDetails);
MMRESULT  WINAPI mixerSetControlDetails(HMIXEROBJ hmxobj, LPMIXERCONTROLDETAILS pmxcd, DWORD fdwDetails);

#ifdef __cplusplus
} /* extern "C" */
#endif

#endif /* _MMSYSTEM_H */
