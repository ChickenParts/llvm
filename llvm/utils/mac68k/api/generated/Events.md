# Event Manager API/ABI reference

> Generated from `api/catalog.d/Events.*.json` by `api/modulegen.py`.

Exact-width event records, masks, modifier constants, callback types, and Pascal stack-trap bridges for the classic Macintosh application event loop.

## Types

| Name | ABI form | Size | Alignment | Meaning |
|---|---|---:|---:|---|
| `EventKind` | alias of `UInt16` | 2 | 2 | Classic Event Manager event code. |
| `EventMask` | alias of `UInt16` | 2 | 2 | Bit mask selecting classes of events. |
| `EventModifiers` | alias of `UInt16` | 2 | 2 | Keyboard, mouse-button, and activation modifier bits attached to an event. |
| `FKEYUPP` | alias of `FKEYProcPtr` | 4 | 2 | Non-CFM 68K function-key procedure pointer. |
| `EventRecordPtr` | EventRecord * | 4 | 2 | Writable pointer to an EventRecord. |
| `ConstEventRecordPtr` | const EventRecord * | 4 | 2 | Read-only pointer to an EventRecord. |
| `KeyMapPtr` | UInt32 * | 4 | 2 | Pointer to the first word of a four-word keyboard bitmap. |
| `ConstVoidPtr` | const void * | 4 | 2 | Read-only untyped pointer used by keyboard translation tables. |
| `UInt32Ptr` | UInt32 * | 4 | 2 | Writable pointer to a 32-bit Event Manager state value. |
| `KeyMap` | UInt32[4] | 16 | 2 | 128-bit bitmap containing the current state of all virtual keys. |
| `EventRecord` | record | 16 | 2 | Classic Event Manager record containing the event kind, message, timestamp, location, and modifiers. |
| `FKEYProcPtr` | pascal void (void) | 4 | 2 | Pascal callback used by classic function-key resources. |

### `EventRecord` layout

Classic Event Manager record containing the event kind, message, timestamp, location, and modifiers.

| Offset | Field | Type |
|---:|---|---|
| 0 | `what` | `EventKind` |
| 2 | `message` | `UInt32` |
| 6 | `when` | `UInt32` |
| 10 | `where` | `Point` |
| 14 | `modifiers` | `EventModifiers` |

## Constants

| Name | Value | Meaning |
|---|---:|---|
| `nullEvent` | `0` | No event is available. |
| `mouseDown` | `1` | Mouse button press event. |
| `mouseUp` | `2` | Mouse button release event. |
| `keyDown` | `3` | Key press event. |
| `keyUp` | `4` | Key release event. |
| `autoKey` | `5` | Repeated-key event. |
| `updateEvt` | `6` | Window update event. |
| `diskEvt` | `7` | Disk insertion event. |
| `activateEvt` | `8` | Window activation event. |
| `osEvt` | `15` | Operating-system event. |
| `kHighLevelEvent` | `23` | High-level event, including Apple events. |
| `mDownMask` | `0x0002` | Select mouse-button press events. |
| `mUpMask` | `0x0004` | Select mouse-button release events. |
| `keyDownMask` | `0x0008` | Select key press events. |
| `keyUpMask` | `0x0010` | Select key release events. |
| `autoKeyMask` | `0x0020` | Select repeated-key events. |
| `updateMask` | `0x0040` | Select window update events. |
| `diskMask` | `0x0080` | Select disk insertion events. |
| `activMask` | `0x0100` | Select window activation events. |
| `highLevelEventMask` | `0x0400` | Select high-level events. |
| `osMask` | `0x8000` | Select operating-system events. |
| `everyEvent` | `0xFFFF` | Select every classic event class. |
| `charCodeMask` | `0x000000FFUL` | Mask selecting the character code in a key-event message. |
| `keyCodeMask` | `0x0000FF00UL` | Mask selecting the virtual-key code in a key-event message. |
| `adbAddrMask` | `0x00FF0000UL` | Mask selecting the ADB address in an event message. |
| `osEvtMessageMask` | `0xFF000000UL` | Mask selecting the operating-system event subtype. |
| `mouseMovedMessage` | `0x00FA` | Operating-system message code for mouse movement. |
| `suspendResumeMessage` | `1` | Operating-system message code for suspend and resume. |
| `resumeFlag` | `1` | Message flag distinguishing resume from suspend. |
| `convertClipboardFlag` | `2` | Resume-message flag indicating clipboard conversion. |
| `activeFlag` | `0x0001` | Activation-state modifier. |
| `btnState` | `0x0080` | Mouse-button state modifier. |
| `cmdKey` | `0x0100` | Command-key modifier. |
| `shiftKey` | `0x0200` | Shift-key modifier. |
| `alphaLock` | `0x0400` | Caps Lock modifier. |
| `optionKey` | `0x0800` | Option-key modifier. |
| `controlKey` | `0x1000` | Control-key modifier. |
| `rightShiftKey` | `0x2000` | Right Shift modifier. |
| `rightOptionKey` | `0x4000` | Right Option modifier. |
| `rightControlKey` | `0x8000` | Right Control modifier. |

