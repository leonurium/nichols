#import <Foundation/Foundation.h>
#import <AppKit/AppKit.h>

NS_ASSUME_NONNULL_BEGIN

/// Presents a full-width interactive view in the system-modal Touch Bar.
///
/// Based on two working open-source implementations (jangoeksu/TouchBarPET and
/// hamzabdr36/TouchBarPet), which both use this exact arrangement:
///
/// - The bar's single item is a custom `NSView` with
///   `allowedTouchTypes = [.direct]`, `intrinsicContentSize = 1085 x 30`, and
///   `touchesBegan/Moved/Ended` overrides. That is what delivers taps **with
///   coordinates and drags** — a plain button gives neither.
/// - `principalItemIdentifier` must be the *canvas* identifier, and that same
///   identifier must also be in `defaultItemIdentifiers`. Pointing it at the
///   Control Strip anchor asserts in NSTouchBarItemTree.
/// - Presentation uses `presentSystemModalTouchBar:placement:systemTrayItemIdentifier:`
///   when available (placement 1 = stays until dismissed).
@interface NBTouchBarTray : NSObject

/// Installs `bar` as the system-modal bar, with `trayID` as the Control Strip anchor.
+ (BOOL)presentBar:(NSTouchBar *)bar trayIdentifier:(NSString *)trayID
    NS_SWIFT_NAME(present(_:trayIdentifier:));

+ (void)dismissBar:(NSTouchBar *)bar NS_SWIFT_NAME(dismiss(_:));

/// Adds `item` to the Control Strip and makes it visible.
+ (void)installTrayItem:(NSTouchBarItem *)item identifier:(NSString *)identifier
    NS_SWIFT_NAME(installItem(_:identifier:));

/// Removes the Control Strip item.
+ (void)removeTrayItem:(NSString *)identifier NS_SWIFT_NAME(removeItem(_:));

/// Whether the close box is shown while the modal bar is frontmost.
+ (void)setCloseBoxVisible:(BOOL)visible;

@end

NS_ASSUME_NONNULL_END
