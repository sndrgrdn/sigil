#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <CoreServices/CoreServices.h>
#import <Foundation/Foundation.h>
#import <dispatch/dispatch.h>
#import <stdatomic.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>
#import "sigil_native.h"
#import "sigil_native_internal.h"

typedef struct {
    char *title;
    char *path;
    char *bundle_id;
} SigilAppEntry;

typedef struct {
    SigilAppEntry *entries;
    uint32_t count;
    uint32_t cap;
} SigilAppSnapshot;

static char *dup_nsstring(NSString *s) {
    if (s == nil) {
        char *empty = (char *)calloc(1u, 1u);
        return empty;
    }
    const char *utf8 = [s UTF8String];
    if (utf8 == NULL) {
        char *empty = (char *)calloc(1u, 1u);
        return empty;
    }
    size_t len = strlen(utf8);
    char *copy = (char *)malloc(len + 1u);
    if (copy == NULL) {
        return NULL;
    }
    memcpy(copy, utf8, len + 1u);
    return copy;
}

static uint8_t copy_cstr_to_buf(const char *src, uint8_t *dst, uint64_t cap, uint64_t *out_len) {
    if (out_len == NULL) {
        return 0u;
    }
    if (src == NULL) {
        *out_len = 0u;
        return 1u;
    }
    uint64_t len = (uint64_t)strlen(src);
    if (len > cap) {
        *out_len = cap;
        if (dst != NULL && cap > 0u) {
            memcpy(dst, src, (size_t)cap);
        }
        return 0u;
    }
    *out_len = len;
    if (dst != NULL && len > 0u) {
        memcpy(dst, src, (size_t)len);
    }
    return 1u;
}

static bool snapshot_push(SigilAppSnapshot *snap, NSString *title, NSString *path, NSString *bundle_id) {
    if (snap->count == snap->cap) {
        uint32_t next_cap = snap->cap == 0u ? 64u : snap->cap * 2u;
        SigilAppEntry *next = (SigilAppEntry *)realloc(snap->entries, (size_t)next_cap * sizeof(SigilAppEntry));
        if (next == NULL) {
            return false;
        }
        snap->entries = next;
        snap->cap = next_cap;
    }
    char *t = dup_nsstring(title);
    char *p = dup_nsstring(path);
    char *b = dup_nsstring(bundle_id);
    if (t == NULL || p == NULL || b == NULL) {
        free(t);
        free(p);
        free(b);
        return false;
    }
    snap->entries[snap->count].title = t;
    snap->entries[snap->count].path = p;
    snap->entries[snap->count].bundle_id = b;
    snap->count += 1u;
    return true;
}

static void add_app_bundle(
    SigilAppSnapshot *snap,
    NSFileManager *fm,
    NSMutableSet<NSString *> *seen_paths,
    NSString *app_path
) {
    NSString *canon = [app_path stringByStandardizingPath];
    if ([seen_paths containsObject:canon]) {
        return;
    }
    BOOL is_dir = NO;
    if (![fm fileExistsAtPath:canon isDirectory:&is_dir] || !is_dir) {
        return;
    }
    NSString *plist_path = [canon stringByAppendingPathComponent:@"Contents/Info.plist"];
    NSDictionary *info = [NSDictionary dictionaryWithContentsOfFile:plist_path];
    if (info != nil) {
        id bg = info[@"LSBackgroundOnly"];
        if ([bg isKindOfClass:[NSNumber class]] && [(NSNumber *)bg boolValue]) {
            return;
        }
        if ([bg isKindOfClass:[NSString class]] && [(NSString *)bg isEqualToString:@"1"]) {
            return;
        }
    }
    NSString *bundle_id = @"";
    if (info != nil && [info[@"CFBundleIdentifier"] isKindOfClass:[NSString class]]) {
        bundle_id = info[@"CFBundleIdentifier"];
    }
    if ([bundle_id isEqualToString:@"com.sndrgrdn.sigil"]) {
        return;
    }
    [seen_paths addObject:canon];

    NSString *title = nil;
    if (info != nil) {
        id disp = info[@"CFBundleDisplayName"];
        if ([disp isKindOfClass:[NSString class]] && [(NSString *)disp length] > 0u) {
            title = disp;
        } else {
            id name = info[@"CFBundleName"];
            if ([name isKindOfClass:[NSString class]] && [(NSString *)name length] > 0u) {
                title = name;
            }
        }
    }
    if (title == nil || title.length == 0u) {
        title = [[canon lastPathComponent] stringByDeletingPathExtension];
    }
    (void)snapshot_push(snap, title, canon, bundle_id);
}

