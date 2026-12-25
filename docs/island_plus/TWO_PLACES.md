# One inside, one outside: result of the study (O11)

**Go, after the second gate (25 December 2026).** The four questions that could have ended it were tried in the probe, and none did.
Two residents were apart, one on the island and one in a building with its staff. Each changed something, they joined, saved
and restarted, and nothing was lost or doubled. The gate shows that it can be built. It is a probe, not a feature.

| Part of the gate | Result |
|---|---|
| 1. Stable turns | **Go.** 30 minutes, no hang, memory nearly flat |
| 2. Joining again | **Go, with a rule:** never split or join while anything is in progress. Storage and decorating not tried |
| 3. A door while the other plays | **Go.** The other player stands still for 0.5 to 0.8 seconds at each door |
| 4. Sound | **Go by the numbers.** Nobody has listened to it |

Still against it: one graphics fault without an explanation, and wrong letters in texts (see "What is still wrong").

**Decided by the user (25 December 2026):**
- One running program that holds **two whole states of the game** and swaps them each frame is accepted. It is not two linked
  copies talking to each other, yet it is not one island with a room open in it either.
- About half a second of standing still for the other player at each door is accepted. Shorter is welcome, not required.
- The work stays on its own branch, `ip/two-places`. It is not merged into `island-plus` or `main` unless the user says so.
  `island-plus` may be merged into it.

All addresses are main 3.0.3. "Seen" was run and looked at; "read" is from code; "guess" is neither.
The probes were in a throwaway copy of the runtime and are not in this branch. Only copies of test saves were used.

## What a place is

Seen, by walking the heaps and comparing memory:
- One `SceneMgr` with one `Scene` heap of 580 MB. A stage change empties and refills it.
- The managers live on outside it, but each holds one place: field, collision, structures, furniture, conversation scripts.
  There is one resident set of menu pages.
- Between the island and Nook's Cranny, 104,730 memory pages (409 MB) differ. In the game's own data 968 words in 260 groups differ.
  Two moments on the same island differ in 3,567 pages (14 MB).

Read: a stage change (0x2817ecc) goes through one global state (0x54c10d0). `stageName` (0x54cdaf8) has 43 direct uses,
the field of `FieldItemMgr` (0x509d040, +0x1f8) has 176.

## The ways compared

| Way | Result |
|---|---|
| a. The room as actors far out on the island | Not tried. Read: every use of the one stage name and the one field would need an answer per player, and staff scripts belong to a stage. Nothing found makes it better than c for "all buildings" |
| b. Two places, with chosen globals and managers switched | Dropped. The differing words are spread over 260 groups and lead into most heaps; missing one is a crash (guess: never finished) |
| **c. The whole state twice, swapped each frame** | **Best.** Nobody has to know which global belongs to what. The memory is not copied: the two copies change address (`mremap`) |

How c works in the probe: at a door the state is copied once. From then on, at the end of each frame, the game's threads are
brought to rest, the memory of the two places changes address, and the graphics objects and threads of the other place take over.

## What was run and seen in the first study

| Run | Seen |
|---|---|
| Island and Nook's Cranny, a turn each frame | Both halves right. One controller walked on the island, the other in the shop, at the same time |
| Menus | Pockets open in the shop while the island's player walked; then the phone open on the island and the pockets still open in the shop |
| Talk | A shop conversation open in one half with the island drawn in the other |
| Museum entrance (`IdrMuseumEnt00`, the tent of the early game) | Drawn next to the island, 10 seconds or more |
| Resident Services (`IdrOffice01`) | Same, with a conversation |
| Able Sisters (`IdrTailor`, save `late`) | Same, with a conversation |
| A resident's home and a villager's home (`PlayerHouse6`, `NpcHouse0`) | Loaded and ran, but the test put the player outside the walls, so little of the room was in view |
| One save for both places | With the `Save` heap left out of the swap, items given on the island were in the pockets of the player in the shop |

Not run then: anything bought, stored or decorated while apart; the finished museum and its wings; upper floors and cellars; saving
while apart. In these runs both places had the **same resident** as main player.

