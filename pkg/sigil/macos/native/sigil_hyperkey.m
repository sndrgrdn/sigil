#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <CoreGraphics/CoreGraphics.h>
#import <Foundation/Foundation.h>
#import <dlfcn.h>
#import <pthread.h>
#import <stdatomic.h>
#import <stdbool.h>
#import <stdint.h>
#import <stdlib.h>
#import <string.h>
#import "sigil_native.h"
#import "sigil_native_internal.h"

static const int64_t SIGIL_OWN_TAG = 0x48595052LL;
static const uint16_t SIGIL_KVK_CONTROL = 0x3bu;
static const uint16_t SIGIL_KVK_CAPS_LOCK = 0x39u;
static const uint16_t SIGIL_KVK_F18 = 0x4fu;

static const uint64_t SIGIL_HID_USAGE_CAPS_LOCK = 0x700000039ULL;
static const uint64_t SIGIL_HID_USAGE_F18 = 0x70000006DULL;
static const uint32_t SIGIL_HID_PAGE_GD = 0x01u;
static const uint32_t SIGIL_HID_USAGE_KEYBOARD = 0x06u;

static const uint64_t SIGIL_FLAG_CAPS_LOCK = 0x10000ULL;
static const uint64_t SIGIL_FLAG_SHIFT = 0x20000ULL;
static const uint64_t SIGIL_FLAG_CTRL = 0x40000ULL;
static const uint64_t SIGIL_FLAG_ALT = 0x80000ULL;
static const uint64_t SIGIL_FLAG_CMD = 0x100000ULL;
static const uint64_t SIGIL_FLAG_FUNCTION = 0x800000ULL;
static const uint64_t SIGIL_FLAG_HYPER = 0x1C0029ULL;

static const uint8_t SIGIL_MOD_CMD = 1u;
static const uint8_t SIGIL_MOD_CTRL = 2u;
static const uint8_t SIGIL_MOD_ALT = 4u;
static const uint8_t SIGIL_MOD_SHIFT = 8u;

enum {
    SIGIL_MAX_SHORTCUTS = 64,
    SIGIL_MAX_BUNDLE_LEN = 256,
};

typedef enum {
    SIGIL_RL_STARTING = 0,
    SIGIL_RL_RUNNING = 1,
    SIGIL_RL_STOP_REQUESTED = 2,
    SIGIL_RL_STOPPED = 3,
} SigilRunLoopPhase;

typedef enum {
    SIGIL_ACT_PASS = 0,
    SIGIL_ACT_DROP = 1,
    SIGIL_ACT_FLAGS = 2,
    SIGIL_ACT_MODIFIER = 3,
    SIGIL_ACT_REMAP = 4,
    SIGIL_ACT_SHORTCUT = 5,
} SigilTapAction;

typedef struct {
    uint16_t keycode;
    uint8_t modifiers;
    char bundle_id[SIGIL_MAX_BUNDLE_LEN];
    uint64_t bundle_len;
} SigilShortcutEntry;

typedef CFTypeRef (*sigil_hid_client_create_fn)(CFAllocatorRef);
typedef CFArrayRef (*sigil_hid_client_copy_services_fn)(CFTypeRef);
typedef int (*sigil_hid_service_conforms_to_fn)(CFTypeRef, uint32_t, uint32_t);
typedef CFTypeRef (*sigil_hid_service_get_registry_id_fn)(CFTypeRef);
typedef CFTypeRef (*sigil_hid_service_copy_prop_fn)(CFTypeRef, CFStringRef);
typedef uint8_t (*sigil_hid_service_set_prop_fn)(CFTypeRef, CFStringRef, CFTypeRef);

typedef struct {
    bool initialized;
    sigil_hid_client_create_fn client_create;
    sigil_hid_client_copy_services_fn copy_services;
    sigil_hid_service_conforms_to_fn conforms_to;
    sigil_hid_service_get_registry_id_fn get_registry_id;
    sigil_hid_service_copy_prop_fn copy_prop;
    sigil_hid_service_set_prop_fn set_prop;
} SigilIoKitFns;

static SigilIoKitFns g_iokit = {0};
static pthread_mutex_t g_iokit_once_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_remap_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_mutex_t g_tap_mu = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t g_ready_cond = PTHREAD_COND_INITIALIZER;

static SigilShortcutEntry g_shortcuts[SIGIL_MAX_SHORTCUTS];
static uint32_t g_shortcut_count = 0u;

