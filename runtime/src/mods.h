// Luau mods (modkit/): the host modkit runs in here.
#pragma once

#include <cstdint>
#include <string>

#include <modkit.h>

#include <nx/cpu.h>

namespace nx {

// Before nnMain, on the game's main thread: the mods of game.mods that have a main.luau
void mods_load(const char* version, uint64_t base, const mk_lib* libs, size_t lib_count);
// The game reads its pads: once per frame, on that thread (hle_hid.cpp)
void mods_frame();
// `fn` runs in mods_frame, once per frame on the game thread, whether there are mods or not
using FrameFn = void (*)(CPU&);
void add_frame_callback(FrameFn fn);
// The game committed its save (hle_fs.cpp): the mods' game.data goes with it
void mods_save();
// The presenter, inside an ImGui frame
bool mods_have_ui();
// On the game's main thread, in mods_frame: mk_eval as the mod "agent" (agent_link.cpp). A null source unloads it
std::string mods_eval(const char* source, const char* input);
void mods_draw_ui(const mk_ui& ui);
size_t mods_times(mk_time* times, size_t room);
bool mods_loaded();  // whether there are any
size_t mods_setting_count();
mk_setting mods_setting(size_t index);
void mods_set_setting(size_t index, double value);

// detours.cpp: `fn` runs instead of the game's function at `address`, `original`; false when there is none there. Set again,
// `fn` has the new slot. Another `fn` there runs inside of it, from call_past_detour, or, with `outer`, around it
using DetourFn = void (*)(CPU&, uint64_t address, Fn original, int slot);
bool set_detour(uint64_t address, DetourFn fn, int slot, bool outer = false);
// The next detour there, or the function itself, from a detour
void call_past_detour(CPU& c, uint64_t address, Fn fn);

}  // namespace nx
