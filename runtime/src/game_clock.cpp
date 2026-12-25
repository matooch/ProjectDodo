#include "game_clock.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <ctime>
#include <mutex>
#include <string>
#include <thread>

#include "config.h"
#include "day_curve.h"
#include "rustendo.h"
#include "platform.h"

namespace nx {

namespace {
std::atomic<int64_t> g_offset{0};
std::atomic<int> g_speed{1};  // game.clock_speed, with a custom time only: that many times faster; 0: stopped
// game.clock_speed = "curve": a day in 20 minutes, 14 of them daytime (day_curve.h). It is a stopped clock whose moment
// the ticker moves, so it too stays put while the game is closed.
constexpr int kCurve = -1;
int speed_of(const std::string& text) {
    return text == "curve" ? kCurve : std::clamp(text.empty() ? 1 : std::atoi(text.c_str()), 0, 60);
}
bool holds_moment(int speed) { return speed <= 0; }  // stopped or kCurve: the time is g_frozen, not an offset
// Changes of the offset: the ticker's, the player's new date and a reload of the setting, one at a time (else a tick
// could write an old offset over the date just chosen). g_dirty: time gained that config.ini doesn't have yet.
std::mutex g_mu;
bool g_dirty = false;
// Stopped (speed 0) or kCurve: the island's moment (unix seconds), kept in config.ini as game.clock_frozen_at so that
// it stays put through a suspend, a closed game or a restart; the offset is worked out from it at each tick.
std::atomic<int64_t> g_frozen{0};
double g_part = 0;  // kCurve, under g_mu: the part of a second past g_frozen
// Under g_mu: a mod steers the clock (game_clock_steer). The settings then neither change it nor get its time: they are
// what it goes back to.
bool g_steered = false;

// Under g_mu: the offset (and a stopped clock's moment) into config.ini (written by config_save, outside the lock).
bool note_offset() {
    if (!g_dirty || g_steered) return false;
    config_set("game.time_travel_offset", std::to_string(g_offset.load(std::memory_order_relaxed)));
    if (holds_moment(g_speed.load(std::memory_order_relaxed)))
        config_set("game.clock_frozen_at", std::to_string(g_frozen.load()));
    g_dirty = false;
    return true;
}

// The second of the island's day at a moment, in the host's time zone as the game's clock is.
double second_of_day(int64_t moment) {
    const time_t t = time_t(moment);
    std::tm tm{};
#if defined(_WIN32)
    localtime_s(&tm, &t);
#else
    localtime_r(&t, &tm);
#endif
    return tm.tm_hour * 3600 + tm.tm_min * 60 + tm.tm_sec;
}

// Under g_mu: kCurve's moment, `real` seconds later.
void move_along_curve(double real) {
    const int64_t moment = g_frozen.load(std::memory_order_relaxed);
    // a hair more: a step that ends at 5:00 or midnight is that second, not just before it
    const double part = g_part + day_curve::step(second_of_day(moment) + g_part, real) + 0.0005;
    const double whole = std::floor(part);
    g_part = std::max(part - whole - 0.0005, 0.0);
    g_frozen.store(moment + int64_t(whole), std::memory_order_relaxed);
}

// A faster clock (Settings > Game, "Clock speed"): every second the time-travel offset gains speed - 1 seconds and the
// clocks in time:u's shared memory are rewritten (the game reads them as an offset plus the steady clock, so only a
// moved offset moves its time). The offset goes to config.ini every 10 s and when the game is closed or sent to the
// background (game_clock_save), so the time gained stays after a restart: going back to the computer's clock is a time
// travel backwards, which the player chooses (real-time sync). Paused while Rustendo's services are on: the servers
// expect an island in real time. kCurve moves its moment instead, four times a second: at its speeds a step a second
// would be up to 2.4 minutes of the island's time.
void speed_ticker() {
    uint64_t moved_at = 0;  // when kCurve last moved; 0: it did not at the last tick
    for (int tick = 0, quarter = 0;;) {
        // Just after the steady clock's next second (svc_time.cpp: steady_seconds is monotonic_ns / 1e9): the game's
        // time, offset + steady clock, then moves when the clocks below are rewritten, not a second before (which
        // would make a stopped clock read X, X+1, X).
        const bool curve = g_speed.load(std::memory_order_acquire) == kCurve;
        const uint64_t every = curve ? 250000000ull : 1000000000ull;
        const uint64_t now = plat::monotonic_ns();
        std::this_thread::sleep_for(std::chrono::nanoseconds((now / every + 1) * every + 100000ull - now));
        const bool second = !curve || ++quarter % 4 == 0;
        if (second) tick++;
        bool save = false;
        {
            std::lock_guard lk(g_mu);
            const int k = g_speed.load(std::memory_order_acquire);  // under the lock: a reload can't slip in between
            const bool online = rustendo::online_services_active();
            if (k != kCurve || online) moved_at = 0;
            if (holds_moment(k)) {
                const int64_t real = game_clock_real_unix_seconds();
                if (online) {  // the servers expect real time: the island goes on from where it stood, then stops again
                    g_frozen.store(real + g_offset.load(std::memory_order_relaxed));
                    g_part = 0;
                } else {
                    if (k == kCurve) {
                        const uint64_t at = plat::monotonic_ns();
                        // a second at most: a computer that slept does not take the island with it
                        if (moved_at) move_along_curve(std::min(double(at - moved_at) / 1e9, 1.0));
                        moved_at = at;
                    }
                    g_offset.store(g_frozen.load() - real, std::memory_order_relaxed);
                    nx_time_refresh_shared_clocks();
                }
                g_dirty = true;
            } else if (k != 1 && !online) {
                g_offset.fetch_add(k - 1, std::memory_order_relaxed);
                g_dirty = true;
                nx_time_refresh_shared_clocks();
            }
            if ((second && tick % 10 == 0) || k == 1) save = note_offset();
        }
        if (save) config_save();
    }
}

void start_ticker(int speed) {
    static std::once_flag started;
    if (speed != 1) std::call_once(started, [] { std::thread(speed_ticker).detach(); });
}
}  // namespace

void game_clock_save() {
    bool save;
    {
        std::lock_guard lk(g_mu);
        save = note_offset();
    }
    if (save) config_save();
}

void game_clock_set_offset(int64_t offset) {
    {
        std::lock_guard lk(g_mu);
        g_offset.store(offset, std::memory_order_relaxed);
        g_dirty = false;
        if (!g_steered) config_set("game.time_travel_offset", std::to_string(offset));
        if (holds_moment(g_speed.load(std::memory_order_relaxed))) {  // at the new date
            g_frozen.store(game_clock_real_unix_seconds() + offset);
            g_part = 0;
            if (!g_steered) config_set("game.clock_frozen_at", std::to_string(g_frozen.load()));
        }
        nx_time_refresh_shared_clocks();
    }
    config_save();
}

int64_t game_clock_real_unix_seconds() {
    return std::chrono::duration_cast<std::chrono::seconds>(std::chrono::system_clock::now().time_since_epoch())
        .count();
}

int64_t game_clock_unix_seconds() {
    // stopped or kCurve: the moment itself, not real time + an offset last worked out up to a second ago
    if (holds_moment(g_speed.load(std::memory_order_acquire))) return g_frozen.load(std::memory_order_relaxed);
    return game_clock_real_unix_seconds() + g_offset.load(std::memory_order_relaxed);
}

void game_clock_apply_config() {
    // NX_TIME_OFFSET set before the game (a script, a benchmark) wins over the setting.
    static const char* const s_override = config_env_override("NX_TIME_OFFSET");
    std::lock_guard lk(g_mu);
    if (g_steered) return;
    // leaving (or reloading) a stop: from the stopped moment exactly
    if (holds_moment(g_speed.load(std::memory_order_relaxed))) {
        g_offset.store(g_frozen.load() - game_clock_real_unix_seconds(), std::memory_order_relaxed);
        g_dirty = true;
    }
    note_offset();  // time gained before this reload: into config.ini, so it is read back below
    int64_t offset = 0;
    int speed = 1;
    if (s_override) {
        offset = std::strtoll(s_override, nullptr, 10);
    } else if (!config_get_bool("game.time_travel_enabled", true)) {
        offset = config_get_int64("game.time_travel_offset", 0);
        speed = speed_of(config_get("game.clock_speed"));
    }
    if (holds_moment(speed)) {  // at the moment kept from before (a restart), else where the island is now
        const std::string at = config_get("game.clock_frozen_at");
        const int64_t real = game_clock_real_unix_seconds();
        g_frozen.store(at.empty() ? real + offset : std::strtoll(at.c_str(), nullptr, 10));
        offset = g_frozen.load() - real;
        config_set("game.clock_frozen_at", std::to_string(g_frozen.load()));
    } else if (!s_override && !config_get("game.clock_frozen_at").empty()) {
        config_set("game.clock_frozen_at", "");  // a moment from an earlier stop must not come back
    }
    g_offset.store(offset, std::memory_order_relaxed);
    g_speed.store(speed, std::memory_order_release);  // after g_frozen: a reader that sees 0 sees the moment
    start_ticker(speed);
    nx_time_refresh_shared_clocks();
}

void game_clock_steer(const char* speed, const int64_t* moment) {
    bool save = false;
    {
        std::lock_guard lk(g_mu);
        if (!g_steered) save = note_offset();  // the player's own clock: up to here
        const int64_t real = game_clock_real_unix_seconds();
        const int before = g_speed.load(std::memory_order_relaxed);
        const int now = speed ? speed_of(speed) : before;
        const int64_t at = moment ? *moment
                           : holds_moment(before) ? g_frozen.load(std::memory_order_relaxed)
                                                  : real + g_offset.load(std::memory_order_relaxed);
        if (moment || !holds_moment(before)) g_part = 0;
        g_steered = true;
        g_frozen.store(at, std::memory_order_relaxed);
        g_offset.store(at - real, std::memory_order_relaxed);
        g_speed.store(now, std::memory_order_release);
        start_ticker(now);
        nx_time_refresh_shared_clocks();
    }
    if (save) config_save();
}

void game_clock_release() {
    {
        std::lock_guard lk(g_mu);
        if (!g_steered) return;
        g_steered = false;
        g_dirty = false;
        g_part = 0;
        g_speed.store(1, std::memory_order_release);  // nothing of the mod's is kept
        g_offset.store(0, std::memory_order_relaxed);
    }
    game_clock_apply_config();
}

}  // namespace nx