static bool g_hyper_held = false;
static uint64_t g_swallowed[4] = {0u, 0u, 0u, 0u};
static bool g_active = false;
static bool g_stopped = true;
static uint64_t g_remap_gen = 0u;
static _Atomic bool g_remap_pending = false;
static _Atomic bool g_atexit_registered = false;

static CFMachPortRef g_tap_port = NULL;
static CFRunLoopRef g_tap_runloop = NULL;
static SigilRunLoopPhase g_rl_phase = SIGIL_RL_STOPPED;
static bool g_ready_done = false;
static bool g_ready_ok = false;
static pthread_t g_tap_thread;
static bool g_tap_thread_valid = false;
static dispatch_queue_t g_worker_queue = nil;
static id g_wake_observer = nil;
static NSMutableDictionary<NSString *, NSArray<NSDictionary *> *> *g_replaced_mappings = nil;

static void sigil_load_sym(void *handle, const char *name, void *out_fn_ptr) {
    void *sym = dlsym(handle, name);
    memcpy(out_fn_ptr, &sym, sizeof(sym));
}

static const SigilIoKitFns *sigil_iokit(void) {
    pthread_mutex_lock(&g_iokit_once_mu);
    if (!g_iokit.initialized) {
        void *h = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_LAZY);
        if (h != NULL) {
            sigil_load_sym(h, "IOHIDEventSystemClientCreateSimpleClient", &g_iokit.client_create);
            sigil_load_sym(h, "IOHIDEventSystemClientCopyServices", &g_iokit.copy_services);
            sigil_load_sym(h, "IOHIDServiceClientConformsTo", &g_iokit.conforms_to);
            sigil_load_sym(h, "IOHIDServiceClientGetRegistryID", &g_iokit.get_registry_id);
            sigil_load_sym(h, "IOHIDServiceClientCopyProperty", &g_iokit.copy_prop);
            sigil_load_sym(h, "IOHIDServiceClientSetProperty", &g_iokit.set_prop);
        }
        g_iokit.initialized = true;
    }
    pthread_mutex_unlock(&g_iokit_once_mu);
    return &g_iokit;
}

static NSString *sigil_keyboard_id(CFTypeRef svc, const SigilIoKitFns *fns) {
    if (fns->get_registry_id != NULL) {
        CFTypeRef raw = fns->get_registry_id(svc);
        if (raw != NULL && CFGetTypeID(raw) == CFNumberGetTypeID()) {
            int64_t val = 0;
            if (CFNumberGetValue((CFNumberRef)raw, kCFNumberSInt64Type, &val)) {
                return [NSString stringWithFormat:@"%lld", (long long)val];
            }
        }
    }
    return [NSString stringWithFormat:@"%p", svc];
}

static NSArray<NSDictionary *> *sigil_read_mappings(CFTypeRef svc, const SigilIoKitFns *fns) {
    if (fns->copy_prop == NULL) {
        return @[];
    }
    CFTypeRef raw = fns->copy_prop(svc, CFSTR("UserKeyMapping"));
    if (raw == NULL) {
        return @[];
    }
    id obj = CFBridgingRelease(raw);
    if (![obj isKindOfClass:[NSArray class]]) {
        return @[];
    }
    NSMutableArray<NSDictionary *> *out = [NSMutableArray array];
    for (id item in (NSArray *)obj) {
        if (![item isKindOfClass:[NSDictionary class]]) {
            continue;
        }
        NSDictionary *d = (NSDictionary *)item;
        id src = d[@"HIDKeyboardModifierMappingSrc"];
        id dst = d[@"HIDKeyboardModifierMappingDst"];
        if ([src isKindOfClass:[NSNumber class]] && [dst isKindOfClass:[NSNumber class]]) {
            [out addObject:@{
                @"HIDKeyboardModifierMappingSrc": @([(NSNumber *)src unsignedLongLongValue]),
                @"HIDKeyboardModifierMappingDst": @([(NSNumber *)dst unsignedLongLongValue]),
            }];
        }
    }
    return out;
}

static bool sigil_write_mappings(CFTypeRef svc, NSArray<NSDictionary *> *mappings, const SigilIoKitFns *fns) {
    if (fns->set_prop == NULL) {
        return false;
    }
    return fns->set_prop(svc, CFSTR("UserKeyMapping"), (__bridge CFTypeRef)mappings) != 0u;
}

