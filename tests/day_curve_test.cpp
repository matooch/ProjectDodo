// The 20-minute day (day_curve.h) and the clock that follows it (game_clock.cpp, with the settings and the platform
// played by the test). Standalone:
//   c++ -std=c++20 -pthread -Iruntime/src -Iruntime/include tests/day_curve_test.cpp runtime/src/game_clock.cpp
// or through CMake (-DNX_TESTS=ON, ctest). It takes about 10 s of real time. Exit code 0: every case passed.
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdio>
#include <cstdlib>
#include <map>
#include <mutex>
#include <string>
#include <thread>

#include "config.h"
#include "day_curve.h"
#include "game_clock.h"
#include "platform.h"
#include "rustendo.h"

namespace {
int g_failed = 0;
void expect(bool ok, const char* what, int line) {
    if (!ok) std::printf("FAIL line %d: %s\n", line, what), g_failed++;
}
#define EXPECT(x) expect((x), #x, __LINE__)

std::mutex g_lock;
std::map<std::string, std::string> g_config;
std::atomic<bool> g_online{false};
std::atomic<int> g_saves{0};
}  // namespace

namespace nx {
std::string config_get(const std::string& key, const std::string& fallback) {
    std::lock_guard lk(g_lock);
    auto it = g_config.find(key);
    return it == g_config.end() || it->second.empty() ? fallback : it->second;
}
void config_set(const std::string& key, const std::string& value) {
    std::lock_guard lk(g_lock);
    g_config[key] = value;
}
bool config_get_bool(const std::string& key, bool fallback) {
    const std::string v = config_get(key, "");
    return v.empty() ? fallback : v == "1";
}
int config_get_int(const std::string& key, int fallback) {
    const std::string v = config_get(key, "");
    return v.empty() ? fallback : std::atoi(v.c_str());
}
int64_t config_get_int64(const std::string& key, int64_t fallback) {
    const std::string v = config_get(key, "");
    return v.empty() ? fallback : std::strtoll(v.c_str(), nullptr, 10);
}
bool config_save() { return g_saves++, true; }
const char* config_env_override(const char*) { return nullptr; }
void nx_time_refresh_shared_clocks() {}
namespace rustendo {
bool online_services_active() { return g_online; }
}
namespace plat {
uint64_t monotonic_ns() {
    return uint64_t(std::chrono::duration_cast<std::chrono::nanoseconds>(
                        std::chrono::steady_clock::now().time_since_epoch()).count());
}
}  // namespace plat
}  // namespace nx

