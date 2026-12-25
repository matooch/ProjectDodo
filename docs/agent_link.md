# The agent link

An AI agent, or you in a terminal, can ask the running game things and change it: items, Bells, Nook Miles, the mods'
settings, button presses, pictures, and scripts. Linux and macOS; not on Windows yet. Seen running on Linux only.

## Turning it on

F1 > Mods > **Let programs on this computer change the game** (`agent.link = 1` in `config.ini`). It is off by default.
**Let them run scripts too** (`agent.scripts = 1`) is a switch of its own: a script can do all that a mod can, so a bad one can
crash the game or damage the island. With no mod on, there is no Mods page: write it into `config.ini` and start the game again.

## The command

`tools/agent/dodo.py`, Python alone:

```
dodo.py status
dodo.py find "log st"
dodo.py give "iron nugget" 30        # --store: into the home's storage
dodo.py bells 5000                   # savings, miles, tickets; negative takes
dodo.py settings bank
dodo.py set island_plus.bank_miles 15000
dodo.py press "press ZL; wait 90; press B"
dodo.py screenshot now.png
dodo.py run script.luau              # reset: ends what scripts left running
```

It finds the game by `--game <data folder>`, `DODO_GAME`, or `OUT` in `private/island_plus.conf`. `--help` has the rest.

## For an AI agent

`dodo.py mcp` is an MCP server with the same as tools. For Claude Code, once:

```
claude mcp add dodo -- python3 /path/to/ProjectDodo/tools/agent/dodo.py mcp
```

## What keeps the island safe

- Only programs of your own user on this computer: a Unix socket, `<data folder>/agent.sock`, nothing on the network.
- Before the first change of each run of the game the island, as it was last saved, is backed up (F1 > Saves). Without a
  backup nothing is changed. The 10 newest are kept.
- Items, money and scripts wait while the player is in a menu, a talk or a door, or the game loads: such a request is
  refused as busy, and the command asks again for 15 seconds (`--wait`). `run --anytime` does not wait. Nothing in an online session.
- Settings and button presses do not wait. Presses go to player 1 beside their own.
- A script that runs longer than 2 seconds is stopped. What it did until then stays done.
- What is changed is saved when the game saves, not before.

Only residents who are in the game now can be given something. Items get no variant: the first colour.

## The protocol

A line of JSON each way: `{"do": "give", "args": {"item": "stone", "count": 3}}`, then `{"ok": true, "result": ...}` or
`{"ok": false, "error": "..."}`. An error starting with `busy:` means nothing was done and it may work later. Verbs of the game are in
`modkit/games/acnh/agent.luau`, the rest in `runtime/src/agent_link.cpp`.