static void scan_dir(
    SigilAppSnapshot *snap,
    NSFileManager *fm,
    NSMutableSet<NSString *> *seen_paths,
    NSString *dir,
    int depth
) {
    if (depth > 3) {
        return;
    }
    BOOL is_dir = NO;
    if (![fm fileExistsAtPath:dir isDirectory:&is_dir] || !is_dir) {
        return;
    }
    NSError *err = nil;
    NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:dir error:&err];
    if (items == nil) {
        return;
    }
    for (NSString *name in items) {
        if ([name hasPrefix:@"."]) {
            continue;
        }
        NSString *full = [dir stringByAppendingPathComponent:name];
        if ([[name pathExtension] caseInsensitiveCompare:@"app"] == NSOrderedSame) {
            add_app_bundle(snap, fm, seen_paths, full);
            continue;
        }
        BOOL child_dir = NO;
        if (depth < 3 && [fm fileExistsAtPath:full isDirectory:&child_dir] && child_dir) {
            scan_dir(snap, fm, seen_paths, full, depth + 1);
        }
    }
}

static int compare_app_entries(const void *a, const void *b) {
    const SigilAppEntry *ea = (const SigilAppEntry *)a;
    const SigilAppEntry *eb = (const SigilAppEntry *)b;
    int cmp = strcmp(ea->path != NULL ? ea->path : "", eb->path != NULL ? eb->path : "");
    if (cmp != 0) {
        return cmp;
    }
    cmp = strcmp(ea->bundle_id != NULL ? ea->bundle_id : "", eb->bundle_id != NULL ? eb->bundle_id : "");
    if (cmp != 0) {
        return cmp;
    }
    return strcmp(ea->title != NULL ? ea->title : "", eb->title != NULL ? eb->title : "");
}

static NSArray<NSString *> *parse_newline_paths(const uint8_t *dirs_ptr, uint64_t dirs_len) {
    if (dirs_ptr == NULL || dirs_len == 0u) {
        return nil;
    }
    NSString *raw = sigil_nsstring_utf8(dirs_ptr, dirs_len, 65536u);
    if (raw == nil || raw.length == 0u) {
        return nil;
    }
    NSMutableArray<NSString *> *out = [NSMutableArray array];
    for (NSString *line in [raw componentsSeparatedByString:@"\n"]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (trimmed.length > 0u) {
            [out addObject:trimmed];
        }
    }
    return out;
}

static NSArray<NSString *> *sigil_default_app_roots(void) {
    NSString *home_apps = [NSHomeDirectory() stringByAppendingPathComponent:@"Applications"];
    return @[
        @"/Applications",
        @"/System/Applications",
        @"/System/Library/CoreServices/Applications",
        home_apps,
    ];
}

static uint64_t scan_apps_with_roots(NSArray<NSString *> *roots, bool include_finder) {
    SigilAppSnapshot *snap = (SigilAppSnapshot *)calloc(1u, sizeof(SigilAppSnapshot));
    if (snap == NULL) {
        return 0u;
    }
    NSFileManager *fm = [[NSFileManager alloc] init];
    NSMutableSet<NSString *> *seen_paths = [NSMutableSet setWithCapacity:128u];
    for (NSString *root in roots) {
        scan_dir(snap, fm, seen_paths, root, 0);
    }
    if (include_finder) {
        add_app_bundle(snap, fm, seen_paths, @"/System/Library/CoreServices/Finder.app");
    }
    if (snap->count > 1u) {
        qsort(snap->entries, (size_t)snap->count, sizeof(SigilAppEntry), compare_app_entries);
    }
    return (uint64_t)(uintptr_t)snap;
}

uint64_t sigil_mac_scan_apps_snapshot(void) {
    @autoreleasepool {
        return scan_apps_with_roots(sigil_default_app_roots(), true);
    }
}

uint64_t sigil_mac_scan_apps_snapshot_in(const uint8_t *dirs_ptr, uint64_t dirs_len) {
    @autoreleasepool {
        NSArray<NSString *> *roots = parse_newline_paths(dirs_ptr, dirs_len);
        if (roots == nil || roots.count == 0u) {
            return 0u;
        }
        return scan_apps_with_roots(roots, false);
    }
}

