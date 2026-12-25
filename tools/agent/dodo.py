#!/usr/bin/env python3
"""dodo: asks the running game things and changes it, over the agent link (docs/agent_link.md). Python alone, no packages.

  dodo.py status                          what is going on
  dodo.py find <text>                     items by a part of their name
  dodo.py give <item> [count]             into the pockets (--store: the home's storage)
  dodo.py bells|savings|miles|tickets <count>    adds, or takes when negative
  dodo.py pockets                         what is in them
  dodo.py say <text>                      a line on the screen
  dodo.py settings [text]                 the mods' settings
  dodo.py set <setting> <value>
  dodo.py press "<script>"                buttons: "press ZL; wait 90; walk up 30" (tools/play/gen.py)
  dodo.py screenshot [file.png]
  dodo.py backup                          of the island as it was last saved
  dodo.py run <file.luau | -> [--anytime] a script, when scripts are allowed; reset: ends what scripts left running
  dodo.py reset
  dodo.py mcp                             the same as tools for an AI agent, an MCP server on stdin and stdout

  --game <folder>   the game's data folder; else $DODO_GAME, else private/island_plus.conf's OUT
  --player <name or number>   another resident than who plays, for give, pockets, bells...
  --wait <seconds>  how long to ask again while the game is busy (15)
"""
import argparse
import base64
import json
import os
import re
import socket
import struct
import sys
import time
import zlib

REPO = os.path.dirname(os.path.dirname(os.path.dirname(os.path.realpath(__file__))))
MOST_WIDE = 1280  # a picture's width


class Failed(Exception):
    pass


def game_folder(given=None):
    if given or os.environ.get("DODO_GAME"):
        return given or os.environ["DODO_GAME"]
    try:
        with open(os.path.join(REPO, "private", "island_plus.conf"), encoding="utf-8") as f:
            found = re.search(r"^\s*OUT=(.*)$", f.read(), re.M)
        if found:
            return os.path.expandvars(found[1].strip().strip("\"'"))
    except OSError:
        pass
    raise Failed("say where the game is: --game <folder> or DODO_GAME")


class Game:
    def __init__(self, folder=None, wait=15):
        self.folder, self.wait = folder, wait

    def once(self, request):
        path = os.path.join(game_folder(self.folder), "agent.sock")
        with socket.socket(socket.AF_UNIX, socket.SOCK_STREAM) as s:
            s.settimeout(60)
            try:
                s.connect(path)
            except OSError as e:
                raise Failed(f"no game is listening ({path}): start it, and turn on F1 > Mods > "
                             '"Let programs on this computer change the game"') from e
            try:
                s.sendall(json.dumps(request, ensure_ascii=False).encode() + b"\n")
                held = b""
                while not held.endswith(b"\n"):
                    part = s.recv(65536)
                    if not part:
                        raise Failed("the game closed the link before it answered: whether it was done is not known")
                    held += part
            except OSError as e:
                raise Failed(f"the game did not answer: whether it was done is not known ({e})") from e
        return json.loads(held)

    def ask(self, do, anytime=False, **args):
        """The whole answer. A "busy:" one did nothing, so it is asked again."""
        request = {"do": do, "args": {k: v for k, v in args.items() if v is not None}, "anytime": anytime}
        until = time.monotonic() + self.wait
        while True:
            answer = self.once(request)
            if answer["ok"]:
                return answer
            if not answer["error"].startswith("busy:") or time.monotonic() >= until:
                error = answer["error"] if do == "run" else answer["error"].split("\n    ")[0]  # where in the verb is nobody's
                raise Failed(error + ("\n" + answer["printed"] if answer.get("printed") else ""))
            time.sleep(0.5)

    def press(self, script):
        sys.path.insert(0, os.path.join(REPO, "tools", "play"))
        import gen
        played = gen.Gen()
        try:
            if "include" in script.split():
                raise ValueError("no include here")
            played.run_text(script, "")
        except (SystemExit, ValueError, IndexError, KeyError) as e:
            raise Failed(f"press: {e}") from e
        return self.ask("press", input=",".join(f"{frame}:{what}" for frame, what in played.items)), played.t

    def picture(self):
        path = self.ask("screenshot")["result"]
        with open(path, "rb") as f:
            data = f.read()
        os.unlink(path)
        return png(data)


