// STAGE-ONLY TRACE (never upstream), lane runbtn. Prototypes for the probes in NSApplication.m (DarlingUITrace.inc).
#import <Foundation/Foundation.h>
#import <AppKit/NSEvent.h>
#import <AppKit/NSView.h>

BOOL DarlingUITraceOn(void);
BOOL DarlingUITraceActive(void);                  // trace on and armed (or a key equivalent is being dispatched)
void DarlingUITrace(NSString *format, ...);
NSString *DarlingUITraceChain(SEL action);
NSString *DarlingUITraceViewChain(NSView *view);
NSString *DarlingUITraceClassChain(id object);
void DarlingUITraceMouseDown(NSView *hit, NSEvent *event);
@class NSToolbarItem, NSCell;
void DarlingUITraceCellEnabled(NSCell *cell, BOOL flag, void *caller);
void DarlingUITraceToolbarValidation(NSToolbarItem *item, id target, BOOL enabled);