typedef struct {
    FSEventStreamRef stream;
    void *queue_retained;
    _Atomic uint64_t generation;
    _Atomic bool stopped;
} SigilAppWatcher;

static void sigil_apps_fsevent_cb(
    ConstFSEventStreamRef stream_ref,
    void *client_info,
    size_t num_events,
    void *event_paths,
    const FSEventStreamEventFlags event_flags[],
    const FSEventStreamEventId event_ids[]
) {
    (void)stream_ref;
    (void)event_paths;
    (void)event_flags;
    (void)event_ids;
    if (client_info == NULL || num_events == 0u) {
        return;
    }
    SigilAppWatcher *w = (SigilAppWatcher *)client_info;
    if (atomic_load_explicit(&w->stopped, memory_order_acquire)) {
        return;
    }
    atomic_fetch_add_explicit(&w->generation, 1u, memory_order_release);
    sigil_mac_wake_loop();
}

uint64_t sigil_mac_apps_watcher_open(const uint8_t *dirs_ptr, uint64_t dirs_len) {
    @autoreleasepool {
        NSArray<NSString *> *roots = (dirs_ptr != NULL && dirs_len > 0u)
            ? parse_newline_paths(dirs_ptr, dirs_len)
            : sigil_default_app_roots();
        if (roots == nil || roots.count == 0u) {
            return 0u;
        }
        SigilAppWatcher *w = (SigilAppWatcher *)calloc(1u, sizeof(SigilAppWatcher));
        if (w == NULL) {
            return 0u;
        }
        atomic_init(&w->generation, 0u);
        atomic_init(&w->stopped, false);

        dispatch_queue_t q = dispatch_queue_create("com.sndrgrdn.sigil.apps-watcher", DISPATCH_QUEUE_SERIAL);
        if (q == nil) {
            free(w);
            return 0u;
        }

        FSEventStreamContext ctx = {
            .version = 0,
            .info = w,
            .retain = NULL,
            .release = NULL,
            .copyDescription = NULL,
        };
        FSEventStreamCreateFlags flags = kFSEventStreamCreateFlagUseCFTypes
            | kFSEventStreamCreateFlagWatchRoot;
        FSEventStreamRef stream = FSEventStreamCreate(
            kCFAllocatorDefault,
            sigil_apps_fsevent_cb,
            &ctx,
            (__bridge CFArrayRef)roots,
            kFSEventStreamEventIdSinceNow,
            0.25,
            flags
        );
        if (stream == NULL) {
            free(w);
            return 0u;
        }
        w->stream = stream;
        w->queue_retained = (void *)CFBridgingRetain(q);
        FSEventStreamSetDispatchQueue(stream, q);
        if (!FSEventStreamStart(stream)) {
            FSEventStreamInvalidate(stream);
            FSEventStreamRelease(stream);
            (void)CFBridgingRelease(w->queue_retained);
            free(w);
            return 0u;
        }
        return (uint64_t)(uintptr_t)w;
    }
}

uint64_t sigil_mac_apps_watcher_generation(uint64_t handle) {
    if (handle == 0u) {
        return 0u;
    }
    const SigilAppWatcher *w = (const SigilAppWatcher *)(uintptr_t)handle;
    return atomic_load_explicit(&w->generation, memory_order_acquire);
}

void sigil_mac_apps_watcher_close(uint64_t handle) {
    if (handle == 0u) {
        return;
    }
    @autoreleasepool {
        SigilAppWatcher *w = (SigilAppWatcher *)(uintptr_t)handle;
        atomic_store_explicit(&w->stopped, true, memory_order_release);
        if (w->stream != NULL) {
            FSEventStreamStop(w->stream);
            FSEventStreamInvalidate(w->stream);
            FSEventStreamRelease(w->stream);
            w->stream = NULL;
        }
        if (w->queue_retained != NULL) {
            dispatch_queue_t q = (__bridge dispatch_queue_t)w->queue_retained;
            dispatch_sync(q, ^{});
            (void)CFBridgingRelease(w->queue_retained);
            w->queue_retained = NULL;
        }
        free(w);
    }
}

uint32_t sigil_mac_scan_apps_len(uint64_t handle) {
    if (handle == 0u) {
        return 0u;
    }
    const SigilAppSnapshot *snap = (const SigilAppSnapshot *)(uintptr_t)handle;
    return snap->count;
}