### Time (RTX 3090, 120 fps game, island and Nook's Cranny)

- 120.0 turns a second, so 60 pictures a second for each player, for about two minutes, until a hang that is now solved.
- A turn cost about 0.95 ms (memory 0.8, graphics objects 0.14), the worst 5.2 ms. The game itself took 4.0 ms at first, 5.5 later.
- The Able Sisters were slower: 73 turns a second, with 6.8 ms for graphics objects. One reading, just after the start;
  whether it settles is not known.
- On the built-in Radeon it held the 30 of the 30 fps game.
- Read, not tried: each place gets 60 of the 120 updates, so each needs the game speed made for 60. With the 120 patch as
  it is, both places would run at half speed.

## The second gate

### 1. Stable turns

Seen: 30 minutes at the 120 fps game with both players walking, about 180,000 turns. No hang, no crash; I ended it myself.
Memory was at 6.09 GB after five minutes and at 6.16 after thirty: about 3 MB a minute, not explained, against 145 MB a second before.
Both places had the same resident. A second test game ran for much of the time.

- 120 turns a second while one was in the shop. Later both were on the island and it was 104 on average.
  That is not a slow leak: the graphics objects to swap went from 4,000 to 10,900 in one step and stayed there.
- 132 turns were put off because a thread was not ready. Three times both players stood still for up to 3 seconds.
  That was a wait in the probe, removed afterwards (part 3). The 30 minutes were not repeated with the newer build.

The causes, all in the probe and not in the game:

| Fault | Cause | Answer |
|---|---|---|
| Hang on 0x500311f170 | A turn was made while a shared thread held a lock the other place waited for | A turn only when every shared thread rests at the same point in both places |
| Hang in a shared worker | Its stack and registers belonged to one place only | Both are kept per place |
| Crash after a while | Thread objects of the sleeping place were freed | They are kept alive |
| 145 MB a second | Old command lists were never thrown away | Kept per place, and thrown away again |

### 2. Joining again

How it was done, only with what the game has: split while both stand still in a party. In one place the lead goes to player 2, who
ends the session; in the other, player 1 ends it. Each is then alone in their own place, with phone and pockets.
To join, player 2's state is dropped and player 1 calls player 2 with the phone.

Seen, two residents, on a copy of a two-player save:

| Apart | After joining, saving and restarting the ordinary build |
|---|---|
| Player 2 walked into the Resident Services tent, sold 12 apples for 6,000 Bells, bought a bucket for 1,000 | 5,000 Bells, the bucket, no apples |
| Player 1 dropped 9 branches on the island during that talk | Not in the pockets; 9 on the ground, and could be picked up |

The apples and branches were given by a script; the trades and the drop were the game's own. An earlier run, with a dropped hat
and an item given to player 2 but no trade, also lost nothing.

- **What survives:** the state on the island. The save is one for both, so pockets and Bells need no carrying over.
- **The rule:** one split was made by accident during a villager's talk. The talk then went on in both places, and one
  gift was given twice (two hats in the pockets). So: no split and no join while a talk, menu or animation is running.
- **Not nice yet:** calling goes through the phone and a loading picture, and puts both on the plaza. A feature needs its own
  way, which is not written. Ending the session also put player 1 in front of their tent.
- **Not tried:** storage, decorating, both changing the island itself, saving while apart, a new day while apart.

### 3. A door while the other plays

Seen: out to the island where the other player was, and in again, three times each in one run; also from the shop to the museum
tent, and player 2 leaving the tent through its real door. No crash, no hang; both went on playing.

- The other player stands still for about 0.5 seconds going in and 0.6 to 0.8 going out. It was 6.4 seconds at first, because the
  probe waited for a thread that waited for the game. Without a second place the same door has no such pause.
- Guess: loading in smaller pieces between turns would shorten it further. Not tried.
- After leaving, there are **two live copies of the island** until the players are joined. What player 2 changes there was not tested;
  the safe rule is to join at the door.

### 4. Sound

