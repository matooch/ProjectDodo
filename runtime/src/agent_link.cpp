// The agent link (agent_link.h). A Unix socket, <data root>/agent.sock, that only this computer's same user can open. A
// request is a line of JSON, {"do": "give", "args": {...}, "anytime": false}, its answer another:
// {"ok": true, "result": ...} or {"ok": false, "error": "..."}; an error that starts with "busy:" may pass if asked again.
// What the game itself is asked runs on its main thread between two frames (mods_eval), one request a frame: the verbs of
// modkit/games/acnh/agent.luau, and with agent.scripts on any script. The rest is answered here.
#include "agent_link.h"

#include <atomic>
#include <chrono>
#include <condition_variable>
#include <cstdio>
#include <deque>
#include <filesystem>
#include <memory>
#include <mutex>
#include <set>
#include <string>
#include <thread>

#include <nx/runtime.h>

#include "config.h"
#include "json.h"
#include "mods.h"
#include "platform.h"
#include "save_storage.h"
#include "saves.h"

#if !defined(_WIN32)
#include <poll.h>
#include <sys/socket.h>
#include <sys/stat.h>
#include <sys/un.h>
#include <unistd.h>
#endif

namespace nx {

#if defined(_WIN32)

void agent_link_start() {
    if (config_get_bool("agent.link", false)) log("agent: the link is not there on Windows yet");
}

#else

namespace {

namespace fs = std::filesystem;
using namespace std::chrono_literals;

constexpr size_t kMostRequest = 1 << 20;
constexpr int kMostClients = 8;
constexpr auto kPatience = 10s;  // for the game to reach a frame

bool link_on() { return config_get_bool("agent.link", false); }

std::string json_text(const std::string& text) {
    std::string out = "\"";
    for (const char c : text) {
        char code[8];
        if (c == '"' || c == '\\') out += '\\', out += c;
        else if (c == '\n') out += "\\n";
        else if (uint8_t(c) < 0x20) std::snprintf(code, sizeof code, "\\u%04x", c), out += code;
        else out += c;
    }
    return out + '"';
}

std::string failed(const std::string& why) { return "{\"ok\":false,\"error\":" + json_text(why) + "}"; }
std::string good(const std::string& json) { return "{\"ok\":true,\"result\":" + json + "}"; }

std::string text_of(const json::Json* object, const char* key) {
    const json::Json* v = object ? object->get(key) : nullptr;
    return v && (v->kind == json::Json::String || v->kind == json::Json::Number || v->kind == json::Json::Bool) ? v->str : "";
}

// ---- on the game's main thread ----------------------------------------------------------------------------------------

struct Work {
    std::string check, source, input;  // check: run first, its error is the answer; no source: unload what scripts left
    std::string answer;
    bool started = false, done = false;
};

struct Shared {
    std::mutex lock;
    std::condition_variable done;
    std::deque<std::shared_ptr<Work>> work;
    std::mutex change;  // one that changes the game at a time
    std::string backup;  // of this session, before the first change
};
Shared& shared() {
    static auto* s = new Shared;  // the threads outlive main's statics
    return *s;
}
std::atomic<int> g_waiting{0};

void agent_frame(CPU&) {
    if (!g_waiting) return;
    Shared& s = shared();
    std::shared_ptr<Work> work;
    {
        std::lock_guard lock(s.lock);
        if (s.work.empty()) return;
        work = s.work.front();
        s.work.pop_front();
        g_waiting--;
        work->started = true;
    }
    std::string answer;
    if (work->source.empty()) {
        mods_eval(nullptr, nullptr);
        answer = good("true");
    } else {
        if (!work->check.empty()) answer = mods_eval(work->check.c_str(), nullptr);
        if (work->check.empty() || answer.starts_with("{\"ok\":true")) answer = mods_eval(work->source.c_str(), work->input.c_str());
    }
    std::lock_guard lock(s.lock);
    work->answer = std::move(answer);
    work->done = true;
    s.done.notify_all();
}

std::string in_game(std::string check, std::string source, std::string input) {
    auto work = std::make_shared<Work>();
    work->check = std::move(check), work->source = std::move(source), work->input = std::move(input);
    Shared& s = shared();
    std::unique_lock lock(s.lock);
    s.work.push_back(work);
    g_waiting++;
    if (!s.done.wait_for(lock, kPatience, [&] { return work->started; })) {
        if (std::erase(s.work, work)) g_waiting--;  // it must not run once nobody waits for it
        return failed("busy: the game shows no new frames now");
    }
    if (!s.done.wait_for(lock, kPatience, [&] { return work->done; })) return failed("the game did not come back from it");
    return work->answer;
}

// ---- on the link's threads --------------------------------------------------------------------------------------------

// A copy of the island as it was last saved, before the first change of this run of the game. False: `why`
bool back_up(std::string* why) {
    Shared& s = shared();
    if (!s.backup.empty() || !saves::has_save()) return true;
    for (int k = 0; k < 3; k++) {  // the game may be saving
        if (k) std::this_thread::sleep_for(1s);
        s.backup = saves::backup_now(why);
        if (!s.backup.empty()) {
            log("agent: the island is backed up as %s", s.backup.c_str());
            return true;
        }
    }
    return false;
}

// The next frame, as a PPM in frames/ (nvn_debug.cpp): its path, for who asked to take away
std::string picture() {
    const fs::path root = fs::u8path(plat::data_root()), frames = root / "frames";
    std::error_code ec;
    std::set<fs::path> before;
    for (const auto& file : fs::directory_iterator(frames, ec)) before.insert(file.path());
    if (!save_storage::write_whole(root / "dump_frames", "1 1")) return failed("the data folder cannot be written");
    for (int k = 0; k < 100; k++) {
        std::this_thread::sleep_for(50ms);
        for (const auto& file : fs::directory_iterator(frames, ec)) {
            if (file.path().extension() != ".ppm" || before.contains(file.path())) continue;
            unsigned width = 0, height = 0;
            for (int tries = 0; tries < 40; tries++) {  // until all of it is there
                if (FILE* f = plat::fopen_utf8(file.path().string(), "rb")) {
                    const int got = std::fscanf(f, "P6 %u %u 255", &width, &height);
                    std::fclose(f);
                    if (got == 2 && fs::file_size(file.path(), ec) >= uintmax_t(width) * height * 3) return good(json_text(file.path().string()));
                }
                std::this_thread::sleep_for(50ms);
            }
        }
    }
    fs::remove(root / "dump_frames", ec);
    return failed("busy: the game shows no new frames now");
}

// NX_INPUT's syntax (hle_hid.cpp): "<frame>:<what>,...", frames from now on
std::string press(const std::string& input) {
    if (input.empty() || input.size() > 20000 || input.find_first_not_of("abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789:,") != input.npos)
        return failed("input is \"<frame>:<button>,...\"");
    if (!save_storage::write_whole(fs::u8path(plat::data_root()) / "input_live", input)) return failed("the data folder cannot be written");
    return good("true");
}

std::string number(double v) {
    char text[32];
    std::snprintf(text, sizeof text, "%.10g", v);
    return text;
}

std::string settings() {
    std::string out = "[";
    for (size_t k = 0; k < mods_setting_count(); k++) {
        const mk_setting s = mods_setting(k);
        if (s.kind == MK_HEADING) continue;
        out += (out.size() > 1 ? ",{" : "{") + ("\"id\":" + json_text(std::string(s.mod) + "." + s.id)) + ",\"name\":" + json_text(s.name) + ",\"info\":" + json_text(s.info) + ",\"value\":";
        if (s.kind == MK_TOGGLE) out += s.value ? "true" : "false";
        else if (s.kind == MK_CHOICE) out += json_text(s.options[size_t(s.value)]);
        else out += number(s.value) + ",\"min\":" + number(s.min) + ",\"max\":" + number(s.max) + ",\"step\":" + number(s.step);
        if (s.kind == MK_CHOICE) {
            out += ",\"options\":[";
            for (size_t o = 0; o < s.option_count; o++) out += (o ? "," : "") + json_text(s.options[o]);
            out += "]";
        }
        out += "}";
    }
    return good(out + "]");
}

std::string set_setting(const std::string& id, const std::string& value) {
    for (size_t k = 0; k < mods_setting_count(); k++) {
        const mk_setting s = mods_setting(k);
        if (s.kind == MK_HEADING || id != std::string(s.mod) + "." + s.id) continue;
        double wanted = 0;
        if (s.kind == MK_TOGGLE) {
            if (value != "true" && value != "false") return failed(id + " is true or false");
            wanted = value == "true";
        } else if (s.kind == MK_CHOICE) {
            size_t o = 0;
            while (o < s.option_count && value != s.options[o]) o++;
            if (o == s.option_count) return failed(id + " has no option " + value);
            wanted = double(o);
        } else {
            char* end = nullptr;
            wanted = std::strtod(value.c_str(), &end);
            if (value.empty() || *end || !(wanted >= s.min && wanted <= s.max)) return failed(id + " is " + number(s.min) + " to " + number(s.max));
        }
        mods_set_setting(k, wanted);
        config_save();
        return good("true");
    }
    return failed("no setting " + id);
}

const std::set<std::string> kReads = {"status", "find", "pockets", "say"};

std::string answer(const std::string& line) {
    json::Json request;
    json::Parser parser{line};
    if (!parser.value(request) || request.kind != json::Json::Object) return failed("a request is a line of JSON: " + parser.error);
    const std::string verb = text_of(&request, "do");
    const json::Json* args = request.get("args");
    const bool scripts = config_get_bool("agent.scripts", false);

    if (verb == "screenshot") return picture();
    if (verb == "settings") return settings();
    if (verb == "reset") return in_game("", "", "");
    if (kReads.contains(verb)) {
        std::string text = in_game("", "return require('@acnh/agent').ask(...)", line);
        const std::string start = "{\"ok\":true,\"result\":{";
        if (verb == "status" && text.starts_with(start)) text.insert(start.size(), scripts ? "\"scripts\":true," : "\"scripts\":false,");
        return text;
    }

    const std::string code = verb == "run" ? text_of(args, "code") : "";
    if (verb == "run" && !scripts) return failed("scripts are off: F1 > Mods > \"Let them run scripts too\"");
    if (verb == "run" && code.empty()) return failed("run needs args.code");

    std::lock_guard one(shared().change);
    // Asked before the backup, and in the frame it runs in again
    const bool native = verb == "backup" || verb == "press" || verb == "set";
    const char* check = text_of(&request, "anytime") == "true" && verb == "run" ? "require('@acnh/agent').check(true)" : "require('@acnh/agent').check(false)";
    if (!native)
        if (std::string refused = in_game("", check, "{}"); !refused.starts_with("{\"ok\":true")) return refused;
    std::string why;
    if (!back_up(&why)) return failed("busy: the island could not be backed up first: " + why);
    log("agent: %s", line.substr(0, 300).c_str());
    std::string text;
    if (verb == "backup") {  // one more than the first change's
        const std::string made = saves::backup_now(&why);
        return made.empty() ? failed("busy: " + why) : good(json_text(made));
    }
    if (verb == "press") text = press(text_of(args, "input"));
    else if (verb == "set") text = set_setting(text_of(args, "id"), text_of(args, "value"));
    else if (verb == "run") text = in_game(check, code, line);
    else text = in_game(check, "return require('@acnh/agent').ask(...)", line);
    if (!shared().backup.empty()) text.pop_back(), text += ",\"backup\":" + json_text(shared().backup) + "}";
    return text;
}

bool same_user(int client) {
#if defined(__linux__)
    ucred peer{};
    socklen_t size = sizeof peer;
    return getsockopt(client, SOL_SOCKET, SO_PEERCRED, &peer, &size) == 0 && peer.uid == geteuid();
#else
    uid_t user;
    gid_t group;
    return getpeereid(client, &user, &group) == 0 && user == geteuid();
#endif
}

std::atomic<int> g_clients{0};

void serve(int client) {
    std::string held;
    char part[4096];
    for (ssize_t n; held.size() < kMostRequest && (n = recv(client, part, sizeof part, 0)) > 0;) {
        held.append(part, size_t(n));
        for (size_t end; (end = held.find('\n')) != held.npos;) {
            const std::string line = held.substr(0, end);
            held.erase(0, end + 1);
            std::string reply = (link_on() ? answer(line) : failed("the agent link was turned off")) + "\n";
            for (size_t at = 0; at < reply.size();) {
#if defined(MSG_NOSIGNAL)
                const ssize_t sent = send(client, reply.data() + at, reply.size() - at, MSG_NOSIGNAL);
#else
                const ssize_t sent = send(client, reply.data() + at, reply.size() - at, 0);
#endif
                if (sent <= 0) break;
                at += size_t(sent);
            }
        }
    }
    close(client);
    g_clients--;
}

// The socket, or -1; an old one that nobody listens on any more is replaced
int open_socket(const std::string& path) {
    sockaddr_un name{};
    name.sun_family = AF_UNIX;
    if (path.size() >= sizeof name.sun_path) return errno = ENAMETOOLONG, -1;
    path.copy(name.sun_path, path.size());
    const auto* address = reinterpret_cast<const sockaddr*>(&name);

    const int probe = socket(AF_UNIX, SOCK_STREAM, 0);
    const bool taken = probe >= 0 && connect(probe, address, sizeof name) == 0;
    if (probe >= 0) close(probe);
    if (taken) return errno = EADDRINUSE, -1;
    struct stat old{};
    if (lstat(path.c_str(), &old) == 0) {
        if (!S_ISSOCK(old.st_mode)) return errno = EEXIST, -1;
        unlink(path.c_str());
    }

    const int s = socket(AF_UNIX, SOCK_STREAM, 0);
    // Nobody can connect before listen, so not before it is the user's alone
    if (s >= 0 && bind(s, address, sizeof name) == 0 && chmod(path.c_str(), 0600) == 0 && listen(s, 4) == 0) return s;
    const int why = errno;
    if (s >= 0) close(s);
    return errno = why, -1;
}

void listen_while_on() {
    const std::string path = plat::data_root() + "/agent.sock";
    int s = -1;
    bool told = false;
    for (;;) {
        if (link_on() != (s >= 0)) {
            if (s >= 0) {
                close(s), unlink(path.c_str()), s = -1;
                log("agent: the link is closed");
            } else if ((s = open_socket(path)) >= 0) {
                log("agent: listening on %s", path.c_str());
                told = false;
            } else if (!std::exchange(told, true)) {
                log("agent: no link on %s: %s", path.c_str(), std::strerror(errno));
            }
        }
        pollfd wait{s, POLLIN, 0};
        if (s < 0) {
            std::this_thread::sleep_for(500ms);
        } else if (poll(&wait, 1, 500) > 0) {
            const int client = accept(s, nullptr, nullptr);
            if (client < 0) continue;
#if defined(SO_NOSIGPIPE)
            const int on = 1;
            setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, sizeof on);
#endif
            if (!same_user(client) || g_clients >= kMostClients) {
                close(client);
                continue;
            }
            g_clients++;
            std::thread(serve, client).detach();
        }
    }
}

}  // namespace

void agent_link_start() {
    add_frame_callback(agent_frame);
    std::thread(listen_while_on).detach();
}

#endif

}  // namespace nx