uint8_t sigil_mac_scan_apps_get(
    uint64_t handle,
    uint32_t index,
    uint8_t *title_buf,
    uint64_t title_cap,
    uint64_t *out_title_len,
    uint8_t *path_buf,
    uint64_t path_cap,
    uint64_t *out_path_len,
    uint8_t *bundle_buf,
    uint64_t bundle_cap,
    uint64_t *out_bundle_len
) {
    if (handle == 0u) {
        return 0u;
    }
    const SigilAppSnapshot *snap = (const SigilAppSnapshot *)(uintptr_t)handle;
    if (index >= snap->count) {
        return 0u;
    }
    const SigilAppEntry *e = &snap->entries[index];
    uint8_t ok = 1u;
    ok &= copy_cstr_to_buf(e->title, title_buf, title_cap, out_title_len);
    ok &= copy_cstr_to_buf(e->path, path_buf, path_cap, out_path_len);
    ok &= copy_cstr_to_buf(e->bundle_id, bundle_buf, bundle_cap, out_bundle_len);
    return ok;
}

void sigil_mac_scan_apps_free(uint64_t handle) {
    if (handle == 0u) {
        return;
    }
    SigilAppSnapshot *snap = (SigilAppSnapshot *)(uintptr_t)handle;
    for (uint32_t i = 0u; i < snap->count; i++) {
        free(snap->entries[i].title);
        free(snap->entries[i].path);
        free(snap->entries[i].bundle_id);
    }
    free(snap->entries);
    free(snap);
}

static void ax_raise_first_window(pid_t pid) {
    if (pid <= 0 || !AXIsProcessTrusted()) {
        return;
    }
    AXUIElementRef app_el = AXUIElementCreateApplication(pid);
    if (app_el == NULL) {
        return;
    }
    CFTypeRef windows_val = NULL;
    AXError err = AXUIElementCopyAttributeValue(app_el, kAXWindowsAttribute, &windows_val);
    if (err == kAXErrorSuccess && windows_val != NULL && CFGetTypeID(windows_val) == CFArrayGetTypeID()) {
        CFArrayRef wins = (CFArrayRef)windows_val;
        CFIndex count = CFArrayGetCount(wins);
        if (count > 0) {
            AXUIElementRef win = (AXUIElementRef)CFArrayGetValueAtIndex(wins, 0);
            CFTypeRef min_val = NULL;
            if (AXUIElementCopyAttributeValue(win, kAXMinimizedAttribute, &min_val) == kAXErrorSuccess && min_val != NULL) {
                if (CFGetTypeID(min_val) == CFBooleanGetTypeID() && CFBooleanGetValue((CFBooleanRef)min_val)) {
                    (void)AXUIElementSetAttributeValue(win, kAXMinimizedAttribute, kCFBooleanFalse);
                }
                CFRelease(min_val);
            }
            (void)AXUIElementPerformAction(win, kAXRaiseAction);
        }
    }
    if (windows_val != NULL) {
        CFRelease(windows_val);
    }
    CFRelease(app_el);
}

static bool sigil_has_onscreen_layer0_window(pid_t pid) {
    CGWindowListOption opts = kCGWindowListOptionOnScreenOnly | kCGWindowListExcludeDesktopElements;
    CFArrayRef list = CGWindowListCopyWindowInfo(opts, kCGNullWindowID);
    if (list == NULL) {
        return false;
    }
    bool found = false;
    CFIndex count = CFArrayGetCount(list);
    for (CFIndex i = 0; i < count; i++) {
        CFDictionaryRef dict = (CFDictionaryRef)CFArrayGetValueAtIndex(list, i);
        if (dict == NULL || CFGetTypeID(dict) != CFDictionaryGetTypeID()) {
            continue;
        }
        CFNumberRef pid_num = (CFNumberRef)CFDictionaryGetValue(dict, kCGWindowOwnerPID);
        CFNumberRef layer_num = (CFNumberRef)CFDictionaryGetValue(dict, kCGWindowLayer);
        int64_t owner_pid = 0;
        int64_t layer = -1;
        if (pid_num != NULL && CFGetTypeID(pid_num) == CFNumberGetTypeID()
            && layer_num != NULL && CFGetTypeID(layer_num) == CFNumberGetTypeID()
            && CFNumberGetValue(pid_num, kCFNumberSInt64Type, &owner_pid)
            && CFNumberGetValue(layer_num, kCFNumberSInt64Type, &layer)
            && owner_pid == (int64_t)pid && layer == 0) {
            found = true;
            break;
        }
    }
    CFRelease(list);
    return found;
}

