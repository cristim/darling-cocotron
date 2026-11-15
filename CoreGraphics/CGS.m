/*
 This file is part of Darling.

 Copyright (C) 2020 Lubos Dolezel

 Darling is free software: you can redistribute it and/or modify
 it under the terms of the GNU General Public License as published by
 the Free Software Foundation, either version 3 of the License, or
 (at your option) any later version.

 Darling is distributed in the hope that it will be useful,
 but WITHOUT ANY WARRANTY; without even the implied warranty of
 MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
 GNU General Public License for more details.

 You should have received a copy of the GNU General Public License
 along with Darling.  If not, see <http://www.gnu.org/licenses/>.
*/
#include <CoreGraphics/CoreGraphicsPrivate.h>
#import <Foundation/Foundation.h>
#include <dispatch/dispatch.h>
#include <stdatomic.h>
#import <CoreGraphics/CGSConnection.h>
#import <CoreGraphics/CGSWindow.h>
#import <CoreGraphics/CGWindowPrivate.h>
#import <CoreGraphics/CGSSurface.h>
#include <pthread.h>
#include <stdio.h>
#include <unistd.h>

static NSMutableDictionary<NSNumber*, CGSConnection*>* g_connections = nil;
static Boolean g_denyConnections = FALSE;


static _Atomic CGSConnectionID g_nextConnectionID = 1;
static Class g_backendClass = nil;

__attribute__((visibility("hidden"))) CFMutableArrayRef g_cgsNotifyProc;
__attribute__((visibility("hidden"))) pthread_mutex_t g_cgsNotifyProcMutex = PTHREAD_MUTEX_INITIALIZER;

typedef struct
{
	CGSNotifyProcPtr proc;
	CGSNotificationType notificationType;
	void* private;
} NotifyProcEntry;

CGError CGSSetDenyWindowServerConnections(Boolean deny)
{
	NSUInteger connectionCount;
	@synchronized(g_connections)
	{
		connectionCount = g_connections.count;
	}

	if (deny && connectionCount > 0)
	{
		return kCGErrorFailure;
	}

	g_denyConnections = deny;
	return kCGSErrorSuccess;
}

extern void _CGSResetMainConnection(void);

void CGSShutdownServerConnections(void)
{
	@synchronized(g_connections)
	{
		[g_connections removeAllObjects];
	}
	_CGSResetMainConnection();
}

__attribute__((constructor))
void CGSInitialize(void)
{
	static dispatch_once_t once;
	dispatch_once(&once, ^{
		g_connections = [[NSMutableDictionary alloc] initWithCapacity: 1];
	});
}

static void _CGSLoadBackend(void)
{
	NSBundle* cgBundle = [NSBundle bundleForClass: [CGSConnection class]];
	NSMutableArray<NSBundle*>* backends = [NSMutableArray new];

	for (NSString *path in [cgBundle pathsForResourcesOfType: @"backend" inDirectory: @"Backends"])
	{
		NSBundle* backendBundle = [NSBundle bundleWithPath: path];
		if ([backendBundle load])
			[backends addObject: backendBundle];
	}

	// Sort them according to the NSPriority key in their Info.plist files.
	[backends sortUsingComparator: ^(NSBundle *b1, NSBundle *b2) {
		NSNumber *p1 = [b1 objectForInfoDictionaryKey: @"NSPriority"];
		NSNumber *p2 = [b2 objectForInfoDictionaryKey: @"NSPriority"];
		return [p2 compare: p1];
	}];

	// Try to instantiate them in that order.
	for (NSBundle *backendBundle in backends)
	{
		Class cls = [backendBundle principalClass];
		if ([cls isAvailable])
		{
			g_backendClass = cls;
			break;
		}
	}
	[backends release];
}

CGError CGSNewConnection(CGSDictionaryObj attribs, CGSConnectionID* connId)
{
	*connId = -1;

	if (g_denyConnections)
		return kCGErrorCannotComplete;

	static dispatch_once_t once;
	dispatch_once(&once, ^{
		_CGSLoadBackend();
	});

	if (!g_backendClass)
		return kCGErrorCannotComplete;
	
	CGSConnectionID newConnID = g_nextConnectionID++;
	CGSConnection* conn = [[g_backendClass alloc] initWithConnectionID: newConnID];

	if (conn != nil)
	{
		*connId = newConnID;
		@synchronized(g_connections)
		{
			[g_connections setObject: conn forKey: [NSNumber numberWithInt: newConnID]];
		}
		[conn release];
		return kCGSErrorSuccess;
	}
	else
		return kCGErrorFailure;
}

CGSConnection* _CGSConnectionForID(CGSConnectionID connId)
{
	@synchronized(g_connections)
	{
		return [g_connections objectForKey:[NSNumber numberWithInt: connId]];
	}
}

