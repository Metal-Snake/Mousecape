//
//  apply.m
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#import "MCDefs.h"
#import "create.h"
#import "backup.h"
#import "restore.h"
#import "MCPrefs.h"
#import "NSBitmapImageRep+ColorSpace.h"
#import "longanim.h"
#import "validate.h"
#import "lock.h"

// Rebuilds each vertically stacked sheet from the frames at `indices` (in that order,
// repeats allowed), `count` frames in all. Nil if a sheet can't hold its frames, or would
// grow past the image size limit (repeated frames can make a sheet many times larger).
static NSArray *sheetsWithFrames(NSArray *sheets, NSUInteger frameCount, const NSUInteger *indices, NSUInteger count) {
    if (frameCount == 0 || count == 0)
        return nil;
    NSMutableArray *result = [NSMutableArray arrayWithCapacity:sheets.count];
    CGColorSpaceRef space = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
    for (id object in sheets) {
        CGImageRef sheet = (CGImageRef)object;
        size_t width = CGImageGetWidth(sheet);
        size_t frameHeight = CGImageGetHeight(sheet) / frameCount;
        BOOL fits = width > 0 && frameHeight > 0 && count <= MCMaximumImagePixels / (width * frameHeight);
        CGContextRef ctx = !fits ? NULL : CGBitmapContextCreate(NULL, width, frameHeight * count, 8, 0, space,
                                                                (CGBitmapInfo)kCGImageAlphaPremultipliedLast);
        if (!ctx) {
            result = nil;
            break;
        }
        for (NSUInteger k = 0; k < count; k++) {
            // Cropping counts from the top, drawing from the bottom.
            CGImageRef frame = CGImageCreateWithImageInRect(sheet, CGRectMake(0, indices[k] * frameHeight, width, frameHeight));
            CGContextDrawImage(ctx, CGRectMake(0, (count - 1 - k) * frameHeight, width, frameHeight), frame);
            CGImageRelease(frame);
        }
        CGImageRef image = CGBitmapContextCreateImage(ctx);
        CGContextRelease(ctx);
        if (!image) {
            result = nil;
            break;
        }
        [result addObject:(id)image];
        CGImageRelease(image);
    }
    CGColorSpaceRelease(space);
    return result;
}

static NSUInteger gcdOf(NSUInteger a, NSUInteger b) {
    return b == 0 ? a : gcdOf(b, a % b);
}

// The shortest frame worth making: one refresh of a 60 Hz display. Shorter frames are never
// seen and only multiply the frames. The same as FrameSelection.shortestFrame in CapeKit.
static const double MCShortestFrame = 1.0 / 60;

// The longest a frame counts, in seconds. Longer ones are taken as this long; without a
// limit, a huge duration in a cape overflowed the frame counts below. The same as
// FrameSelection.longestFrame in CapeKit.
static const double MCLongestFrame = 3600;

static double limitedDuration(NSNumber *duration) {
    return MIN(duration.doubleValue, MCLongestFrame);
}

// For frames with their own durations: the frames to show (into `indices`, room for
// `limit`) and one duration for all, so the animation keeps its timing. Repeats each frame
// in units of the durations' common divisor when that fits in `limit` frames and the unit
// is at least MCShortestFrame (exact); otherwise samples the loop at evenly spaced moments,
// the middle of each slot, with as many slots as fit in `limit` without one being shorter
// than MCShortestFrame. The same as FrameSelection.byTime in CapeKit. Returns the number of
// frames, 0 if the durations can't be used.
NSUInteger MCFramesByTime(NSArray *durations, NSUInteger *indices, CGFloat *duration, NSUInteger limit) {
    NSUInteger n = durations.count;
    if (n == 0 || limit == 0) return 0;
    double total = 0;
    for (NSNumber *d in durations) {
        if (![d isKindOfClass:[NSNumber class]] || !(d.doubleValue > 0)) return 0;
        total += limitedDuration(d);
    }
    // Exactly, in the unit the durations came in: jiffies (Windows) or milliseconds.
    const double units[] = { 1.0 / 60, 0.001 };
    for (int u = 0; u < 2; u++) {
        BOOL whole = YES;
        NSUInteger divisor = 0, expanded = 0;
        for (NSNumber *d in durations) {
            double ticks = limitedDuration(d) / units[u];
            if (fabs(ticks - round(ticks)) >= 0.01 || round(ticks) < 1) { whole = NO; break; }
            divisor = gcdOf(divisor, (NSUInteger)round(ticks));
        }
        if (!whole) continue;
        for (NSNumber *d in durations) expanded += (NSUInteger)round(limitedDuration(d) / units[u]) / divisor;
        if (expanded <= limit && divisor * units[u] >= MCShortestFrame - 1e-9) {
            NSUInteger k = 0;
            for (NSUInteger i = 0; i < n; i++) {
                NSUInteger repeats = (NSUInteger)round(limitedDuration(durations[i]) / units[u]) / divisor;
                for (NSUInteger r = 0; r < repeats; r++) indices[k++] = i;
            }
            *duration = divisor * units[u];
            return expanded;
        }
        break;
    }
    // The small addition keeps a loop of whole display frames from losing one to rounding.
    NSUInteger slots = (NSUInteger)MAX(1.0, floor(total / MCShortestFrame + 1e-6));
    if (slots > limit) slots = limit;
    double slot = total / slots;
    for (NSUInteger k = 0; k < slots; k++) {
        double moment = (k + 0.5) * slot, end = 0;
        NSUInteger frame = n - 1;
        for (NSUInteger i = 0; i < n; i++) {
            end += limitedDuration(durations[i]);
            if (moment < end) { frame = i; break; }
        }
        indices[k] = frame;
    }
    *duration = slot;
    return slots;
}

