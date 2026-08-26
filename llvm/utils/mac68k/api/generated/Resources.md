# Resource Manager API/ABI reference

> Generated from `api/catalog.d/Resources.*.json` by `api/modulegen.py`.

Exact-width compatibility types, constants, and Pascal stack-trap bridges for classic resource files and resource handles.

## Types

| Name | ABI form | Size | Alignment | Meaning |
|---|---|---:|---:|---|
| `ResType` | alias of `OSType` | 4 | 2 | Four-character resource type code. |
| `ResFileRefNum` | alias of `SInt16` | 2 | 2 | Resource Manager file reference number. |
| `ResourceID` | alias of `SInt16` | 2 | 2 | Signed 16-bit resource identifier. |
| `ResAttributes` | alias of `SInt16` | 2 | 2 | Resource or resource-map attribute bit set. |

## Constants

| Name | Value | Meaning |
|---|---:|---|
| `resSysHeap` | `0x40` | Load a resource into the system heap. |
| `resPurgeable` | `0x20` | Mark a loaded resource purgeable. |
| `resLocked` | `0x10` | Load a resource locked. |
| `resProtected` | `0x08` | Protect a resource from modification. |
| `resPreload` | `0x04` | Load a resource when its resource file opens. |
| `resChanged` | `0x02` | Record that a resource changed in memory. |
| `mapReadOnly` | `0x80` | Resource map is read-only. |
| `mapCompact` | `0x40` | Resource file needs compaction. |
| `mapChanged` | `0x20` | Resource map must be written at update time. |
| `resSysRefBit` | `7` | Bit number selecting a system versus local resource reference. |
| `resSysHeapBit` | `6` | Bit number for the system-heap resource attribute. |
| `resPurgeableBit` | `5` | Bit number for the purgeable resource attribute. |
| `resLockedBit` | `4` | Bit number for the locked resource attribute. |
| `resProtectedBit` | `3` | Bit number for the protected resource attribute. |
| `resPreloadBit` | `2` | Bit number for the preload resource attribute. |
| `resChangedBit` | `1` | Bit number for the changed resource attribute. |
| `mapReadOnlyBit` | `7` | Bit number for the read-only map attribute. |
| `mapCompactBit` | `6` | Bit number for the compact-map attribute. |
| `mapChangedBit` | `5` | Bit number for the changed-map attribute. |
| `kResFileNotOpened` | `-1` | Resource-file open failure result. |
| `kSystemResFile` | `0` | Resource-file reference for the System file. |

## Routines

