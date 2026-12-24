// A day of the island in 20 minutes, 14 of them daytime (6:00 to 19:00): the clock's speed follows a cosine, slowest
// at 12:30 (48 times real time) and fastest at 0:30 (144 times). No OS calls here: tests/day_curve_test.cpp.
#pragma once
#include <algorithm>
#include <cmath>

namespace nx::day_curve {

constexpr double kDay = 86400, kRealDay = 1200;    // seconds: the island's day, and how long it lasts
constexpr double kMiddle = 12.5 * 3600;            // the middle of the daytime
constexpr double kDepth = 0.5;                     // 0: the same speed all day
constexpr double kNewDay = 5 * 3600;               // the game's day begins at 5:00
constexpr double kTurn = 2 * 3.14159265358979323846 / kDay;

// Real seconds from midnight to a second of the island's day; past a day it goes on (kDay is kRealDay).
inline double real_at(double second) {
    return kRealDay * (second / kDay + kDepth / (kTurn * kDay) *
                                           (std::sin(kTurn * (second - kMiddle)) + std::sin(kTurn * kMiddle)));
}

// Island seconds in a real one at a second of the day.
inline double speed_at(double second) {
    return kDay / kRealDay / (1 + kDepth * std::cos(kTurn * (second - kMiddle)));
}

// The second of the island's day `real` seconds after `second`. Exact, so how often the clock is moved does not
// change how long a day is.
inline double after(double second, double real) {
    const double goal = real_at(second) + real;
    // real_at is within kRealDay * kDepth / pi of a straight line, and only rises
    double low = second, high = goal / kRealDay * kDay + kDay;
    for (int i = 0; i < 60 && high - low > 1e-6; i++) {
        const double middle = (low + high) / 2;
        (real_at(middle) < goal ? low : high) = middle;
    }
    return (low + high) / 2;
}

// How many island seconds a step of `real` seconds is. It ends at 5:00 and at midnight rather than going past them, so
// that the game sees a new day and a new date from their first second.
inline double step(double second, double real) {
    if (real <= 0) return 0;
    const double end = second < kNewDay ? kNewDay : kDay;
    return std::min(after(second, real), end) - second;
}

}  // namespace nx::day_curve