// Keeps every n-th frame, n as small as possible to stay within `limit`, and shows each
// one n times as long, so the animation still runs at the same speed. Returns NO, and
// changes nothing, if the sheets can't be rebuilt.
static BOOL reduceFrames(NSArray **images, NSUInteger *frameCount, CGFloat *frameDuration, NSUInteger limit,
                         NSString *ident) {
    NSUInteger step = (*frameCount + limit - 1) / limit;
    NSUInteger count = (*frameCount + step - 1) / step;
    NSUInteger indices[MCMaxLongFrameCount];
    for (NSUInteger k = 0; k < count; k++) indices[k] = k * step;
    NSArray *sheets = sheetsWithFrames(*images, *frameCount, indices, count);
    if (!sheets)
        return NO;
    MMLog("Reducing %s from %lu to %lu frames", ident.UTF8String, (unsigned long)*frameCount, (unsigned long)count);
    *images = sheets;
    *frameDuration *= step;
    *frameCount = count;
    return YES;
}

NSUInteger MCAppliedFrameLimit(NSArray *images, NSUInteger frameCount) {
    if (frameCount <= MCMaxFrameCount)
        return MCMaxFrameCount;
    return MCFrameLimit(MCPixelsPerFrame(images, frameCount), MCLongAnimationsAvailable());
}

BOOL applyCursorForIdentifier(NSUInteger frameCount, CGFloat frameDuration, CGPoint hotSpot, CGSize size, NSArray *images, NSString *ident, NSUInteger repeatCount) {
    // macOS takes a hot spot only inside the cursor (0 <= x < width, 0 <= y < height) and
    // refuses the cursor otherwise (error 1000). Themes, Xcursor ones especially, put it on
    // the right or bottom edge, or mirroring moves it just past the left one: move it in.
    CGPoint inside = CGPointMake(MAX(0, MIN(hotSpot.x, size.width - 1)), MAX(0, MIN(hotSpot.y, size.height - 1)));
    if (!CGPointEqualToPoint(inside, hotSpot)) {
        MMLog("Moving the hot spot of %s from (%.1f, %.1f) to (%.1f, %.1f), inside the cursor", ident.UTF8String,
              hotSpot.x, hotSpot.y, inside.x, inside.y);
        hotSpot = inside;
    }
    // More frames than the limit (MCMaxFrameCount, or more with long animations): reduce.
    NSUInteger limit = MCAppliedFrameLimit(images, frameCount);
    if (frameCount > limit)
        reduceFrames(&images, &frameCount, &frameDuration, limit, ident);

    // Over MCMaxFrameCount only through the internal call (longanim.m). If that fails,
    // fall back to MCMaxFrameCount frames and the public call.
    if (frameCount > MCMaxFrameCount && frameCount <= MCMaxLongFrameCount) {
        CGError err = MCRegisterLongCursor(CGSMainConnectionID(), ident.UTF8String, size, hotSpot,
                                           frameCount, frameDuration, images);
        if (err == kCGErrorSuccess) {
            MMLog("Registered %s with %lu frames", ident.UTF8String, (unsigned long)frameCount);
            return YES;
        }
        MMLog(YELLOW "Registering %s with %lu frames failed (error %d), reducing to %d" RESET,
              ident.UTF8String, (unsigned long)frameCount, err, MCMaxFrameCount);
        reduceFrames(&images, &frameCount, &frameDuration, MCMaxFrameCount, ident);
    }
    if (frameCount > MCMaxFrameCount || frameCount < 1) {
        MMLog(BOLD RED "Frame count of %s out of range [1...24]", ident.UTF8String);
        return NO;
    }

    char *idenfifier = (char *)ident.UTF8String;
    int seed = 0;
    CGError err = CGSRegisterCursorWithImages(CGSMainConnectionID(),
                                              idenfifier,
                                              true,
                                              true,
                                              size,
                                              hotSpot,
                                              frameCount,
                                              frameDuration,
                                              (__bridge CFArrayRef)images,
                                              &seed);
    
    if (err != kCGErrorSuccess)
        MMLog(BOLD RED "Registering %s failed (error %d)" RESET, ident.UTF8String, err);
    return (err == kCGErrorSuccess);
}

