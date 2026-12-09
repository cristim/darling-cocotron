#import <Foundation/Foundation.h>
#import <AppKit/AppKitExport.h>
#import <AppKit/AppKitIvarLayout.h>
#import <AppKit/NSAnimation.h>
#import <AppKit/NSViewController.h>

NS_ASSUME_NONNULL_BEGIN

@protocol NSPageControllerDelegate;

typedef NSString *NSPageControllerObjectIdentifier;

typedef NS_ENUM(NSInteger, NSPageControllerTransitionStyle) {
    NSPageControllerTransitionStyleStackHistory,
    NSPageControllerTransitionStyleStackBook,
    NSPageControllerTransitionStyleHorizontalStrip,
};

@interface NSPageController : NSViewController <NSAnimatablePropertyContainer, NSCoding> {
    NS_LEGACY_IVAR_PAD(_NSPageControllerReserved, 64)
    NS_EXTRA_IVARS_BEGIN(NSPageController)
        id<NSPageControllerDelegate> _delegate;
        NSViewController *_selectedViewController;
        NSArray *_arrangedObjects;
        NSMutableDictionary *_viewControllersByIdentifier;
        NSDictionary *_animations;
        NSInteger _selectedIndex;
        NSPageControllerTransitionStyle _transitionStyle;
    NS_EXTRA_IVARS_END(NSPageController)
}

@property (weak, nullable) id<NSPageControllerDelegate> delegate;
@property (readonly, strong, nullable) NSViewController *selectedViewController;
@property (copy) NSArray *arrangedObjects;
@property NSInteger selectedIndex;
@property NSPageControllerTransitionStyle transitionStyle;

- (void)navigateForwardToObject:(id)object;
- (IBAction)navigateForward:(nullable id)sender;
- (IBAction)navigateBack:(nullable id)sender;
- (IBAction)takeSelectedIndexFrom:(nullable id)sender;
- (void)completeTransition;

@end

@protocol NSPageControllerDelegate <NSObject>
@optional
- (NSPageControllerObjectIdentifier)pageController:(NSPageController *)pageController
                               identifierForObject:(id)object;
- (NSViewController *)pageController:(NSPageController *)pageController
         viewControllerForIdentifier:(NSPageControllerObjectIdentifier)identifier;
- (void)pageController:(NSPageController *)pageController
 prepareViewController:(NSViewController *)viewController
            withObject:(nullable id)object;
- (NSRect)pageController:(NSPageController *)pageController
          frameForObject:(nullable id)object;
- (void)pageControllerWillStartLiveTransition:(NSPageController *)pageController;
- (void)pageControllerDidEndLiveTransition:(NSPageController *)pageController;
- (void)pageController:(NSPageController *)pageController
   didTransitionToObject:(id)object;
@end

NS_ASSUME_NONNULL_END
