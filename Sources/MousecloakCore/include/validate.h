//
//  validate.h
//  Mousecape
//
//  Checks on the cursors of a cape before the engine uses them. Capes are untrusted input.
//

#ifndef Mousecape_validate_h
#define Mousecape_validate_h

#import "MCDefs.h"

// The largest cursor size and the farthest hot spot, in points. The same as
// CapeCursor.maximumPoints in CapeKit.
extern const double MCMaximumPoints;

// Whether a cursor name is one the engine keeps its backups under. A cape that registered
// one would replace the backup, and a reset would bring back the cape's image instead of
// the system's. The same rule as CapeCursor.isReservedIdentifier in CapeKit.
extern BOOL MCIsReservedCursorName(NSString *name);

// Why the entry `cursor` of a cape can't be used under `name`, or nil if it can: the types
// of its values, their ranges and the sizes of its images (from their headers).
extern NSString *MCCursorProblem(NSString *name, id cursor);

#endif