BOOL applyCapeForIdentifier(NSDictionary *cursor, NSString *identifier, BOOL restore) {
    if (!cursor || !identifier) {
        NSLog(@"bad seed");
        return NO;
    }

    BOOL lefty = MCFlag(MCPreferencesHandednessKey) && !restore;
    // Left-handed mode: the cursor's own left-handed images if it has them; otherwise
    // mirrored when the cape says so, or, without a say, when it is a pointer.
    NSArray *leftReps = cursor[MCCursorDictionaryLeftHandedRepresentationsKey];
    BOOL ownImages = lefty && [leftReps isKindOfClass:[NSArray class]] && leftReps.count > 0;
    NSNumber *mirrorFlag = cursor[MCCursorDictionaryMirrorForLeftHandedKey];
    BOOL mirror = lefty && !ownImages
        && ([mirrorFlag isKindOfClass:[NSNumber class]] ? mirrorFlag.boolValue : MCCursorIsPointer(identifier));
    NSNumber *frameCount    = cursor[MCCursorDictionaryFrameCountKey];
    NSNumber *frameDuration = cursor[MCCursorDictionaryFrameDuratiomKey];
    //    NSNumber *repeatCount   = cursor[MCCursorDictionaryRepeatCountKey];
    
    CGPoint hotSpot         = CGPointMake([cursor[MCCursorDictionaryHotSpotXKey] doubleValue],
                                          [cursor[MCCursorDictionaryHotSpotYKey] doubleValue]);
    CGSize size             = CGSizeMake([cursor[MCCursorDictionaryPointsWideKey] doubleValue],
                                         [cursor[MCCursorDictionaryPointsHighKey] doubleValue]);
    NSArray *reps           = ownImages ? leftReps : cursor[MCCursorDictionaryRepresentationsKey];
    NSMutableArray *images  = [NSMutableArray array];

    if (ownImages) {
        MMLog("Left-handed images for %s", identifier.UTF8String);
        NSNumber *x = cursor[MCCursorDictionaryLeftHandedHotSpotXKey], *y = cursor[MCCursorDictionaryLeftHandedHotSpotYKey];
        hotSpot = (x && y) ? CGPointMake(x.doubleValue, y.doubleValue) : CGPointMake(size.width - hotSpot.x - 1, hotSpot.y);
    } else if (mirror) {
        MMLog("Lefty mode for %s", identifier.UTF8String);
        hotSpot.x = size.width - hotSpot.x - 1;
    }

    for (id object in reps) {
        CFTypeID type = CFGetTypeID((__bridge CFTypeRef)object);
        NSBitmapImageRep *rep;
        if (type == CGImageGetTypeID()) {
            rep = [[[NSBitmapImageRep alloc] initWithCGImage:(__bridge CGImageRef)object] autorelease];
        } else {
            rep = [[[NSBitmapImageRep alloc] initWithData:object] autorelease];
        }
        // Images that can't be tagged as sRGB (CMYK) stay as they are.
        rep = rep.retaggedSRGBSpace ?: rep;
        if (!rep.CGImage) {
            MMLog(BOLD RED "An image of %s can't be read" RESET, identifier.UTF8String);
            return NO;
        }

        if (!mirror) {
            // special case if array has a type of CGImage already there is no need to convert it
            if (type == CGImageGetTypeID()) {
                images[images.count] = object;
                continue;
            }
            
            images[images.count] = (__bridge id)[rep CGImage];
            
        } else {
            NSBitmapImageRep *newRep = [[[NSBitmapImageRep alloc] initWithBitmapDataPlanes:NULL
                                                                               pixelsWide:rep.pixelsWide
                                                                               pixelsHigh:rep.pixelsHigh
                                                                            bitsPerSample:8
                                                                          samplesPerPixel:4
                                                                                 hasAlpha:YES
                                                                                 isPlanar:NO
                                                                           colorSpaceName:NSCalibratedRGBColorSpace
                                                                              bytesPerRow:4 * rep.pixelsWide
                                                                             bitsPerPixel:32] autorelease];
            NSGraphicsContext *ctx = newRep ? [NSGraphicsContext graphicsContextWithBitmapImageRep:newRep] : nil;
            if (!ctx) {
                MMLog(BOLD RED "An image of %s can't be mirrored" RESET, identifier.UTF8String);
                return NO;
            }
            [NSGraphicsContext saveGraphicsState];
            [NSGraphicsContext setCurrentContext:ctx];
            NSAffineTransform *transform = [NSAffineTransform transform];
            [transform translateXBy:rep.pixelsWide yBy:0];
            [transform scaleXBy:-1 yBy:1];
            [transform concat];

            [rep drawInRect:NSMakeRect(0, 0, rep.pixelsWide, rep.pixelsHigh)
                   fromRect:NSZeroRect
                  operation:NSCompositingOperationSourceOver
                   fraction:1.0
             respectFlipped:NO
                      hints:nil];
            [NSGraphicsContext restoreGraphicsState];
            images[images.count] = (__bridge id)[newRep CGImage];
        }
    }
    
    NSArray *sheets = images;
    // At least one frame, as in CapeKit: a missing or negative count means a still cursor.
    NSUInteger count = (NSUInteger)MAX((NSInteger)1, frameCount.integerValue);
    CGFloat duration = frameDuration.doubleValue;
    NSArray *durations = cursor[MCCursorDictionaryFrameDurationsKey];
    // Mirrored, an animation runs the other way (a spinner turns back); played backwards
    // it looks right again. The cape can switch this off per cursor.
    NSUInteger *backwards = mirror && count > 1 && MCReversesWhenMirrored(cursor)
        ? calloc(count, sizeof(NSUInteger)) : NULL;     // calloc refuses a count that overflows
    if (backwards) {
        for (NSUInteger k = 0; k < count; k++)
            backwards[k] = count - 1 - k;
        NSArray *reversed = sheetsWithFrames(images, count, backwards, count);
        free(backwards);
        if (reversed) {
            MMLog("Playing %s backwards, as it is mirrored", identifier.UTF8String);
            images = [[reversed mutableCopy] autorelease];
            sheets = images;
            if ([durations isKindOfClass:[NSArray class]])
                durations = durations.reverseObjectEnumerator.allObjects;
        }
    }
    // Frames with their own durations: the window server takes one duration for all, so
    // pick the frames by time instead of keeping every n-th one at the average.
    if (!restore && [durations isKindOfClass:[NSArray class]] && durations.count == count && count > 1) {
        // As many frames as a cursor with these images may have, so the timing is exact
        // more often.
        NSUInteger indices[MCMaxLongFrameCount];
        CGFloat timed = duration;
        NSUInteger limit = MCFrameLimit(MCPixelsPerFrame(images, count), MCLongAnimationsAvailable());
        NSUInteger timedCount = MCFramesByTime(durations, indices, &timed, limit);
        NSArray *timedSheets = timedCount > 0 ? sheetsWithFrames(images, count, indices, timedCount) : nil;
        if (timedSheets) {
            MMLog("Timing %s by its frame durations: %lu frames of %.3f s", identifier.UTF8String,
                  (unsigned long)timedCount, timed);
            sheets = timedSheets;
            count = timedCount;
            duration = timed;
        }
    }

    return applyCursorForIdentifier(count, duration, hotSpot, size, sheets, identifier, 0);
}

