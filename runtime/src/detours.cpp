// The mods' hooks on the game's functions (mods.h). A mod may be loaded while the game runs: a new map takes the place of
// one that threads may read, which is kept. The runtime has some of its own (nvn_split.cpp): several on one function run one
// inside the other, the mods' first, so that they see what the game passes and the runtime sees what they made of it.
#include <algorithm>
#include <atomic>
#include <cstdint>
#include <unordered_map>
#include <vector>

#include <nx/runtime.h>

#include "mods.h"
#include "platform.h"

namespace nx {

namespace {
struct Hook {
    DetourFn fn;
    int slot;
};
struct Detour {
    Fn original;
    std::vector<Hook> hooks;  // the outermost first
};
using Detours = std::unordered_map<uint64_t, Detour>;
std::atomic<const Detours*> g_detours{new Detours};
thread_local uint64_t t_past_detour = 0;  // the function call_past_detour is calling
thread_local size_t t_depth = 0;          // the hook that runs, of those of its function

void run_hook(CPU& c, uint64_t address, const Detour& d, size_t depth) {
    struct Depth {  // an exception of the game's may pass
        size_t before = t_depth;
        ~Depth() { t_depth = before; }
    } keep;
    t_depth = depth;
    d.hooks[depth].fn(c, address, d.original, d.hooks[depth].slot);
}
}  // namespace

bool set_detour(uint64_t address, DetourFn fn, int slot, bool outer) {
    const LoadedModule* lm = module_at(address);
    if (!lm) return false;

    const ModuleInfo* mi = lm->info;
    const uint64_t off = address - lm->base;
    const FuncEntry* end = mi->funcs + mi->func_count;
    const FuncEntry* f = std::lower_bound(mi->funcs, end, off, [](const FuncEntry& e, uint64_t o) { return e.offset < o; });
    if (f == end || f->offset != off) return false;

    auto* all = new Detours(*g_detours.load());
    Detour& d = (*all)[address];
    d.original = f->fn;
    const auto same = std::find_if(d.hooks.begin(), d.hooks.end(), [&](const Hook& h) { return h.fn == fn; });
    if (same != d.hooks.end())
        same->slot = slot;
    else
        d.hooks.insert(outer ? d.hooks.begin() : d.hooks.end(), {fn, slot});
    g_detours.store(all, std::memory_order_release);
    mi->hooked[f - mi->funcs] = 1;
    return true;
}

void call_past_detour(CPU& c, uint64_t address, Fn fn) {
    const Detours& all = *g_detours.load(std::memory_order_acquire);
    const auto d = all.find(address);
    if (d != all.end() && t_depth + 1 < d->second.hooks.size()) return run_hook(c, address, d->second, t_depth + 1);
    t_past_detour = address;
    fn(c);
}

}  // namespace nx

// Called by the generated code at the start of a function with its hooked flag on: true when the detour ran instead.
NX_GAME_API bool nx_detour(nx::CPU& c, uint64_t pc) {
    if (nx::t_past_detour == pc) {
        nx::t_past_detour = 0;
        return false;
    }
    const nx::Detours& all = *nx::g_detours.load(std::memory_order_acquire);
    const auto d = all.find(pc);
    if (d == all.end()) return false;  // its flag was seen before it was
    nx::run_hook(c, pc, d->second, 0);
    return true;
}
