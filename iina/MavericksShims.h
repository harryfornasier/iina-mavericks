#import <Cocoa/Cocoa.h>

/// Whether the view of a controller is loaded. Only works where AppKit has no `isViewLoaded` (OS X 10.9).
BOOL IINAHasLoadedView(NSViewController * _Nonnull controller);
