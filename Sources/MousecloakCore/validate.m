//
//  validate.m
//  Mousecape
//
//  Checks on the cursors of a cape before the engine uses them. Capes are untrusted input,
//  and the engine reads the files itself (the agent, mousecloak --apply), so it can't rely
//  on CapeKit having looked at them.
//

#import "validate.h"
#import "backup.h"

const double MCMaximumPoints = 4096;

// The window server's registration call takes at most this many images per cursor.
static const NSUInteger maximumImages = 64;

BOOL MCIsReservedCursorName(NSString *name) {
    return [name hasPrefix:backupStringForIdentifier(@"")];
}

// A missing value is fine (it counts as 0); one that is there has to be a number in range.
static BOOL isMissingOrBetween(id value, double minimum, double maximum) {
    if (!value)
        return YES;
    if (![value isKindOfClass:[NSNumber class]])
        return NO;
    double number = [value doubleValue];
    return number >= minimum && number <= maximum;      // false for NaN
}

static NSString *problemWithImages(id images, double frameCount) {
    if (![images isKindOfClass:[NSArray class]] || [images count] == 0 || [images count] > maximumImages)
        return @"it has no list of images, or too many";
    double totalPixels = 0;
    for (id data in images) {
        CGSize size = MCImagePixelSize(data);
        if (size.width < 1 || size.height < 1)
            return @"an image can't be read";
        if (size.width * size.height > MCMaximumImagePixels)
            return @"an image is too large";
        if (size.height < frameCount)
            return @"an image has fewer rows than the cursor has frames";
        totalPixels += size.width * size.height;
    }
    // The sheets for all pixel densities together: the largest one makes up most of it.
    return totalPixels > 2.0 * MCMaximumImagePixels ? @"its images are too large together" : nil;
}

NSString *MCCursorProblem(NSString *name, id cursor) {
    if (!MCIsSafeIdentifier(name))
        return @"its name can't be used";
    if (MCIsReservedCursorName(name))
        return @"its name is reserved for Mousecape's backups";
    if (![cursor isKindOfClass:[NSDictionary class]])
        return @"it is not a cursor";

    NSNumber *width = cursor[MCCursorDictionaryPointsWideKey], *height = cursor[MCCursorDictionaryPointsHighKey];
    if (!width || !height || !isMissingOrBetween(width, 0, MCMaximumPoints)
        || !isMissingOrBetween(height, 0, MCMaximumPoints) || width.doubleValue == 0 || height.doubleValue == 0)
        return @"its size is out of range";
    for (const NSString *key in @[MCCursorDictionaryHotSpotXKey, MCCursorDictionaryHotSpotYKey,
                                  MCCursorDictionaryLeftHandedHotSpotXKey, MCCursorDictionaryLeftHandedHotSpotYKey]) {
        if (!isMissingOrBetween(cursor[key], -MCMaximumPoints, MCMaximumPoints))
            return @"its hot spot is out of range";
    }
    if (!isMissingOrBetween(cursor[MCCursorDictionaryFrameCountKey], -(double)MCMaximumImagePixels, MCMaximumImagePixels))
        return @"its frame count is out of range";
    if (!isMissingOrBetween(cursor[MCCursorDictionaryFrameDuratiomKey], -DBL_MAX, DBL_MAX))
        return @"its frame duration is not a number";

    double frameCount = [cursor[MCCursorDictionaryFrameCountKey] doubleValue];
    NSString *problem = problemWithImages(cursor[MCCursorDictionaryRepresentationsKey], frameCount);
    // An empty list of left-handed images counts as none.
    id leftHanded = cursor[MCCursorDictionaryLeftHandedRepresentationsKey];
    if (!problem && [leftHanded isKindOfClass:[NSArray class]] && [leftHanded count] > 0)
        problem = problemWithImages(leftHanded, frameCount);
    return problem;
}