static bool sigil_entry_is_caps(NSDictionary *entry) {
    NSNumber *src = entry[@"HIDKeyboardModifierMappingSrc"];
    return src != nil && src.unsignedLongLongValue == SIGIL_HID_USAGE_CAPS_LOCK;
}

static bool sigil_entry_is_caps_to_f18(NSDictionary *entry) {
    NSNumber *src = entry[@"HIDKeyboardModifierMappingSrc"];
    NSNumber *dst = entry[@"HIDKeyboardModifierMappingDst"];
    return src != nil && dst != nil
        && src.unsignedLongLongValue == SIGIL_HID_USAGE_CAPS_LOCK
        && dst.unsignedLongLongValue == SIGIL_HID_USAGE_F18;
}

static bool sigil_is_exact_caps_to_f18(NSArray<NSDictionary *> *mappings) {
    NSUInteger caps_count = 0u;
    for (NSDictionary *entry in mappings) {
        if (sigil_entry_is_caps(entry)) {
            caps_count++;
            if (!sigil_entry_is_caps_to_f18(entry)) {
                return false;
            }
        }
    }
    return caps_count == 1u;
}

static void sigil_restore_services(
    CFArrayRef services,
    const SigilIoKitFns *fns,
    NSDictionary<NSString *, NSArray<NSDictionary *> *> *saved
) {
    CFIndex count = CFArrayGetCount(services);
    for (CFIndex i = 0; i < count; i++) {
        CFTypeRef svc = CFArrayGetValueAtIndex(services, i);
        if (svc == NULL || fns->conforms_to(svc, SIGIL_HID_PAGE_GD, SIGIL_HID_USAGE_KEYBOARD) == 0) {
            continue;
        }
        NSString *kid = sigil_keyboard_id(svc, fns);
        NSArray<NSDictionary *> *prior = saved[kid];
        if (prior == nil) {
            continue;
        }
        NSArray<NSDictionary *> *current = sigil_read_mappings(svc, fns);
        if (!sigil_is_exact_caps_to_f18(current)) {
            continue;
        }
        NSMutableArray<NSDictionary *> *restored = [NSMutableArray array];
        for (NSDictionary *entry in current) {
            if (!sigil_entry_is_caps(entry)) {
                [restored addObject:entry];
            }
        }
        [restored addObjectsFromArray:prior];
        (void)sigil_write_mappings(svc, restored, fns);
    }
}

static void sigil_claim_keyboards_for(uint64_t generation) {
    @autoreleasepool {
        pthread_mutex_lock(&g_remap_mu);
        pthread_mutex_lock(&g_tap_mu);
        bool ok_to_claim = (!g_stopped && g_remap_gen == generation);
        pthread_mutex_unlock(&g_tap_mu);
        if (!ok_to_claim) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }

        const SigilIoKitFns *fns = sigil_iokit();
        if (fns->client_create == NULL || fns->copy_services == NULL || fns->conforms_to == NULL) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }
        CFTypeRef client = fns->client_create(kCFAllocatorDefault);
        if (client == NULL) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }
        CFArrayRef services = fns->copy_services(client);
        if (services == NULL) {
            CFRelease(client);
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }

        NSMutableDictionary<NSString *, NSArray<NSDictionary *> *> *newly_claimed = [NSMutableDictionary dictionary];
        NSMutableArray<NSString *> *adopted = [NSMutableArray array];

        CFIndex count = CFArrayGetCount(services);
        for (CFIndex i = 0; i < count; i++) {
            CFTypeRef svc = CFArrayGetValueAtIndex(services, i);
            if (svc == NULL || fns->conforms_to(svc, SIGIL_HID_PAGE_GD, SIGIL_HID_USAGE_KEYBOARD) == 0) {
                continue;
            }
            NSArray<NSDictionary *> *current = sigil_read_mappings(svc, fns);
            NSString *kid = sigil_keyboard_id(svc, fns);
            if (sigil_is_exact_caps_to_f18(current)) {
                [adopted addObject:kid];
                continue;
            }

            NSMutableArray<NSDictionary *> *next = [NSMutableArray arrayWithCapacity:current.count + 1u];
            NSMutableArray<NSDictionary *> *prior = [NSMutableArray array];
            for (NSDictionary *entry in current) {
                if (sigil_entry_is_caps(entry)) {
                    if (!sigil_entry_is_caps_to_f18(entry)) {
                        [prior addObject:entry];
                    }
                } else {
                    [next addObject:entry];
                }
            }
            [next addObject:@{
                @"HIDKeyboardModifierMappingSrc": @(SIGIL_HID_USAGE_CAPS_LOCK),
                @"HIDKeyboardModifierMappingDst": @(SIGIL_HID_USAGE_F18),
            }];
            if (sigil_write_mappings(svc, next, fns)) {
                newly_claimed[kid] = prior;
            }
        }

        pthread_mutex_lock(&g_tap_mu);
        bool still_valid = (!g_stopped && g_remap_gen == generation);
        if (still_valid) {
            if (g_replaced_mappings == nil) {
                g_replaced_mappings = [NSMutableDictionary dictionary];
            }
            for (NSString *kid in newly_claimed) {
                if (g_replaced_mappings[kid] == nil) {
                    g_replaced_mappings[kid] = newly_claimed[kid];
                }
            }
            for (NSString *kid in adopted) {
                if (g_replaced_mappings[kid] == nil) {
                    g_replaced_mappings[kid] = @[];
                }
            }
        }
        pthread_mutex_unlock(&g_tap_mu);

        if (!still_valid && newly_claimed.count > 0u) {
            sigil_restore_services(services, fns, newly_claimed);
        }

        CFRelease(services);
        CFRelease(client);
        pthread_mutex_unlock(&g_remap_mu);
    }
}

