// Split screen in one game (video.split_screen, off unless turned on): nvn_split.cpp.
#pragma once
#include <cstdint>
#include <string>

#include "nvn_vk.h"

namespace nx::nvn {

// How one frame was drawn: carried from its present on the game's thread to the replay of it. Parts are of the picture's
// width; `from` slides and `line` moves while one picture becomes two (docs/island_plus/SPLIT_SCREEN.md).
struct SplitMark {
    bool split = false;  // one of two views; else the frame is shown as it is
    bool right = false;  // which side it is on
    float line = 0.5f;   // where the left view ends and the right one begins
    float from = 0.25f;  // where the view's part of the frame begins
    float gap = 1;       // how much of the black line between them there is
    float apart = 1;     // 0: the two are the halves of one picture
    bool main = true;    // the main player's, whose phone it is
};

SplitMark split_submit();                 // game thread, each submit: how the frame it draws is shown
void split_allow(const SplitMark& m);     // replay thread, before gpu_submit
// Replay thread, after each draw to the screen: whether it was the scene's last, and split_before_ui is to be called (no
// pass open). It lays the view's own scene under the corners the game draws its clock, map and signs in.
bool split_scene_done(const std::string& fragment_shader);
void split_before_ui(VkCommandBuffer cb, GpuImage& screen);
void split_undrawn(bool on);  // game thread: the step that begins (true) or has ended is not drawn (nvn_keep_speed.cpp)
SplitMark split_present();  // game thread, each present: the frame presented now. The next one gets the other view
bool split_marked(const SplitMark& m);  // replay thread: whether split_compose has anything to do
// The view's part of `src` is kept, and `src` becomes both views side by side (no pass open).
void split_compose(VkCommandBuffer cb, GpuImage& src, const SplitMark& m);

}  // namespace nx::nvn