| Routine | Trap | Stack ABI | Availability | Summary |
|---|---|---|---|---|
| `ResFileRefNum InitResources(void)` | `0xA995` | Pascal stack (word result slot), callee pop; trap 0xA995 | System 1.0 | Initializes the Resource Manager and opens the application resource file. |
| `ResFileRefNum CurResFile(void)` | `0xA994` | Pascal stack (word result slot), callee pop; trap 0xA994 | System 1.0 | Returns the current resource-file reference number. |
| `OSErr ResError(void)` | `0xA9AF` | Pascal stack (word result slot), callee pop; trap 0xA9AF | System 1.0 | Returns the most recent Resource Manager error. |
| `void UseResFile(ResFileRefNum refNum)` | `0xA998` | Pascal stack (refNum:ResFileRefNum word), callee pop; trap 0xA998 | System 1.0 | Makes an open resource file current. |
| `void CloseResFile(ResFileRefNum refNum)` | `0xA99A` | Pascal stack (refNum:ResFileRefNum word), callee pop; trap 0xA99A | System 1.0 | Closes an open resource file. |
| `void SetResLoad(Boolean load)` | `0xA99B` | Pascal stack (load:Boolean word), callee pop; trap 0xA99B | System 1.0 | Enables or disables automatic resource loading. |
| `SInt16 CountTypes(void)` | `0xA99E` | Pascal stack (word result slot), callee pop; trap 0xA99E | System 1.0 | Counts resource types visible through the current resource chain. |
| `SInt16 CountResources(ResType theType)` | `0xA99C` | Pascal stack (word result slot, theType:ResType long), callee pop; trap 0xA99C | System 1.0 | Counts resources of a type visible through the current resource chain. |
| `Handle GetIndResource(ResType theType, SInt16 index)` | `0xA99D` | Pascal stack (long result slot, theType:ResType long, index:SInt16 word), callee pop; trap 0xA99D | System 1.0 | Returns a resource by one-based index within a type. |
| `Handle GetResource(ResType theType, ResourceID theID)` | `0xA9A0` | Pascal stack (long result slot, theType:ResType long, theID:ResourceID word), callee pop; trap 0xA9A0 | System 1.0 | Finds a resource by type and ID through the current resource chain. |
| `Handle Get1Resource(ResType theType, ResourceID theID)` | `0xA81F` | Pascal stack (long result slot, theType:ResType long, theID:ResourceID word), callee pop; trap 0xA81F | System 1.0 | Finds a resource by type and ID only in the current resource file. |
| `Handle GetNamedResource(ResType theType, ConstStr255Param name)` | `0xA9A1` | Pascal stack (long result slot, theType:ResType long, name:ConstStr255Param long), callee pop; trap 0xA9A1 | System 1.0 | Finds a named resource through the current resource chain. |
| `Handle Get1NamedResource(ResType theType, ConstStr255Param name)` | `0xA820` | Pascal stack (long result slot, theType:ResType long, name:ConstStr255Param long), callee pop; trap 0xA820 | System 1.0 | Finds a named resource only in the current resource file. |
| `void LoadResource(Handle theResource)` | `0xA9A2` | Pascal stack (theResource:Handle long), callee pop; trap 0xA9A2 | System 1.0 | Loads a resource handle if its data is not resident. |
| `void ReleaseResource(Handle theResource)` | `0xA9A3` | Pascal stack (theResource:Handle long), callee pop; trap 0xA9A3 | System 1.0 | Releases a Resource Manager-owned resource handle. |
| `void DetachResource(Handle theResource)` | `0xA992` | Pascal stack (theResource:Handle long), callee pop; trap 0xA992 | System 1.0 | Removes a resource handle from Resource Manager ownership without disposing it. |
| `ResFileRefNum HomeResFile(Handle theResource)` | `0xA9A4` | Pascal stack (word result slot, theResource:Handle long), callee pop; trap 0xA9A4 | System 1.0 | Returns the resource file containing a resource. |
| `ResAttributes GetResAttrs(Handle theResource)` | `0xA9A6` | Pascal stack (word result slot, theResource:Handle long), callee pop; trap 0xA9A6 | System 1.0 | Returns the attributes of a resource. |
| `void SetResAttrs(Handle theResource, ResAttributes attrs)` | `0xA9A7` | Pascal stack (theResource:Handle long, attrs:ResAttributes word), callee pop; trap 0xA9A7 | System 1.0 | Changes the in-memory attributes of a resource. |
| `void ChangedResource(Handle theResource)` | `0xA9AA` | Pascal stack (theResource:Handle long), callee pop; trap 0xA9AA | System 1.0 | Marks a resource as changed so an update writes it. |
| `void RemoveResource(Handle theResource)` | `0xA9AD` | Pascal stack (theResource:Handle long), callee pop; trap 0xA9AD | System 1.0 | Removes a resource entry from its resource map. |
| `void UpdateResFile(ResFileRefNum refNum)` | `0xA999` | Pascal stack (refNum:ResFileRefNum word), callee pop; trap 0xA999 | System 1.0 | Writes changed resources and map information to a resource file. |
| `void WriteResource(Handle theResource)` | `0xA9B0` | Pascal stack (theResource:Handle long), callee pop; trap 0xA9B0 | System 1.0 | Writes one changed resource to disk. |
| `Size GetResourceSizeOnDisk(Handle theResource)` | `0xA9A5` | Pascal stack (long result slot, theResource:Handle long), callee pop; trap 0xA9A5 | System 1.0 | Returns the resource data size stored in its resource file. |
| `Size GetMaxResourceSize(Handle theResource)` | `0xA821` | Pascal stack (long result slot, theResource:Handle long), callee pop; trap 0xA821 | System 1.0 | Returns the largest size to which a resource can grow in place. |

## References

### `inside-macintosh-resource-manager` — Inside Macintosh: More Macintosh Toolbox Essentials, 1993 edition, Resource Manager chapters

Publisher: Apple Computer, Inc..

Behavioral reference for resource maps, search order, attributes, and handle ownership.

### `universal-interfaces-2.2-resources` — Universal Interfaces 2.2: Resources.h, Universal Interfaces 2.2, 2.2/Interfaces/CIncludes/Resources.h at revision 328d38f2b72b2d4ceda30170eea32ca6b9de218a

Publisher: Apple Computer, Inc..

Interface reference used for names, signatures, constants, and inline trap words.