static BOOL applyCapeLocked(NSDictionary *dictionary) {
    @autoreleasepool {
        NSDictionary *allCursors = dictionary[MCCursorDictionaryCursorsKey];
        NSString *name = [dictionary[MCCursorDictionaryCapeNameKey] description];

        // The identifier is stored and later becomes a path (the agent reads
        // capes/<identifier>.cape at login), so it has to be a plain file name.
        if (!MCIsSafeIdentifier(dictionary[MCCursorDictionaryIdentifierKey])) {
            MMLog(BOLD RED "The cape's identifier can't be used as a file name" RESET);
            return NO;
        }
        if (![allCursors isKindOfClass:[NSDictionary class]]) {
            MMLog(BOLD RED "The file holds no cursors" RESET);
            return NO;
        }

        // Capes are untrusted: check every cursor before anything on screen changes. One that
        // can't be used is skipped; one bad cursor should not leave the cape half applied.
        // Which ones failed is kept for the app, which names them.
        NSMutableArray *failedCursors = [NSMutableArray array];
        NSMutableDictionary *cursors = [NSMutableDictionary dictionaryWithCapacity:allCursors.count];
        for (NSString *key in allCursors) {
            NSString *problem = MCCursorProblem(key, allCursors[key]);
            if (problem) {
                MMLog(BOLD RED "Skipping %s: %s" RESET, key.UTF8String, problem.UTF8String);
                [failedCursors addObject:key];
            } else {
                cursors[key] = allCursors[key];
            }
        }
        if (cursors.count == 0 && allCursors.count > 0) {
            MMLog(BOLD RED "No cursor of %s can be used" RESET, name.UTF8String);
            return NO;
        }

        resetAllCursors();
        backupAllCursors();
        
        MMLog("Applying cape: %s", name.UTF8String);
        
        // Remember cursors outside the standard set before registering them, so a reset
        // can take them away again even if this apply stops halfway.
        NSMutableSet *extras = [NSMutableSet setWithArray:MCDefault(MCPreferencesAppliedExtraCursorsKey) ?: @[]];
        for (NSString *key in cursors) {
            if (!MCCursorIsStandard(key))
                [extras addObject:key];
        }
        MCSetDefault(extras.allObjects, MCPreferencesAppliedExtraCursorsKey);

        // A cape drawn for the left hand already would turn right-handed again if its
        // pointers were mirrored. Its cursors without a say of their own stay as they are;
        // one that asks to be mirrored still is. (Only left-handed mode reads the flag.)
        if (MCCapeIsDrawnLeftHanded(cursors)) {
            MMLog("Drawn for the left hand: pointers are not mirrored");
            NSMutableDictionary *settled = [NSMutableDictionary dictionaryWithCapacity:cursors.count];
            for (NSString *key in cursors) {
                NSDictionary *cursor = cursors[key];
                if (!cursor[MCCursorDictionaryMirrorForLeftHandedKey]) {
                    NSMutableDictionary *unmirrored = [[cursor mutableCopy] autorelease];
                    unmirrored[MCCursorDictionaryMirrorForLeftHandedKey] = @NO;
                    cursor = unmirrored;
                }
                settled[key] = cursor;
            }
            cursors = settled;
        }

        // A cursor macOS refuses is skipped like the unusable ones above.
        for (NSString *key in cursors) {
            NSDictionary *cape = cursors[key];
            // A variant such as IBeamS (or core cursor 1) with an entry of its own takes its
            // base's mirror setting unless it has its own, so IBeam and IBeamS look alike in
            // left-handed mode. (Not the base's left-handed images: they may not fit. A
            // variant without an entry gets the base's whole entry anyway, below.)
            NSString *base = MCBaseCursorForExtra(key) ?: MCBaseCursorForCoreAlias(key);
            NSDictionary *baseCape = base ? cursors[base] : nil;
            if (baseCape && !cape[MCCursorDictionaryMirrorForLeftHandedKey] && !cape[MCCursorDictionaryLeftHandedRepresentationsKey]) {
                NSMutableDictionary *inherited = [[cape mutableCopy] autorelease];
                if (baseCape[MCCursorDictionaryMirrorForLeftHandedKey])
                    inherited[MCCursorDictionaryMirrorForLeftHandedKey] = baseCape[MCCursorDictionaryMirrorForLeftHandedKey];
                if (baseCape[MCCursorDictionaryReverseWhenMirroredKey] && !cape[MCCursorDictionaryReverseWhenMirroredKey])
                    inherited[MCCursorDictionaryReverseWhenMirroredKey] = baseCape[MCCursorDictionaryReverseWhenMirroredKey];
                cape = inherited;
            }
            MMLog("Hooking for %s", key.UTF8String);
            
            BOOL success = applyCapeForIdentifier(cape, key, NO);
            if (!success) {
                MMLog(BOLD RED "Failed to hook identifier %s, skipping it" RESET, key.UTF8String);
                [failedCursors addObject:key];
            }
        }

        // A variant like ArrowS left over from an earlier cape would hide this cape's Arrow
        // where macOS uses the variant; give it this cape's cursor too. It then shows the
        // cape, so it goes on the list of cursors Mousecape registered, which keeps the next
        // backup from taking it for the system's.
        for (NSUInteger i = 0; extraCursors[i] != nil; i++) {
            NSString *extra = extraCursors[i];
            NSString *base = MCBaseCursorForExtra(extra);
            bool registered = false;
            MCIsCursorRegistered(CGSMainConnectionID(), (char *)extra.UTF8String, &registered);
            if (registered && !cursors[extra] && base && cursors[base]) {
                MMLog("Using %s for %s", base.UTF8String, extra.UTF8String);
                [extras addObject:extra];
                MCSetDefault(extras.allObjects, MCPreferencesAppliedExtraCursorsKey);
                applyCapeForIdentifier(cursors[base], extra, NO);
            }
        }

        // Core cursors 0 and 1 are the arrow and the I-beam by number. Without entries of
        // their own they get the cape's, so an app asking by number sees the cape too. A
        // reset brings them back with the other core cursors.
        for (NSString *alias in @[@"com.apple.cursor.0", @"com.apple.cursor.1"]) {
            NSString *base = MCBaseCursorForCoreAlias(alias);
            if (!cursors[alias] && cursors[base]) {
                MMLog("Using %s for %s", base.UTF8String, alias.UTF8String);
                applyCapeForIdentifier(cursors[base], alias, NO);
            }
        }

        NSUInteger failed = failedCursors.count;
        if (failed == allCursors.count && failed > 0) {
            MMLog(BOLD RED "Could not apply any cursor of %s" RESET, name.UTF8String);
            resetAllCursors();
            return NO;
        }
        
        MCSetDefault(dictionary[MCCursorDictionaryIdentifierKey], MCPreferencesAppliedCursorKey);
        MCSetDefault(failedCursors, MCPreferencesFailedCursorsKey);
        
        if (failed > 0) {
            MMLog(BOLD YELLOW "Applied %s, but %lu cursors failed" RESET, name.UTF8String, (unsigned long)failed);
            return NO;
        }
        MMLog(BOLD GREEN "Applied %s successfully!" RESET, name.UTF8String);
        
        return YES;
    }
}

