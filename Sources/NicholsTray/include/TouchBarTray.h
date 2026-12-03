#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Registers a view as a Control Strip (system tray) item.
///
/// Two findings drive this design (ADR-030):
/// 1. A raw `NSView` in a tray item paints but never receives touches; an
///    `NSButton` in the same place receives them immediately.
/// 2. A SwiftUI view hosting the content is display-only here, so taps are
///    captured by the enclosing button and delivered through `onTap`.
@interface NBTouchBarTray : NSObject

/// Adds `view` to the Control Strip. `onTap` receives the tap location in view
/// coordinates. The item is retained for the life of the process.
+ (BOOL)attachView:(NSView *)view
        identifier:(NSString *)identifier
             width:(CGFloat)width
            height:(CGFloat)height
             onTap:(nullable void (^)(CGPoint location))onTap;

+ (void)detachIdentifier:(NSString *)identifier;

@end

NS_ASSUME_NONNULL_END
