// Split screen in one running game (video.split_screen = 1 / NX_SPLIT; off by default: no hook is made then). The game
// has one camera, so its frames take turns: one is drawn for the main player, the next for the second one of a
// couch co-op, and each present shows the newest picture of both, side by side. Each view gets half the frame rate.
// Between one picture and two nothing jumps: see Change.
// What was found and measured: docs/island_plus/SPLIT_SCREEN.md. 3.0.3 only (checked by the hooked words).
//
// - CameraBase::apply (main+7a8414, x0 = the camera): what the game's camera decided (position +0x290, target +0x2a8)
//   goes from here to everything that draws: the view's matrix, its frustum, the curved world's centre (the target's
//   z), the listener. Its frame's view is chosen here: for the second player those six floats are replaced until the
//   camera is updated next (main+7c1a70, +7c7c30), as much else reads them there.
// - PlayerActorMgr's check of who is off screen (main+2256ad0): it counts up PlayerActor+0x1f34 while a second player is
//   out of the picture and warps them to the main one at 60 (mSharePlaySubWarpTimer). The count is kept at 0.
#include "nvn_split.h"

#include <algorithm>
#include <atomic>
#include <chrono>
#include <cmath>
#include <cstdlib>
#include <cstring>

#include <nx/runtime.h>

#include "config.h"
#include "kernel.h"
#include "mods.h"
#include "platform.h"

