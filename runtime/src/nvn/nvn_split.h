// Split screen in one game (video.split_screen, off unless turned on): nvn_split.cpp.
#pragma once
#include <cstdint>

#include "nvn_vk.h"

namespace nx::nvn {

// How one frame was drawn: carried from its present on the game's thread to the replay of it.
struct SplitMark {
    bool split = false;  // one of two views; else the frame is shown as it is
    uint8_t view = 0;    // 0: the main player's (left), 1: the second player's (right)
};

SplitMark split_present();  // game thread, each present: the frame presented now. The next one gets the other view
bool split_marked(const SplitMark& m);  // replay thread: whether split_compose has anything to do
// The view's part of `src` is kept, and `src` becomes both views side by side (no pass open).
void split_compose(VkCommandBuffer cb, GpuImage& src, const SplitMark& m);

}  // namespace nx::nvn