Seen in the log: at 120 turns a second both places made all their sound on time, 2,000 of 2,000 pieces in ten seconds, and it was mixed
without gaps. In the 30 minutes it ran dry in 10 of 196 ten-second windows, once or twice each. The abort came from a work buffer that was not swapped.
Doors work with sound on. **Not listened to**, and which place should be louder is not decided.

### What is still wrong

1. **A graphics fault.** Once the card reported an error ("KIND violation") and the game stopped. Turns had been started right after
   the split, with both on the island. It did not come back in the later runs, but the cause is not known.
2. **Text.** Letters and name tags are wrong in some pictures while both places are drawn. Guess: they share one picture of the letters.
3. **Speed** with two islands or a large building, and on other cards (below).

## Player 2 as a full player

Seen in the game's own couch co-op: a leader's pockets or talk do not stop the follower, who walks on. A follower who presses
the buttons for pockets, phone or talk gets nothing. Whoever is leader has all of it, and the game can change the leader
(flow `System_SharePlay_Entry`; player states 7 and 8, read).

So when apart, each player is the leader of their own place. Seen with two residents for pockets, phone and trading;
storage and decorating should follow, but that is a guess.
**When both are in one place, player 2 is a follower** without pockets or phone, as in the normal game. Settled: the user
accepts this (25 December 2026). Apart, each is the leader of their own place.

## The holes

| Hole | Answer |
|---|---|
| Both go into the same building | They must be joined first. Joining works on the island; inside a building it was not tried |
| One comes out while the other is far away | Coming out works. Joining puts both on the plaza; keeping them where they are needs our own way |
| Both decorate, or one decorates the home the other is in | In two homes: likely possible, not tried. In one home: one at a time, as player 2 is a follower there |
| Both use one storage | Unknown. The save can be shared, but an open storage page may hold its own copy. One at a time is the safe rule |
| Same character for both, or needed in two places | Possible to happen: each state has its own characters. Keeping each in one place needs our own rule; not tried |
| Bells and items in both places at once | Seen right with two residents, after a restart too. Both changing the island: unknown |
| Saving and leaving while apart | Unknown |
| 5:00, holidays, a shop closing | Unknown. Each state has its own clock and events; both must be joined first |
| Clock stands still in menus and decorating | Likely possible per place, as each has its own; not tried. The two clocks must then be kept equal |
| Light, rain, music, sounds | Light seen right in each half. Rain unknown. Sound runs in both, not listened to |
| One leaves, or a controller goes off | Seen: when a controller is missing the game ends the party and goes back to the last auto-save. This must be caught while apart |
| Flights, visitors, online | Possible: the feature stays off |
| A third and fourth player | Possible in principle: they stay with the main player; not tried |
| Something goes wrong while apart | Copying the save before the first door is possible. The shared save was sound after two joins |

## The parts, in order

The second gate is passed. What is left, nothing of it begun:

1. **Turns made properly** in the runtime instead of the probe: the graphics fault, the letters, the 30 minutes again. *Risk: medium.*
2. **Our own split and join**, without phone, loading picture or moving anybody, and only when nothing is in progress.
   *Risk: high; only the game's own way has been shown, and a mistake here damages an island.*
3. **Doors**: split and join at a real door, a shorter pause. *Risk: medium.*
4. **Storage and decorating** while apart, the first thing the user asked for inside. *Risk: medium; not tried.*
5. **Speed**: the Able Sisters, two islands, game speed for 60 updates a place. *Risk: medium.*
6. **The rules** of the table above: characters, storage, clock, 5:00, leaving, saving. *Risk: medium, much work.*
7. **Every building**, furnished homes and the finished museum included, then the 30 minutes of the brief. *Risk: medium.*

For information: fewer buildings would not make this much smaller, since most of this is needed for the first one already.

## Not known

- Why the card reported a fault, and whether it comes back.
- Whether the two can be joined without the game's call and its loading picture.
- Whether storage and decorating work while apart, and what happens when both change the island.
- How it sounds.
- Speed on other cards and in furnished homes. The swap uses a Linux call; other systems need another way.
