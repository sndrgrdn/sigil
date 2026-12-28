#pragma once

#include <stdbool.h>
#include <stdint.h>

int32_t sigil_mac_frontmost_pid(void);
uint8_t sigil_mac_is_dark_appearance(void);
uint8_t sigil_mac_reduce_motion(void);
uint8_t sigil_mac_reduce_transparency(void);
uint8_t sigil_mac_increase_contrast(void);
uint8_t sigil_mac_open_url(const uint8_t *url_ptr, uint64_t url_len);
uint8_t sigil_mac_ensure_private_dir(const uint8_t *path_ptr, uint64_t path_len);
uint8_t sigil_mac_chmod_0600(const uint8_t *path_ptr, uint64_t path_len);
uint8_t sigil_mac_run_system_action(uint32_t action_code);
uint64_t sigil_mac_fetch_ecb_rates(uint8_t *buf, uint64_t cap);
void sigil_mac_cancel_bg_work(void);
void sigil_mac_wake_loop(void);
uint8_t sigil_mac_opened_at_login(void);
uint8_t sigil_mac_hand_over(void);
float sigil_mac_backing_scale(void);
float sigil_mac_mouse_screen_y(void);
void sigil_mac_style_panel_border(uint32_t rim_rgb, float rim_alpha, float corner_radius);

uint64_t sigil_mac_scan_apps_snapshot(void);
uint64_t sigil_mac_scan_apps_snapshot_in(const uint8_t *dirs_ptr, uint64_t dirs_len);
uint32_t sigil_mac_scan_apps_len(uint64_t handle);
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
);
void sigil_mac_scan_apps_free(uint64_t handle);

uint64_t sigil_mac_apps_watcher_open(const uint8_t *dirs_ptr, uint64_t dirs_len);
uint64_t sigil_mac_apps_watcher_generation(uint64_t handle);
void sigil_mac_apps_watcher_close(uint64_t handle);

uint8_t sigil_mac_launch_or_focus(
    const uint8_t *path_ptr,
    uint64_t path_len,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len,
    uint8_t new_instance
);
uint64_t sigil_mac_running_apps(uint8_t *out, uint64_t cap);
uint8_t sigil_mac_reveal_in_finder(const uint8_t *path_ptr, uint64_t path_len);
uint8_t sigil_mac_quit_app(
    const uint8_t *path_ptr,
    uint64_t path_len,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len
);
uint64_t sigil_mac_draw_app_icon(
    const uint8_t *path_ptr,
    uint64_t path_len,
    float box_pt,
    float scale,
    uint8_t *out,
    uint64_t cap
);

uint8_t sigil_mac_clip_write_text(const uint8_t *ptr, uint64_t len);
uint8_t sigil_mac_clip_send_cmd_v(int32_t target_pid);

uint8_t sigil_mac_accessibility_trusted(uint8_t prompt);
void sigil_mac_hyperkey_clear_shortcuts(void);
uint8_t sigil_mac_hyperkey_register(
    uint16_t keycode,
    uint8_t modifiers,
    const uint8_t *bundle_ptr,
    uint64_t bundle_len
);
uint8_t sigil_mac_hyperkey_start(void);
void sigil_mac_hyperkey_stop(void);
uint8_t sigil_mac_hyperkey_is_active(void);
