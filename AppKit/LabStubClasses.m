/*
 LAB ONLY. Not for upstream, never a PR.

 Generated stubs for private AppKit classes that macOS AppKit exports and Darling's lacks. dyld nils the GOT slots
 of a class the stand-in image does not define (kExportNilClass, darlinghq/darling#3437), which crashes Swift metadata
 creation (e.g. Optional<NSTableViewStyleData> from SwiftUI). The stubs exist only so the symbols are exported.
 Source list: xcode-scratch/xui/rmin/appkit-stub-classes.txt (cache AppKit export trie); superclasses read from the
 cache's objc class data, kept only where Darling defines the superclass, else NSObject.
*/

#import <AppKit/AppKit.h>
#import <Foundation/Foundation.h>

@interface NSAccessibilityAXUIElementWrapper : NSObject
@end
@implementation NSAccessibilityAXUIElementWrapper
@end

@interface NSAnimationManager : NSObject
@end
@implementation NSAnimationManager
@end

@interface NSApplicationSceneWorkspace : NSObject
@end
@implementation NSApplicationSceneWorkspace
@end

@interface NSBackgroundExtensionView : NSView
@end
@implementation NSBackgroundExtensionView
@end

@interface NSBannerView : NSView
@end
@implementation NSBannerView
@end

@interface NSCandidateBarCompositeCandidate : NSObject
@end
@implementation NSCandidateBarCompositeCandidate
@end

@interface NSCollectionViewDiffableDataSource : NSObject
@end
@implementation NSCollectionViewDiffableDataSource
@end

@interface NSColorSwatchScrubberItemView : NSScrubberItemView
@end
@implementation NSColorSwatchScrubberItemView
@end

@interface NSCoreUIImageRep : NSImageRep
@end
@implementation NSCoreUIImageRep
@end

@interface NSCornerStyle : NSObject
@end
@implementation NSCornerStyle
@end

@interface NSFloatRange : NSObject
@end
@implementation NSFloatRange
@end

@interface NSForceClickMonitor : NSObject
@end
@implementation NSForceClickMonitor
@end

@interface NSGlassContainerView : NSGlassEffectContainerView
@end
@implementation NSGlassContainerView
@end

@interface NSGlobalPreferenceTransition : NSObject
@end
@implementation NSGlobalPreferenceTransition
@end

@interface NSHitTestContext : NSObject
@end
@implementation NSHitTestContext
@end

@interface NSInputAlignmentController : NSObject
@end
@implementation NSInputAlignmentController
@end

@interface NSInputAlignmentFilter : NSObject
@end
@implementation NSInputAlignmentFilter
@end

@interface NSInputAlignmentGuide : NSObject
@end
@implementation NSInputAlignmentGuide
@end

@interface NSLabelView : NSControl
@end
@implementation NSLabelView
@end

@interface NSMoveHelper : NSObject
@end
@implementation NSMoveHelper
@end

@interface NSObservableDefaults : NSUserDefaults
@end
@implementation NSObservableDefaults
@end

@interface NSOcclusionDetectionView : NSView
@end
@implementation NSOcclusionDetectionView
@end

@interface NSPathControlItem : NSObject
@end
@implementation NSPathControlItem
@end

@interface NSPopoverAnimationController : NSObject
@end
@implementation NSPopoverAnimationController
@end

@interface NSPopoverFrame : NSVisualEffectView
@end
@implementation NSPopoverFrame
@end

@interface NSSavePanelCustomAction : NSObject
@end
@implementation NSSavePanelCustomAction
@end

@interface NSScrollPocket : NSView
@end
@implementation NSScrollPocket
@end

@interface NSScrubberLayoutAttributes : NSObject
@end
@implementation NSScrubberLayoutAttributes
@end

@interface NSServicesImportFromDevicePasteboardInfo : NSObject
@end
@implementation NSServicesImportFromDevicePasteboardInfo
@end

@interface NSServicesMonitor : NSObject
@end
@implementation NSServicesMonitor
@end