static uint8_t sigil_open_app_url(NSURL *url, uint8_t new_instance) {
    if (url == nil) {
        return 0u;
    }
    NSWorkspaceOpenConfiguration *cfg = [NSWorkspaceOpenConfiguration configuration];
    cfg.activates = YES;
    cfg.createsNewApplicationInstance = (new_instance != 0u);
    BOOL raise_win = (new_instance == 0u);
    [[NSWorkspace sharedWorkspace] openApplicationAtURL:url
                                          configuration:cfg
                                      completionHandler:^(NSRunningApplication *app, NSError *err) {
        if (raise_win && err == nil && app != nil && !app.terminated) {
            pid_t pid = app.processIdentifier;
            dispatch_async(dispatch_get_main_queue(), ^{
                ax_raise_first_window(pid);
            });
        }
    }];
    return 1u;
}

uint8_t sigil_mac_launch_or_focus(
    const uint8_t *path_ptr,
    uint64_t path_len,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len,
    uint8_t new_instance
) {
    @autoreleasepool {
        NSString *path = sigil_nsstring_utf8(path_ptr, path_len, 0u) ?: @"";
        NSString *bundle_id = sigil_nsstring_utf8(bundle_ptr, bundle_len, 0u) ?: @"";

        if (path.length > 0u) {
            NSURL *url = [NSURL fileURLWithPath:path];
            if (url != nil) {
                return sigil_open_app_url(url, new_instance);
            }
        }

        if (bundle_id.length > 0u) {
            NSWorkspace *ws = [NSWorkspace sharedWorkspace];
            NSURL *url = nil;
            NSRunningApplication *target = nil;
            if (new_instance == 0u) {
                for (NSRunningApplication *app in [NSRunningApplication runningApplicationsWithBundleIdentifier:bundle_id]) {
                    if (app.terminated) {
                        continue;
                    }
                    if (app.active) {
                        target = app;
                        break;
                    }
                    if (target == nil) {
                        target = app;
                    }
                }
                if (target != nil) {
                    if (target.active && !target.hidden && sigil_has_onscreen_layer0_window(target.processIdentifier)) {
                        return 1u;
                    }
                    if (target.hidden) {
                        (void)[target unhide];
                    }
                    url = target.bundleURL;
                }
            }
            if (url == nil) {
                url = [ws URLForApplicationWithBundleIdentifier:bundle_id];
            }
            if (url != nil) {
                return sigil_open_app_url(url, new_instance);
            }
            if (target != nil && [target activateWithOptions:0]) {
                ax_raise_first_window(target.processIdentifier);
                return 1u;
            }
        }

        return 0u;
    }
}

uint64_t sigil_mac_running_apps(uint8_t *out, uint64_t cap) {
    if (out == NULL || cap == 0u) {
        return 0u;
    }
    @autoreleasepool {
        NSMutableString *all = [NSMutableString string];
        for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
            if (app.terminated || app.activationPolicy != NSApplicationActivationPolicyRegular) {
                continue;
            }
            NSString *bid = app.bundleIdentifier;
            if (bid != nil && bid.length > 0u) {
                [all appendFormat:@"%@\n", bid];
            }
        }
        NSData *utf8 = [all dataUsingEncoding:NSUTF8StringEncoding];
        if (utf8 == nil || utf8.length == 0u || (uint64_t)utf8.length > cap) {
            return 0u;
        }
        memcpy(out, utf8.bytes, (size_t)utf8.length);
        return (uint64_t)utf8.length;
    }
}

uint8_t sigil_mac_reveal_in_finder(const uint8_t *path_ptr, uint64_t path_len) {
    @autoreleasepool {
        NSString *path = sigil_nsstring_utf8(path_ptr, path_len, 4096u);
        if (path == nil || path.length == 0u || ![[NSFileManager defaultManager] fileExistsAtPath:path]) {
            return 0u;
        }
        NSURL *url = [NSURL fileURLWithPath:path];
        if (url == nil) {
            return 0u;
        }
        [[NSWorkspace sharedWorkspace] activateFileViewerSelectingURLs:@[url]];
        return 1u;
    }
}

