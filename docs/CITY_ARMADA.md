# City ports and enlisted armadas — v0.47

Animal exploration, capture and sanctuary visits are on hold. Their code and saved collections remain intact. Planetary landing now opens a walkable city where you can talk to pilots, enlist their ships and buy randomized parts. Orbiting ship companions stay available.

![Cinderlight recruitment plaza](images/city-cinderlight.webp)

## Start the loop

1. Choose **Planetary cities** on the main menu, or **Enter the Frontier** for solo space flight. New local commanders receive 200 salvage once on their first city visit. Online accounts retain their existing starting balance and separate inventory.
2. In space, **F** hails a prospective pilot within **160m**, outside combat. The contact and your ship hold position for the conversation; other ships continue simulating. Combat or a lost contact ends the hail. Closing the dialogue restores the enlisted ship's AI movement.
3. To land from space, approach one of the first three worlds' outposts within **650m**, or its planet surface within roughly **520m**, outside combat; press **L** or use the chart's city landing button. A city port does not require planetary conquest. Finish an active hail before landing.
4. Walk with **WASD**, look with the mouse, **Shift** to run and **Space** to jump. Approach a person within **4.8m** with a clear path, then press **F**. Blue markers identify available pilots, amber markers identify parts vendors. Residents offer local advice and may decline enlistment.
5. Discuss the contract to see the pilot, hull, trait, equipped parts, actual combat stats and price. **ENLIST** saves a unique pilot/ship record. It joins your deployed fleet if a slot is free; otherwise it waits in reserve. The hired city character boards their ship instead of remaining available for duplicate hires.
6. Vendors show three server/local-generated part offers each. Buying grants one reusable schematic at exactly the quoted price. Stock cannot be bought twice, and old visits' offers expire. Vendors do not sell legendary/mythic relics; existing rare discovery odds remain unchanged.
7. Use **O** or **MY ARMADA** in a city to fit any owned ship and choose deployment. **E within 12m of the landing pad** returns to orbit or the city selector. A landed solo flight restores the same parked session and synchronizes new recruits and fittings.

Esc ends a conversation, or releases/captures the city cursor. Conversation and purchase refusals explain range, blocked paths, funds, stock, capacity, saving, combat or account locks. City transactions save immediately. Local failed purchases roll back both goods and currency; online retries reuse a receipt and cannot charge twice.