@interface NSSharingCollaborationModeRestriction : NSObject
@end
@implementation NSSharingCollaborationModeRestriction
@end

@interface NSSharingServiceItemProvider : NSOperation
@end
@implementation NSSharingServiceItemProvider
@end

@interface NSStepperTouchBarItem : NSTouchBarItem
@end
@implementation NSStepperTouchBarItem
@end

@interface NSSuggestionItem : NSObject
@end
@implementation NSSuggestionItem
@end

@interface NSSuggestionItemResponse : NSObject
@end
@implementation NSSuggestionItemResponse
@end

@interface NSSuggestionItemSection : NSObject
@end
@implementation NSSuggestionItemSection
@end

@interface NSTabBar : NSView
@end
@implementation NSTabBar
@end

@interface NSTabViewControllerSegmentedControlUIProvider : NSObject
@end
@implementation NSTabViewControllerSegmentedControlUIProvider
@end

@interface NSTableViewCellProxy : NSObject
@end
@implementation NSTableViewCellProxy
@end

@interface NSTableViewStyleData : NSObject
@end
@implementation NSTableViewStyleData
@end

@interface NSTearOffTabWindow : NSWindow
@end
@implementation NSTearOffTabWindow
@end

@interface NSTextTouchBarItemController : NSObject
@end
@implementation NSTextTouchBarItemController
@end

@interface NSTitlebarSeparatorView : NSView
@end
@implementation NSTitlebarSeparatorView
@end

@interface NSToolbarItemBadge : NSItemBadge
@end
@implementation NSToolbarItemBadge
@end

@interface NSTouchBarItemOverlay : NSObject
@end
@implementation NSTouchBarItemOverlay
@end

@interface NSTouchBarRangeBackdropView : NSView
@end
@implementation NSTouchBarRangeBackdropView
@end

@interface NSTouchBarRangeView : NSView
@end
@implementation NSTouchBarRangeView
@end

@interface NSUIHeartBeat : NSObject
@end
@implementation NSUIHeartBeat
@end

@interface NSUserInterfaceTheme : NSObject
@end
@implementation NSUserInterfaceTheme
@end

@interface NSViewCornerConfiguration : NSObject
@end
@implementation NSViewCornerConfiguration
@end

@interface NSViewHost : NSObject
@end
@implementation NSViewHost
@end

@interface NSViewHostingTraits : NSObject
@end
@implementation NSViewHostingTraits
@end

@interface NSWindowRestorationArchive : NSObject
@end
@implementation NSWindowRestorationArchive
@end

@interface NSWritingToolsCoordinator : NSObject
@end
@implementation NSWritingToolsCoordinator
@end

@interface _NSCGEventBuffer : NSObject
@end
@implementation _NSCGEventBuffer
@end

@interface _NSCornerRadius : NSObject
@end
@implementation _NSCornerRadius
@end

@interface _NSDatePickerCalendarOverlay : NSObject
@end
@implementation _NSDatePickerCalendarOverlay
@end

@interface _NSGlassEffectViewMaterialContext : NSObject
@end
@implementation _NSGlassEffectViewMaterialContext
@end

@interface _NSIntelligenceUIPlatterView : NSView
@end
@implementation _NSIntelligenceUIPlatterView
@end

@interface _NSKeyboardFocusClipView : NSClipView
@end
@implementation _NSKeyboardFocusClipView
@end

@interface _NSQuickAction : NSObject
@end
@implementation _NSQuickAction
@end

@interface _NSQuickActionProvider : NSObject
@end
@implementation _NSQuickActionProvider
@end

@interface _NSTextFormattingViewControllerComponent : NSObject
@end
@implementation _NSTextFormattingViewControllerComponent
@end

@interface _NSTextFormattingViewControllerComponentGroup : NSObject
@end
@implementation _NSTextFormattingViewControllerComponentGroup
@end

@interface _NSTextFormattingViewControllerConfiguration : NSObject
@end
@implementation _NSTextFormattingViewControllerConfiguration
@end