namespace nx::nvn {

using namespace nx::vk;

namespace {

constexpr uint64_t kApply = 0x7a8414, kUpdate = 0x7c1a70, kUpdateLate = 0x7c7c30, kOffScreen = 0x2256ad0;
constexpr uint64_t kActorMgr = 0x4ab27c0, kPlayers = 0x4ab4718, kMainPlayer = 0x4ab39b0;  // GOT entries of globals

struct Vec {
    float x = 0, y = 0, z = 0;
};
Vec operator+(Vec a, Vec b) { return {a.x + b.x, a.y + b.y, a.z + b.z}; }
Vec operator-(Vec a, Vec b) { return {a.x - b.x, a.y - b.y, a.z - b.z}; }
Vec operator*(Vec a, float s) { return {a.x * s, a.y * s, a.z * s}; }

template <class T>
T get_at(uint64_t address) {
    T v{};
    if (address >= 0x1000 && vm_readable(address, sizeof v)) v = ld<T>(address);
    return v;
}
uint64_t global(uint64_t got) { return get_at<uint64_t>(get_at<uint64_t>(kModuleBase + got)); }

// The game's players by their place (0..7): the actor, 0 when there is none (as main+225754c finds them).
uint64_t player_actor(int index) {
    const uint64_t players = global(kPlayers), mgr = global(kActorMgr);
    const uint32_t handle = players ? get_at<uint32_t>(players + 0xde8 + 4 * uint64_t(index)) : 0;
    if (!handle || !mgr) return 0;
    const uint64_t table = get_at<uint64_t>(get_at<uint64_t>(mgr + 0x1c0) + 8);
    const uint64_t actor = table ? get_at<uint64_t>(table + ((handle >> 17) & 0x7ff8)) : 0;
    return actor && !(get_at<uint32_t>(actor + 0x248) & 2) && get_at<uint32_t>(actor + 0x230) == handle ? actor : 0;
}
int main_player() {
    const uint64_t p = global(kMainPlayer);
    const int index = p && get_at<uint32_t>(p + 0x15c) ? get_at<uint8_t>(p + 0x158) : 0;
    return index < 8 ? index : 0;
}
Vec position_of(uint64_t actor) { return get_at<Vec>(get_at<uint64_t>(actor + 0x68) + 0x278); }

// ---- the frames (game thread) --------------------------------------------------------------------------------------
uint64_t g_frame_no = 0;   // presents so far: the frame the game works on now
SplitMark g_marks[8];      // by frame
bool g_apart = false;      // two pictures now
uint64_t g_camera_frame = ~0ull;
bool g_undrawn = false;    // the step the game is in is not drawn

// Which present shows a camera: the game draws a frame while it already works on the next.
int lag() {
    static const int n = std::getenv("NX_SPLIT_LAG") ? std::atoi(std::getenv("NX_SPLIT_LAG")) : 1;
    return n;
}
// NX_SPLIT_TEST="x,z": without a second player, the second view looks at a place that far from the main one.
bool test_offset(Vec& out) {
    static const Vec v = [] {
        Vec o;
        if (const char* e = std::getenv("NX_SPLIT_TEST")) std::sscanf(e, "%f,%f", &o.x, &o.z);
        return o;
    }();
    out = v;
    return v.x != 0 || v.z != 0;
}
float distance_setting(const char* key, float fallback) { return config_get_float(key, fallback); }

// A view's camera while there are two. The game's own looks at the middle of the group then, so both are ours: the game's
// distance and tilt (zoom: position - target), over a player of their own.
struct Follow {
    Vec at, zoom;
};
Follow g_follow[2];
Vec mix(Vec a, Vec b, float t) { return a + (b - a) * t; }
float mix(float a, float b, float t) { return a + (b - a) * t; }
float ease(float t) { return t * t * (3 - 2 * t); }

// Between one picture and two, each 0 to 1 in time. Two ways, as a camera cannot cross the island in half a second:
// - they walk together or part: at apart = 0 the halves are those of one picture, both drawn from the game's own camera. On the way
//   to 1 each camera goes to its player, and the part of its frame that is shown slides from its half to the middle.
// - one picture is needed while they are apart (a menu, a talk), or two at once far from each other (kSlide): the line
//   moves instead. At wide = 1 the main player's view has the whole width; it goes on to the game's own camera (lean), or
//   stays over them while a message is up.
struct Change {
    float apart = 0, wide = 0, lean = 0;
    float waited = 0;  // seconds for the game's camera, which comes from the middle of the group to a menu's place
    bool main_right = false;  // the side is chosen as the picture parts, and kept
} g_change;
bool g_far = false;             // by the distance, two views
constexpr float kSlide = 160;   // units
constexpr Vec kLead{0, 10, 10};  // where the game's camera looks from a player who stands
std::chrono::steady_clock::time_point g_followed;

// A message window is made for the whole width, and is the main player's: they have the whole picture meanwhile.
std::atomic<uint64_t> g_message{0};  // the last frame one was up
constexpr uint64_t kMessageUpdates[] = {0x2ea3b70, 0x2ea3c70, 0x2ea3e78, 0x2ea3f7c};  // appear, play, next, wait
void message_update(CPU& c, uint64_t address, Fn original, int) {
    g_message = g_frame_no;
    call_past_detour(c, address, original);
}
bool message_up() { return g_message && g_frame_no - g_message < 12; }  // not back to two between two windows

void toward(float& value, bool one, float step) {
    value = one ? std::min(1.0f, value + step) : std::max(0.0f, value - step);
}

// Whether the cameras are ours now: g_follow's, and g_change says how the two pictures stand. The game's own camera is
// `pos`, `at`. `advance`: the first time in a frame.
bool follow(uint64_t camera, Vec pos, Vec at, bool advance) {
    const int32_t state = get_at<int32_t>(camera + 0x408 + 8);  // CameraGame's state: 0 outdoors, 24 fishing
    const bool walks = state == 0 || state == 24;
    const uint64_t first = player_actor(main_player());
    Vec who[2], offset;
    uint64_t second = 0;
    for (int i = 0; i < 8 && !second; i++)
        if (i != main_player()) second = player_actor(i);
    if (first) who[0] = position_of(first);
    if (second) who[1] = position_of(second);
    else if (test_offset(offset)) who[1] = who[0] + offset;
    if (!first || (!second && offset.x == 0 && offset.z == 0)) {
        g_change = {}, g_far = false;
        return g_apart = false;
    }
    if (!advance) return g_apart;

    const Vec d = who[1] - who[0];
    const float away = std::sqrt(d.x * d.x + d.z * d.z);
    g_far = g_far ? away >= distance_setting("video.split_join", 70) : away > distance_setting("video.split_apart", 95);
    // On the way through a door the camera walks for a moment more, and stands still in the wipe with what it saw last
    static std::chrono::steady_clock::time_point stood;
    if (!walks) stood = std::chrono::steady_clock::now();
    const bool settled = g_apart || std::chrono::steady_clock::now() - stood > std::chrono::milliseconds(500);
    const bool two = g_far && walks && settled && !message_up();
    Change& c = g_change;
    if (!g_apart) {
        if (!two) return false;
        c = {};
        c.main_right = d.x < 0;
        if (away > kSlide) c.apart = c.wide = c.lean = 1;
    }

    const auto now = std::chrono::steady_clock::now();
    const float dt = std::clamp(std::chrono::duration<float>(now - g_followed).count(), 1 / 240.0f, 1 / 15.0f);
    g_followed = now;
    const float step = 1 - std::exp(-dt * 7);  // the same at 30, 60 and 120 frames a second
    for (int v = 0; v < 2; v++) {
        const Vec to = who[v] + kLead, gap = to - g_follow[v].at;
        const bool moved = std::sqrt(gap.x * gap.x + gap.z * gap.z) > 100;  // taken somewhere else, as through a door
        if (g_apart && moved && v == 0 && !two) {
            c = {};
            return g_apart = false;
        }
        g_follow[v].at = !g_apart || moved ? to : g_follow[v].at + gap * step;
        if (state == 0 || !g_apart) g_follow[v].zoom = pos - at;
    }
    // Both views of a pair stand the same: the change goes on every second frame
    static float since = 0;
    since += dt;
    if (!g_apart) since = 0;
    else if (!(g_frame_no & 1)) {
        const float seconds = distance_setting("video.split_smooth", 0.5f) * (walks ? 1 : 0.6f);  // a menu does not wait
        const float passed = since, by = seconds > 0 ? passed / seconds : 1;
        since = 0;
        if (c.wide > 0 || (!two && g_far)) {
            toward(c.wide, !two, by);
            const Vec gap = at - g_follow[0].at;
            const bool leans = !two && (!walks || !g_far);
            c.waited = leans ? c.waited + passed : 0;
            if (!leans || c.lean > 0 || c.waited > 1 || std::sqrt(gap.x * gap.x + gap.z * gap.z) < 30) toward(c.lean, leans, by);
            if (!two && c.wide == 1 && c.lean == 1) c = {};
        } else toward(c.apart, two, by);
        if (c.apart == 0) return g_apart = false;
    }
    return g_apart = true;
}

// A view's camera and its part of the picture. The game's own camera is `pos`, `at`; view 0 is the main player's
void view_now(int v, Vec& pos, Vec& at, SplitMark& mark) {
    const Change& c = g_change;
    const float apart = ease(c.apart), wide = ease(c.wide), own = v == 0 ? apart * (1 - ease(c.lean)) : apart;
    at = mix(at, g_follow[v].at, own);
    pos = mix(pos, g_follow[v].at + g_follow[v].zoom, own);
    mark.split = c.wide < 1;
    mark.right = (v == 0) == c.main_right;
    mark.line = mix(0.5f, c.main_right ? 0.0f : 1.0f, wide);
    const float width = mark.right ? 1 - mark.line : mark.line;
    mark.from = mix(mark.right ? 0.5f : 0.0f, 0.5f - width / 2, apart);
    mark.gap = std::min(apart, 1 - wide);
    mark.apart = apart, mark.main = v == 0;
}

bool tracing() {
    static const bool on = std::getenv("NX_SPLIT_TRACE") != nullptr;
    return on;
}

std::string players_text() {
    std::string t;
    char b[80];
    for (int i = 0; i < 8; i++)
        if (const uint64_t actor = player_actor(i)) {
            const Vec p = position_of(actor);
            std::snprintf(b, sizeof b, " %d: %.1f %.1f %.1f state %d", i, double(p.x), double(p.y), double(p.z),
                          get_at<int32_t>(actor + 0x280));
            t += b;
        }
    return t;
}

// A view's values stay in the camera until it is updated next: much of the game asks the camera itself what is
// near enough to be there (main+11fded8 and others read its target).
struct Lent {
    uint64_t camera = 0;
    Vec pos, at, use_pos, use_at;
} g_lent;
bool same(Vec a, Vec b) { return a.x == b.x && a.y == b.y && a.z == b.z; }
void give_back(uint64_t camera) {
    if (!g_lent.camera || g_lent.camera != camera) return;
    if (same(ld<Vec>(camera + 0x290), g_lent.use_pos)) st(camera + 0x290, g_lent.pos);
    if (same(ld<Vec>(camera + 0x2a8), g_lent.use_at)) st(camera + 0x2a8, g_lent.at);
    g_lent.camera = 0;
}

// main+7a8414: CameraBase::apply(this = x0, bool). Twice a frame for the game's camera.
void apply_camera(CPU& c, uint64_t address, Fn original, int) {
    const uint64_t camera = c.x[0];
    static uint64_t game_camera_vtable = kModuleBase + 0x4820860 + 0x10;
    const uint64_t vtable = get_at<uint64_t>(camera);
    if (tracing()) {
        static int n = 0;
        if (n < 12 || n % 1200 == 0)
            log("split: apply camera %llx vtable main+%llx state %d frame %llu lr %s", (unsigned long long)camera,
                (unsigned long long)(vtable - kModuleBase), get_at<int32_t>(camera + 0x410),
                (unsigned long long)g_frame_no, describe(c.x[30]).c_str());
        n++;
    }
    if (vtable != game_camera_vtable && vtable != game_camera_vtable - 0x10) return call_past_detour(c, address, original);

    give_back(camera);  // the second of the frame's two calls
    const Vec pos = ld<Vec>(camera + 0x290), at = ld<Vec>(camera + 0x2a8);
    // A step that is not drawn makes the camera anew for the picture that was to come: the same view's
    const uint64_t frame = g_frame_no - (g_undrawn && g_frame_no ? 1 : 0);
    const bool first = g_camera_frame != frame;
    g_camera_frame = frame;
    const bool two = follow(camera, pos, at, first);
    const bool whole = two && g_change.wide == 1;
    SplitMark mark;
    Vec use_pos = pos, use_at = at;
    if (two) view_now(whole ? 0 : frame & 1, use_pos, use_at, mark);
    g_marks[frame % 8] = mark;
    static int states[9] = {};  // to log each change of a player's or the camera's state
    bool changed = states[8] != get_at<int32_t>(camera + 0x410);
    states[8] = get_at<int32_t>(camera + 0x410);
    for (int i = 0; tracing() && i < 8; i++)
        if (const uint64_t actor = player_actor(i)) {
            const int s = get_at<int32_t>(actor + 0x280);
            changed |= s != states[i], states[i] = s;
        }
    if (tracing() && first && (changed || g_frame_no % 60 == 0))
        log("split: frame %llu %s camera %d at %.1f %.1f %.1f pos %.1f %.1f %.1f, views at %.1f %.1f, %.1f %.1f, players %s",
            (unsigned long long)g_frame_no, whole ? "main's" : two ? "two views" : "one", states[8], double(at.x), double(at.y), double(at.z),
            double(pos.x), double(pos.y), double(pos.z), double(g_follow[0].at.x), double(g_follow[0].at.z),
            double(g_follow[1].at.x), double(g_follow[1].at.z), players_text().c_str());
    if (tracing() && first && two && (g_change.apart < 1 || g_change.wide > 0))
        log("split: change %.3f wide %.3f lean %.3f side %d frame %llu at %.1f %.1f, the game's %.1f %.1f, from %.3f line %.3f",
            double(g_change.apart), double(g_change.wide), double(g_change.lean), g_change.main_right, (unsigned long long)g_frame_no,
            double(use_at.x), double(use_at.z), double(at.x), double(at.z), double(mark.from), double(mark.line));
    if (two) {
        g_lent = {camera, pos, at, use_pos, use_at};
        st(camera + 0x290, g_lent.use_pos), st(camera + 0x2a8, g_lent.use_at);
    }
    call_past_detour(c, address, original);
}

// main+7c1a70 and main+7c7c30, the game's camera's two updates of a frame: it goes on from its own values.
void update_camera(CPU& c, uint64_t address, Fn original, int) {
    give_back(c.x[0]);
    call_past_detour(c, address, original);
}

// main+2256ad0, each frame: nobody is counted as out of the picture, except where there is one picture only.
void off_screen(CPU& c, uint64_t address, Fn original, int) {
    if (get_at<uint64_t>(kModuleBase + kPlayers) && !std::getenv("NX_SPLIT_PULL"))
        for (int i = 0; i < 8; i++)
            if (const uint64_t actor = player_actor(i)) {
                if (tracing() && ld<uint32_t>(actor + 0x1f34)) {
                    static int n = 0;
                    if (n++ < 20) log("split: player %d was off screen for %u frames", i, ld<uint32_t>(actor + 0x1f34));
                }
                st<uint32_t>(actor + 0x1f34, 0);
            }
    call_past_detour(c, address, original);
    // Nor do two views need the face at the edge of the picture that says where a follower is (0, 0: none, as the game does)
    if (const uint64_t players = global(kPlayers); players && g_apart)
        for (int i = 0; i < 8; i++) st<uint64_t>(players + 0xf04 + uint64_t(i) * 8, 0);
}

bool install() {
    const char* e = std::getenv("NX_SPLIT");
    if (e ? e[0] != '1' : !config_get_bool("video.split_screen", false)) return false;
    if (get_at<uint32_t>(kModuleBase + kApply) != 0xd10443ff || get_at<uint32_t>(kModuleBase + kOffScreen) != 0xd10703ff) {
        log("split: main is not 3.0.3's: no split screen");
        return false;
    }
    const bool ok = set_detour(kModuleBase + kApply, apply_camera, 0) &&
                    set_detour(kModuleBase + kUpdate, update_camera, 0) &&
                    set_detour(kModuleBase + kUpdateLate, update_camera, 0) && set_detour(kModuleBase + kOffScreen, off_screen, 0);
    for (uint64_t at : kMessageUpdates) set_detour(kModuleBase + at, message_update, 0);
    log("split: split screen %s", ok ? "on" : "could not hook the game");
    return ok;
}
bool on() {
    static const bool v = install();  // at the first present: the game's modules are there
    return v;
}

// ---- the picture (replay thread, under the GPU lock) -----------------------------------------------------------------
// The newest picture of both views, side by side, and the black for the line between them
struct Both {
    GpuImage image, black;
    bool kept = false, blackened = false;
};
Both g_shown;  // as shown, in the window's format
Both g_scene;  // one view before the game draws its UI, in the scene's format

// The scene is kept in linear light, the window's picture encoded in an RGBA8 one: ours is its sRGB variant, the same for copies,
// and `convert` encodes what it writes. (With HDR both are linear RGBA16F.)
VkFormat kept_format(const GpuImage& src) {
    return src.format == VK_FORMAT_R8G8B8A8_UNORM ? VK_FORMAT_R8G8B8A8_SRGB : src.format;
}

bool make_image(GpuImage& image, const GpuImage& src, uint32_t width) {
    VkDevice d = vk_device();
    if (image.image) {
        if (async_gpu()) frame_wait_all();
        p_vkDeviceWaitIdle(d);
        p_vkDestroyImage(d, image.image, nullptr);
        p_vkFreeMemory(d, image.memory, nullptr);
        image = {};
    }
    VkImageCreateInfo ci{VK_STRUCTURE_TYPE_IMAGE_CREATE_INFO};
    ci.imageType = VK_IMAGE_TYPE_2D, ci.format = kept_format(src), ci.extent = {width, src.height, 1};
    ci.mipLevels = 1, ci.arrayLayers = 1, ci.samples = VK_SAMPLE_COUNT_1_BIT, ci.tiling = VK_IMAGE_TILING_OPTIMAL;
    ci.usage = VK_IMAGE_USAGE_TRANSFER_SRC_BIT | VK_IMAGE_USAGE_TRANSFER_DST_BIT;
    if (p_vkCreateImage(d, &ci, nullptr, &image.image) != VK_SUCCESS) return false;
    VkMemoryRequirements req{};
    p_vkGetImageMemoryRequirements(d, image.image, &req);
    VkMemoryAllocateInfo ai{VK_STRUCTURE_TYPE_MEMORY_ALLOCATE_INFO};
    ai.allocationSize = req.size, ai.memoryTypeIndex = memory_type(req.memoryTypeBits, VK_MEMORY_PROPERTY_DEVICE_LOCAL_BIT);
    if (p_vkAllocateMemory(d, &ai, nullptr, &image.memory) != VK_SUCCESS) {
        p_vkDestroyImage(d, image.image, nullptr);
        image = {};
        return false;
    }
    p_vkBindImageMemory(d, image.image, image.memory, 0);
    image.format = kept_format(src), image.width = width, image.height = src.height;
    return true;
}

void copy(VkCommandBuffer cb, GpuImage& from, GpuImage& to, int32_t from_x, int32_t to_x, uint32_t w, int32_t y = 0,
          int32_t h = 0) {  // h = 0: all of it
    transition(cb, from, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);
    transition(cb, to, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
    VkImageCopy r{};
    r.srcSubresource = r.dstSubresource = {VK_IMAGE_ASPECT_COLOR_BIT, 0, 0, 1};
    r.srcOffset = {from_x, y, 0}, r.dstOffset = {to_x, y, 0}, r.extent = {w, h ? uint32_t(h) : from.height, 1};
    p_vkCmdCopyImage(cb, from.image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL, to.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL,
                     1, &r);
}

// The game's signs in the corners of the whole width, as parts of the picture. A view is only as wide as its half, so each has
// its own set in its own corners; between them it has what the game shows in the middle.
struct Corner {
    float left, right, top, bottom;
    bool at_right;  // of the picture
    bool phone;     // only the main player has one
};
constexpr Corner kCorners[] = {{0, 0.1f, 0, 0.18f, false, true},      // the phone sign
                               {0.93f, 1, 0, 0.1f, true, false},      // while it saves
                               {0, 0.245f, 0.78f, 1, false, false},   // the clock
                               {0.76f, 1, 0.66f, 1, true, false}};    // the map
int32_t part(float of, uint32_t size) { return int32_t(std::lround(of * float(size))); }

SplitMark g_replayed;  // of the submit being replayed
bool g_under = false;  // split_before_ui was there for the frame

// Made for pictures like `src`, the black filled in. False: no memory, the next frame tries again
bool ready(VkCommandBuffer cb, Both& b, const GpuImage& src) {
    if (b.image.width != src.width || b.image.height != src.height || b.image.format != kept_format(src)) {
        b.kept = b.blackened = false;
        if (!make_image(b.image, src, src.width) || !make_image(b.black, src, 2 * std::max(1u, src.width / 960))) {
            b.image.width = 0;
            return false;
        }
    }
    if (!b.blackened) {
        transition(cb, b.black, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL);
        VkClearColorValue black{{0, 0, 0, 1}};
        VkImageSubresourceRange all{VK_IMAGE_ASPECT_COLOR_BIT, 0, 1, 0, 1};
        p_vkCmdClearColorImage(cb, b.black.image, VK_IMAGE_LAYOUT_TRANSFER_DST_OPTIMAL, &black, 1, &all);
        b.blackened = true;
    }
    return true;
}

struct Span {
    int32_t from, to;  // where the view's half begins, in the frame and in the picture of both
    int32_t w;
};
Span span_of(const SplitMark& m, int32_t width) {
    const int32_t line = std::clamp(part(m.line, uint32_t(width)), 0, width);
    return {std::clamp(part(m.from, uint32_t(width)), 0, width), m.right ? line : 0, m.right ? width - line : line};
}

// f(x, y, w, h, half): for each corner the view has, where the game draws it and where that is in the view's half. The corners
// of one picture stay as it parts; the others come from under the line, and a phone sign that is not the view's goes there.
template <class F> void each_corner(const SplitMark& m, uint32_t width, uint32_t height, F f) {
    const Span view = span_of(m, int32_t(width));
    for (const Corner& c : kCorners) {
        const bool own = !c.phone || m.main, was = c.at_right == m.right;
        if (!own && !was) continue;
        const float hidden = !own ? m.apart : was ? 0 : 1 - m.apart;
        if (hidden >= 1) continue;
        const int32_t left = part(c.left, width), w = part(c.right, width) - left, y = part(c.top, height);
        const int32_t aside = int32_t(std::lround(hidden * float(c.at_right ? int32_t(width) - left : left + w)));
        const int32_t half = c.at_right ? view.w - (int32_t(width) - left) + aside : left - aside;
        const int32_t skip = std::max(0, -half), end = std::min(w, view.w - half);
        if (end > skip) f(left + skip, y, end - skip, part(c.bottom, height) - y, half + skip);
    }
}

// The view's half of `src` into the picture of both, and the line between them
void put_view(VkCommandBuffer cb, Both& both, GpuImage& src, const SplitMark& m) {
    const int32_t width = int32_t(src.width);
    const auto put = [&](GpuImage& from, int32_t from_x, int32_t to_x, int32_t w, int32_t y, int32_t h) {
        w = std::min({w, width - to_x, int32_t(from.width) - from_x});
        if (w <= 0) return;
        transition(cb, both.image, VK_IMAGE_LAYOUT_TRANSFER_SRC_OPTIMAL);  // a barrier: copies here may overlap
        copy(cb, from, both.image, from_x, to_x, uint32_t(w), y, h);
    };
    // One picture until now: it is still there where the other view's first one is to come
    if (!both.kept) put(src, 0, 0, width, 0, 0);
    both.kept = true;
    const Span view = span_of(m, width);
    put(src, view.from, view.to, view.w, 0, 0);
    if (g_under)
        each_corner(m, src.width, src.height, [&](int32_t x, int32_t y, int32_t w, int32_t h, int32_t half) {
            put(src, x, view.to + half, w, y, h);
        });
    if (const int32_t gap = int32_t(std::lround(m.gap * float(std::max(1u, src.width / 960)))); gap > 0) {
        const int32_t line = m.right ? view.to : view.w, left = std::max(0, line - gap);
        put(both.black, 0, left, line + gap - left, 0, 0);
    }
}

// The mark of the frame that is drawn now and shown at the next present
SplitMark mark_shown() {
    return g_frame_no >= uint64_t(lag()) ? g_marks[(g_frame_no - uint64_t(lag())) % 8] : SplitMark{};
}

}  // namespace

void split_undrawn(bool on) { g_undrawn = on; }

SplitMark split_present() {
    if (!on()) return {};
    const SplitMark m = mark_shown();
    g_marks[++g_frame_no % 8] = {};  // one picture, unless its camera says otherwise
    return m;
}

bool split_marked(const SplitMark& m) {
    if (!m.split) g_shown.kept = g_under = false;
    return m.split;
}

void split_compose(VkCommandBuffer cb, GpuImage& src, const SplitMark& m) {
    if (src.layout == VK_IMAGE_LAYOUT_UNDEFINED || !ready(cb, g_shown, src)) return;
    put_view(cb, g_shown, src, m);
    copy(cb, g_shown.image, src, 0, 0, src.width);
    g_under = false;
}

SplitMark split_submit() { return on() ? mark_shown() : SplitMark{}; }
void split_allow(const SplitMark& m) { g_replayed = m; }

// The two tonemap shaders of the game (as temporal_is_tonemap): the scene is done, its UI is drawn over it.
bool split_scene_done(const std::string& fs) {
    return g_replayed.split && (fs == "64ae17e74cc3b846" || fs == "3e1bdb382f32d6fe");
}

void split_before_ui(VkCommandBuffer cb, GpuImage& screen) {
    const VkImageLayout was = screen.layout;
    if (!ready(cb, g_scene, screen)) return;
    copy(cb, screen, g_scene.image, 0, 0, screen.width);
    const int32_t from = span_of(g_replayed, int32_t(screen.width)).from;
    each_corner(g_replayed, screen.width, screen.height, [&](int32_t x, int32_t y, int32_t w, int32_t h, int32_t half) {
        w = std::min(w, int32_t(screen.width) - from - half);
        if (w > 0 && from + half != x) copy(cb, g_scene.image, screen, from + half, x, uint32_t(w), y, h);
    });
    transition(cb, screen, was == VK_IMAGE_LAYOUT_UNDEFINED ? VK_IMAGE_LAYOUT_GENERAL : was);
    g_under = true;
}

}  // namespace nx::nvn