![A pilot's enlistment dialogue](images/city-conversation.webp)

## Three city ports

| Port | Planet | Character |
| --- | --- | --- |
| Cinderlight Port | Varkhoss Prime | Crimson industrial buildings, shipwright stalls and veteran captains |
| Lumen Reach | Viridia | Alien trade city, planted terraces, blue-green architecture and independent pilots |
| The Lantern Threshold | Ny’Zaroth | Violet arcades, floating obelisks and the Dreaming Abyss |

Each visit generates **eight prospective pilots, four vendors with three items each, and six residents**. Names, ship callsigns, hull classes, personality lines, combat traits, selected fittings, prices, stock and placement vary. City geography has a shared walkable layout with visit-dependent skyline details and faction colors. Storefront signs use their current vendor names. Repeated windows use one MultiMesh; paving is procedural. Suited pedestrians, slow traffic, the chart monument and distant worlds are generated without external art packages.

New city visits refresh the population and inventory. Space recruitment contacts renew **45 seconds after recruitment or destruction**. Replacements have new identities; an old hired or killed contact cannot be bought again under its old receipt.

## Pilots and fleet customization

Own up to **200 ships**, with **50 deployed**. Each vessel keeps its pilot name, callsign, class, trait and six fitting slots. Enlistment traits include Gunner, Navigator, Engineer, Veteran and Pathfinder, with bounded bonuses to damage, maneuvering, shielding, hull, boost or ability recovery. The same reusable ship Resources and component modifiers calculate the displayed and simulated stats.

**MY ARMADA** edits engines, shields, weapons, utility, collectible crew and appearance. Schematics may fit multiple ships. A collectible crew member can serve only one deployed vessel at a time. A resident NPC pilot and an assigned collectible crew item are distinct: losing the NPC vessel does not delete unrelated schematic/crew collections. Ship visuals refresh when returning to orbit after refitting.

F1–F3 select the first lead ships. **[ / ]** cycles all surviving allies. **1 Follow, 2 Attack selected target, 3 Defend, 4 Regroup, 5 Retreat** command AI wingmates. The previous controlled ship returns to AI control. City-recruited vessels appear physically when you return to the same solo space session; space recruits join immediately.

## Permanent losses

**A destroyed enlisted NPC pilot and their ship are gone from the owned and deployed roster.** This includes NPC vessels you temporarily pilot. Their fittings and trait remain recorded only in the casualty entry; the underlying reusable inventory remains available for future ships. Destroyed NPC ships do not receive the old twelve-second fleet respawn.

The personal flagship is recoverable. In local Free Roam it retains station redeployment; online it remains owned after battle. A defeated commander can continue with that single flagship and recruit replacements. **FALLEN PILOTS** lists recent casualties. Surviving reserve ships remain owned. Quitting/forfeiting a duel settles actual destroyed vessels and does not invent casualties among intact reserves.

Persistent NPC casualties apply to the **local Free Roam enlisted fleet** and **online Fleet Duel**. The separate 3v3, 10v10 and 1–200-per-side arcade formats use simulation fleets and retain their prior progression rules. Legacy six-pilot online Free Roam/Co-op uses recoverable pilot seats; it does not deploy a commander's fifty named NPC ships.

Local casualty writes are immediate. If saving fails, the active session keeps the loss and warns; checkpoints retry saving. Leaving despite a failed-write warning can discard unsaved progress. Online casualties are verified against the immutable deployment snapshot and commit atomically with battle rewards. The host retries a temporary account-service failure before allowing a new match. Stopping a host before pending settlement is saved remains a prototype limitation.

## Online city visits and fleet duels

Sign in through **Online**, then leave active combat/lobbies and select a **VISIT** city button in **Connect & Lobby**. Online city walks are **private instances**: they use server-issued people, prices, stock, receipts and account funds. They are not shared avatar spaces. Local saves cannot supply online ships or currency.

Return from the landing pad, then have two commanders join the same host on opposing teams. Ready both and launch **FLEET DUEL** with each commander's **1–50 selected vessels**. Losing an NPC ship removes it from the server account permanently. The running host includes final-blow casualties before settlement; duplicate replies cannot remove another ship or award twice. A stored roster can hold only one remaining flagship and still start another duel.

Full recruited fleets in legacy online Free Roam, shared city avatars, player city combat and global matchmaking are future work. The current online city economy and Fleet Duel use the existing self-hosted PC/VPS account/combat server. [Host setup](../server/README.md).

## Saves and restoration

Back up **commander_profile.json** and the complete **server-data** folder before upgrading. Local profiles migrate to schema **12**; online profiles migrate to version **3**. Previous hulls, fittings, salvage, collections, wildlife/sanctuary state and discovery records remain saved. Named NPC casualties affect subsequent battles only after migration; old battle history is not retroactively converted into deaths.

The held systems remain in `scripts/surface`, `scripts/sanctuary` and their resources/tests. `gameplay/wildlife_enabled=false` disables normal entry points; **`GD_ENABLE_WILDLIFE=1`** restores the archived wildlife/sanctuary routes. `GD_ENABLE_CREATURES=1` restores the older bundled development mode, including its story/art flags. City and wildlife landing routes are mutually exclusive. `gameplay/companions_enabled=true` stays independent.

## Validation

```sh
godot --headless --path . --editor --import --quit
godot --headless --path . --script res://tests/city_armada_test.gd --fixed-fps 60
python3 -m unittest discover -s tests -p 'test_*service.py'
python3 tests/test_city_online.py
python3 tests/test_fleet_duel_network.py
GD_TEST_DUEL_PACKAGED=1 GD_TEST_COMBAT_BINARY=/path/to/GalacticDominion.x86_64 python3 tests/test_fleet_duel_network.py
python3 tests/test_packaged_cities.py /path/to/exported-server-folder
```

The city suite runs real pedestrian physics, distance/line-of-sight conversations, exact purchasing, failed-save rollback, roster reload, permanent death, replacement contacts, hailing controls and landing/return synchronization. Online UI tests use a real local HTTP account service. Service tests include concurrent city buys, wrong accounts, expiry, match locks, roster capacity and idempotent casualty settlement. Actual ENet fixtures exercise 50v50 elimination, 7v50 forfeits and 1v3 after losses; the packaged host runs normal live 50v50 AI combat. The isolated-package check mirrors the bundled Windows Python import policy without claiming Windows execution.

Archived creature tests explicitly enable their feature flag, and retained combat, Armada, navigation and co-op regressions continue to run. Native Linux 1280×720 captures check the city, dialogue and roster screens. The software renderer logs two existing texture shutdown warnings after closing. Windows GUI, Internet hosting, controllers and sustained human performance/balance playtests remain pending.
