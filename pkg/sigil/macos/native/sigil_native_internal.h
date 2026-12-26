#pragma once

#import <Foundation/Foundation.h>
#include <stdint.h>
#include <string.h>

uint32_t sigil_bg_cancel_gen(void);

static inline NSString *sigil_nsstring_utf8(const uint8_t *ptr, uint64_t len, uint64_t max_len) {
    if (ptr == NULL || len == 0u || (max_len > 0u && len > max_len)) {
        return nil;
    }
    return [[NSString alloc] initWithBytes:ptr length:(NSUInteger)len encoding:NSUTF8StringEncoding];
}

static inline uint64_t sigil_trim_utf8_tail(const uint8_t *buf, uint64_t len) {
    uint64_t end = len;
    uint64_t back = 0u;
    while (end > 0u && back < 4u && (buf[end - 1u] & 0xC0u) == 0x80u) {
        end -= 1u;
        back += 1u;
    }
    if (end == 0u) {
        return len;
    }
    uint8_t lead = buf[end - 1u];
    uint64_t needed = 1u;
    if ((lead & 0x80u) == 0u) {
        return len;
    } else if ((lead & 0xE0u) == 0xC0u) {
        needed = 2u;
    } else if ((lead & 0xF0u) == 0xE0u) {
        needed = 3u;
    } else if ((lead & 0xF8u) == 0xF0u) {
        needed = 4u;
    } else {
        return len;
    }
    return (len - (end - 1u) < needed) ? (end - 1u) : len;
}

static inline uint64_t sigil_copy_nsdata(NSData *data, uint8_t *buf, uint64_t cap_len, bool trim_utf8) {
    if (data == nil || data.length == 0u || buf == NULL || cap_len == 0u) {
        return 0u;
    }
    uint64_t len = (uint64_t)data.length;
    uint64_t to_copy = len < cap_len ? len : cap_len;
    if (trim_utf8 && to_copy < len) {
        to_copy = sigil_trim_utf8_tail((const uint8_t *)data.bytes, to_copy);
    }
    if (to_copy > 0u) {
        memcpy(buf, data.bytes, (size_t)to_copy);
    }
    return to_copy;
}
