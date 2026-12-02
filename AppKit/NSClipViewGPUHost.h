// Opt-in, DARLING_APPKIT_GPU_SCROLL=1: a scroll view that moves a GL texture instead of repainting the window on the CPU.
// The document view is drawn into bands, each band lives in a texture of a native sub window laid over the clip view, and a scroll
// step only draws the textures again at the new offset.

#import <AppKit/NSView.h>

@class NSClipView, NSWindow;

// How many hosts exist: the views' invalidation hooks do nothing while it is 0.
FOUNDATION_EXPORT NSUInteger NSClipViewGPUHostCount(void);
// Changes whenever a view is added, removed, hidden, framed or layered anywhere.
FOUNDATION_EXPORT NSUInteger NSViewHierarchyGeneration(void);

typedef enum { NSClipViewGPUSkipped, NSClipViewGPUPresented, NSClipViewGPUStopped } NSClipViewGPUResult;

@interface NSClipViewGPUHost : NSObject

+ (BOOL) enabled;
// nil when the clip view is not eligible: it then stays on the CPU path. permanent is YES when asking again makes sense only after the
// document, the window or the scale changed.
+ (NSClipViewGPUHost *) hostForClipView: (NSClipView *) clip permanentRefusal: (BOOL *) permanent;
+ (NSString *) refusalForClipView: (NSClipView *) clip structural: (BOOL *) structural;

// Skipped: not on the main thread or inside a frame, nothing was done and the caller leaves its flags alone. Stopped: the host gave up
// and tore itself down, the caller draws on the CPU.
- (NSClipViewGPUResult) present;
// Whether the refusal that stopped the host will not go away by itself.
- (BOOL) refusedStructurally;
// A scroll step or anything else the last frame does not show.
- (void) invalidateFrame;
- (void) invalidateDocumentRect: (NSRect) rect;
- (void) invalidateAll;
// Whether something changed that the last frame does not show.
- (BOOL) needsFrame;
- (void) setHidden: (BOOL) hidden;
- (void) tearDown;

@end

@interface NSView (NSClipViewGPUHostInvalidation)
// YES when the view lies in a clip view that has a host: the rect (the whole view if whole) went to the host and the view must not
// draw it on the CPU.
- (BOOL) _gpuSwallowInvalidation: (NSRect) rect whole: (BOOL) whole;
@end

@interface NSView (NSClipViewGPUHostSupport)
- (void) _gpuMarkNeedsPresent;
- (void) _gpuClearPendingDisplay;
- (BOOL) _hasOverlappingLaterSiblingInTree;
- (NSBitmapImageRep *) _bitmapOfRect: (NSRect) rect scale: (CGFloat) scale;
- (void) _updateLayerVisibility;
@end
