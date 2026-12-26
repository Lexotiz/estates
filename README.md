# Estates (GTA 6, PC via VODKA)

A money-sink mod: buy houses, hangars, a helipad and boat docks with your story cash, then use them. Single player only. Written in Luau for VISE.

**Version 1.0.0.** Needs GTA 6 Xbox build 1.0.2.1, VODKA 0.9+ and VISE. Tested with VISE 0.9.10.

## What it does
- 15 homes, 6 hangars and airfields, 1 rooftop helipad and 3 boat docks: buy on the spot or from the phone app (wallet first, then bank).
- Planes and helicopters: buy once at a hangar or the helipad and bring them out wherever there is room. Airliners need the VCIA Hangar.
- Boats: buy them at any of the 3 docks. They appear in open water nearby.
- Map blips for places for sale and places you own.
- Inside an owned home: bed (choose wake time, autosave, morning coffee), fridge snacks, shower, doors unlocked, police lose you.
- Parking: a car you leave at a home with a parking zone is kept there and comes back after a save/load, with its paint and parts. Boats can be kept at Raul's Houseboat, the Gellhorn Boat Dock and the Vice City Boat Dock.
- Chapter lock (places over $100k stay locked until you turn it off).

## Install
Copy the `scripts` folder from this repo into your `VODKA\scripts` folder (it adds `estates.luau`, six `estates_*.luau` helpers and the icons). Menu: Insert > Extensions & Custom Menus > Estates.
`estates.luau` also uses VISE's own helper libraries (`menu_bridge`, `game_ui`, `list_menu_helpers`, `body_prop`), which are not part of this repo; they come with VISE. Back up your saves first.

## Known limits
- The shop can show a picture for each aircraft and boat. Those pictures are not part of this repo; the menu works without them.
- A parked car comes back when you are between 8 and 80 m from its spot.
- A boat that drifts out of its zone is not kept.
- Mod data is stored beside the install, not per save slot. Loading an older save does not undo a purchase.
- Tired clears through the morning coffee.
- Bug reports: set `DEBUG = true` at the top of `scripts/estates.luau`, repeat the problem and attach `vise.log`.
- Parking duplicate guard: after a script reload, copies of a parked car can still stack (not confirmed fixed).

## Credits and licenses
The door unlock method comes from [AvixWinner/open-all-interiors](https://github.com/AvixWinner/open-all-interiors) (GPL-3.0-or-later) and the door model list from VICEHUSTLING's `drug_doors.luau` (GPL-3.0). Several interior positions come from [viper-mods/mod-safehouses](https://github.com/viper-mods/mod-safehouses) (GPL-3.0). Vehicle paint and parts: [korpsicle/real-garages-vi](https://github.com/korpsicle/real-garages-vi), [joeplenty/menyoo-dx12](https://github.com/joeplenty/menyoo-dx12) and [ACDevkit/Kerosene](https://github.com/ACDevkit/Kerosene) (all MIT, notices in `scripts/lib/estates_look.luau`). Built on [VISE](https://github.com/letilav0/VISE) (MIT).

Not affiliated with Rockstar Games or Take-Two Interactive. Estates itself is released under GPL-3.0 (see `LICENSE`), because two of its files build on GPL-3.0 code.
