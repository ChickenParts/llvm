# DOS32 flock availability

The native SDK exports `<sys/file.h>` and `flock` so applications can compile
and link. Valid lock and unlock requests return `ENOTSUP`: no DOS advisory-lock
provider has been qualified. This clears the stock build gate but does not
provide file locking. Invalid operations return `EINVAL` and invalid descriptors
return `EBADF`.

DOS INT 21h/5C offers mandatory exclusive byte-range locks, not shared advisory
locks. The pinned MS-DOS 6.22 guest without SHARE returns DOS error 1 for a
lock at offset 0x80000000. A future implementation needs a qualified provider,
a documented interoperable sentinel protocol, and contention and descriptor
lifetime tests. No successful lock or unlock is reported until then.
