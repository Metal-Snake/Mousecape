//
//  restore.m
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#import "MCDefs.h"
#import "backup.h"
#import "apply.h"
#import "MCPrefs.h"
#import "lock.h"

NSString *restoreStringForIdentifier(NSString *identifier) {
    return [identifier substringFromIndex:28];
}

// Whether `ident` now carries the images described by `reference`: same point size, frame
// count and pixel sizes. Registering can report success and still change nothing, so every
// restore is checked against what it should have produced. The window server may add
// scaled copies of the images, so extra pixel sizes are fine.
static BOOL registrationMatches(NSString *ident, NSDictionary *reference) {
    NSDictionary *now = capeWithIdentifier(ident);
    if (!now || !reference)
        return NO;
    for (const NSString *key in @[MCCursorDictionaryPointsWideKey, MCCursorDictionaryPointsHighKey]) {
        if (fabs([now[key] doubleValue] - [reference[key] doubleValue]) > 0.01)
            return NO;
    }
    // A backup over the frame limit is applied reduced, so compare with that in mind.
    NSUInteger expectedFrames = [reference[MCCursorDictionaryFrameCountKey] unsignedIntegerValue];
    NSUInteger limit = MCAppliedFrameLimit(reference[MCCursorDictionaryRepresentationsKey], expectedFrames);
    if (expectedFrames > limit) {
        NSUInteger step = (expectedFrames + limit - 1) / limit;
        expectedFrames = (expectedFrames + step - 1) / step;
    }
    if ([now[MCCursorDictionaryFrameCountKey] unsignedIntegerValue] != expectedFrames)
        return NO;
    NSMutableSet *sizesNow = [NSMutableSet set];
    for (id image in now[MCCursorDictionaryRepresentationsKey])
        [sizesNow addObject:@(CGImageGetWidth((CGImageRef)image))];
    for (id image in reference[MCCursorDictionaryRepresentationsKey]) {
        if (![sizesNow containsObject:@(CGImageGetWidth((CGImageRef)image))])
            return NO;
    }
    return YES;
}

// Puts a cursor back from its backup. Returns YES only when the backup was there and the
// cursor now matches it.
//
// The backup stays; the caller removes it with unregisterCursor once it isn't needed.
BOOL restoreCursorForIdentifier(NSString *ident) {
    bool registered = false;
    MCIsCursorRegistered(CGSMainConnectionID(), (char *)ident.UTF8String, &registered);

    NSString *restoreIdent = restoreStringForIdentifier(ident);
    NSDictionary *cape = capeWithIdentifier(ident);
    
    MMLog("Restoring cursor %s from %s", restoreIdent.UTF8String, ident.UTF8String);
    BOOL restored = NO;
    if (cape && registered) {
        restored = applyCapeForIdentifier(cape, restoreIdent, YES);
        if (restored && !registrationMatches(restoreIdent, cape)) {
            MMLog(BOLD RED "Restoring %s reported success but changed nothing" RESET, restoreIdent.UTF8String);
            restored = NO;
        }
    }

    return restored;
}

// Removes a registration, with the global flag: only that removes one another process made,
// and it was usually an earlier mousecloak or app process (NOTES.md, "Registrations last for
// the session"). Returns whether the name is free now; the call reports success either way.
static BOOL unregisterCursor(NSString *ident) {
    CGSRemoveRegisteredCursor(CGSMainConnectionID(), (char *)ident.UTF8String, true);
    bool registered = false;
    MCIsCursorRegistered(CGSMainConnectionID(), (char *)ident.UTF8String, &registered);
    return !registered;
}

// Restores an extra cursor from its backup, or, without one, gives it the standard cursor
// it is a variant of. Returns NO if it is still showing something it shouldn't.
static BOOL removeExtraCursor(NSString *ident) {
    bool hasBackup = false;
    MCIsCursorRegistered(CGSMainConnectionID(), (char *)backupStringForIdentifier(ident).UTF8String, &hasBackup);
    if (hasBackup && restoreCursorForIdentifier(backupStringForIdentifier(ident))) {
        MMLog("Restored %s from its backup", ident.UTF8String);
        unregisterCursor(backupStringForIdentifier(ident));
        return YES;
    }
    bool registered = false;
    MCIsCursorRegistered(CGSMainConnectionID(), (char *)ident.UTF8String, &registered);
    if (!registered)
        return YES;

    // A name the cape made up: take it away again.
    if (![ident hasPrefix:@"com.apple."] && unregisterCursor(ident)) {
        MMLog("Removed %s", ident.UTF8String);
        return YES;
    }

    // Names under com.apple.coregraphics. can't be unregistered at all, not even by the
    // process that registered them, with either flag (NOTES.md). A variant like ArrowS
    // therefore gets the restored standard cursor instead, so it looks like the default
    // wherever macOS uses it.
    // The default comes from the base cursor's backup. On macOS 27 a registered variant
    // shadows its base, even when reading it: asking for Arrow returns ArrowS. So the
    // base itself would hand back the cape's image, and the variant would be "reset" to
    // what it already shows.
    NSString *base = MCBaseCursorForExtra(ident);
    NSDictionary *standard = nil;
    if (base) {
        bool baseBackedUp = false;
        MCIsCursorRegistered(CGSMainConnectionID(), (char *)backupStringForIdentifier(base).UTF8String, &baseBackedUp);
        standard = baseBackedUp ? capeWithIdentifier(backupStringForIdentifier(base)) : capeWithIdentifier(base);
    }
    if (standard) {
        MMLog("Resetting %s to the default %s", ident.UTF8String, base.UTF8String);
        if (applyCapeForIdentifier(standard, ident, YES) && registrationMatches(ident, standard))
            return YES;
        MMLog(BOLD RED "Resetting %s had no effect" RESET, ident.UTF8String);
        return NO;
    }
    MMLog(BOLD YELLOW "Could not reset %s" RESET, ident.UTF8String);
    return NO;
}