static void sigil_restore_all_keyboards(void) {
    @autoreleasepool {
        pthread_mutex_lock(&g_remap_mu);
        pthread_mutex_lock(&g_tap_mu);
        NSDictionary<NSString *, NSArray<NSDictionary *> *> *saved = [g_replaced_mappings copy];
        [g_replaced_mappings removeAllObjects];
        pthread_mutex_unlock(&g_tap_mu);

        if (saved == nil || saved.count == 0u) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }

        const SigilIoKitFns *fns = sigil_iokit();
        if (fns->client_create == NULL || fns->copy_services == NULL || fns->conforms_to == NULL) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }
        CFTypeRef client = fns->client_create(kCFAllocatorDefault);
        if (client == NULL) {
            pthread_mutex_unlock(&g_remap_mu);
            return;
        }
        CFArrayRef services = fns->copy_services(client);
        if (services != NULL) {
            sigil_restore_services(services, fns, saved);
            CFRelease(services);
        }
        CFRelease(client);
        pthread_mutex_unlock(&g_remap_mu);
    }
}

static bool sigil_swallowed_contains(uint16_t kc) {
    return (kc < 256u) && ((g_swallowed[kc >> 6u] & (1ULL << (kc & 63u))) != 0ULL);
}

static void sigil_swallowed_set(uint16_t kc) {
    if (kc < 256u) {
        g_swallowed[kc >> 6u] |= (1ULL << (kc & 63u));
    }
}

static bool sigil_swallowed_clear(uint16_t kc) {
    if (kc >= 256u) {
        return false;
    }
    uint64_t bit = 1ULL << (kc & 63u);
    bool was = (g_swallowed[kc >> 6u] & bit) != 0ULL;
    g_swallowed[kc >> 6u] &= ~bit;
    return was;
}

static void sigil_swallowed_reset(void) {
    memset(g_swallowed, 0, sizeof(g_swallowed));
}

static uint8_t sigil_cgflags_to_mods(uint64_t flags) {
    uint8_t mods = 0u;
    if ((flags & SIGIL_FLAG_CTRL) != 0ULL) {
        mods |= SIGIL_MOD_CTRL;
    }
    if ((flags & SIGIL_FLAG_ALT) != 0ULL) {
        mods |= SIGIL_MOD_ALT;
    }
    if ((flags & SIGIL_FLAG_SHIFT) != 0ULL) {
        mods |= SIGIL_MOD_SHIFT;
    }
    if ((flags & SIGIL_FLAG_CMD) != 0ULL) {
        mods |= SIGIL_MOD_CMD;
    }
    return mods;
}

static void sigil_post_let_go(void) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateHIDSystemState);
    if (src == NULL) {
        return;
    }
    CGEventRef ev = CGEventCreateKeyboardEvent(src, (CGKeyCode)SIGIL_KVK_CONTROL, false);
    if (ev != NULL) {
        CGEventSetType(ev, kCGEventFlagsChanged);
        uint64_t held = (uint64_t)CGEventSourceFlagsState(kCGEventSourceStateHIDSystemState);
        uint64_t clean = held & ~SIGIL_FLAG_CAPS_LOCK & ~SIGIL_FLAG_HYPER;
        CGEventSetFlags(ev, (CGEventFlags)clean);
        CGEventSetIntegerValueField(ev, kCGEventSourceUserData, SIGIL_OWN_TAG);
        CGEventPost(kCGSessionEventTap, ev);
        CFRelease(ev);
    }
    CFRelease(src);
}

