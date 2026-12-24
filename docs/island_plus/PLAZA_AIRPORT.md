# Moving the plaza and the airport (brief O9)

Research only: no feature is built on this yet. Tried in the running game on a test island (24 December).

| | Can it move? | What is missing |
|---|---|---|
| Plaza | Yes, and it stays after save, quit and restart | The old campfire stays behind; trees and items in the way; events and visitors not tested |
| Airport | Only what you see | Its ground belongs to the coast: you sink into the dock and walk through the building |

## Plaza

The save holds the plaza's corner, `EventPlazaLeftUpX` and `EventPlazaLeftUpZ`, in half tiles. Its size is fixed. The
game reads the corner when the island's fields are made and keeps the result in an object of its own.

What worked, eight tiles to the east:

1. Write the new corner to the save.
2. Tell the save that the main field changed. Without this the new corner is lost on the next start.
3. Have the game read the corner again. Without this only the building moves, and the plaza stays where it was.
4. Take the Resident Services entry (tent or building) out of the structure list and put it back, moved by the same amount.
5. Load the island again, as construction does.

Ground, planks, notice board, lamp, new campfire and the map all followed. The building could be seen in its place.

Still open:

- **The old campfire** stays at the old place, also after a restart. It is probably an item of the island (a guess).
- **Ground.** The target was flat, free grass. Water, cliffs and other structures were not tried and must be refused.
- **Trees and items** at the target were not removed. Paths were not tried.
- **Not tested:** entering the moved building, morning announcements, villagers gathering, visitors and events on the
  plaza, and a new day.

Verdict: a feature is realistic. First solve the campfire, then test events and a new day.

## Airport

The airport is an entry of the structure list too. Moved sixteen tiles along the south coast, the building, dock, ramp
and seaplane were drawn at the new place and the map's icon followed.

It cannot be used there. The ground to stand on is not part of the entry: it comes from the block of coast below. At the
new place there is plain beach, so the player sinks into the dock and walks through the building. The map still shows a
dock at the old place.

A real move must therefore exchange coast blocks in `SaveOutsideField` as well as move the entry. That was not tried. It
would allow only the places where a block with a dock fits, not any position. Arrivals, flights and visitors were not
tested.

Verdict: leave it out until an exchange of coast blocks has been shown to work.
