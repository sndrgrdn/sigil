#import <AppKit/AppKit.h>
#import <Carbon/Carbon.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <errno.h>
#import <fcntl.h>
#import <stdatomic.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>
#import "sigil_native.h"
#import "sigil_native_internal.h"

static NSString *sigil_utf8_string(const uint8_t *ptr, uint64_t len) {
    return sigil_nsstring_utf8(ptr, len, 16384u);
}

int32_t sigil_mac_frontmost_pid(void) {
    @autoreleasepool {
        NSRunningApplication *app = [[NSWorkspace sharedWorkspace] frontmostApplication];
        if (app == nil) {
            return 0;
        }
        pid_t pid = app.processIdentifier;
        if (pid <= 0 || pid == getpid()) {
            return 0;
        }
        return (int32_t)pid;
    }
}

uint8_t sigil_mac_is_dark_appearance(void) {
    @autoreleasepool {
        NSString *style = [[NSUserDefaults standardUserDefaults] stringForKey:@"AppleInterfaceStyle"];
        return (style != nil && [style caseInsensitiveCompare:@"Dark"] == NSOrderedSame) ? 1u : 0u;
    }
}

uint8_t sigil_mac_reduce_motion(void) {
    @autoreleasepool {
        return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceMotion] ? 1u : 0u;
    }
}

uint8_t sigil_mac_reduce_transparency(void) {
    @autoreleasepool {
        return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldReduceTransparency] ? 1u : 0u;
    }
}

uint8_t sigil_mac_increase_contrast(void) {
    @autoreleasepool {
        return [[NSWorkspace sharedWorkspace] accessibilityDisplayShouldIncreaseContrast] ? 1u : 0u;
    }
}

uint8_t sigil_mac_open_url(const uint8_t *url_ptr, uint64_t url_len) {
    @autoreleasepool {
        NSString *raw = sigil_utf8_string(url_ptr, url_len);
        if (raw == nil) {
            return 0u;
        }
        NSURL *url = [NSURL URLWithString:raw];
        if (url == nil) {
            return 0u;
        }
        NSString *scheme = url.scheme;
        if (scheme == nil || scheme.length == 0u) {
            return 0u;
        }
        return [[NSWorkspace sharedWorkspace] openURL:url] ? 1u : 0u;
    }
}

static uint8_t sigil_fchmod_nofollow(NSString *path, mode_t mode, int extra_flags, bool allow_missing) {
    const char *cpath = path.fileSystemRepresentation;
    if (cpath == NULL) {
        return 0u;
    }
    int fd = open(cpath, O_RDONLY | O_NOFOLLOW | O_CLOEXEC | extra_flags);
    if (fd < 0) {
        return (allow_missing && errno == ENOENT) ? 1u : 0u;
    }
    int rc = fchmod(fd, mode);
    close(fd);
    return (rc == 0) ? 1u : 0u;
}

uint8_t sigil_mac_ensure_private_dir(const uint8_t *path_ptr, uint64_t path_len) {
    @autoreleasepool {
        NSString *path = sigil_utf8_string(path_ptr, path_len);
        if (path == nil) {
            return 0u;
        }
        NSFileManager *fm = [NSFileManager defaultManager];
        NSDictionary<NSFileAttributeKey, id> *attrs = @{
            NSFilePosixPermissions: @(0700),
        };
        NSError *err = nil;
        if (![fm createDirectoryAtPath:path withIntermediateDirectories:YES attributes:attrs error:&err]) {
            return 0u;
        }
        return sigil_fchmod_nofollow(path, 0700, O_DIRECTORY, false);
    }
}

uint8_t sigil_mac_chmod_0600(const uint8_t *path_ptr, uint64_t path_len) {
    @autoreleasepool {
        NSString *path = sigil_utf8_string(path_ptr, path_len);
        if (path == nil) {
            return 0u;
        }
        uint8_t ok = sigil_fchmod_nofollow(path, 0600, 0, true);
        NSString *wal = [path stringByAppendingString:@"-wal"];
        NSString *shm = [path stringByAppendingString:@"-shm"];
        ok = (uint8_t)(ok & sigil_fchmod_nofollow(wal, 0600, 0, true));
        ok = (uint8_t)(ok & sigil_fchmod_nofollow(shm, 0600, 0, true));
        return ok;
    }
}

static _Atomic uint32_t g_sigil_bg_cancel_gen = 0u;

uint32_t sigil_bg_cancel_gen(void) {
    return atomic_load_explicit(&g_sigil_bg_cancel_gen, memory_order_acquire);
}

void sigil_mac_cancel_bg_work(void) {
    atomic_fetch_add_explicit(&g_sigil_bg_cancel_gen, 1u, memory_order_release);
}

void sigil_mac_wake_loop(void) {
    dispatch_async(dispatch_get_main_queue(), ^{
        NSEvent *ev = [NSEvent otherEventWithType:NSEventTypeApplicationDefined
                                         location:NSZeroPoint
                                    modifierFlags:0
                                        timestamp:0
                                     windowNumber:0
                                          context:nil
                                          subtype:0
                                            data1:0
                                            data2:0];
        if (ev != nil) {
            [NSApp postEvent:ev atStart:NO];
        }
    });
}