def png(ppm):
    head = re.match(rb"P6\s(\d+) (\d+)\s255\s", ppm)
    width, height = int(head[1]), int(head[2])
    step = max(1, -(-width // MOST_WIDE))
    rows = []
    for y in range(0, height - step + 1, step):
        at = head.end() + y * width * 3
        row = ppm[at:at + width * 3]
        if step > 1:
            small = bytearray(width // step * 3)
            for c in range(3):
                small[c::3] = row[c::3 * step][:width // step]
            row = bytes(small)
        rows.append(b"\0" + row)

    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))
    return (b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width // step, len(rows), 8, 2, 0, 0, 0))
            + chunk(b"IDAT", zlib.compress(b"".join(rows), 6)) + chunk(b"IEND", b""))


# ---- MCP: JSON-RPC, a message a line ---------------------------------------------------------------------------------

def _tool(name, about, props=None, required=(), reads=False):
    return {"name": name, "description": about,
            "inputSchema": {"type": "object", "properties": props or {}, "required": list(required), "additionalProperties": False},
            "annotations": {"readOnlyHint": reads, "destructiveHint": not reads, "openWorldHint": False}}


_TEXT, _WHOLE = {"type": "string"}, {"type": "integer"}
_WHO = {"player": {"type": "string", "description": "Another resident than who plays: a name, or number from 0"}}
_ITEM = {"item": {"type": "string", "description": "The item's whole name, label or id, as find_items gives them"},
         "count": {"type": "integer", "minimum": 1, "maximum": 2000}, **_WHO}
TOOLS = [
    _tool("game_status", "The running Animal Crossing game: who plays, money, the island's date and villagers, and whether it is busy.", reads=True),
    _tool("screenshot", "What the game shows now.", reads=True),
    _tool("find_items", "Items by a part of their name.", {"text": _TEXT, "limit": _WHOLE}, ["text"], True),
    _tool("pockets", "What a resident carries.", _WHO, reads=True),
    _tool("give_item", "Puts items in the pockets. The answer's put is how many there was room for.", _ITEM, ["item"]),
    _tool("store_item", "Puts items in the home's storage.", _ITEM, ["item"]),
    _tool("add_money", "Adds Bells in the pocket, savings, Nook Miles or the hotel's tickets; a negative count takes.",
          {"what": {"type": "string", "enum": ["bells", "savings", "miles", "tickets"]}, "count": _WHOLE, **_WHO}, ["what", "count"]),
    _tool("say", "Shows the player a line at the top of the screen.", {"text": _TEXT}, ["text"]),
    _tool("mod_settings", "The mods' settings and their values, those with this text in them.", {"text": _TEXT}, reads=True),
    _tool("set_mod_setting", "Changes a mod's setting, by its id of mod_settings.", {"id": _TEXT, "value": _TEXT}, ["id", "value"]),
    _tool("press_buttons", "Presses buttons for the player, who may be playing: ask them first. Lines or ;-separated: press <button> [times] [gap], "
          "hold <button> <frames>, walk <up|down|left|right> <frames>, wait <frames>. Buttons: A B X Y L R ZL ZR Plus Minus Up Down Left Right.",
          {"script": _TEXT}, ["script"]),
    _tool("backup_island", "Backs up the island as it was last saved. The first change of a session does so by itself."),
    _tool("run_luau", "Runs a Luau script in the game, with the mod API of modkit/README.md (require(\"@acnh\")); returns what it returns and prints. "
          "Only when the player allowed scripts. A wrong one can crash the game or damage the island. anytime: also while the player is busy.",
          {"code": _TEXT, "anytime": {"type": "boolean"}}, ["code"]),
    _tool("reset_scripts", "Ends the hooks and onFrame functions that scripts left running."),
]


def settings_with(game, text):
    text = (text or "").lower()
    return [s for s in game.ask("settings")["result"] if text in f"{s['id']} {s['name']} {s['info']}".lower()]


def call_tool(game, name, a):
    simple = {
        "game_status": lambda: game.ask("status"),
        "find_items": lambda: game.ask("find", text=a["text"], limit=a.get("limit")),
        "pockets": lambda: game.ask("pockets", player=a.get("player")),
        "give_item": lambda: game.ask("give", item=a["item"], count=a.get("count"), player=a.get("player")),
        "store_item": lambda: game.ask("store", item=a["item"], count=a.get("count"), player=a.get("player")),
        "add_money": lambda: game.ask("add", what=a["what"], count=a["count"], player=a.get("player")),
        "say": lambda: game.ask("say", text=a["text"]),
        "mod_settings": lambda: {"result": settings_with(game, a.get("text"))},
        "set_mod_setting": lambda: game.ask("set", id=a["id"], value=a["value"]),
        "backup_island": lambda: game.ask("backup"),
        "run_luau": lambda: game.ask("run", anytime=bool(a.get("anytime")), code=a["code"]),
        "reset_scripts": lambda: game.ask("reset"),
    }
    if name == "screenshot":
        return [{"type": "image", "data": base64.b64encode(game.picture()).decode(), "mimeType": "image/png"}]
    if name == "press_buttons":
        frames = game.press(a["script"])[1]
        return [{"type": "text", "text": f"pressed; it plays for {frames} frames from now"}]
    if name not in simple:
        raise Failed(f"no tool {name}")
    answer = {k: v for k, v in simple[name]().items() if k != "ok" and v != ""}
    return [{"type": "text", "text": json.dumps(answer, ensure_ascii=False)}]


def mcp(game):
    for line in sys.stdin:
        if not line.strip():
            continue
        try:
            message = json.loads(line)
        except ValueError:
            reply = {"jsonrpc": "2.0", "id": None, "error": {"code": -32700, "message": "no JSON"}}
        else:
            if "id" not in message or "method" not in message:
                continue  # a notification, or an answer to nothing we asked
            method, params, reply = message["method"], message.get("params") or {}, {"jsonrpc": "2.0", "id": message["id"]}
            if method == "initialize":
                reply["result"] = {"protocolVersion": params.get("protocolVersion", "2025-06-18"), "capabilities": {"tools": {}},
                                   "serverInfo": {"name": "dodo", "version": "1"},
                                   "instructions": "Changes a running game that someone may be playing: make only the changes they asked for."}
            elif method == "tools/list":
                reply["result"] = {"tools": TOOLS}
            elif method == "ping":
                reply["result"] = {}
            elif method == "tools/call":
                try:
                    reply["result"] = {"content": call_tool(game, params.get("name"), params.get("arguments") or {})}
                except KeyError as e:
                    reply["result"] = {"content": [{"type": "text", "text": f"missing {e}"}], "isError": True}
                except (Failed, OSError, ValueError) as e:
                    reply["result"] = {"content": [{"type": "text", "text": str(e)}], "isError": True}
            else:
                reply["error"] = {"code": -32601, "message": f"no method {method}"}
        sys.stdout.write(json.dumps(reply) + "\n")
        sys.stdout.flush()


# ---- the command -----------------------------------------------------------------------------------------------------

def main():
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter, usage="dodo.py <command> ...")
    p.add_argument("command")
    p.add_argument("rest", nargs="*")
    p.add_argument("--game")
    p.add_argument("--player")
    p.add_argument("--wait", type=float, default=15)
    p.add_argument("--store", action="store_true")
    p.add_argument("--anytime", action="store_true")
    a = p.parse_intermixed_args()
    game, rest, do = Game(a.game, a.wait), a.rest, a.command

    def need(least, most):
        if not least <= len(rest) <= most:
            raise Failed(f"{do}: see dodo.py --help")

    if do == "mcp":
        return mcp(game)
    if do in ("status", "backup", "reset"):
        need(0, 0)
        answer = game.ask(do)
    elif do == "pockets":
        need(0, 0)
        answer = game.ask(do, player=a.player)
    elif do in ("find", "say"):
        need(1, 99)
        answer = game.ask(do, text=" ".join(rest))
    elif do == "give":
        need(1, 2)
        answer = game.ask("store" if a.store else "give", item=rest[0], count=rest[1] if len(rest) > 1 else None, player=a.player)
    elif do in ("bells", "savings", "miles", "tickets"):
        need(1, 1)
        answer = game.ask("add", what=do, count=rest[0], player=a.player)
    elif do == "settings":
        need(0, 1)
        for s in settings_with(game, rest[0] if rest else ""):
            print(f"{s['id']} = {json.dumps(s['value'])}    {s['name']}")
        return
    elif do == "set":
        need(2, 2)
        answer = game.ask("set", id=rest[0], value=rest[1])
    elif do == "press":
        need(1, 1)
        answer, _ = game.press(rest[0])
    elif do == "screenshot":
        need(0, 1)
        path = rest[0] if rest else time.strftime("dodo-%Y%m%d-%H%M%S.png")
        data = game.picture()
        with open(path, "wb") as f:
            f.write(data)
        print(os.path.abspath(path))
        return
    elif do == "run":
        need(1, 1)
        if rest[0] == "-":
            code = sys.stdin.read()
        else:
            with open(rest[0], encoding="utf-8") as f:
                code = f.read()
        answer = game.ask("run", anytime=a.anytime, code=code)
    else:
        raise Failed(f"no command {do}: see dodo.py --help")
    if answer.get("printed"):
        print(answer["printed"], end="")
    print(json.dumps(answer["result"], indent=2, ensure_ascii=False))
    if answer.get("backup"):
        print(f"(this session's backup: {answer['backup']})", file=sys.stderr)


if __name__ == "__main__":
    try:
        main()
    except (Failed, OSError) as e:
        sys.exit(f"dodo: {e}")
    except KeyboardInterrupt:
        sys.exit(130)