static void sigil_transform_to_modifier(CGEventRef event, uint64_t flags) {
    CGEventSetType(event, kCGEventFlagsChanged);
    CGEventSetIntegerValueField(event, kCGKeyboardEventKeycode, (int64_t)SIGIL_KVK_CONTROL);
    CGEventSetFlags(event, (CGEventFlags)flags);
}

static void sigil_schedule_remap(uint64_t generation) {
    bool expected = false;
    if (!atomic_compare_exchange_strong_explicit(
            &g_remap_pending,
            &expected,
            true,
            memory_order_acq_rel,
            memory_order_acquire)) {
        return;
    }
    dispatch_queue_t q = g_worker_queue;
    if (q == nil) {
        atomic_store_explicit(&g_remap_pending, false, memory_order_release);
        return;
    }
    dispatch_async(q, ^{
        atomic_store_explicit(&g_remap_pending, false, memory_order_release);
        sigil_claim_keyboards_for(generation);
    });
}

static void sigil_dispatch_shortcut(const char *bundle_id, uint64_t bundle_len) {
    if (bundle_id == NULL || bundle_len == 0u) {
        return;
    }
    dispatch_queue_t q = g_worker_queue;
    if (q == nil) {
        return;
    }
    uint8_t *buf = (uint8_t *)malloc((size_t)bundle_len);
    if (buf == NULL) {
        return;
    }
    memcpy(buf, bundle_id, (size_t)bundle_len);
    dispatch_async(q, ^{
        (void)sigil_mac_launch_or_focus(NULL, 0u, buf, bundle_len, 0u);
        free(buf);
    });
}