void* _CGSNativeDisplay(CGSConnectionID connId)
{
	return [_CGSConnectionForID(connId) nativeDisplay];
}

void* _CGSNativeWindowForID(CGSConnectionID connId, CGSWindowID winId)
{
	CGSConnection* conn = _CGSConnectionForID(connId);
	return [[conn windowForId: winId] nativeWindow];
}

void* _CGSNativeWindowForSurfaceID(CGSConnectionID connId, CGSWindowID winId, CGSSurfaceID surfaceId)
{
	CGSConnection* conn = _CGSConnectionForID(connId);
	return [[[conn windowForId: winId] surfaceForId: surfaceId] nativeWindow];
}

CGError CGSReleaseConnection(CGSConnectionID connId)
{
	NSNumber* num = [NSNumber numberWithInt:connId];

	@synchronized(g_connections)
	{
		if (![g_connections objectForKey: num])
			return kCGErrorInvalidConnection;
		[g_connections removeObjectForKey: num];
	}
	return kCGSErrorSuccess;
}

CGSConnectionID _CGSDefaultConnection(void)
{
	return CGSMainConnectionID();
}

CGSConnectionID CGSDefaultConnectionForThread(void)
{
	return CGSMainConnectionID();
}

CGPoint CGSCurrentInputPointerPosition(void)
{
	return [_CGSConnectionForID(CGSMainConnectionID()) mouseLocation];
}

static CGError getWindow(CGSConnectionID cid, CGSWindowID wid, CGSWindow** out)
{
	CGSConnection* c = _CGSConnectionForID(cid);
	if (!c)
		return kCGErrorInvalidConnection;

	CGSWindow* window = [c windowForId: wid];
	if (!window)
		return kCGErrorIllegalArgument;

	*out = window;
	return kCGSErrorSuccess;
}

CGError CGSNewWindow(CGSConnectionID conn, CFIndex flags, float x_offset, float y_offset, const CGSRegionRef region, CGSWindowID* windowID)
{
	CGSConnection* c = _CGSConnectionForID(conn);
	if (!c)
		return kCGErrorInvalidConnection;

	CGSWindow* window = [c newWindow: region];
	if (!window)
		return kCGErrorIllegalArgument;
	
	*windowID = window.windowId;
	return kCGSErrorSuccess;
}

CGError CGSReleaseWindow(CGSConnectionID cid, CGSWindowID wid)
{
	CGSConnection* c = _CGSConnectionForID(cid);
	if (!c)
		return kCGErrorInvalidConnection;
	return [c destroyWindow: wid];
}

CGError CGSSetWindowShape(CGSConnectionID cid, CGSWindowID wid, float x_offset, float y_offset, const CGSRegionRef shape)
{
	CGSWindow* window;
	CGError err = getWindow(cid, wid, &window);

	if (err != kCGSErrorSuccess)
		return err;
	
	return [window setRegion: shape];
}

OSStatus CGSOrderWindow(CGSConnectionID cid, CGSWindowID wid, CGSWindowOrderingMode place, CGSWindowID relativeToWindow)
{
	CGSConnection* c = _CGSConnectionForID(cid);
	if (!c)
		return kCGErrorInvalidConnection;

	CGSWindow* window = [c windowForId: wid];
	if (!window)
		return kCGErrorIllegalArgument;

	CGSWindow* relativeTo = [c windowForId: relativeToWindow];
	return [window orderWindow: place relativeTo: relativeTo];
}

CGError CGSMoveWindow(CGSConnectionID cid, CGSWindowID wid, const CGPoint *window_pos)
{
	CGSWindow* window;
	CGError err = getWindow(cid, wid, &window);
	
	if (err != kCGSErrorSuccess)
		return err;
	
	return [window moveTo: window_pos];
}

extern CGError CGSSetWindowOpacity(CGSConnectionID cid, CGSWindowID wid, bool isOpaque);
extern CGError CGSSetWindowLevel(CGSConnectionID cid, CGSWindowID wid, CGWindowLevel level);

// Window server calls on application windows. There is no separate window
// server: the window id is the AppKit window number, which maps to the
// process's platform window (CGWindow, e.g. the X11 backend window). The
// connection id isn't checked, because applications typically pass
// -[NSGraphicsContext contextID] and every window belongs to this process.

static CGWindow* platformWindowForID(CGSWindowID wid)
{
	return [CGWindow windowWithWindowNumber: wid];
}

// Transforms are recorded and reported back, but not applied: the X11 backend
// has no way to scale or rotate a top-level window. Apps use them for window
// animations, which then simply don't show.
static NSMutableDictionary<NSNumber*, NSValue*>* g_windowTransforms = nil;

