//
//  MCDefs.c
//  Mousecape
//
//  Created by Alex Zielenski on 2/1/14.
//  Copyright (c) 2014 Alex Zielenski. All rights reserved.
//

#include "MCDefs.h"
#import "CGSInternal/CGSCursor.h"
#import <UniformTypeIdentifiers/UniformTypeIdentifiers.h>
//NSArray *defaultCursors = nil;

NSString *defaultCursors[] = {
    @"com.apple.coregraphics.Arrow",
    @"com.apple.coregraphics.IBeam",
    @"com.apple.coregraphics.IBeamXOR",
    @"com.apple.coregraphics.Alias",
    @"com.apple.coregraphics.Copy",
    @"com.apple.coregraphics.Move",
    @"com.apple.coregraphics.ArrowCtx",
    @"com.apple.coregraphics.Wait",
    @"com.apple.coregraphics.Empty",
    nil };

NSString *extraCursors[] = {
    @"com.apple.coregraphics.ArrowS",
    @"com.apple.coregraphics.IBeamS",
    nil };

NSString *MCErrorDomain = @"com.alexzielenski.mousecape.error";

const CGFloat   MCCursorCreatorVersion               = 2.0;
const CGFloat   MCCursorParserVersion                = 2.0;

const NSString *MCCursorDictionaryMinimumVersionKey  = @"MinimumVersion";
const NSString *MCCursorDictionaryVersionKey         = @"Version";
const NSString *MCCursorDictionaryCursorsKey         = @"Cursors";
const NSString *MCCursorDictionaryAuthorKey          = @"Author";
const NSString *MCCursorDictionaryCloudKey           = @"Cloud";
const NSString *MCCursorDictionaryHiDPIKey           = @"HiDPI";
const NSString *MCCursorDictionaryIdentifierKey      = @"Identifier";
const NSString *MCCursorDictionaryCapeNameKey        = @"CapeName";
const NSString *MCCursorDictionaryCapeVersionKey     = @"CapeVersion";

const NSString *MCCursorDictionaryFrameCountKey      = @"FrameCount";
const NSString *MCCursorDictionaryFrameDuratiomKey   = @"FrameDuration";
const NSString *MCCursorDictionaryFrameDurationsKey  = @"FrameDurations";
const NSString *MCCursorDictionaryMirrorForLeftHandedKey        = @"MirrorForLeftHanded";
const NSString *MCCursorDictionaryLeftHandedRepresentationsKey  = @"LeftHandedRepresentations";
const NSString *MCCursorDictionaryLeftHandedHotSpotXKey         = @"LeftHandedHotSpotX";
const NSString *MCCursorDictionaryLeftHandedHotSpotYKey         = @"LeftHandedHotSpotY";
const NSString *MCCursorDictionaryReverseWhenMirroredKey        = @"ReverseWhenMirrored";
//const NSString *MCCursorDictionaryRepeatCountKey     = @"RepeatCount";
const NSString *MCCursorDictionaryHotSpotXKey        = @"HotSpotX";
const NSString *MCCursorDictionaryHotSpotYKey        = @"HotSpotY";
const NSString *MCCursorDictionaryPointsWideKey      = @"PointsWide";
const NSString *MCCursorDictionaryPointsHighKey      = @"PointsHigh";
const NSString *MCCursorDictionaryRepresentationsKey = @"Representations";

NSString *UUID() {
    CFUUIDRef theUUID = CFUUIDCreate(NULL);
    CFStringRef string = CFUUIDCreateString(NULL, theUUID);
    CFRelease(theUUID);
    return [(NSString *)string autorelease];
}

NSString *MMGet(NSString *prompt) {
    MMOut("%s: ", prompt.UTF8String);
    
    char get[256] = {0};

    // The size passed to fgets has to be the buffer's own; it was one byte larger.
    fgets(get, sizeof(get), stdin);
    
    // remove newline
    char *pos;
    if ((pos = strchr(get, '\n')) != NULL)
        *pos = '\0';
    
    return @(get);
}

void CGImageWriteToFile(CGImageRef image, CFStringRef path) {
	CFURLRef url = CFURLCreateWithFileSystemPath(NULL, path , kCFURLPOSIXPathStyle, false);
    CGImageDestinationRef destination = CGImageDestinationCreateWithURL(url, (CFStringRef)UTTypePNG.identifier, 1, NULL);
	CFRelease(url);
	
    CGImageDestinationAddImage(destination, image, nil);
    
    bool success = CGImageDestinationFinalize(destination);
    if (!success) {
        MMLog("Failed to write image to %s", [(__bridge NSString *)path UTF8String]);
    }
    
    CFRelease(destination);
}