uint8_t sigil_mac_quit_app(
    const uint8_t *path_ptr,
    uint64_t path_len,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len
) {
    @autoreleasepool {
        NSString *raw_path = sigil_nsstring_utf8(path_ptr, path_len, 4096u) ?: @"";
        NSString *resolved = (raw_path.length > 0u) ? raw_path.stringByResolvingSymlinksInPath : @"";
        NSString *bundle_id = sigil_nsstring_utf8(bundle_ptr, bundle_len, 1024u) ?: @"";
        if (resolved.length == 0u && bundle_id.length == 0u) {
            return 0u;
        }
        uint8_t count = 0u;
        for (NSRunningApplication *app in [[NSWorkspace sharedWorkspace] runningApplications]) {
            if (app.terminated || app.activationPolicy != NSApplicationActivationPolicyRegular) {
                continue;
            }
            NSString *app_path = (app.bundleURL.path != nil) ? app.bundleURL.path.stringByResolvingSymlinksInPath : @"";
            BOOL same_path = (resolved.length > 0u) && [app_path isEqualToString:resolved];
            BOOL same_id = (bundle_id.length > 0u) && [app.bundleIdentifier isEqualToString:bundle_id];
            if ((same_path || same_id) && [app terminate]) {
                count = (uint8_t)(count + 1u);
            }
        }
        return count > 0u ? 1u : 0u;
    }
}

uint64_t sigil_mac_draw_app_icon(
    const uint8_t *path_ptr,
    uint64_t path_len,
    float box_pt,
    float scale,
    uint8_t *out,
    uint64_t cap
) {
    if (path_ptr == NULL || path_len == 0u || out == NULL || cap == 0u) {
        return 0u;
    }
    if (!(box_pt > 0.0f) || !(scale > 0.0f)) {
        return 0u;
    }
    @autoreleasepool {
        long side_l = lroundf(box_pt * scale);
        if (side_l <= 0 || side_l > 256) {
            return 0u;
        }
        uint64_t side = (uint64_t)side_l;
        if (side * side * 4u > cap) {
            return 0u;
        }
        NSString *path = sigil_nsstring_utf8(path_ptr, path_len, 4096u);
        if (path == nil || path.length == 0u) {
            return 0u;
        }
        NSString *resolved = path.stringByResolvingSymlinksInPath;
        if (![[NSFileManager defaultManager] fileExistsAtPath:resolved]) {
            return 0u;
        }
        NSImage *img = [[NSWorkspace sharedWorkspace] iconForFile:resolved];
        if (img == nil) {
            return 0u;
        }
        memset(out, 0, (size_t)(side * side * 4u));
        CGColorSpaceRef cs = CGColorSpaceCreateWithName(kCGColorSpaceSRGB);
        if (cs == NULL) {
            return 0u;
        }
        CGContextRef ctx = CGBitmapContextCreate(
            out,
            (size_t)side,
            (size_t)side,
            8u,
            (size_t)(side * 4u),
            cs,
            (CGBitmapInfo)kCGImageAlphaPremultipliedLast
        );
        CGColorSpaceRelease(cs);
        if (ctx == NULL) {
            return 0u;
        }
        NSGraphicsContext *prev = [NSGraphicsContext currentContext];
        NSGraphicsContext *ns_ctx = [NSGraphicsContext graphicsContextWithCGContext:ctx flipped:NO];
        [NSGraphicsContext setCurrentContext:ns_ctx];
        ns_ctx.imageInterpolation = NSImageInterpolationHigh;
        [img drawInRect:NSMakeRect(0.0, 0.0, (CGFloat)side, (CGFloat)side)
               fromRect:NSZeroRect
              operation:NSCompositingOperationSourceOver
               fraction:1.0];
        [NSGraphicsContext setCurrentContext:prev];
        CGContextRelease(ctx);
        for (uint64_t i = 0u; i < side * side; i++) {
            uint8_t *px = out + i * 4u;
            uint32_t a = (uint32_t)px[3];
            if (a > 0u && a < 255u) {
                for (int k = 0; k < 3; k++) {
                    uint32_t v = ((uint32_t)px[k] * 255u + a / 2u) / a;
                    px[k] = (uint8_t)(v > 255u ? 255u : v);
                }
            }
        }
        return side;
    }
}