BOOL applyCape(NSDictionary *dictionary) {
    return MCWithCursorLock(^BOOL { return applyCapeLocked(dictionary); });
}

BOOL applyCapeAtPath(NSString *path) {
    NSDictionary *cape = [NSDictionary dictionaryWithContentsOfFile:path];
    if (cape)
        return applyCape(cape);
    MMLog(BOLD RED "Could not find valid file at %s to apply" RESET, path.UTF8String);
    return NO;
}

static BOOL applyDefaultCursorsLocked(void) {
    BOOL reset = resetAllCursors();
    if (!MCFlag(MCPreferencesHandednessKey))
        return reset;

    // Left-handed: register mirrored copies of the system's pointers, taken from what the
    // reset just put back. The backups keep the unmirrored ones for the next reset.
    backupAllCursors();
    NSMutableArray *identifiers = [[MCPointerCursorIdentifiers() mutableCopy] autorelease];
    for (NSUInteger i = 0; extraCursors[i] != nil; i++) {
        bool registered = false;
        MCIsCursorRegistered(CGSMainConnectionID(), (char *)extraCursors[i].UTF8String, &registered);
        if (registered && MCCursorIsPointer(extraCursors[i]))
            [identifiers addObject:extraCursors[i]];
    }
    // Mirrored variants are Mousecape's registrations, like a cape's (see backupAllCursors).
    NSMutableSet *mirroredExtras = [NSMutableSet set];
    for (NSString *identifier in identifiers) {
        if (!MCCursorIsStandard(identifier))
            [mirroredExtras addObject:identifier];
    }
    if (mirroredExtras.count)
        MCSetDefault(mirroredExtras.allObjects, MCPreferencesAppliedExtraCursorsKey);
    NSUInteger failed = 0;
    for (NSString *identifier in identifiers) {
        NSDictionary *cursor = capeWithIdentifier(identifier);
        if (!cursor)
            continue;
        MMLog("Mirroring %s", identifier.UTF8String);
        if (!applyCapeForIdentifier(cursor, identifier, NO))
            failed++;
    }
    if (failed)
        MMLog(BOLD RED "Could not mirror %lu cursors" RESET, (unsigned long)failed);
    return reset && failed == 0;
}

BOOL applyDefaultCursors(void) {
    return MCWithCursorLock(^BOOL { return applyDefaultCursorsLocked(); });
}