## Routines

| Routine | Trap | Stack ABI | Availability | Summary |
|---|---|---|---|---|
| `Boolean GetNextEvent(EventMask eventMask, EventRecordPtr theEvent)` | `0xA970` | Pascal stack (word result slot, eventMask:EventMask word, theEvent:EventRecordPtr long), callee pop; trap 0xA970 | System 1.0 | Removes and returns the next matching event from the event queue. |
| `Boolean WaitNextEvent(EventMask eventMask, EventRecordPtr theEvent, UInt32 sleep, RgnHandle mouseRgn)` | `0xA860` | Pascal stack (word result slot, eventMask:EventMask word, theEvent:EventRecordPtr long, sleep:UInt32 long, mouseRgn:RgnHandle long), callee pop; trap 0xA860 | System 6 | Waits for a matching event while allowing the system to schedule other cooperative tasks. |
| `Boolean EventAvail(EventMask eventMask, EventRecordPtr theEvent)` | `0xA971` | Pascal stack (word result slot, eventMask:EventMask word, theEvent:EventRecordPtr long), callee pop; trap 0xA971 | System 1.0 | Reports the next matching event without removing it from the event queue. |
| `void GetMouse(PointPtr mouseLoc)` | `0xA972` | Pascal stack (mouseLoc:PointPtr long), callee pop; trap 0xA972 | System 1.0 | Returns the current mouse position in local coordinates. |
| `Boolean Button(void)` | `0xA974` | Pascal stack (word result slot), callee pop; trap 0xA974 | System 1.0 | Reports whether the mouse button is currently down. |
| `Boolean StillDown(void)` | `0xA973` | Pascal stack (word result slot), callee pop; trap 0xA973 | System 1.0 | Reports whether the mouse button remains down without a queued mouse-up event. |
| `Boolean WaitMouseUp(void)` | `0xA977` | Pascal stack (word result slot), callee pop; trap 0xA977 | System 1.0 | Waits for and reports a mouse-button release. |
| `void GetKeys(KeyMapPtr theKeys)` | `0xA976` | Pascal stack (theKeys:KeyMapPtr long), callee pop; trap 0xA976 | System 1.0 | Copies the current keyboard state into a four-word KeyMap. |
| `UInt32 KeyTranslate(ConstVoidPtr transData, UInt16 keycode, UInt32Ptr state)` | `0xA9C3` | Pascal stack (long result slot, transData:ConstVoidPtr long, keycode:UInt16 word, state:UInt32Ptr long), callee pop; trap 0xA9C3 | System 1.0 | Translates a virtual-key code through a keyboard translation table and updates dead-key state. |
| `UInt32 TickCount(void)` | `0xA975` | Pascal stack (long result slot), callee pop; trap 0xA975 | System 1.0 | Returns the number of sixtieth-second ticks since system startup. |
| `void FlushEvents(EventMask whichMask, EventMask stopMask)` | `0x201F 0xA032` | Pascal stack (whichMask:EventMask word, stopMask:EventMask word), callee pop; trap 0x201F 0xA032 | System 1.0 | Discards queued events selected by a mask until an event matching the stop mask is encountered. |
| `void SystemTask(void)` | `0xA9B4` | Pascal stack (no values), callee pop; trap 0xA9B4 | System 1.0 | Gives desk accessories and other system software time to perform periodic work. |
| `Boolean SystemEvent(ConstEventRecordPtr theEvent)` | `0xA9B2` | Pascal stack (word result slot, theEvent:ConstEventRecordPtr long), callee pop; trap 0xA9B2 | System 1.0 | Lets system software handle an event before the application processes it. |

## References

### `inside-macintosh-event-manager` — Inside Macintosh: Macintosh Toolbox Essentials, 1992 edition, Event Manager chapter

Publisher: Apple Computer, Inc..

Behavioral reference for event records, event masks, keyboard state, and the classic application event loop.

### `universal-interfaces-2.2-events` — Universal Interfaces 2.2: Events.h, Universal Interfaces 2.2, 2.2/Interfaces/CIncludes/Events.h at revision 328d38f2b72b2d4ceda30170eea32ca6b9de218a

Publisher: Apple Computer, Inc..

Declaration, constant, record-layout, and inline trap reference used to normalize this compatibility surface.
