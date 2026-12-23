//
//  lock.h
//  Mousecape
//
//  Lets only one process at a time change the cursors.
//

#ifndef Mousecape_lock_h
#define Mousecape_lock_h

#import "MCDefs.h"

// Runs `work` while no other Mousecape process (app, agent, mousecloak) applies or resets
// cursors, and returns its result. Interleaved, one could back up the other's cape as the
// system's cursors. Waits up to 10 seconds, then goes ahead anyway: a process that hangs
// must not block the cursors for good. Calls may be nested.
extern BOOL MCWithCursorLock(BOOL (^work)(void));

#endif
