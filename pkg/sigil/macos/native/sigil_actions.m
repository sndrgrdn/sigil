#import <AppKit/AppKit.h>
#import <CoreAudio/CoreAudio.h>
#import <Foundation/Foundation.h>
#import <IOKit/pwr_mgt/IOPMLib.h>
#import <dlfcn.h>
#import <string.h>
#import "sigil_native.h"
#import "sigil_native_internal.h"

static uint8_t sigil_open_settings_url(NSString *url_str) {
    NSURL *url = [NSURL URLWithString:url_str];
    if (url == nil) {
        return 0u;
    }
    return [[NSWorkspace sharedWorkspace] openURL:url] ? 1u : 0u;
}

static AudioObjectID sigil_default_output_device(void) {
    AudioObjectID dev = kAudioObjectUnknown;
    UInt32 size = (UInt32)sizeof(dev);
    AudioObjectPropertyAddress addr = {
        kAudioHardwarePropertyDefaultOutputDevice,
        kAudioObjectPropertyScopeGlobal,
        kAudioObjectPropertyElementMain,
    };
    OSStatus st = AudioObjectGetPropertyData(
        kAudioObjectSystemObject,
        &addr,
        0u,
        NULL,
        &size,
        &dev
    );
    return (st == noErr) ? dev : kAudioObjectUnknown;
}

static uint8_t sigil_adjust_volume(float delta) {
    AudioObjectID dev = sigil_default_output_device();
    if (dev == kAudioObjectUnknown) {
        return 0u;
    }
    AudioObjectPropertyAddress addr = {
        kAudioDevicePropertyVolumeScalar,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain,
    };
    if (!AudioObjectHasProperty(dev, &addr)) {
        addr.mElement = 1u;
    }
    Float32 vol = 0.0f;
    UInt32 size = (UInt32)sizeof(vol);
    if (AudioObjectGetPropertyData(dev, &addr, 0u, NULL, &size, &vol) != noErr) {
        return 0u;
    }
    Float32 next = vol + delta;
    if (next < 0.0f) {
        next = 0.0f;
    } else if (next > 1.0f) {
        next = 1.0f;
    }
    if (addr.mElement == kAudioObjectPropertyElementMain) {
        return (AudioObjectSetPropertyData(dev, &addr, 0u, NULL, size, &next) == noErr) ? 1u : 0u;
    }
    OSStatus s1 = AudioObjectSetPropertyData(dev, &addr, 0u, NULL, size, &next);
    addr.mElement = 2u;
    if (AudioObjectHasProperty(dev, &addr)) {
        (void)AudioObjectSetPropertyData(dev, &addr, 0u, NULL, size, &next);
    }
    return (s1 == noErr) ? 1u : 0u;
}

static uint8_t sigil_toggle_mute(void) {
    AudioObjectID dev = sigil_default_output_device();
    if (dev == kAudioObjectUnknown) {
        return 0u;
    }
    AudioObjectPropertyAddress addr = {
        kAudioDevicePropertyMute,
        kAudioDevicePropertyScopeOutput,
        kAudioObjectPropertyElementMain,
    };
    if (!AudioObjectHasProperty(dev, &addr)) {
        return 0u;
    }
    UInt32 muted = 0u;
    UInt32 size = (UInt32)sizeof(muted);
    if (AudioObjectGetPropertyData(dev, &addr, 0u, NULL, &size, &muted) != noErr) {
        return 0u;
    }
    muted = (muted == 0u) ? 1u : 0u;
    return (AudioObjectSetPropertyData(dev, &addr, 0u, NULL, size, &muted) == noErr) ? 1u : 0u;
}

static uint8_t sigil_toggle_dark_mode(void) {
    NSString *src = @"tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode";
    NSAppleScript *script = [[NSAppleScript alloc] initWithSource:src];
    if (script == nil) {
        return 0u;
    }
    NSDictionary *err = nil;
    (void)[script executeAndReturnError:&err];
    return (err == nil) ? 1u : 0u;
}

static uint8_t sigil_lock_screen(void) {
    void *handle = dlopen("/System/Library/PrivateFrameworks/login.framework/Versions/Current/login", RTLD_LAZY);
    if (handle == NULL) {
        return 0u;
    }
    typedef void (*lock_fn_t)(void);
    void *sym = dlsym(handle, "SACLockScreenImmediate");
    if (sym == NULL) {
        dlclose(handle);
        return 0u;
    }
    lock_fn_t fn = NULL;
    memcpy(&fn, &sym, sizeof(fn));
    fn();
    dlclose(handle);
    return 1u;
}

