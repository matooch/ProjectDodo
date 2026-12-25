# Player 2 plays their own game: brief (nothing built)

**The wish:** in party play the second player has their own pockets, conversations and so on, instead of their finds going to the
box in Resident Services. Two people, each playing their own game, at the same time on the same island.

## What the game does now

Read and seen: one of the two is the leader. The leader has pockets, phone and talk; the follower walks, uses tools and picks
things up, and what they pick up goes to the box. The leader's open pockets or talk do not stop the follower. The game can change
who leads.

## The ways

| | What player 2 gets | What it costs |
|---|---|---|
| **A. Finds go home** | What the follower picks up goes to their own pockets, and to the box only when those are full | Small. A part of the mod, no change of the runtime |
| **B. Leader by button** | Player 2 presses pockets, phone or talk and leads from then on; it opens for them. Player 1 walks on as the follower | Medium. The game's own change of leader, but quick and without the phone. One at a time: two open pockets at once are not possible |
| **C. Apart, each their own** | Everything, fully at once: menus, talk, shops, homes | Large; it is the work on `ip/two-places`, where it has been shown in a probe |
| **D. Always apart, also side by side** | C even while standing next to each other | Very large. Each would see their own copy of the island: villagers and fish in other places, and the other player only as a drawn figure that has to be added |

## Proposed

**A, then B, then C.** A and B work together with today's split screen; C takes over once the two are apart. D is not proposed: the
island would no longer be the same one for both, which is the point of playing together.

What stays with the leader even then: visitors, going to other islands, saving and ending.

## The parts

1. **A.** Find where a follower's find is sent to the box, and offer it to the pockets of that resident first. Check: pick up, dig up,
   shake, fish, net, buy; full pockets; saving and a restart; the counts of both.
2. **B.** Find the game's change of leader (flow `System_SharePlay_Entry`, player states 7 and 8) and run it without its scene when the
   follower presses a button that only a leader has, then pass the press on. Check: during a talk of the leader it waits; the split
   view, clock, map and phone sign follow; the camera does not jump.
3. **C.** Steps 2 to 6 of `TWO_PLACES.md` on its branch.

*Risk:* 1 low to medium, 2 medium, 3 as written there.

## To decide

1. A and B first on `island-plus`, or everything only on the two-places branch? **Proposed:** A and B on `island-plus`.
2. When player 2 talks to a villager, whose friendship grows? **Proposed:** theirs, as the leader then.