// The most pixels an image from a cape may have to be decoded; the same limit as
// CursorSheet.maximumPixels in CapeKit (a 10x sheet of a 64-point cursor, 120 frames).
const NSUInteger MCMaximumImagePixels = 640 * 640 * 120;

CGSize MCImagePixelSize(id data) {
    if (![data isKindOfClass:[NSData class]])
        return CGSizeZero;
    CGImageSourceRef source = CGImageSourceCreateWithData((CFDataRef)data, NULL);
    if (!source)
        return CGSizeZero;
    NSDictionary *properties = [(NSDictionary *)CGImageSourceCopyPropertiesAtIndex(source, 0, NULL) autorelease];
    CFRelease(source);
    return CGSizeMake([properties[(NSString *)kCGImagePropertyPixelWidth] doubleValue],
                      [properties[(NSString *)kCGImagePropertyPixelHeight] doubleValue]);
}

// PNG data for an image as a cape stores it. Capes hold PNG or TIFF (captured cursors are
// TIFF); PNG is returned as it is, anything else converted. Nil if the data isn't an image
// or is larger than MCMaximumImagePixels, checked from its header before decoding.
NSData *MCPNGDataFromImageData(id data) {
    if (![data isKindOfClass:[NSData class]])
        return nil;
    static const unsigned char signature[8] = { 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n' };
    if ([data length] >= sizeof(signature) && memcmp([data bytes], signature, sizeof(signature)) == 0)
        return data;

    CGSize size = MCImagePixelSize(data);
    if (size.width < 1 || size.height < 1 || size.width * size.height > MCMaximumImagePixels)
        return nil;

    NSBitmapImageRep *rep = [NSBitmapImageRep imageRepWithData:data];
    return [rep representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
}

NSData *pngDataForImage(id image) {
    if ([image isKindOfClass:[NSBitmapImageRep class]]) {
        return [(NSBitmapImageRep *)image TIFFRepresentationUsingCompression:NSTIFFCompressionLZW factor:1.0];
    }
    
    // CGImage
    CGImageRef obj = (CGImageRef)image;
    CFMutableDataRef mutableData = CFDataCreateMutable(kCFAllocatorDefault, 0);
    CGImageDestinationRef dest = CGImageDestinationCreateWithData(mutableData, (CFStringRef)UTTypePNG.identifier, 1, NULL);
    CGImageDestinationAddImage(dest, obj, NULL);
    CGImageDestinationFinalize(dest);
    
    CFRelease(dest);
    
    return [(NSData *)mutableData autorelease];
}

NSDictionary *capeWithIdentifier(NSString *identifier) {
    
    NSUInteger frameCount;
    CGFloat frameDuration;
    CGPoint hotSpot;
    CGSize size;
    CFArrayRef representations = NULL;
    bool registered = false;
    
    MCIsCursorRegistered(CGSMainConnectionID(), (char *)identifier.UTF8String, &registered);
    if (!registered)
        return nil;

    CGError error = 0;
    if (![identifier hasPrefix:@"com.apple.cursor"]) {
        error = CGSCopyRegisteredCursorImages(CGSMainConnectionID(), (char*)identifier.UTF8String, &size, &hotSpot, &frameCount, &frameDuration, &representations);
    } else {
        error = CoreCursorCopyImages(CGSMainConnectionID(), [[identifier pathExtension] intValue], &representations, &size, &hotSpot, &frameCount, &frameDuration);
    }
    
    if (error || !representations || !CFArrayGetCount(representations)) {
        if (representations)
            CFRelease(representations);
        return nil;
    }
    
    NSDictionary *dict = @{MCCursorDictionaryFrameCountKey: @(frameCount), MCCursorDictionaryFrameDuratiomKey: @(frameDuration), MCCursorDictionaryHotSpotXKey: @(hotSpot.x), MCCursorDictionaryHotSpotYKey: @(hotSpot.y), MCCursorDictionaryPointsWideKey: @(size.width), MCCursorDictionaryPointsHighKey: @(size.height), MCCursorDictionaryRepresentationsKey: (__bridge NSArray *)representations};
    
    CFRelease(representations);
    
    return dict;
}

extern NSDictionary *cursorMap() {
    static NSDictionary *cursorNameMap = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        cursorNameMap = [[NSDictionary dictionaryWithObjectsAndKeys:
                          @"Resize N-S", @"com.apple.cursor.23",
                          @"Camera 2", @"com.apple.cursor.9",
                          @"IBeam H.", @"com.apple.cursor.26",
                          @"Window NE", @"com.apple.cursor.29",
                          @"Busy", @"com.apple.cursor.4",
                          @"Ctx Arrow", @"com.apple.coregraphics.ArrowCtx",
                          @"Arrow S", @"com.apple.coregraphics.ArrowS",
                          @"IBeam S", @"com.apple.coregraphics.IBeamS",
                          @"Open", @"com.apple.cursor.12",
                          @"Window N-S", @"com.apple.cursor.32",
                          @"Window SE", @"com.apple.cursor.35",
                          @"Counting Down", @"com.apple.cursor.15",
                          @"Window W", @"com.apple.cursor.38",
                          @"Resize E", @"com.apple.cursor.18",
                          @"Cell", @"com.apple.cursor.41",
                          @"Resize N", @"com.apple.cursor.21",
                          @"Copy Drag", @"com.apple.cursor.5",
                          @"Ctx Menu", @"com.apple.cursor.24",
                          @"Window E", @"com.apple.cursor.27",
                          @"Window NE-SW", @"com.apple.cursor.30",
                          @"Camera", @"com.apple.cursor.10",
                          @"Window NW", @"com.apple.cursor.33",
                          @"Pointing", @"com.apple.cursor.13",
                          @"IBeamXOR", @"com.apple.coregraphics.IBeamXOR",
                          @"Copy", @"com.apple.coregraphics.Copy",
                          @"Arrow", @"com.apple.coregraphics.Arrow",
                          @"Counting Up/Down", @"com.apple.cursor.16",
                          @"Window S", @"com.apple.cursor.36",
                          @"Resize Square", @"com.apple.cursor.39",
                          @"Resize W-E", @"com.apple.cursor.19",
                          @"Zoom In", @"com.apple.cursor.42",
                          @"Resize S", @"com.apple.cursor.22",
                          @"IBeam", @"com.apple.coregraphics.IBeam",
                          @"Move", @"com.apple.coregraphics.Move",
                          @"Crosshair", @"com.apple.cursor.7",
                          @"Poof", @"com.apple.cursor.25",
                          @"Wait", @"com.apple.coregraphics.Wait",
                          @"Link", @"com.apple.cursor.2",
                          @"Window E-W", @"com.apple.cursor.28",
                          @"Window N", @"com.apple.cursor.31",
                          @"Closed", @"com.apple.cursor.11",
                          @"Alias", @"com.apple.coregraphics.Alias",
                          @"Empty", @"com.apple.coregraphics.Empty",
                          @"Counting Up", @"com.apple.cursor.14",
                          @"Window NW-SE", @"com.apple.cursor.34",
                          @"Crosshair 2", @"com.apple.cursor.8",
                          @"Window SW", @"com.apple.cursor.37",
                          @"Resize W", @"com.apple.cursor.17",
                          @"Help", @"com.apple.cursor.40",
                          @"Forbidden", @"com.apple.cursor.3",
                          @"Cell XOR", @"com.apple.cursor.20",
                          @"Zoom Out", @"com.apple.cursor.43", nil] retain];
    });
    
    return cursorNameMap;
}

