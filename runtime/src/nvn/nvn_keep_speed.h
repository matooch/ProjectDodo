// The game's speed kept when it cannot draw every frame in time (video.keep_speed). The decisions are here, without OS
// calls: tests/pacing_test.cpp. What is done with them: nvn_keep_speed.cpp.
#pragma once
#include <algorithm>
#include <cstdint>

namespace nx::nvn {

// The game steps once for each frame, so frames that come late slow it down. Here each step has its time on a schedule,
// and one that is behind it goes on at once.
class Schedule {
public:
    // Each step: the time, how long a step lasts.
    void step(uint64_t now, uint64_t asked) {
        behind_ = next_ && now > next_ ? now - next_ : 0;
        if (!next_ || behind_ > kMost) next_ = now, behind_ = 0;  // a load or a stall is not made up for
        // Ahead: the display is faster than the schedule says, nothing is saved up. Behind: a little is forgiven
        // (at most 0.2%), or a display slower than its name (119.88 Hz) would lose a frame now and then.
        next_ = std::min(next_, now + asked) + asked + std::min(behind_, asked / 2) / 250;
    }
    uint64_t behind() const { return behind_; }

private:
    static constexpr uint64_t kMost = 100'000'000;
    uint64_t next_ = 0, behind_ = 0;
};

// Which steps go without a picture: those more than a frame behind, always two in a row. The game keeps what it found to
// be visible for every second step, and with two views taking turns one was drawn with what the other sees after an odd
// number of them. Every third pair is drawn whatever happens.
class LateFrames {
public:
    bool drop(uint64_t behind, uint64_t asked) {
        if (left_) return left_--, true;
        if (behind <= asked + asked / 2 || pairs_ == 2) return pairs_ = 0, false;
        pairs_++, left_ = 1;
        return true;
    }

private:
    int left_ = 0, pairs_ = 0;
};

}  // namespace nx::nvn