namespace {
using namespace nx;
constexpr double kHour = 3600;

// Real seconds from one hour of the island's day to another, in steps as the clock's.
double played(double from, double to, double tick) {
    double at = from, real = 0;
    while (at < to - 1e-3) at += day_curve::step(at, tick), real += tick;
    return real;
}

void curve() {
    using namespace day_curve;
    EXPECT(std::fabs(real_at(0)) < 1e-9 && std::fabs(real_at(kDay) - 1200) < 1e-6);
    const double day = real_at(19 * kHour) - real_at(6 * kHour);
    std::printf("daytime %.2f of %.2f s (%.2f%%)\n", day, real_at(kDay), day / 12);
    EXPECT(std::fabs(day - 840) < 5);
    EXPECT(std::fabs(speed_at(12.5 * kHour) - 48) < 1e-6 && std::fabs(speed_at(0.5 * kHour) - 144) < 1e-6);
    for (double t = 0; t < kDay; t += 60) {
        EXPECT(std::fabs(speed_at(t + 60) - speed_at(t)) < 0.5);  // no jump to see
        EXPECT(std::fabs(real_at(after(t, 0.25)) - real_at(t) - 0.25) < 1e-6);
        EXPECT(std::fabs((after(t, 0.01) - t) / 0.01 - speed_at(t)) < 0.1);
    }
    for (double tick : {0.1, 0.25, 1.0}) {  // as long in any steps: 5:00 and midnight end one each
        EXPECT(std::fabs(played(0, kDay, tick) - 1200) <= 2 * tick + 1e-6);
        EXPECT(std::fabs(played(6 * kHour, 19 * kHour, tick) - 840) < 5);
    }
    EXPECT(std::fabs(kNewDay - 1 + step(kNewDay - 1, 1) - kNewDay) < 1e-6);
    EXPECT(std::fabs(kDay - 1 + step(kDay - 1, 1) - kDay) < 1e-6);
    EXPECT(step(kNewDay, 1) > 60 && step(0, 1) > 60);  // and it goes on from there
    EXPECT(step(100, 0) == 0 && step(100, -1) == 0);
}

int64_t local(int hour, int minute, int second) {
    std::tm tm{};
    tm.tm_year = 2027 - 1900, tm.tm_mon = 0, tm.tm_mday = 20;
    tm.tm_hour = hour, tm.tm_min = minute, tm.tm_sec = second, tm.tm_isdst = -1;
    return int64_t(std::mktime(&tm));
}
void wait(double seconds) { std::this_thread::sleep_for(std::chrono::duration<double>(seconds)); }
void go_to(int64_t moment) { game_clock_set_offset(moment - game_clock_real_unix_seconds()); }

// A mod's clock (game_clock_steer), from a settings' curve
void steered() {
    const int64_t date = local(4, 0, 0);
    game_clock_steer("0", nullptr);
    const std::string kept = config_get("game.clock_frozen_at", ""), offset = config_get("game.time_travel_offset", "");
    game_clock_steer(nullptr, &date);
    wait(1.2);
    EXPECT(game_clock_unix_seconds() == date);  // held
    game_clock_steer("curve", nullptr);
    wait(2);  // a stopped clock's ticker comes each second
    EXPECT(game_clock_unix_seconds() > date + 60);
    game_clock_steer("1", &date);
    wait(1.1);
    EXPECT(std::llabs(game_clock_unix_seconds() - date - 1) <= 1);
    game_clock_steer("curve", nullptr);  // from there
    EXPECT(std::llabs(game_clock_unix_seconds() - date - 1) <= 40);
    game_clock_save();
    game_clock_apply_config();  // the settings do not reach it, nor it them
    go_to(date + 3600);         // but the player's date does
    EXPECT(std::llabs(game_clock_unix_seconds() - date - 3600) <= 40);
    EXPECT(config_get("game.clock_frozen_at", "") == kept && config_get("game.time_travel_offset", "") == offset);
    game_clock_release();
    EXPECT(std::llabs(game_clock_unix_seconds() - std::strtoll(kept.c_str(), nullptr, 10)) <= 40);
    wait(2);
    EXPECT(game_clock_unix_seconds() > std::strtoll(kept.c_str(), nullptr, 10) + 20);
}

void ticking() {
    config_set("game.time_travel_enabled", "0");
    config_set("game.clock_speed", "curve");
    config_set("game.clock_frozen_at", std::to_string(local(12, 0, 0)));  // closed at noon, then opened
    game_clock_apply_config();
    EXPECT(std::llabs(game_clock_unix_seconds() - local(12, 0, 0)) <= 1);

    wait(0.6);  // the ticker runs
    int64_t from = game_clock_unix_seconds(), last = from;
    auto start = std::chrono::steady_clock::now();
    while (std::chrono::steady_clock::now() - start < std::chrono::seconds(3)) {
        const int64_t now = game_clock_unix_seconds();
        EXPECT(now >= last && now - last <= 30);  // never back, in small steps
        last = now;
        wait(0.01);
    }
    std::printf("3 s at noon: %lld s of the island's\n", (long long)(last - from));
    EXPECT(std::llabs(last - from - 3 * 48) <= 16);

    go_to(local(4, 59, 0));  // the new day is seen from its first second
    bool five = false;
    for (int i = 0; i < 200; i++) five |= game_clock_unix_seconds() == local(5, 0, 0), wait(0.01);
    EXPECT(five);
    EXPECT(game_clock_unix_seconds() > local(5, 0, 0));

    g_online = true;  // the servers' time runs as real time does
    wait(1.2);
    from = game_clock_unix_seconds();
    wait(2);
    EXPECT(std::llabs(game_clock_unix_seconds() - from - 2) <= 1);
    g_online = false;

    config_set("game.clock_speed", "0");  // stopped where it was
    from = game_clock_unix_seconds();
    game_clock_apply_config();
    EXPECT(std::llabs(game_clock_unix_seconds() - from) <= 40);
    from = game_clock_unix_seconds();
    wait(1.2);
    EXPECT(game_clock_unix_seconds() == from);

    config_set("game.clock_speed", "curve");
    game_clock_apply_config();
    EXPECT(game_clock_unix_seconds() == from);
    wait(1.2);
    game_clock_save();
    EXPECT(std::llabs(config_get_int64("game.clock_frozen_at", 0) - game_clock_unix_seconds()) <= 40);
    EXPECT(game_clock_unix_seconds() > from);
    EXPECT(g_saves < 8);  // the file is not written at every tick
    steered();
}
}  // namespace

int main() {
    curve();
    ticking();
    std::printf(g_failed ? "%d failed\n" : "all passed\n", g_failed);
    std::fflush(stdout);
    std::_Exit(g_failed != 0);  // the ticker's thread still runs
}
