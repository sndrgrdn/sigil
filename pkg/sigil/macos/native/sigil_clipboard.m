#import <AppKit/AppKit.h>
#import <ApplicationServices/ApplicationServices.h>
#import <Carbon/Carbon.h>
#import <Foundation/Foundation.h>
#import <stdint.h>
#import "sigil_native.h"

static const NSUInteger SIGIL_CLIP_MAX_TEXT_BYTES = 2u * 1024u * 1024u;

uint8_t sigil_mac_clip_write_text(const uint8_t *ptr, uint64_t len) {
    @autoreleasepool {
        if (ptr == NULL || len > SIGIL_CLIP_MAX_TEXT_BYTES) {
            return 0u;
        }
        NSString *text = @"";
        if (len > 0u) {
            text = [[NSString alloc] initWithBytes:ptr
                                            length:(NSUInteger)len
                                          encoding:NSUTF8StringEncoding];
            if (text == nil) {
                return 0u;
            }
        }
        NSPasteboard *pb = [NSPasteboard generalPasteboard];
        if (pb == nil) {
            return 0u;
        }
        [pb clearContents];
        return [pb setString:text forType:NSPasteboardTypeString] ? 1u : 0u;
    }
}

static CGKeyCode sigil_key_for_char(UniChar ch, bool with_cmd, CGKeyCode fallback) {
    TISInputSourceRef src_ref = TISCopyCurrentASCIICapableKeyboardLayoutInputSource();
    CFDataRef data = (src_ref != NULL) ? (CFDataRef)TISGetInputSourceProperty(src_ref, kTISPropertyUnicodeKeyLayoutData) : NULL;
    CGKeyCode found = fallback;
    if (data != NULL) {
        const UCKeyboardLayout *layout = (const UCKeyboardLayout *)CFDataGetBytePtr(data);
        UInt32 mod_state = with_cmd ? (UInt32)((cmdKey >> 8) & 0xFF) : 0u;
        for (CGKeyCode kc = 0; kc < 50; kc++) {
            UInt32 dead = 0u;
            UniChar typed[4];
            UniCharCount typed_len = 0u;
            OSStatus st = UCKeyTranslate(layout, kc, kUCKeyActionDown, mod_state, LMGetKbdType(),
                                         kUCKeyTranslateNoDeadKeysMask, &dead, 4u, &typed_len, typed);
            if (st == noErr && typed_len == 1u && typed[0] == ch) {
                found = kc;
                break;
            }
        }
    }
    if (src_ref != NULL) {
        CFRelease(src_ref);
    }
    return found;
}

static uint8_t sigil_post_cmd_v(void) {
    CGEventSourceRef src = CGEventSourceCreate(kCGEventSourceStateCombinedSessionState);
    if (src == NULL) {
        return 0u;
    }
    CGKeyCode kv = sigil_key_for_char((UniChar)'v', true, (CGKeyCode)kVK_ANSI_V);
    CGEventRef down = CGEventCreateKeyboardEvent(src, kv, true);
    CGEventRef up = CGEventCreateKeyboardEvent(src, kv, false);
    uint8_t ok = 0u;
    if (down != NULL && up != NULL) {
        CGEventSetFlags(down, kCGEventFlagMaskCommand);
        CGEventSetFlags(up, kCGEventFlagMaskCommand);
        CGEventPost(kCGSessionEventTap, down);
        CGEventPost(kCGSessionEventTap, up);
        ok = 1u;
    }
    if (down != NULL) {
        CFRelease(down);
    }
    if (up != NULL) {
        CFRelease(up);
    }
    CFRelease(src);
    return ok;
}

static bool sigil_target_is_front(int32_t target_pid) {
    NSRunningApplication *front = [[NSWorkspace sharedWorkspace] frontmostApplication];
    return front != nil && (int32_t)front.processIdentifier == target_pid;
}

static void sigil_paste_when_ready(int32_t target_pid, int tries_left) {
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 20 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
        if (!sigil_target_is_front(target_pid)) {
            if (tries_left > 0) {
                sigil_paste_when_ready(target_pid, tries_left - 1);
            }
            return;
        }
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 40 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
            if (sigil_target_is_front(target_pid)) {
                (void)sigil_post_cmd_v();
            }
        });
    });
}

uint8_t sigil_mac_clip_send_cmd_v(int32_t target_pid) {
    @autoreleasepool {
        if (!AXIsProcessTrusted()) {
            NSDictionary *opts = @{(__bridge id)kAXTrustedCheckOptionPrompt: @YES};
            (void)AXIsProcessTrustedWithOptions((__bridge CFDictionaryRef)opts);
            return 0u;
        }
        if (target_pid <= 0) {
            return sigil_post_cmd_v();
        }
        sigil_paste_when_ready(target_pid, 25);
        return 1u;
    }
}
