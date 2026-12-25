// In-game clock: the host's time plus the time-travel offset (game.time_travel_* in config.ini, or NX_TIME_OFFSET
// set before the game, which wins). With a custom time, game.clock_speed (2-60) makes it run that many times faster,
// 0 stops it, and "curve" makes a day last 20 minutes, 14 of them daytime (day_curve.h).
#pragma once

#include <cstdint>

namespace nx {

int64_t game_clock_real_unix_seconds();
int64_t game_clock_unix_seconds();

// Reads the offset from config.ini. Call after changing game.time_travel_*.
void game_clock_apply_config();
// A new custom date: the offset set and saved, in step with the faster clock's ticks (game.clock_speed).
void game_clock_set_offset(int64_t offset);
// The time a faster clock gained, into config.ini: when the game is closed or sent to the background.
void game_clock_save();

// A mod steers the clock (modkit's game.clock): at a speed as game.clock_speed is written (null: as it runs), from a
// moment (unix seconds; null: where it is). The settings are not touched: a date chosen in them moves the island, and
// game_clock_release goes back to them. It lasts until the game closes.
void game_clock_steer(const char* speed, const int64_t* moment);
void game_clock_release();

// svc_time.cpp: rewrites the system clocks in time:u's shared memory (once the game has mapped it).
void nx_time_refresh_shared_clocks();

}  // namespace nx