NSString *nameForCursorIdentifier(NSString *identifier) {
    NSString *name = cursorMap()[identifier];
    return name ?: @"Unknown";
}

NSString *cursorIdentifierForName(NSString *name) {
    NSArray *keys = [cursorMap() allKeysForObject:name];
    if (keys.count)
        return keys[0];
    return UUID();
}

CGError MCIsCursorRegistered(CGSConnectionID cid, char *cursorName, bool *registered) {
//    if (CGSIsCursorRegistered != NULL) {
//        return CGSIsCursorRegistered(cid, cursorName, registered);
//    }
    
    size_t size = 0;
    CGError err = 0;
    err = CGSGetRegisteredCursorDataSize(cid, cursorName, &size);
    
    *registered = !((BOOL)err) && size > 0;
    
    return err;
}

// One of the cursors macOS always has: the core cursors and the default coregraphics set.
BOOL MCCursorIsStandard(NSString *identifier) {
    if ([identifier hasPrefix:@"com.apple.cursor."])
        return YES;
    for (NSUInteger i = 0; defaultCursors[i] != nil; i++) {
        if ([defaultCursors[i] isEqualToString:identifier])
            return YES;
    }
    return NO;
}

// For an extra variant such as ArrowS, the standard cursor it stands in for (Arrow).
NSString *MCBaseCursorForExtra(NSString *identifier) {
    if (![identifier hasPrefix:@"com.apple.coregraphics."] || ![identifier hasSuffix:@"S"])
        return nil;
    NSString *base = [identifier substringToIndex:identifier.length - 1];
    return MCCursorIsStandard(base) ? base : nil;
}

