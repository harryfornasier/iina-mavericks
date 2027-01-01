//
//  MavericksShims.m
//  iina
//
//  OS X 10.9 never sends viewDidLoad, viewWillAppear or viewDidAppear to view
//  controllers, and doesn't look for a nib named after the class. IINA relies
//  on all of these, so provide them when AppKit doesn't.
//

#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>
#import "MavericksShims.h"

/// Invisible subview that reports when the view containing it becomes visible.
@interface IINAAppearanceObserverView : NSView
@property (nonatomic, weak) NSViewController *controller;
@property (nonatomic) BOOL appeared;
@end

@implementation IINAAppearanceObserverView

- (void)update {
  BOOL visible = self.window != nil && !self.isHiddenOrHasHiddenAncestor;
  if (visible == self.appeared) return;
  self.appeared = visible;
  if (!visible) return;
  id controller = self.controller;
  for (NSString *name in @[@"viewWillAppear", @"viewDidAppear"]) {
    SEL selector = NSSelectorFromString(name);
    if ([controller respondsToSelector:selector]) {
      ((void (*)(id, SEL))[controller methodForSelector:selector])(controller, selector);
    }
  }
}

- (void)viewDidMoveToWindow {
  [super viewDidMoveToWindow];
  [self update];
}

- (void)viewDidHide {
  [super viewDidHide];
  [self update];
}

- (void)viewDidUnhide {
  [super viewDidUnhide];
  [self update];
}

- (NSView *)hitTest:(NSPoint)point {
  return nil;
}

@end

static void (*originalLoadView)(id, SEL);
static char topLevelObjectsKey;
static char viewLoadedKey;

BOOL IINAHasLoadedView(NSViewController *controller) {
  return objc_getAssociatedObject(controller, &viewLoadedKey) != nil;
}

static void loadView(NSViewController *self, SEL _cmd) {
  if (self.nibName != nil) {
    originalLoadView(self, _cmd);
  } else {
    // Swift class names include the module, nib names don't.
    NSString *name = [NSStringFromClass([self class]) componentsSeparatedByString:@"."].lastObject;
    NSArray *objects = nil;
    if (![[NSBundle mainBundle] loadNibNamed:name owner:self topLevelObjects:&objects]) {
      [NSException raise:NSInternalInconsistencyException format:@"Cannot load nib %@", name];
    }
    objc_setAssociatedObject(self, &topLevelObjectsKey, objects, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  }

  objc_setAssociatedObject(self, &viewLoadedKey, @YES, OBJC_ASSOCIATION_RETAIN_NONATOMIC);

  SEL didLoad = NSSelectorFromString(@"viewDidLoad");
  if ([self respondsToSelector:didLoad]) {
    ((void (*)(id, SEL))[self methodForSelector:didLoad])(self, didLoad);
  }

  IINAAppearanceObserverView *observer = [[IINAAppearanceObserverView alloc] initWithFrame:NSZeroRect];
  observer.controller = self;
  [self.view addSubview:observer];
}

@interface IINAMavericksShims : NSObject
@end

@implementation IINAMavericksShims

+ (void)load {
  if ([NSViewController instancesRespondToSelector:NSSelectorFromString(@"viewDidLoad")]) return;
  Method method = class_getInstanceMethod([NSViewController class], @selector(loadView));
  originalLoadView = (void (*)(id, SEL))method_getImplementation(method);
  method_setImplementation(method, (IMP)loadView);
}

@end
