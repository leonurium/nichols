#import "TouchBarTray.h"
#import <dlfcn.h>

// All private symbols are resolved at runtime (dlopen/dlsym, respondsToSelector)
// so the app still builds and launches if Apple renames or removes any of them.
// The arrangement below is taken from two working open-source projects
// (jangoeksu/TouchBarPET, hamzabdr36/TouchBarPet). See ADR-035.

static void *NBSymbol(const char *name) {
    static void *handle = NULL;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        handle = dlopen("/System/Library/PrivateFrameworks/DFRFoundation.framework/DFRFoundation",
                        RTLD_LAZY);
    });
    return handle ? dlsym(handle, name) : NULL;
}

@implementation NBTouchBarTray

+ (BOOL)presentBar:(NSTouchBar *)bar trayIdentifier:(NSString *)trayID {
    if (bar == nil || trayID.length == 0) { return NO; }
    Class cls = [NSTouchBar class];

    // macOS 10.14+: the placement variant. Placement 1 = system modal, and it
    // stays until dismissed. This is the call that actually keeps the bar up.
    SEL withPlacement =
        NSSelectorFromString(@"presentSystemModalTouchBar:placement:systemTrayItemIdentifier:");
    if ([cls respondsToSelector:withPlacement]) {
        IMP imp = [cls methodForSelector:withPlacement];
        ((void (*)(id, SEL, id, NSInteger, id))imp)(cls, withPlacement, bar, 1, trayID);
        return YES;
    }

    // Older / alias names, newest first.
    NSArray<NSString *> *names = @[
        @"presentSystemModalTouchBar:systemTrayItemIdentifier:",
        @"presentSystemModalFunctionBar:systemTrayItemIdentifier:",
    ];
    for (NSString *name in names) {
        SEL selector = NSSelectorFromString(name);
        if ([cls respondsToSelector:selector]) {
            IMP imp = [cls methodForSelector:selector];
            ((void (*)(id, SEL, id, id))imp)(cls, selector, bar, trayID);
            return YES;
        }
    }
    return NO;
}

+ (void)dismissBar:(NSTouchBar *)bar {
    if (bar == nil) { return; }
    Class cls = [NSTouchBar class];
    for (NSString *name in @[@"dismissSystemModalTouchBar:", @"dismissSystemModalFunctionBar:"]) {
        SEL selector = NSSelectorFromString(name);
        if ([cls respondsToSelector:selector]) {
            IMP imp = [cls methodForSelector:selector];
            ((void (*)(id, SEL, id))imp)(cls, selector, bar);
            return;
        }
    }
}

+ (void)installTrayItem:(NSTouchBarItem *)item identifier:(NSString *)identifier {
    if (item == nil || identifier.length == 0) { return; }
    SEL selector = NSSelectorFromString(@"addSystemTrayItem:");
    if ([NSTouchBarItem respondsToSelector:selector]) {
        IMP imp = [NSTouchBarItem methodForSelector:selector];
        ((void (*)(id, SEL, id))imp)([NSTouchBarItem class], selector, item);
    }
    void (*setPresence)(NSString *, BOOL) =
        (void (*)(NSString *, BOOL))NBSymbol("DFRElementSetControlStripPresenceForIdentifier");
    if (setPresence) { setPresence(identifier, YES); }
}

+ (void)removeTrayItem:(NSString *)identifier {
    if (identifier.length == 0) { return; }
    void (*setPresence)(NSString *, BOOL) =
        (void (*)(NSString *, BOOL))NBSymbol("DFRElementSetControlStripPresenceForIdentifier");
    if (setPresence) { setPresence(identifier, NO); }
}

+ (void)setCloseBoxVisible:(BOOL)visible {
    void (*fn)(BOOL) = (void (*)(BOOL))NBSymbol("DFRSystemModalShowsCloseBoxWhenFrontMost");
    if (fn) { fn(visible); }
}

@end
