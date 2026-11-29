# DOS32 time API

`clock_getres` supports the same clock IDs as `clock_gettime`: DOS realtime has
10 ms resolution, and the BIOS-tick monotonic clock reports 54,925,402 ns
(the tick duration rounded up). A null result pointer is accepted.

`sleep` uses the monotonic clock and yields to the optional cooperative
scheduler at each wait point. It returns the unslept seconds rounded up after
an interrupt and does not form an overflowing absolute deadline. Without the
optional scheduler it uses the same polling strategy as DOS32 `poll`.

`clock` returns `(clock_t)-1` with `ENOTSUP`; the available DOS wall and BIOS
clocks do not measure process CPU time.
