# An island that produces: farming, workshops, helpers (a proposal, nothing built)

**The wish:** a game loop with a production economy in the manner of Stardew Valley. Change the island for farming and production,
sell what it makes, make goods out of other goods, buy seeds that grow only in their season, and give villagers jobs.

## What the game already has

- Crops: wheat, sugarcane, tomatoes, potatoes, carrots and pumpkins. They grow by the day, give more when watered and grow again.
  Beside them flowers, fruit trees, bushes, bamboo, mushrooms and turnips.
- Processing: crafting and cooking, with hundreds of recipes that already take one thing and make another.
- Selling: the shop, the drop-off box (for less), and a hot item each day.
- With this mod: a day of 20 minutes, a year of 20 days (5 days a season), instant crafting in batches, the terrain and decorating
  editors, loans.

So growing, making and selling are there. Missing are **reasons**: demand, chains worth building, a season's plan, and help.

## Decided

- **Beside the normal game:** worth it, never needed. The shop and all else pay as before.
- **A mod of its own,** `mods/production/`, that works without Island Plus, and also together with it.
- **What villagers collect** goes where the player says, for each job or for all: into a **collection chest** of its own, to look
  through and take from, or **sold at once** to Timmy and Tommy, with one line in the evening on what was sold and for how much.
  The chest is the start; when it is full, the rest is sold, so that nothing is lost. Sold at once pays the shop's price of the day,
  less than an order does.

What that asks of it:

- It uses only the mod API (`modkit/`) and files of its own: nothing from `mods/island_plus/`, no change of the runtime.
- Growth, workshops and orders count in days of the game and parts of a day, never in minutes. So it plays the same with the
  normal clock, where a workshop is ready in some hours, and with the 20 minutes of Short Days (`mods/short_days`).
- A season is what the game's date says. In the normal game it lasts three months, so seeds then change rarely, and the orders
  bring the variety; with Short Days' year of 20 days it lasts five.
- Prices are shown in full before a sale, so that Island Plus's own prices and loans and these do not surprise anyone together.
- To test each part alone, with Short Days, and with Island Plus too.

## The loop

1. Morning: the **order board** says what is wanted and what is paid.
2. Plant, water, pick and collect; set the workshops going.
3. Goods are ready later the same day or tomorrow.
4. Deliver or sell; the money buys land, workshops, seeds and helpers.
5. The season changes, the fields change with it.

## The parts

| Part | What it is | How it can be made | Size |
|---|---|---|---|
| **1. Seasonal seeds** | Seeds in the shop by season; a crop out of season does not grow | The game's crops, and the mod says when each grows | Small |
| **2. Orders** | A board in the phone: 3 orders a day, more with a higher rank. Better paid than the shop, some for a season | An app, like the bank | Small |
| **3. Workshops** | Furniture that works: a kitchen makes flour, a brick oven bread, a wooden barrel juice. Goods go in, time passes, others come out | The game's furniture and food items; the mod keeps what is inside and until when | Medium |
| **4. Quality** | Watered every day, or rested soil: a better price | Kept by the mod for each field; the item itself cannot show it | Medium |
| **5. Helpers** | A villager waters, picks, or carries goods for a wage | First: the work is done and they stand by. Later: they are seen doing it, which is much harder | Medium, then large |
| **6. Prices that move** | What is sold a lot pays less for some days | A price at the sale, as the mod does for turnips | Small |
| **7. New goods** | Things the game does not have, as cheese or wine | Needs new pictures, models and texts. **Not proposed**; there are enough food items to stand for them | Large |

With Short Days' 20 minutes a day a harvest takes about an hour of play, and a season five days: two harvests a season, one of a slow crop.

## Proposed order

**First version: 1, 2 and 3.** That is already a loop: seasonal crops, workshops, orders. Then 5 in its simple form, then 6 and 4. Each is
a switch of its own, and off means the game as it is.

## To decide

1. **Seasons:** a) out of season nothing is sold and nothing grows on *(proposed)*; b) it grows, but slowly; c) crops die at the change of
   season, as in Stardew Valley.
2. **Helpers:** a) one job a day for each villager, the wage in bells *(proposed)*; b) free, by friendship; c) only invited ones.
3. **For two players:** a) one island, one order board, each their own money *(proposed)*; b) a common purse for the farm.
4. **Where are workshops?** a) any place, outside and at home *(proposed)*; b) only on a plot of land for it.
