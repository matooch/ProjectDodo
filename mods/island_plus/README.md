# Island Plus

Island Plus is a pack of quality-of-life changes for your island. It adds phone apps, quick crafting, instant construction and more. It starts on your island's second day, and it switches itself off whenever other players are visiting or you are visiting them.

> **Back up your save first.** Island Plus changes your save file. Make a copy of it before you turn the mod on.

## Installing

1. Put the folder `mods/island_plus` in your game folder.
2. Turn it on in the launcher's **Mods** window, or add this line to `config.ini`:

   ```ini
   game.mods = island_plus
   ```

3. In the game, press **F1** and open the **Mods** page to change the mod's settings.

Start a new island without Island Plus and turn it on when your first day is over: nothing of it happens before, the game
cannot be saved on that day, and in one of our tests with the mod on the nap that ends it never stopped loading.

On Linux, with a checkout of this repository that has built the game before, `tools/island_plus.sh build` does all this and
`tools/island_plus.sh play` starts the game, a new island's first day without Island Plus. Its first lines say how.

**Controllers** go by position, not by what is printed on the buttons: the right one is the game's A, the bottom one B, the top one X
and the left one Y. So on an Xbox controller you confirm with the button marked B. The pictures in the game show the letters of
the controller in your hands. **F1 > Controls** can change it.

## Features

