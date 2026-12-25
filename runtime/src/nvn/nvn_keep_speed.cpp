// The game's speed kept when it cannot draw every frame in time (video.keep_speed, NX_KEEP_SPEED).
//
// The game's logic steps once for each frame it draws. With SpeedFix at 120 fps, two players apart on an island took
// 9.6 ms a frame instead of 8.3 (its main thread, not the graphics card): the whole game ran at 86% of its speed. Now a
// game that is behind its schedule (nvn_keep_speed.h) leaves out the drawing of a step and goes on at once.
//
// The game's framework (sead) has a way to step without drawing, which is used here. GameFramework + 0x242: bit 0, only
// every second step is drawn; bit 1, whose turn it is. With 1 there, a frame (main+3b0ee70) does all but the drawing
// (main+37b8d2c), and does not count what was drawn before as ready to be shown. Its end (main+37b94d0) waits for the GPU
// and the display, and presents: left out too, as there is nothing new to show. 3.0.3 only (checked by the hooked words).
#include "nvn_keep_speed.h"

#include <cstdlib>

#include <nx/runtime.h>

#include "config.h"
#include "kernel.h"
#include "mods.h"
#include "nvn_split.h"
#include "nvn_vk.h"
#include "platform.h"

namespace nx {
int display_tick_hz();  // hle_vi.cpp
}

namespace nx::nvn {

namespace {

constexpr uint64_t kFrame = 0x3b0ee70, kFrameEnd = 0x37b94d0, kTurns = 0x242;

// All on the game's main thread.
uint64_t g_asked = 0;    // how long a step lasts; 0: not known yet
bool g_undrawn = false;  // this step has no picture

void count(uint64_t now, bool drop) {
    static uint64_t steps = 0, dropped = 0, from = 0, time = 0;
    if (!from) from = now;
    time += g_asked, dropped += drop;
    if (++steps < 1200) return;
    if (dropped)
        log("nvn: the game at %.1f%% of its speed, %llu of %llu steps not drawn", 100.0 * double(time) / double(now - from),
            (unsigned long long)dropped, (unsigned long long)steps);
    steps = dropped = time = 0, from = now;
}

void frame(CPU& c, uint64_t address, Fn original, int) {
    static Schedule schedule;
    static LateFrames late;
    const uint64_t turns = c.x[0] + kTurns;
    if (!g_asked || ld<uint8_t>(turns)) return call_past_detour(c, address, original);  // its own turns: left alone
    const uint64_t now = plat::monotonic_ns();
    schedule.step(now, g_asked);
    g_undrawn = late.drop(schedule.behind(), g_asked);
    count(now, g_undrawn);
    if (!g_undrawn) return call_past_detour(c, address, original);
    split_undrawn(true);
    st<uint8_t>(turns, 1);
    call_past_detour(c, address, original);
    st<uint8_t>(turns, 0);
    split_undrawn(false);
    g_undrawn = false;
}

void frame_end(CPU& c, uint64_t address, Fn original, int) {
    if (!g_undrawn) call_past_detour(c, address, original);
}

bool install() {
    const char* e = std::getenv("NX_KEEP_SPEED");
    const char* fix = std::getenv("NX_SPEEDFIX");
    // Without SpeedFix the game steps by the time that has passed, and has its speed anyway
    const bool fixed = display_tick_hz() > 60 || (fix && fix[0] == '1');
    if (e ? e[0] != '1' : !config_get_bool("video.keep_speed", fixed)) return false;
    if (!vm_readable(kModuleBase + kFrame, 4) || ld<uint32_t>(kModuleBase + kFrame) != 0xa9be7bfd ||
        ld<uint32_t>(kModuleBase + kFrameEnd) != 0xa9bd7bfd) {
        log("nvn: main is not 3.0.3's: its speed is not kept when frames are late");
        return false;
    }
    const bool ok = set_detour(kModuleBase + kFrameEnd, frame_end, 0) && set_detour(kModuleBase + kFrame, frame, 0);
    log("nvn: the game's speed is %s when frames are late", ok ? "kept" : "not kept (could not hook the game)");
    return ok;
}

}  // namespace

void keep_speed_present(uint64_t asked) {
    static const bool on = install();  // at the first present: the game's modules are there
    if (on) g_asked = asked;
}

}  // namespace nx::nvn