static BOOL resetAllCursorsLocked(void) {
    // Back up first. Without backups nothing has been applied in this login session yet,
    // so the cursors on screen are the system's own; backing them up only afterwards would
    // capture what this reset puts in place of missing backups (the Wait fallback below).
    backupAllCursors();

    MMLog("Restoring cursors...");
    NSMutableArray *failed = [NSMutableArray array];
    
    // Cursors outside the standard set first: put back what the system had, remove the rest.
    // On macOS 27 a variant like ArrowS shadows its base, so Arrow can only be restored
    // and checked once ArrowS shows the default again.
    NSMutableSet *extras = [NSMutableSet setWithArray:MCDefault(MCPreferencesAppliedExtraCursorsKey) ?: @[]];
    for (NSUInteger i = 0; extraCursors[i] != nil; i++) {
        [extras addObject:extraCursors[i]];
    }
    for (NSString *extra in extras) {
        if (!removeExtraCursor(extra))
            [failed addObject:extra];
    }
    // A variant that still shows the cape stays on the list, so the next backup doesn't take
    // it for the system's. Any other name is given up on: trying again wouldn't help.
    NSMutableArray *failedVariants = [NSMutableArray array];
    for (NSUInteger i = 0; extraCursors[i] != nil; i++) {
        if ([failed containsObject:extraCursors[i]])
            [failedVariants addObject:extraCursors[i]];
    }
    MCSetDefault(failedVariants.count ? failedVariants : nil, MCPreferencesAppliedExtraCursorsKey);

    // Then the standard cursors, from their backups
    NSUInteger i = 0;
    NSString *key = nil;
    BOOL waitRestored = YES, arrowRestored = NO;
    NSMutableArray *usedBackups = [NSMutableArray array];
    while ((key = defaultCursors[i]) != nil) {
        bool hasBackup = false;
        MCIsCursorRegistered(CGSMainConnectionID(), (char *)backupStringForIdentifier(key).UTF8String, &hasBackup);
        BOOL restored = restoreCursorForIdentifier(backupStringForIdentifier(key));
        if (restored)
            [usedBackups addObject:backupStringForIdentifier(key)];
        if ([key isEqualToString:@"com.apple.coregraphics.Arrow"])
            arrowRestored = restored;
        if ([key isEqualToString:@"com.apple.coregraphics.Wait"])
            waitRestored = restored;
        else if (hasBackup && !restored)
            [failed addObject:key];
        i++;
    }

    // The next apply should back up what this reset put on screen, instead of the first
    // backup of the session counting for good, so restored backups go. A backup that could
    // not be restored stays, so the next backup can't take the cape's cursor for the
    // system's. The arrow's backup stands for all of them (backupAllCursors): while it stays,
    // the others have to as well, or they would never be backed up again. For the same
    // reason it is the first to go (it is the first in defaultCursors).
    if (arrowRestored) {
        for (NSString *backup in usedBackups)
            unregisterCursor(backup);
    }

    // Backup auxiliary cursors
    MMLog("Restoring core cursors...");
    if (CoreCursorUnregisterAll(CGSMainConnectionID()) == 0) {
        MCSetDefault(NULL, MCPreferencesAppliedCursorKey);
        
        for (int x = 0; x < 45; x++) {
            CoreCursorSet(CGSMainConnectionID(), x);
        }

        // Without a backup of Wait (the original Mousecape could not back up its long
        // animation), take the system's busy cursor, which the core cursors just brought back.
        if (!waitRestored) {
            NSDictionary *busy = capeWithIdentifier(@"com.apple.cursor.4");
            if (busy) {
                MMLog("Resetting Wait to the system busy cursor");
                if (!applyCapeForIdentifier(busy, @"com.apple.coregraphics.Wait", YES)
                    || !registrationMatches(@"com.apple.coregraphics.Wait", busy))
                    [failed addObject:@"com.apple.coregraphics.Wait"];
            }
        }
    } else {
        MMLog(BOLD RED "Received an error while restoring core cursors." RESET);
        [failed addObject:@"core cursors"];
    }

    if (failed.count) {
        MMLog(BOLD RED "Could not reset: %s" RESET, [failed componentsJoinedByString:@", "].UTF8String);
        return NO;
    }
    MMLog(BOLD GREEN "Successfully restored all cursors." RESET);
    return YES;
}

BOOL resetAllCursors(void) {
    return MCWithCursorLock(^BOOL { return resetAllCursorsLocked(); });
}