static CGEventRef sigil_tap_callback(
    CGEventTapProxy proxy,
    CGEventType type,
    CGEventRef event,
    void *user_info
) {
    (void)proxy;
    (void)user_info;

    if (type == kCGEventTapDisabledByTimeout || type == kCGEventTapDisabledByUserInput) {
        bool was_held = false;
        CFMachPortRef port = NULL;
        pthread_mutex_lock(&g_tap_mu);
        was_held = g_hyper_held;
        g_hyper_held = false;
        sigil_swallowed_reset();
        if (type == kCGEventTapDisabledByTimeout && g_tap_port != NULL) {
            port = (CFMachPortRef)CFRetain(g_tap_port);
        }
        pthread_mutex_unlock(&g_tap_mu);
        if (was_held) {
            sigil_post_let_go();
        }
        if (port != NULL) {
            CGEventTapEnable(port, true);
            CFRelease(port);
        }
        return event;
    }

    if (CGEventGetIntegerValueField(event, kCGEventSourceUserData) == SIGIL_OWN_TAG) {
        return event;
    }
    if (type != kCGEventKeyDown && type != kCGEventKeyUp && type != kCGEventFlagsChanged) {
        return event;
    }

    int64_t raw_kc = CGEventGetIntegerValueField(event, kCGKeyboardEventKeycode);
    uint16_t keycode = (raw_kc >= 0 && raw_kc <= 0xFFFF) ? (uint16_t)raw_kc : 0xFFFFu;
    bool autorepeat = (type == kCGEventKeyDown)
        && (CGEventGetIntegerValueField(event, kCGKeyboardEventAutorepeat) != 0);
    uint64_t flags = (uint64_t)CGEventGetFlags(event);

    SigilTapAction action = SIGIL_ACT_PASS;
    uint64_t out_flags = flags;
    uint64_t remap_gen = 0u;
    char matched_bundle[SIGIL_MAX_BUNDLE_LEN];
    uint64_t matched_len = 0u;

    pthread_mutex_lock(&g_tap_mu);

    bool injected = false;
    if (type == kCGEventKeyDown && keycode == SIGIL_KVK_F18) {
        if (autorepeat) {
            action = SIGIL_ACT_DROP;
        } else {
            g_hyper_held = true;
            out_flags = (flags & ~SIGIL_FLAG_FUNCTION & ~SIGIL_FLAG_CAPS_LOCK) | SIGIL_FLAG_HYPER;
            action = SIGIL_ACT_MODIFIER;
        }
    } else if (type == kCGEventKeyUp && keycode == SIGIL_KVK_F18) {
        g_hyper_held = false;
        out_flags = flags & ~SIGIL_FLAG_FUNCTION & ~SIGIL_FLAG_CAPS_LOCK;
        action = SIGIL_ACT_MODIFIER;
    } else if (type == kCGEventFlagsChanged && keycode == SIGIL_KVK_CAPS_LOCK
               && (flags & SIGIL_FLAG_CAPS_LOCK) != 0ULL) {
        action = SIGIL_ACT_REMAP;
        remap_gen = g_remap_gen;
    } else if (g_hyper_held) {
        out_flags = (flags & ~SIGIL_FLAG_CAPS_LOCK) | SIGIL_FLAG_HYPER;
        injected = true;
    }

    if (action == SIGIL_ACT_PASS) {
        if (type == kCGEventKeyDown) {
            uint8_t mods = sigil_cgflags_to_mods(out_flags);
            for (uint32_t i = 0u; i < g_shortcut_count; i++) {
                if (g_shortcuts[i].keycode == keycode && g_shortcuts[i].modifiers == mods) {
                    if (autorepeat) {
                        action = SIGIL_ACT_DROP;
                    } else {
                        sigil_swallowed_set(keycode);
                        matched_len = g_shortcuts[i].bundle_len;
                        memcpy(matched_bundle, g_shortcuts[i].bundle_id, (size_t)matched_len);
                        action = SIGIL_ACT_SHORTCUT;
                    }
                    break;
                }
            }
            if (action == SIGIL_ACT_PASS && autorepeat && sigil_swallowed_contains(keycode)) {
                action = SIGIL_ACT_DROP;
            }
        } else if (type == kCGEventKeyUp && sigil_swallowed_clear(keycode)) {
            action = SIGIL_ACT_DROP;
        }

        if (action == SIGIL_ACT_PASS && injected) {
            action = SIGIL_ACT_FLAGS;
        }
    }

    pthread_mutex_unlock(&g_tap_mu);

    switch (action) {
        case SIGIL_ACT_REMAP:
            sigil_schedule_remap(remap_gen);
            return NULL;
        case SIGIL_ACT_SHORTCUT:
            sigil_dispatch_shortcut(matched_bundle, matched_len);
            return NULL;
        case SIGIL_ACT_DROP:
            return NULL;
        case SIGIL_ACT_MODIFIER:
            sigil_transform_to_modifier(event, out_flags);
            return event;
        case SIGIL_ACT_FLAGS:
            CGEventSetFlags(event, (CGEventFlags)out_flags);
            return event;
        case SIGIL_ACT_PASS:
            return event;
    }
    return event;
}

static void sigil_rl_stop_observer(CFRunLoopObserverRef observer, CFRunLoopActivity activity, void *info) {
    (void)observer;
    (void)activity;
    (void)info;
    bool should_stop = false;
    pthread_mutex_lock(&g_tap_mu);
    if (g_rl_phase == SIGIL_RL_STOP_REQUESTED) {
        should_stop = true;
    } else if (g_rl_phase == SIGIL_RL_STARTING) {
        g_rl_phase = SIGIL_RL_RUNNING;
    }
    pthread_mutex_unlock(&g_tap_mu);
    if (should_stop) {
        CFRunLoopStop(CFRunLoopGetCurrent());
    }
}

static void sigil_signal_tap_ready(bool ok) {
    pthread_mutex_lock(&g_tap_mu);
    g_ready_ok = ok;
    g_ready_done = true;
    pthread_cond_signal(&g_ready_cond);
    pthread_mutex_unlock(&g_tap_mu);
}