| Feature | What it does | Where to find it | Limits |
| --- | --- | --- | --- |
| Island Setup | Asks about your island at the start: native fruit, airport colour, starter money and Miles. Opens by itself once. | The **Island Plus** app in your phone. It has a **Confirm** button and a **Close** button. | Only opens once on its own; open the app again any time. |
| Island look | Sets your native fruit (Apple, Orange, Pear, Peach, Cherry) and the airport's colour (Blue, Yellow, Red, Green). | Choices on the Island Setup page. | One more colour value was left out: it crashed the island. |
| A short day | A day lasts 20 minutes, 14 of them daytime. The island's time is the mod's: it is kept with the save, stands still while the game is closed, in menus, conversations and while decorating, and shops never close (Nook's Cranny does, once the twins have a home). | Nowhere; it just works. | The first day is in your own time. In an online session the day runs at its normal speed. |
| Calendar | A year of 20 days, five in each season: at 5 AM the island goes to the next one. The four holidays stay, other events do not take place, birthdays do, and each night counts as one. | Nowhere; it just works. | Needs days of 20 minutes. At the end of the year the island goes back to 2027. |
| Rest until the morning | One more answer when you lie in your bed: the game goes on at 6 AM of the next day, and with it comes all that a new day brings. | In your own bed at home: **Should I get some sleep?**, then **Rest until the morning.** | Only in your own bed at home. |
| Catalog | Sells every item in every colour. Pants, socks and shoes are categories of their own. | The **Catalog** app in your phone. Buttons: **Colour -**, **Colour +**, **Pattern -**, **Pattern +**, **Buy**. Keys: **X** searches, **ZR** changes colour, **ZL** goes back a colour, **Y** shows more, **+** buys. | — |
| Bank | Loans with a 10% fee, starter bells once per island, and starter Nook Miles once per resident. | The **Bank** app in your phone. Buttons: **Get starter Bells**, **Get starter Miles**, **Borrow (10% fee)**, **Repay**, **Withdraw savings**. | The loan is the mod's own; the house's loan story is untouched. |
| Residents | Any villager moves in at once while fewer than ten live here, or stays as a guest who walks about by day. Their plot goes on the nearest clear ground, or a free plot is taken, and the night that builds their house is run for that house alone. | The **Residents** app in your phone. Pick a name, then **Move in**, **Be a guest**, **Send home** or **Cancel**. | Ten residents at most, and go outside first. A new house needs clear, flat ground near you. |
| Campsite | Choose who is at the campsite, from every villager, without an amiibo. The tent goes up at once. | The **Campers** app in your phone. Pick a name, then **Yes** to invite them. | Only villagers who do not live on the island; the island needs a campsite. A change of the setting needs a restart. |
| Homes | Edit any villager's home, inside and outside, at any time. It opens the game's own remodelling, and what you decide stands at once instead of the next morning. | The **Homes** app in your phone. Pick **Whose home?**, then change the house. | Tents cannot be changed: the house is there tomorrow. |
| Homes for Isabelle and the twins | A home for Isabelle and one for Timmy and Tommy, on a plot you choose. Each looks like a villager's home, sign and all. Walk in and decorate as at home, choose the walls, roof and door in front of the home, which shows each choice at once, move the home, or take it away. Stop at the sign to read whose home it is. | The **New homes** app in your phone. Pick **Isabelle** or **Timmy and Tommy**, then **build a home**; afterwards **another outside**, **move the home** or **take the home away**. | They use the player houses 7 and 8, which nobody has; an island with seven or eight real players has no room for both. Only outside, on your island. |
| Timmy and Tommy at home | Once they have a home, Nook's Cranny closes at 10 PM and opens at 8 AM, and in between both are at home: they walk about and have a word for you. They sell nothing there. | Build their home with **New homes**, then visit at night. | They are in the first room only, and need two free places on its floor. The phone's catalog and turnips stay open at night. |
| Isabelle at home | Once Isabelle has a home, they are there from 9 PM to 6 AM, in pajamas, and not at the desk in Resident Services. Tom Nook stays. You can call Isabelle in: they come in pajamas, do all they do by day, and are at home again when you have left. | Build their home with **New homes**, then visit at night. To call: stand at the **telephone on Isabelle's desk** in Resident Services. | They are in the first room only. At the desk at night too until Tom Nook has introduced you, and before the island's first evaluation. At the countdown and the fireworks they are outside, as in the game. |
| Dressing the villagers | You choose the top, headwear and accessory of any villager on your island, in every colour the game has. They keep it on until you choose again, or give them their own choice back. | The **Wardrobe** app in your phone. Pick the villager, then what they wear. | Villagers wear no trousers, socks or shoes. While a choice stands, a gift of clothes is not kept on. |
| Asking villagers to leave | A villager goes at once, taken away as the game's own day change takes one. The island keeps its memory of them, their house is empty and its plot is free. | The **Goodbyes** app in your phone. Pick **Who do you ask to leave?**, then **Yes**. | A change of the setting needs a restart. The island loads again around you. |
| Nook Miles Tickets | Buys several tickets at once, for as many Miles and as much pocket room as there are. | The **Tickets** app in your phone. Buttons: **Buy 1**, **Buy 5**, **Buy 10**, **Buy 50**, **Other amount**. | 2,000 Miles each. |
| Orders | Nook Shopping, Nook Miles and hotel orders arrive at once, without waiting for the mail. | Nowhere; it just works. | — |
| Turnips | A turnip market with new prices each day. Buy any day in the phone. Turnips do not spoil. | The **Turnips** app in your phone. Buttons: **Buy 10**, **Buy 100**, **Buy 500**, **Sell all**. | — |
| Redd | Redd's four artworks change daily, and one is always a piece the museum lacks. | Redd's ship, as in the game, and the **Redd** app in your phone: each of the four has a **Buy** button at 4,980 bells, which reads **Sold** once bought. | One of his artworks a day, for each player. Nothing says which is a fake. His ship takes the week's one visitor slot, so it cannot stand beside another visitor. |
| Bridges and inclines | Resident Services takes more than its 8 or 10 bridges and inclines. | The counter at Resident Services. | All buildings, bridges and inclines share 47 places; see "Keep room for buildings". |
| Construction | Paid bridges, inclines, moves and demolitions finish at once, as many a day as you like. | Nowhere; the work finishes while you stand or walk around. | The island reloads around you after the work. |
| Unlocks | From the island's second day every resident has the recipes, the tool ring, full pockets and the permits, and the shops sell what they would only later. | Nowhere; it just works. | Only abilities: tools and licence items are still made or bought, and the story and the tutorial still play. |
| Unbreakable tools | Using a tool no longer wears it, golden tools too. | Nowhere; it just works. | — |
| Crafting | Craft many of one item at once. | At a workbench: press **minus** at the recipe list, then leave the list. In a crafting screen, **X** makes all and **Y** shows only what the materials are for, or all of them again. | Kitchen recipes are not in the list. Up to 99 at once. |
| Able Sisters | Buy many clothes at once with a basket. | In the fitting room: **minus** adds to the basket, and **X** asks for the basket, which opens once you are out of the room. In the basket, **X** buys all and **A** takes a thing out. | Up to 40 items of 10 kinds. The basket is not saved. |
| Storage | One button puts everything in your pockets away into the storage, so you can go and drop things off. The storage shed asks what to do before its page opens, and one more answer is **Put all away except tools.** | In the storage of your own home, wherever you open it from: press **minus**; at the shed, before its page opens. The button says how many went away and how many stayed. | Tools stay in the pockets. What you hold or wear, and what may not be stored, stays too. |
| Island decorating | Move many placed things at once, and copy furniture, free or at its catalog price. You see the island itself from above, and each change as you make it. | The **Decorating** app in your phone. Keys as in the terrain editor. | Only outside, on your island. |
| Fish of a kind in a year | Five of each fish a year; then others bite in their place until the new year. For the whole island, all residents together. | Nowhere; it just works. | Creatures you dive for are not counted. What the rod brings up besides fish, such as a stone, counts too. |
| The decorating cursor | The stick moves the cursor of the decorating mode at home at a speed you choose. The game took a step per frame, made for 30 a second, so at 120 fps it went four times too fast. | Nowhere; it just works. | Only while decorating a room at home. |
| Terrain editor | Change much of the island's land at once. You see the island itself from above, and each change as you make it. | The **Terrain** app in your phone. **ZL**: near, further away, or a map of all of it. **L** and **R** undo and redo. | Only outside, on your island. |

## Settings

Press **F1**, open the **Mods** page, and pick **Island Plus**.

| Setting | What it does | Default |
| --- | --- | --- |
| Start now | Does not wait for the island's second day. | Off |
| A day in 20 minutes | 14 of them daytime. Off: the clock you chose in Game. | On |
| Time waits for you | It stands still in menus, conversations and while decorating. | On |
| Shops never close | Nook's Cranny and the Able Sisters. Nook's Cranny closes at night while the twins have a home. | On |
| A year of 20 days | Five days in each season, and at 5 AM the island goes to the next one. Needs days of 20 minutes. | On |
| Birthdays on played days | A villager's birthday is on the nearest played day; yours is played as it is. | On |
| Quiet mornings | The morning announcement says nothing, except on the four holidays. | On |
| Rest until the morning | One more answer in your bed: on to 6 AM of the next day. | On |
| Catalog app | A phone app that sells every item in every colour. | On |
| Everything is free | Catalog items cost nothing. | Off |
| Bank app | Loans, starter bells and Miles, in the phone. | On |
| Starter bells | Paid once per island; 0 for none. | 500,000 |
| Starter Miles | Nook Miles, once per resident. Raise it later to get the difference; 0 for none. | 10,000 |
| Ticket app | A phone app that buys several Nook Miles Tickets at once. | On |
| Choose the camper | A NookPhone app to pick who comes to the campsite. A change needs a restart. | On |
| Homes app | A phone app to edit any villager's house, inside and outside. | On |
| Wardrobe app | A phone app to choose what your villagers wear. | On |
| Homes for Isabelle and the twins | A phone app: a home for Isabelle and one for Timmy and Tommy. They stay when this is off. | On |
| Timmy and Tommy at home | Once they have one, Nook's Cranny closes at night and they are there. Off: the shop follows Shops never close, and the home stays empty. | On |
| Isabelle at home | Once there is one, Isabelle is there from 9 PM to 6 AM and can be called to the office. Off: always at the desk. | On |
| Isabelle in pajamas | At home, and when called at night. Off: Isabelle's usual clothes. | On |
| Choose who moves in | A NookPhone app: any villager moves in at once, or stays as a guest. A change needs a restart. | On |
| Guests beside the ten residents | Up to 8 who walk about by day, until your hotel is open, which has its own guests. | On |
| Ask villagers to leave | A NookPhone app to send a villager away at once. A change needs a restart. | On |
| Orders arrive at once | Nook Shopping, Nook Miles and hotel orders do not wait for the mail. | On |
| Daily turnip market | New prices each day, bought any day in the phone; no spoiling. | On |
| New art every day | Redd's four artworks change daily; one the museum lacks. | On |
| Redd walks the island (no talking) | Daily, beside the day's visitor. He cannot be talked to and his ship does not come. | Off |
| Redd in the phone | Buy one of his four artworks each day. | On |
| More bridges and inclines | The office takes orders beyond its 8 or 10. | On |
| Most bridges | The most bridges you may order. | 15 |
| Most inclines | The most inclines you may order. | 15 |
| Keep room for buildings | All buildings, bridges and inclines share 47 places; keeps those for villagers' houses, shops and moves. | On |
| Instant construction | Paid bridges and inclines, moves and demolitions are done at once, as many a day as you like. | On |
| Tool ring and tools | The tool ring, and the axe and scoop stick recipes the shops sell. | On |
| All DIY and cooking recipes | Every DIY and cooking recipe is known. | On |
| Island Designer and all permits | Island Designer, and the river, cliff and ground permits. | On |
| 40 pocket slots | Forty slots in the pockets. | On |
| Everything on sale | The shops sell what they would only later. | On |
| Unbreakable tools | Using a tool does not wear it. Also golden tools. | On |
| Craft many at once | Minus at a workbench's recipe list, then leave the list. | On |
| Basket | Minus in the fitting room adds; X, then Cancel, to pay. | On |
| Put all away | A button (Minus) in storage: everything in the pockets goes in. | On |
| Keep tools | Tools stay in the pockets. | On |
| Island decorating | An app in the phone: move many things at once. | On |
| Plants and stones too | The editor also moves what grows there. | Off |
| Copy furniture | Copies cost nothing. | On |
| Copies cost their price | A copy costs what the Catalog app asks for it. Undoing gives the bells back. | Off |
| Steps to undo (decorating) | How many decorating steps you can undo. | 50 |
| Fish of a kind in a year | Then others bite, until the new year. 0: no limit. | 5 |
| No jokes on a catch | A caught fish is only named. | On |
| Cursor speed | How fast the stick moves the cursor while decorating a room, in percent. 100 is the console's. | 100 |
| Terrain editor | An app in the phone: change much of the island at once. | On |
| Highest level | Of cliffs made in the editor. | 3 |
| Steps to undo (terrain) | How many terrain steps you can undo. | 50 |

## Two players

Two residents can play on one island together, in the game's own couch co-op. By default they share one picture.

With `video.split_screen = 1` in the game's `config.ini`, each of you has a view of your own while you are apart, and one picture while you are near. It is off by default, and only the game's 3.0.3 does it.

- Only two views: a third or fourth player has none.
- The clock, the map and the phone sign sit in the corners, which two views cut off.
- Leave temporal antialiasing, upscaling and frame generation off: they use the frame before, which is the other player's.
- The game keeps its speed when frames are late, with `video.keep_speed` (on with a SpeedFix): it steps on without drawing until it has caught up, which in split screen was 99.8% of the speed where it was 86% ([docs/FPS120.md](../../docs/FPS120.md)).

## Known limits

- The mod acts only from the island's second day, and never in an online session.
- Redd on foot cannot be talked to, so buy his art in the phone; his ship takes the week's one visitor slot and cannot stand beside another visitor.
- One more airport colour value crashed the island, so it is not offered.
- Instant construction reloads the island after each job, so use it while you are free, not in an online session.
- Kitchen recipes are not offered for making many at once.
- Turning off "Keep room for buildings" can leave no place for houses, shops or a move, because all structures share 47 places.
- Unlocks give only abilities: tools and licence items are still made or bought, and the story and the tutorial still play.
- **Put all away** works only in the storage of your own home and at the shed.
- Guests are the game's own hotel guests: once the hotel is open, the game fills the list itself each day.
- A villager you ask to leave is gone at once, and the island loads again around you.
- A villager who still lives in a tent has no home to change: the house is there tomorrow.
- The mod keeps the date, the bank account and the turnip prices of one island, in `user/mod_data/island_plus.json`. Before you start another island or switch to one, close the game and move that file away; put it back when you return to the first.
- Isabelle's home and the twins' home take the last two player houses: take one away before you play without the mod with a seventh player, or that player's tent is lost.
- The island's first day is in your own time, and in an online session the day runs at its normal speed.
- The campsite app invites only a villager who does not live on the island, and only once the island has a campsite.
- A year of 20 days needs days of 20 minutes: with a longer day, a day of the year lasts longer.
- The game's own clock stops at 2099; after that the island's year goes back to 2027.
