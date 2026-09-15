; The runtime driver is kept in start.S so the caller compiles one
; preprocessed 8086 source and cannot accidentally link two _start symbols.
; This file remains as the named boot-side source required by the fixture
; contract.  start.S contains the recording old vector, capture_state,
; foreign-segment setup, flags seed, stack sentinels, and boot signature.
;
; The implementation uses explicit wrapped word accesses and adjacent
; segment/stack transitions.  It intentionally avoids bulk string copies and
; instructions newer than the 8086.
