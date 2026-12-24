# Yolk desktop Objective-C extensions (#468)

Yolk's desktop toolkit needs protocols, constant strings, non-atomic retained
and copied properties, blocks, categories, fast enumeration and autorelease
pools. The compiler owns lowering and metadata. Yolk owns runtime registration,
allocation, lifetime, reflection, and guest acceptance. Target remains
little-endian x86-64 ELF LP64, manual reference counting.

The approved approach keeps the existing 48-byte module descriptor and the
yolk-1.0 spelling. A new runtime accepts old flags-zero modules, validates
feature flags against its enabled feature mask, and rejects unsupported bits
before publishing any object. Old runtimes already reject nonzero flags.
Separate fixed-size 40-byte extension records associate metadata arrays with
their owning module. A new runtime could instead use a separate version
spelling, but feature flags permit independent feature admission and preserve
the existing module stride. No foreign runtime libraries or symbols are used.

Feature bits are 1 protocols, 2 constant strings, 4 ownership properties,
8 blocks, 16 categories, 32 enumeration, 64 pools. Hook use marks the owning
module even if it has no classes or selector cells. A metadata feature has
a matching extension record in .yolk.objc.extension; protocols also use a
separate conformance record kind (0x100, requiring protocols). The runtime
validates counts, pointers, record sizes, version and feature membership
before constructing the class forest, then atomically publishes.

Protocols use named descriptors, inherited names and required/optional
instance/class method descriptions with the same encoding and hash rules as
v1 methods. Class and category conformance lists reference protocol names.
The compiler calls yolk_objc_get_protocol_v1(name) for a canonical protocol
handle. Declarations can reference a definition in another linked module.
Protocol lookup is an expression evaluated at runtime; a C file-scope
initializer requiring a constant address cannot use it.
Identically named definitions must agree. Categories contain target class,
category name, instance/class method lists and protocol conformance records;
duplicate method definitions are rejected before publication.

Strings use a writable static 32-byte object with isa, 32-bit immortal strong
count, 32-bit zero padding, pointer to NUL-terminated UTF-8 bytes and 64-bit
byte length (embedded NUL supported). A string record names the class
(-fconstant-string-class, default YolkConstantString) and points at the object.
The loader checks the class layout and initializes isa before any code runs.
The runtime treats the immortal count UINT32_MAX as special for retain/release.
No allocation or initialization call is emitted.

Non-atomic synthesized retain/copy setters call
yolk_objc_set_property_v1(receiver, signed byte offset, value, copy flag).
The runtime retains or copies the incoming value first, replaces the slot,
and releases the old value, allowing self-assignment and nil. Atomic retained
or copied properties diagnose. Ordinary value properties keep existing lowering.

Blocks reuse Clang's block literal, descriptor, capture, byref and invocation
layout. External class objects are yolk_objc_global_block_class_v1 and
yolk_objc_stack_block_class_v1. External helpers are
yolk_objc_block_object_assign_v1 and yolk_objc_block_object_dispose_v1, with the
usual block field flags and byref forwarding semantics. Runtime owns heap
copy, strong captures, reference counts, and Objective-C dispatch for block
objects. No Apple/GNU block globals or helper references. ARC remains disabled.
Block descriptors include signature and layout slots after any copy/dispose
helpers; the layout slot is null. Managed byref captures carry their ownership
in the copy/dispose helpers and the layout-kind flag, with no extended bitmap.

Enumeration uses the LP64 state {uint64_t state; id *items; uint64_t *mutations;
uint64_t extra[5];}, 16 item temporary storage, and Yolk's
yolk_objc_enumerate_v1(receiver,state,buffer,capacity) typed hook. Runtime
dispatches countByEnumeratingWithState:objects:count: using the declared ABI
and returns zero for nil. Mutation invokes yolk_objc_enumeration_mutation_v1.
Pool scopes call yolk_objc_pool_push_v1() and yolk_objc_pool_pop_v1(token)
with normal scope cleanup on returns and branches.

Feature flags provide the kernel's disable/admission mechanism. ARC,
Objective-C exceptions, boxed numbers and collection literals remain outside
this issue. Unsupported targets continue to diagnose. Qualification includes
IR, ELF sections/relocations, negative foreign-runtime symbols and diagnostic
rather than crash tests, plus regression checks for v1-only objects.