static uint8_t sigil_sleep_system(void) {
    io_connect_t port = IOPMFindPowerManagement(MACH_PORT_NULL);
    if (port == IO_OBJECT_NULL) {
        return 0u;
    }
    IOReturn ret = IOPMSleepSystem(port);
    IOServiceClose(port);
    return (ret == kIOReturnSuccess) ? 1u : 0u;
}

static uint8_t sigil_empty_trash(void) {
    NSFileManager *fm = [NSFileManager defaultManager];
    NSString *trash = [NSHomeDirectory() stringByAppendingPathComponent:@".Trash"];
    NSError *list_err = nil;
    NSArray<NSString *> *entries = [fm contentsOfDirectoryAtPath:trash error:&list_err];
    if (list_err != nil || entries == nil) {
        return 0u;
    }
    uint8_t all_ok = 1u;
    for (NSString *name in entries) {
        NSString *full = [trash stringByAppendingPathComponent:name];
        NSError *rm_err = nil;
        if (![fm removeItemAtPath:full error:&rm_err]) {
            all_ok = 0u;
        }
    }
    return all_ok;
}

uint8_t sigil_mac_run_system_action(uint32_t action_code) {
    @autoreleasepool {
        switch (action_code) {
            case 0u:
                return sigil_toggle_dark_mode();
            case 1u:
                return sigil_lock_screen();
            case 2u:
                return sigil_sleep_system();
            case 3u:
                return sigil_empty_trash();
            case 4u:
                return sigil_adjust_volume(0.0625f);
            case 5u:
                return sigil_adjust_volume(-0.0625f);
            case 6u:
                return sigil_toggle_mute();
            case 7u:
            case 11u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.Sound-Settings.extension");
            case 8u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.BluetoothSettings");
            case 9u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.wifi-settings-extension");
            case 10u:
                return sigil_open_settings_url(@"x-apple.systempreferences:");
            case 12u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.Displays-Settings.extension");
            case 13u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.Keyboard-Settings.extension");
            case 14u:
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension");
            case 15u:
                (void)sigil_mac_accessibility_trusted(1u);
                return sigil_open_settings_url(@"x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility");
            default:
                return 0u;
        }
    }
}

uint64_t sigil_mac_fetch_ecb_rates(uint8_t *buf, uint64_t cap) {
    if (buf == NULL || cap == 0u) {
        return 0u;
    }
    @autoreleasepool {
        NSURL *url = [NSURL URLWithString:@"https://api.frankfurter.dev/v1/latest?base=EUR"];
        if (url == nil) {
            return 0u;
        }
        NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
        cfg.timeoutIntervalForRequest = 2.5;
        cfg.timeoutIntervalForResource = 2.5;
        cfg.URLCache = nil;
        cfg.HTTPCookieStorage = nil;
        cfg.URLCredentialStorage = nil;
        NSURLSession *session = [NSURLSession sessionWithConfiguration:cfg];

        dispatch_semaphore_t sem = dispatch_semaphore_create(0);
        __block NSData *payload = nil;
        NSURLSessionDataTask *task = [session dataTaskWithURL:url
                                            completionHandler:^(NSData *data, NSURLResponse *response, NSError *error) {
            if (error == nil && [response isKindOfClass:[NSHTTPURLResponse class]]) {
                NSHTTPURLResponse *http = (NSHTTPURLResponse *)response;
                if (http.statusCode == 200 && data != nil && data.length > 0u) {
                    payload = data;
                }
            }
            dispatch_semaphore_signal(sem);
        }];
        [task resume];

        uint32_t start_gen = sigil_bg_cancel_gen();
        bool got_response = false;
        for (int i = 0; i < 50; i++) {
            dispatch_time_t slice = dispatch_time(DISPATCH_TIME_NOW, (int64_t)(50000000LL));
            if (dispatch_semaphore_wait(sem, slice) == 0) {
                got_response = true;
                break;
            }
            if (sigil_bg_cancel_gen() != start_gen) {
                break;
            }
        }
        [session finishTasksAndInvalidate];
        if (!got_response || payload == nil) {
            [task cancel];
            return 0u;
        }
        uint64_t n = (uint64_t)payload.length;
        if (n > cap) {
            return 0u;
        }
        memcpy(buf, payload.bytes, (size_t)n);
        return n;
    }
}