// Core cursors 0 and 1 are the arrow and the I-beam under their numbers: for those, Arrow
// and IBeam. Apps ask for the named cursors; a request by number should show the cape too.
NSString *MCBaseCursorForCoreAlias(NSString *identifier) {
    if ([identifier isEqualToString:@"com.apple.cursor.0"])
        return @"com.apple.coregraphics.Arrow";
    if ([identifier isEqualToString:@"com.apple.cursor.1"])
        return @"com.apple.coregraphics.IBeam";
    return nil;
}

// The cursors left-handed mode mirrors: everything that points with its tip. Arrow comes
// first, so variants registered later in a session are mirrored from the right images.
NSArray *MCPointerCursorIdentifiers() {
    static NSArray *pointers = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        NSDictionary *c = cursorMap();
        NSMutableArray *list = [NSMutableArray array];
        for (NSString *name in @[@"Arrow", @"Alias", @"Busy", @"Closed", @"Copy Drag", @"Counting Down",
                                 @"Counting Up", @"Counting Up/Down", @"Ctx Menu", @"Forbidden", @"Link",
                                 @"Move", @"Open", @"Pointing", @"Poof", @"Wait", @"Zoom In", @"Zoom Out"]) {
            NSString *identifier = [c allKeysForObject:name].firstObject;
            if (identifier)
                [list addObject:identifier];
        }
        pointers = [list copy];
    });
    return pointers;
}

BOOL MCIsSafeIdentifier(NSString *identifier) {
    if (![identifier isKindOfClass:[NSString class]] || identifier.length == 0
        || [identifier hasPrefix:@"."] || [identifier hasPrefix:@"~"])
        return NO;
    if ([identifier lengthOfBytesUsingEncoding:NSUTF8StringEncoding] > 200)
        return NO;
    NSMutableCharacterSet *unsafe = [NSMutableCharacterSet characterSetWithCharactersInString:@"/:\\"];
    [unsafe formUnionWithCharacterSet:[NSCharacterSet controlCharacterSet]];
    [unsafe formUnionWithCharacterSet:[NSCharacterSet newlineCharacterSet]];
    return [identifier rangeOfCharacterFromSet:unsafe].location == NSNotFound;
}

BOOL MCHotSpotIsLeftHanded(double x, double y, double width, double height) {
    // A right-handed arrow has its tip in the left third; an arrow pointing straight up has
    // it in the middle. Only a tip clearly to the right counts.
    return width > 0 && height > 0 && x > width * 0.6 && y < height * 0.5;
}

BOOL MCCapeIsDrawnLeftHanded(NSDictionary *cursors) {
    if (![cursors isKindOfClass:[NSDictionary class]])
        return NO;
    NSDictionary *arrow = cursors[@"com.apple.coregraphics.Arrow"];
    if (![arrow isKindOfClass:[NSDictionary class]])
        return NO;
    NSNumber *x = arrow[MCCursorDictionaryHotSpotXKey], *y = arrow[MCCursorDictionaryHotSpotYKey];
    NSNumber *width = arrow[MCCursorDictionaryPointsWideKey], *height = arrow[MCCursorDictionaryPointsHighKey];
    for (id value in @[x ?: [NSNull null], y ?: [NSNull null], width ?: [NSNull null], height ?: [NSNull null]]) {
        if (![value isKindOfClass:[NSNumber class]])
            return NO;
    }
    return MCHotSpotIsLeftHanded(x.doubleValue, y.doubleValue, width.doubleValue, height.doubleValue);
}

BOOL MCReversesWhenMirrored(NSDictionary *cursor) {
    NSNumber *frames = cursor[MCCursorDictionaryFrameCountKey];
    NSNumber *flag = cursor[MCCursorDictionaryReverseWhenMirroredKey];
    BOOL animated = [frames isKindOfClass:[NSNumber class]] && frames.unsignedIntegerValue > 1;
    return animated && !([flag isKindOfClass:[NSNumber class]] && !flag.boolValue);
}

BOOL MCCursorIsPointer(NSString *identifier) {
    // A variant such as ArrowS is a pointer when its base is: on macOS 27 ArrowS is the
    // arrow people see, so left-handed mode has to mirror it too. Core cursor 0 is the
    // arrow as well.
    NSString *base = MCBaseCursorForExtra(identifier) ?: MCBaseCursorForCoreAlias(identifier);
    return [MCPointerCursorIdentifiers() containsObject:identifier]
        || (base && [MCPointerCursorIdentifiers() containsObject:base]);
}
