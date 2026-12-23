//
//  MCDefs.h
//  Mousecape
//
//  Created by Alex Zielenski on 2/11/13.
//  Copyright (c) 2013 Alex Zielenski. All rights reserved.
//

#ifndef Mousecape_MCDefs_h
#define Mousecape_MCDefs_h

#define MMOut(format, ...) fprintf(stdout, format, ## __VA_ARGS__)
#define MMLog(format, ...) MMOut(format "\n", ## __VA_ARGS__)

#import <Cocoa/Cocoa.h>
#import "CGSInternal/CGSCursor.h"
#import "CGSInternal/CGSAccessibility.h"

#define RESET   "\033[0m"
#define BLACK   "\033[30m"      /* Black */
#define RED     "\033[31m"      /* Red */
#define GREEN   "\033[32m"      /* Green */
#define YELLOW  "\033[33m"      /* Yellow */
#define BLUE    "\033[34m"      /* Blue */
#define MAGENTA "\033[35m"      /* Magenta */
#define CYAN    "\033[36m"      /* Cyan */
#define WHITE   "\033[37m"      /* White */
#define BOLD    "\033[1m"

extern NSString *defaultCursors[];
// Cursors some capes register that macOS does not have by default (newer variants of the
// arrow and I-beam). Reset removes them again unless the system had them before.
extern NSString *extraCursors[];
// CGSRegisterCursorWithImages refuses animations with more frames than this. The check
// sits in SkyLight's client code; the window server itself takes more (NOTES.md, "Frame
// limit"), which longanim.m uses when it can.
#define MCMaxFrameCount 24
// The most frames longanim.m registers for one cursor, and the most pixels, all its
// images together: longer animations are still reduced, so one cursor can't take
// hundreds of MB in the window server. The same as CapeCursor.longAnimationFrameLimit and
// .longAnimationPixelLimit in CapeKit.
#define MCMaxLongFrameCount 256
#define MCMaxLongAnimationPixels (1 << 24)
extern NSString *MCErrorDomain;
extern NSDictionary *cursorNameMap;

typedef NS_ENUM(NSInteger, MCErrorCode) {
    MCErrorInvalidCapeCode = -1,
    MCErrorWriteFailCode   = -2,
    
    MCErrorInvalidFormatCode = -100,
    MCErrorMultipleCursorIdentifiersCode = -101
};

extern const CGFloat   MCCursorCreatorVersion;
extern const CGFloat   MCCursorParserVersion;
extern const NSString *MCCursorDictionaryMinimumVersionKey;
extern const NSString *MCCursorDictionaryVersionKey;
extern const NSString *MCCursorDictionaryCursorsKey;
extern const NSString *MCCursorDictionaryAuthorKey;
extern const NSString *MCCursorDictionaryCloudKey;
extern const NSString *MCCursorDictionaryHiDPIKey;
extern const NSString *MCCursorDictionaryIdentifierKey;
extern const NSString *MCCursorDictionaryCapeNameKey;
extern const NSString *MCCursorDictionaryCapeVersionKey;

// Required cursors for cape format 2.0
extern const NSString *MCCursorDictionaryFrameCountKey;
extern const NSString *MCCursorDictionaryFrameDuratiomKey;
// Optional (this fork): each frame's own duration in seconds, when they differ.
// FrameDuration then holds their average.
extern const NSString *MCCursorDictionaryFrameDurationsKey;
// Optional (this fork), for left-handed mode: whether to mirror the cursor (missing: the
// pointer list decides), and images with their hot spot to show instead of mirroring.
extern const NSString *MCCursorDictionaryMirrorForLeftHandedKey;
extern const NSString *MCCursorDictionaryLeftHandedRepresentationsKey;
extern const NSString *MCCursorDictionaryLeftHandedHotSpotXKey;
extern const NSString *MCCursorDictionaryLeftHandedHotSpotYKey;
// Whether a mirrored animation plays backwards (default yes); see MCReversesWhenMirrored.
extern const NSString *MCCursorDictionaryReverseWhenMirroredKey;
//extern const NSString *MCCursorDictionaryRepeatCountKey;
extern const NSString *MCCursorDictionaryHotSpotXKey;
extern const NSString *MCCursorDictionaryHotSpotYKey;
extern const NSString *MCCursorDictionaryPointsWideKey;
extern const NSString *MCCursorDictionaryPointsHighKey;
extern const NSString *MCCursorDictionaryRepresentationsKey;

extern NSDictionary *cursorMap(void);
extern NSString *nameForCursorIdentifier(NSString *identifier);
extern NSString *cursorIdentifierForName(NSString *name);

extern NSString *UUID(void);
extern NSDictionary *capeWithIdentifier(NSString *identifier);
extern void CGImageWriteToFile(CGImageRef image, CFStringRef path);
extern NSData *pngDataForImage(id image);
extern const NSUInteger MCMaximumImagePixels;
// Width and height of an image in pixels, read from its header without decoding it; zero if
// `data` isn't an image. The same as CursorSheet.pixelSize in CapeKit.
extern CGSize MCImagePixelSize(id data);
extern NSData *MCPNGDataFromImageData(id data);
extern NSString *MMGet(NSString *prompt);

extern CGError MCIsCursorRegistered(CGSConnectionID cid, char *cursorName, bool *registered);
extern BOOL MCCursorIsPointer(NSString *identifier);
// Whether a hot spot at (x, y) in a cursor of size width × height is where a left-handed
// arrow has its tip: the right part of the upper half. The same rule as
// CapeCursor.pointsLikeLeftHandedArrow in CapeKit.
extern BOOL MCHotSpotIsLeftHanded(double x, double y, double width, double height);
// Whether a cape (its Cursors dictionary) is drawn for the left hand: its arrow points to
// the top right. Left-handed mode doesn't mirror such a cape unless a cursor asks for it.
extern BOOL MCCapeIsDrawnLeftHanded(NSDictionary *cursors);
// Whether a cursor that left-handed mode mirrors plays its animation backwards: mirroring
// turns a spinning wait cursor the other way, and backwards turns it right again. Yes for
// every animated cursor unless its ReverseWhenMirrored is NO. The same rule as
// CapeCursor.reversesWhenMirrored in CapeKit.
extern BOOL MCReversesWhenMirrored(NSDictionary *cursor);
// Whether a cape or cursor identifier is safe as a file name (identifiers come from cape
// files and become paths): not empty, no "/", ":" or "\\", no control characters, no
// leading dot or tilde. The same rule as Cape.isValidIdentifier in CapeKit.
extern BOOL MCIsSafeIdentifier(NSString *identifier);
extern NSArray *MCPointerCursorIdentifiers(void);
extern BOOL MCCursorIsStandard(NSString *identifier);
extern NSString *MCBaseCursorForExtra(NSString *identifier);
extern NSString *MCBaseCursorForCoreAlias(NSString *identifier);
#endif