static void *sigil_tap_thread_main(void *arg) {
    (void)arg;
    @autoreleasepool {
        CGEventMask mask = CGEventMaskBit(kCGEventKeyDown)
            | CGEventMaskBit(kCGEventKeyUp)
            | CGEventMaskBit(kCGEventFlagsChanged);
        CFMachPortRef port = CGEventTapCreate(
            kCGHIDEventTap,
            kCGHeadInsertEventTap,
            kCGEventTapOptionDefault,
            mask,
            sigil_tap_callback,
            NULL
        );
        if (port == NULL) {
            sigil_signal_tap_ready(false);
            return NULL;
        }

        CFRunLoopSourceRef source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0);
        if (source == NULL) {
            CFRelease(port);
            sigil_signal_tap_ready(false);
            return NULL;
        }

        CFRunLoopObserverRef observer = CFRunLoopObserverCreate(
            kCFAllocatorDefault,
            kCFRunLoopEntry | kCFRunLoopBeforeWaiting,
            true,
            0,
            sigil_rl_stop_observer,
            NULL
        );
        if (observer == NULL) {
            CFRelease(source);
            CFRelease(port);
            sigil_signal_tap_ready(false);
            return NULL;
        }

        CFRunLoopRef rl = CFRunLoopGetCurrent();
        CFRunLoopAddSource(rl, source, kCFRunLoopCommonModes);
        CFRunLoopAddObserver(rl, observer, kCFRunLoopCommonModes);
        CGEventTapEnable(port, true);

        pthread_mutex_lock(&g_tap_mu);
        g_tap_port = (CFMachPortRef)CFRetain(port);
        g_tap_runloop = (CFRunLoopRef)CFRetain(rl);
        g_rl_phase = SIGIL_RL_STARTING;
        g_ready_ok = true;
        g_ready_done = true;
        pthread_cond_signal(&g_ready_cond);
        pthread_mutex_unlock(&g_tap_mu);

        CFRunLoopRun();

        pthread_mutex_lock(&g_tap_mu);
        g_rl_phase = SIGIL_RL_STOPPED;
        if (g_tap_port != NULL) {
            CFRelease(g_tap_port);
            g_tap_port = NULL;
        }
        if (g_tap_runloop != NULL) {
            CFRelease(g_tap_runloop);
            g_tap_runloop = NULL;
        }
        pthread_mutex_unlock(&g_tap_mu);

        CGEventTapEnable(port, false);
        CFRunLoopRemoveSource(rl, source, kCFRunLoopCommonModes);
        CFRunLoopSourceInvalidate(source);
        CFRunLoopRemoveObserver(rl, observer, kCFRunLoopCommonModes);
        CFRunLoopObserverInvalidate(observer);
        CFRelease(observer);
        CFRelease(source);
        CFMachPortInvalidate(port);
        CFRelease(port);
    }
    return NULL;
}

static void sigil_hyperkey_atexit(void) {
    sigil_mac_hyperkey_stop();
}

uint8_t sigil_mac_accessibility_trusted(uint8_t prompt) {
    @autoreleasepool {
        if (prompt != 0u) {
            NSDictionary *opts = @{(__bridge NSString *)kAXTrustedCheckOptionPrompt: @YES};
            return AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts) ? 1u : 0u;
        }
        return AXIsProcessTrusted() ? 1u : 0u;
    }
}

void sigil_mac_hyperkey_clear_shortcuts(void) {
    pthread_mutex_lock(&g_tap_mu);
    g_shortcut_count = 0u;
    pthread_mutex_unlock(&g_tap_mu);
}

uint8_t sigil_mac_hyperkey_register(
    uint16_t keycode,
    uint8_t modifiers,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len
) {
    if (bundle_ptr == NULL || bundle_len == 0u || bundle_len >= SIGIL_MAX_BUNDLE_LEN || modifiers == 0u) {
        return 0u;
    }
    pthread_mutex_lock(&g_tap_mu);
    SigilShortcutEntry *slot = NULL;
    for (uint32_t i = 0u; i < g_shortcut_count; i++) {
        if (g_shortcuts[i].keycode == keycode && g_shortcuts[i].modifiers == modifiers) {
            slot = &g_shortcuts[i];
            break;
        }
    }
    if (slot == NULL) {
        if (g_shortcut_count >= SIGIL_MAX_SHORTCUTS) {
            pthread_mutex_unlock(&g_tap_mu);
            return 0u;
        }
        slot = &g_shortcuts[g_shortcut_count++];
        slot->keycode = keycode;
        slot->modifiers = modifiers;
    }
    memcpy(slot->bundle_id, bundle_ptr, (size_t)bundle_len);
    slot->bundle_id[bundle_len] = '\0';
    slot->bundle_len = bundle_len;
    pthread_mutex_unlock(&g_tap_mu);
    return 1u;
}

uint8_t sigil_mac_hyperkey_is_active(void) {
    pthread_mutex_lock(&g_tap_mu);
    bool active = g_active;
    pthread_mutex_unlock(&g_tap_mu);
    return active ? 1u : 0u;
}

