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

/// Swift class names include the module, nib names don't. Before 10.10 the runtime returns the
/// mangled name, such as _TtC4IINA22PlaylistViewController. The numbers are the lengths of the parts.
static NSString *nibNameForClass(Class class) {
  NSString *name = NSStringFromClass(class);
  if (![name hasPrefix:@"_TtC"]) return [name componentsSeparatedByString:@"."].lastObject;
  NSScanner *scanner = [NSScanner scannerWithString:name];
  scanner.scanLocation = 4;
  NSInteger length = 0;
  NSString *part = name;
  while ([scanner scanInteger:&length] && length > 0 && scanner.scanLocation + length <= name.length) {
    part = [name substringWithRange:NSMakeRange(scanner.scanLocation, length)];
    scanner.scanLocation += length;
  }
  return part;
}

static void loadView(NSViewController *self, SEL _cmd) {
  // AppKit's own controllers, such as those of the open panel, don't expect any of this
  if ([NSBundle bundleForClass:[self class]] != [NSBundle mainBundle]) {
    originalLoadView(self, _cmd);
    return;
  }

  if (self.nibName != nil) {
    originalLoadView(self, _cmd);
  } else {
    NSString *name = nibNameForClass([self class]);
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

static void (*originalReportException)(id, SEL, NSException *);

/// AppKit catches exceptions in event handlers and only logs them, so a call to a method that
/// 10.9 doesn't have looks like a click that does nothing. Show the first one instead.
static void reportException(NSApplication *self, SEL _cmd, NSException *exception) {
  originalReportException(self, _cmd, exception);

  NSArray *symbols = exception.callStackSymbols ?: @[];
  NSString *details = [NSString stringWithFormat:@"%@: %@\n\n%@\n", exception.name, exception.reason,
                       [symbols componentsJoinedByString:@"\n"]];
  NSString *path = [@"~/Library/Logs/IINA-error.txt" stringByExpandingTildeInPath];

  static BOOL reported = NO;
  if (reported) return;
  reported = YES;
  [details writeToFile:path atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  // Not with dispatch_async, which would hold up the main queue while the alert is open
  CFRunLoopPerformBlock(CFRunLoopGetMain(), kCFRunLoopCommonModes, ^{
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = @"IINA ran into a problem";
    alert.informativeText = [NSString stringWithFormat:@"%@\n\nDetails were saved to ~/Library/Logs/IINA-error.txt",
                             exception.reason];
    [alert runModal];
  });
}

@interface IINAMavericksShims : NSObject
@end

@implementation IINAMavericksShims

+ (void)load {
  if ([NSViewController instancesRespondToSelector:NSSelectorFromString(@"viewDidLoad")]) return;

  Method report = class_getInstanceMethod([NSApplication class], @selector(reportException:));
  originalReportException = (void (*)(id, SEL, NSException *))method_getImplementation(report);
  method_setImplementation(report, (IMP)reportException);

  Method method = class_getInstanceMethod([NSViewController class], @selector(loadView));
  originalLoadView = (void (*)(id, SEL))method_getImplementation(method);
  method_setImplementation(method, (IMP)loadView);
}

@end