CGError CGSSetWindowTransformAtPlacement(CGSConnectionID cid, CGSWindowID wid, int32_t placement, int32_t reserved, CGAffineTransform transform)
{
	if (!platformWindowForID(wid))
		return kCGErrorIllegalArgument;

	NSValue* value = [NSValue valueWithBytes: &transform objCType: @encode(CGAffineTransform)];
	@synchronized([CGWindow class])
	{
		if (!g_windowTransforms)
			g_windowTransforms = [NSMutableDictionary new];
		g_windowTransforms[@(wid)] = value;
	}
	return kCGSErrorSuccess;
}

// Calendar imports the placement-less form. The prototype, (connection, window, CGAffineTransform), is the one
// sequelpro's Frameworks/PSMTabBar/PSMTabDragAssistant.h:99 declares for its own use (BSD application code). The
// window server's behaviour is not documented: GUESS that it is the At-placement call with placement 0 and
// reserved 0, the values applications pass to that one in practice (CoreGraphicsPrivate.h), so the transform is
// recorded and reported back by CGSGetWindowTransformAtPlacement and not applied. The sequelpro declaration types
// the two identifiers as NSInteger and the result as OSStatus; the low 32 bits of the identifiers and the 32-bit
// result are the same values.
CGError CGSSetWindowTransform(CGSConnectionID cid, CGSWindowID wid, CGAffineTransform transform)
{
	return CGSSetWindowTransformAtPlacement(cid, wid, 0, 0, transform);
}

// Calendar imports CGSDisableUpdateToken and CGSReenableUpdateToken. Observed on a real Mac (macOS 26.1,
// stubs_f1_probe3.txt, probes 1 and 3): the disable call returned a large positive value (above 1011, so not a
// CGError), a second call returned a different one, re-enabling each returned 0, and re-enabling with the token 0
// asserted and aborted the process ("Assertion failed: (token != 0), function SLSReenableUpdateToken"). Everything
// else is a GUESS (not in the public documentation, not observed): by their names they hold back and release the
// window server's screen updates, as the public NSDisableScreenUpdates / NSEnableScreenUpdates pair does, and
// without a window server nothing is composited behind the application's back, so nothing is held back. The
// prototypes (connection, then a token as the second argument, which the probes passed) are a guess; the token's
// meaning is a guess; its value here is a counter from 0x10000, so that it is nonzero, differs per call and is not
// in the CGError range. Re-enable accepts any nonzero value (a token never issued, an unbalanced call) and returns
// 0; like the Mac it aborts on 0 (only the low 32 bits are read, since the caller's token width is unknown). The
// first call of each prints a note to stderr, so the call is never silent.
static int64_t g_nextUpdateToken = 0x10000;

int64_t CGSDisableUpdateToken(void)
{
	static int reported;
	if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
		fprintf(stderr, "CoreGraphics: CGSDisableUpdateToken returns a token; screen updates are never held back\n");
	return __atomic_fetch_add(&g_nextUpdateToken, 1, __ATOMIC_RELAXED);
}

int64_t CGSReenableUpdateToken(uint32_t connection, uint32_t token)
{
	(void) connection;
	if (token == 0) {
		fprintf(stderr, "Assertion failed: (token != 0), function CGSReenableUpdateToken\n");
		abort();
	}
	static int reported;
	if (!__atomic_exchange_n(&reported, 1, __ATOMIC_RELAXED))
		fprintf(stderr, "CoreGraphics: CGSReenableUpdateToken accepts the token; screen updates are never held back\n");
	return 0;
}

CGError CGSGetWindowTransformAtPlacement(CGSConnectionID cid, CGSWindowID wid, int32_t placement, void *reserved, CGAffineTransform *outTransform)
{
	if (!outTransform)
		return kCGErrorIllegalArgument;
	if (!platformWindowForID(wid))
		return kCGErrorIllegalArgument;

	CGAffineTransform transform = CGAffineTransformIdentity;
	@synchronized([CGWindow class])
	{
		NSValue* value = g_windowTransforms[@(wid)];
		if (value)
			[value getValue: &transform];
	}
	*outTransform = transform;
	return kCGSErrorSuccess;
}

int CGSServerOperationState(int state)
{
	return 0;
}

CGError CGSGetWindowProperty(CGSConnectionID cid, CGSWindowID wid, CFStringRef key, CFTypeRef *outValue)
{
	CGSWindow* window;
	CGError err = getWindow(cid, wid, &window);
	
	if (err != kCGSErrorSuccess)
		return err;
	
	return [window getProperty: key value: outValue];
}

CGError CGSSetWindowProperty(CGSConnectionID cid, CGSWindowID wid, CFStringRef key, CFTypeRef value)
{
	CGSWindow* window;
	CGError err = getWindow(cid, wid, &window);
	
	if (err != kCGSErrorSuccess)
		return err;
	
	return [window setProperty: key value: value];
}