uint8_t sigil_mac_hyperkey_start(void) {
    @autoreleasepool {
        pthread_mutex_lock(&g_tap_mu);
        if (g_active) {
            pthread_mutex_unlock(&g_tap_mu);
            return 1u;
        }
        g_stopped = false;
        g_hyper_held = false;
        sigil_swallowed_reset();
        g_remap_gen++;
        uint64_t gen = g_remap_gen;
        g_ready_done = false;
        g_ready_ok = false;
        if (g_worker_queue == nil) {
            g_worker_queue = dispatch_queue_create("com.sndrgrdn.sigil.hyperkey-worker", DISPATCH_QUEUE_SERIAL);
        }
        pthread_mutex_unlock(&g_tap_mu);

        if (pthread_create(&g_tap_thread, NULL, sigil_tap_thread_main, NULL) != 0) {
            pthread_mutex_lock(&g_tap_mu);
            g_stopped = true;
            pthread_mutex_unlock(&g_tap_mu);
            return 0u;
        }

        pthread_mutex_lock(&g_tap_mu);
        while (!g_ready_done) {
            pthread_cond_wait(&g_ready_cond, &g_tap_mu);
        }
        bool ok = g_ready_ok;
        if (ok) {
            g_active = true;
            g_tap_thread_valid = true;
        } else {
            g_stopped = true;
        }
        bool need_observer = ok && (g_wake_observer == nil);
        pthread_mutex_unlock(&g_tap_mu);

        if (!ok) {
            (void)pthread_join(g_tap_thread, NULL);
            return 0u;
        }

        bool expected = false;
        if (atomic_compare_exchange_strong(&g_atexit_registered, &expected, true)) {
            atexit(sigil_hyperkey_atexit);
        }

        if (need_observer) {
            id obs = [[[NSWorkspace sharedWorkspace] notificationCenter]
                addObserverForName:NSWorkspaceDidWakeNotification
                            object:nil
                             queue:nil
                        usingBlock:^(NSNotification *note) {
                (void)note;
                CFMachPortRef port = NULL;
                uint64_t wake_gen = 0u;
                bool active = false;
                pthread_mutex_lock(&g_tap_mu);
                active = g_active && !g_stopped;
                wake_gen = g_remap_gen;
                if (active && g_tap_port != NULL) {
                    port = (CFMachPortRef)CFRetain(g_tap_port);
                }
                pthread_mutex_unlock(&g_tap_mu);
                if (port != NULL) {
                    CGEventTapEnable(port, true);
                    CFRelease(port);
                }
                if (active) {
                    sigil_schedule_remap(wake_gen);
                }
            }];
            bool keep = false;
            pthread_mutex_lock(&g_tap_mu);
            if (g_active && !g_stopped && g_wake_observer == nil) {
                g_wake_observer = obs;
                keep = true;
            }
            pthread_mutex_unlock(&g_tap_mu);
            if (!keep) {
                [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:obs];
            }
        }

        sigil_claim_keyboards_for(gen);
        return 1u;
    }
}

void sigil_mac_hyperkey_stop(void) {
    @autoreleasepool {
        bool was_held = false;
        CFRunLoopRef rl = NULL;
        bool need_join = false;
        pthread_t th = 0;
        id obs = nil;

        pthread_mutex_lock(&g_tap_mu);
        if (!g_active && g_stopped) {
            pthread_mutex_unlock(&g_tap_mu);
            return;
        }
        g_active = false;
        g_stopped = true;
        g_remap_gen++;
        was_held = g_hyper_held;
        g_hyper_held = false;
        sigil_swallowed_reset();
        if (g_rl_phase != SIGIL_RL_STOPPED) {
            g_rl_phase = SIGIL_RL_STOP_REQUESTED;
        }
        if (g_tap_runloop != NULL) {
            rl = (CFRunLoopRef)CFRetain(g_tap_runloop);
        }
        if (g_tap_thread_valid) {
            th = g_tap_thread;
            g_tap_thread_valid = false;
            need_join = true;
        }
        obs = g_wake_observer;
        g_wake_observer = nil;
        pthread_mutex_unlock(&g_tap_mu);

        if (obs != nil) {
            [[[NSWorkspace sharedWorkspace] notificationCenter] removeObserver:obs];
        }
        if (rl != NULL) {
            CFRunLoopStop(rl);
            CFRunLoopWakeUp(rl);
            CFRelease(rl);
        }
        if (need_join) {
            (void)pthread_join(th, NULL);
        }
        dispatch_queue_t q = g_worker_queue;
        if (q != nil) {
            dispatch_sync(q, ^{});
        }
        sigil_restore_all_keyboards();
        if (was_held) {
            sigil_post_let_go();
        }
    }
}
