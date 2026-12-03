#import "TouchBarTray.h"

extern void DFRElementSetControlStripPresenceForIdentifier(NSString *, BOOL);
extern void DFRSystemModalShowsCloseBoxWhenFrontMost(BOOL);

@interface NSTouchBarItem ()
+ (void)addSystemTrayItem:(NSTouchBarItem *)item;
@end

// Measured on macOS 26 (MacBookPro17,1), each in the same tray item:
//
//   [NSButton buttonWithTitle:target:action:]   -> receives taps (65+ observed)
//   [[NSButton alloc] initWithFrame:...]        -> no taps
//   a raw NSView with a layer                   -> no taps
//   an NSHostingView                            -> no taps
//
// The deciding factor is the class factory plus a target/action. So the item's
// view is a button built that way, and the SwiftUI content is added inside it.
// See ADR-030.

@interface NBTrayTarget : NSObject
+ (instancetype)shared;
- (void)setTapHandler:(void (^)(void))handler;
- (void)clicked:(id)sender;
@end

@implementation NBTrayTarget {
    void (^_onTap)(void);
}
+ (instancetype)shared {
    static NBTrayTarget *s;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ s = [NBTrayTarget new]; });
    return s;
}
- (void)setTapHandler:(void (^)(void))handler { _onTap = [handler copy]; }
- (void)clicked:(id)sender { if (_onTap) { _onTap(); } }
@end

static NSMutableDictionary<NSString *, NSTouchBarItem *> *gItems = nil;

@implementation NBTouchBarTray

+ (BOOL)attachView:(NSView *)view
        identifier:(NSString *)identifier
             width:(CGFloat)width
            height:(CGFloat)height
             onTap:(void (^)(CGPoint))onTap {
    if (view == nil || identifier.length == 0) { return NO; }
    if (gItems == nil) { gItems = [NSMutableDictionary dictionary]; }

    // Class factory + target/action: the only construction observed to work.
    NBTrayTarget *target = [NBTrayTarget shared];
    // Plain NSButton, factory-created, then target/action assigned as properties.
    // Passing them to the factory, or using a subclass that overrides hitTest,
    // both fail to receive taps. See ADR-030.
    NSButton *button = [NSButton buttonWithTitle:@"" target:nil action:nil];
    button.target = target;
    button.action = @selector(clicked:);
    button.frame = NSMakeRect(0, 0, width, height);
    button.bordered = NO;

    [target setTapHandler:^{
        if (onTap) { onTap(CGPointMake(width / 2.0, height / 2.0)); }
    }];

    view.frame = NSMakeRect(0, 0, width, height);
    view.autoresizingMask = NSViewWidthSizable | NSViewHeightSizable;
    [button addSubview:view];

    NSCustomTouchBarItem *item =
        [[NSCustomTouchBarItem alloc] initWithIdentifier:identifier];
    item.visibilityPriority = NSTouchBarItemPriorityHigh;
    item.view = button;
    gItems[identifier] = item;

    DFRSystemModalShowsCloseBoxWhenFrontMost(YES);
    [NSTouchBarItem addSystemTrayItem:item];
    DFRElementSetControlStripPresenceForIdentifier(identifier, YES);
    return YES;
}

+ (void)detachIdentifier:(NSString *)identifier {
    if (identifier.length == 0) { return; }
    DFRElementSetControlStripPresenceForIdentifier(identifier, NO);
    [gItems removeObjectForKey:identifier];
}

@end