static _Atomic bool g_sigil_opened_at_login = false;

__attribute__((constructor))
static void sigil_watch_login_launch(void) {
    [[NSNotificationCenter defaultCenter]
        addObserverForName:NSApplicationDidFinishLaunchingNotification
                    object:nil
                     queue:nil
                usingBlock:^(NSNotification *note) {
        (void)note;
        NSAppleEventDescriptor *ev = [[NSAppleEventManager sharedAppleEventManager] currentAppleEvent];
        if (ev != nil && ev.eventID == kAEOpenApplication) {
            NSAppleEventDescriptor *prop = [ev paramDescriptorForKeyword:keyAEPropData];
            if (prop != nil && prop.enumCodeValue == keyAELaunchedAsLogInItem) {
                atomic_store_explicit(&g_sigil_opened_at_login, true, memory_order_release);
            }
        }
    }];
}

uint8_t sigil_mac_opened_at_login(void) {
    return atomic_load_explicit(&g_sigil_opened_at_login, memory_order_acquire) ? 1u : 0u;
}

uint8_t sigil_mac_hand_over(void) {
    @autoreleasepool {
        NSString *bundle_id = [[NSBundle mainBundle] bundleIdentifier];
        if (bundle_id == nil || bundle_id.length == 0u) {
            return 0u;
        }
        pid_t my_pid = getpid();
        NSArray<NSRunningApplication *> *apps =
            [NSRunningApplication runningApplicationsWithBundleIdentifier:bundle_id];
        for (NSRunningApplication *app in apps) {
            if (app.processIdentifier == my_pid || app.terminated || app.bundleURL == nil) {
                continue;
            }
            dispatch_semaphore_t sem = dispatch_semaphore_create(0);
            NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
            [[NSWorkspace sharedWorkspace] openApplicationAtURL:app.bundleURL
                                                  configuration:cfg
                                              completionHandler:^(NSRunningApplication *opened, NSError *err) {
                (void)opened;
                (void)err;
                dispatch_semaphore_signal(sem);
            }];
            (void)dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 3 * NSEC_PER_SEC));
            return 1u;
        }
        return 0u;
    }
}

float sigil_mac_backing_scale(void) {
    @autoreleasepool {
        NSWindow *win = [NSApp keyWindow];
        CGFloat scale = (win != nil) ? win.backingScaleFactor : 0.0;
        if (!(scale > 0.0)) {
            NSScreen *main_scr = [NSScreen mainScreen];
            scale = (main_scr != nil) ? main_scr.backingScaleFactor : 0.0;
        }
        return (scale > 0.0) ? (float)scale : 2.0f;
    }
}

float sigil_mac_mouse_screen_y(void) {
    @autoreleasepool {
        return (float)[NSEvent mouseLocation].y;
    }
}

void sigil_mac_style_panel_border(uint32_t rim_rgb, float rim_alpha, float corner_radius) {
    @autoreleasepool {
        CGFloat r = (CGFloat)((rim_rgb >> 16u) & 0xFFu) / 255.0;
        CGFloat g = (CGFloat)((rim_rgb >> 8u) & 0xFFu) / 255.0;
        CGFloat b = (CGFloat)(rim_rgb & 0xFFu) / 255.0;
        CGFloat a = (CGFloat)(rim_alpha < 0.0f ? 0.0f : (rim_alpha > 1.0f ? 1.0f : rim_alpha));
        NSColor *rim = [NSColor colorWithSRGBRed:r green:g blue:b alpha:a];
        CGFloat rad = (corner_radius > 0.0f) ? (CGFloat)corner_radius : 0.0;

        for (NSWindow *w in [NSApp windows]) {
            if (![w isKindOfClass:[NSPanel class]]) {
                continue;
            }
            NSView *root = w.contentView;
            if (root == nil) {
                continue;
            }
            root.wantsLayer = YES;
            root.layer.cornerRadius = rad;
            root.layer.cornerCurve = kCACornerCurveContinuous;
            root.layer.masksToBounds = rad > 0.0;
            for (NSView *sub in root.subviews) {
                if ([sub isKindOfClass:[NSVisualEffectView class]] && !sub.hidden) {
                    NSVisualEffectView *fv = (NSVisualEffectView *)sub;
                    fv.material = NSVisualEffectMaterialPopover;
                    fv.blendingMode = NSVisualEffectBlendingModeBehindWindow;
                    fv.state = NSVisualEffectStateActive;
                }
                if (sub.layer != nil && [sub.layer isKindOfClass:[CAMetalLayer class]]) {
                    sub.layer.cornerRadius = rad;
                    sub.layer.cornerCurve = kCACornerCurveContinuous;
                    sub.layer.masksToBounds = rad > 0.0;
                    sub.layer.borderWidth = 1.0;
                    sub.layer.borderColor = rim.CGColor;
                }
            }
            [w invalidateShadow];
        }
    }
}