CGError getSurface(CGSConnectionID cid, CGSWindowID wid, CGSSurfaceID sid, CGSSurface** surface)
{
	CGSWindow* window;

	CGError err = getWindow(cid, wid, &window);
	if (err != kCGSErrorSuccess)
		return err;

	*surface = [window surfaceForId: sid];
	return (*surface) ? kCGSErrorSuccess : kCGErrorIllegalArgument;
}

CGError CGSAddSurface(CGSConnectionID cid, CGSWindowID wid, CGSSurfaceID *sid)
{
	CGSWindow* window;

	CGError err = getWindow(cid, wid, &window);
	if (err != kCGSErrorSuccess)
		return err;
	
	CGSSurface* surface = [window createSurface];
	if (!surface)
		return kCGErrorFailure;
	
	*sid = surface.surfaceId;
	return kCGSErrorSuccess;
}

CGError CGSRemoveSurface(CGSConnectionID cid, CGSWindowID wid, CGSSurfaceID sid)
{
	CGSSurface* surface;

	CGError err = getSurface(cid, wid, sid, &surface);
	if (err != kCGSErrorSuccess)
		return err;

	[surface invalidate];
	return kCGSErrorSuccess;
}

CGError CGSSetSurfaceBounds(CGSConnectionID cid, CGSWindowID wid, CGSSurfaceID sid, CGRect rect)
{
	CGSSurface* surface;

	CGError err = getSurface(cid, wid, sid, &surface);
	if (err != kCGSErrorSuccess)
		return err;

	return [surface setBounds: rect];
}

CGSConnection* _CGSConnectionFromEventRecord(const CGSEventRecordPtr record)
{
	if (!record)
		return nil;
	return _CGSConnectionForID(record->connection);
}

static void simplyFree(CFAllocatorRef allocator, const void* mem)
{
	free((void*) mem);
}

CGError CGSRegisterNotifyProc(CGSNotifyProcPtr proc, CGSNotificationType notificationType, void* private)
{
	static dispatch_once_t once;

	dispatch_once(&once, ^{
		CFArrayCallBacks cb = {
			.release = simplyFree,
			.version = 0,
		};
		g_cgsNotifyProc = CFArrayCreateMutable(NULL, 0, &cb);
	});

	NotifyProcEntry* e = (NotifyProcEntry*) malloc(sizeof(NotifyProcEntry));
	e->proc = proc;
	e->notificationType = notificationType;
	e->private = private;

	pthread_mutex_lock(&g_cgsNotifyProcMutex);
	CFArrayAppendValue(g_cgsNotifyProc, e);
	pthread_mutex_unlock(&g_cgsNotifyProcMutex);

	return kCGSErrorSuccess;
}

CGError CGSRemoveNotifyProc(CGSNotifyProcPtr proc, CGSNotificationType notificationType)
{
	if (!g_cgsNotifyProc)
		return kCGSErrorSuccess;

	pthread_mutex_lock(&g_cgsNotifyProcMutex);

	// This code is not too efficient, but it is called so rarely (if ever), it doesn't matter.
	for (CFIndex i = 0; i < CFArrayGetCount(g_cgsNotifyProc); i++)
	{
		NotifyProcEntry* e = (NotifyProcEntry*) CFArrayGetValueAtIndex(g_cgsNotifyProc, i);
		if (e->proc == proc && e->notificationType == notificationType)
		{
			CFArrayRemoveValueAtIndex(g_cgsNotifyProc, i);
			break;
		}
	}

	pthread_mutex_unlock(&g_cgsNotifyProcMutex);

	return kCGSErrorSuccess;
}

// Neither a background blur nor secure event input exists without a window
// server, so these succeed without an effect.
CGError CGSSetWindowBackgroundBlurRadiusWithOpacityHint(CGSConnectionID cid, CGSWindowID wid, int radius, float opacityHint)
{
	return kCGSErrorSuccess;
}

CGError CGSSetSecureEventInput(CGSConnectionID cid, bool enable)
{
	return kCGSErrorSuccess;
}

// Same PSN as HIServices' GetCurrentProcess().
OSErr CPSGetCurrentProcess(CPSProcessSerNum *psn)
{
	if (!psn)
		return paramErr;
	psn->highLongOfPSN = 0;
	psn->lowLongOfPSN = getpid();
	return noErr;
}

// No-ops: key focus is handled by AppKit's X11 windows.
OSErr CPSStealKeyFocus(CPSProcessSerNum *psn, uint32_t options)
{
	return noErr;
}

OSErr CPSReleaseKeyFocus(CPSProcessSerNum *psn)
{
	return noErr;
}
