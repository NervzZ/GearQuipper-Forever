# Changelog

## 1.4.1

- "[Previous equipment]" now does what it says: on an event it puts back exactly the gear you wore before that event's counterpart (dismounting: what you wore before mounting), including items you had put on by hand, such as a fishing pole over your usual set. `/gq switch $PREVIOUSEQUIPMENT` goes back to the gear before the last switch, and used twice it goes back and forth. Before, it put on the item you had last equipped by hand in every slot, so it could mix items of several sets and change slots your set does not touch. This came from the original GearQuipper
- Like "[Previous set]", it also works when other events come in between, and it does nothing when the counterpart did not run because of its PvE / PvP / battleground ticks
- The helmet and cloak visibility of the set you go back to comes back with "[Previous equipment]"

## 1.4.0

- New events for the Events tab: **on entering / leaving dungeon** and **on entering / leaving raid instance**. Unlike "on joining party" they only count inside the instance, so a party in the open world leaves your gear alone. Releasing your spirit and running back does not count as leaving
- New events **on opening / closing profession window**, for any profession or one you choose (a set with Cookie's Stirring Rod while cooking, for example). A profession you choose goes before "Any profession". The swap follows the window: disenchanting from an action bar while the window is closed does not trigger it
- New **in battlegrounds** tick next to PvE and PvP. Inside a battleground only this tick counts, so a swimming set can stay off in Arathi Basin. Your existing bindings work as before: they follow their PvP tick until you change them
- The ticks of a binding can now be changed right on its row in the Events tab, without deleting the binding
- "[Previous set]" on an event now goes back to the set you wore before that event's counterpart, also when other events came in between. Before, going swimming inside a battleground made "on leaving battleground" put the swimming set back on, and getting into and out of the water during one fight could leave you in a wrong set
- A set switch requested while you are dead now happens as soon as you are alive again, instead of after your next cast or fight
- GearQuipper no longer moves items while a spell such as Disenchant or an enchant waits for you to pick an item. The switch happens right after
- The data broker tooltip names "[Previous set]" bindings correctly

## 1.3.0

- At a vendor, set items that cannot be sold (no sell price) and refundable set items are now greyed out with the red cross too, like the rest of your set items. Clicking them works as without GearQuipper: the vendor refuses an item without a sell price, and the game asks before a refund
- At a mailbox, the items of your sets are greyed out with the red cross in your bags as well (Blizzard's bags and EllesmereUI's bags), so you see what to keep before you send something. Clicks and dragging work as usual there. The marks follow the "Protect set items from selling" option

## 1.2.2

- Grey items saved in a set (old leveling gear) are no longer protected at vendors. Junk sellers such as EllesmereUI's automatic junk selling sold them at every vendor visit, and GearQuipper bought them back each time
- When GearQuipper buys an item back it now says so: "GearQuipper bought back [item]: this item is saved in set X. Sell it anyway?". The question before a sale stays "Are you sure you want to sell [item]?"
- A Yes is final and counts for one copy: an item you agreed to sell is not bought back afterwards and you are not asked a second time, also with a full buyback list at the vendor (common while leveling), when you answered in combat and sold it yourself before combat ended, or when a buy-back had failed or you closed the vendor right after. With two identical copies (two rings), one Yes never sells both, also when you answer Yes twice in combat
- An item waiting to be bought back at the next vendor (sold in combat) is not bought back once your sets no longer need it: taken out of its set, or you have another copy

## 1.2.1

- Each character has its own sets again. WoW Forever gives characters a first name and a surname, and GearQuipper told characters apart by the first name only, so every character with the same first name shared the same sets, event bindings and current set. Sets are now saved under the full name
- Sets that characters with the same first name shared go to the character that carries most of their items (worn or in the bags), with their event bindings, the first time it logs in. A character carrying none of them starts with its own Default set. A set whose items are mostly in the bank comes over when that character opens its bank

## 1.2.0

- Action bars per set are back from the original GearQuipper, off by default: tick **Action bars** in a set's right-click menu and the set saves your action bars and puts them back when you equip it (after the gear). Only slots that differ are changed; something the game cannot place (a spell you no longer know, a deleted macro) is named in chat once and its slot left as it is. Actions GearQuipper could not put back (pet spells, companions) are never removed from your bars
- Changes you make to your action bars are saved into the set you wear ("Save action bars when:" in the options, default Always). Many slots changing at once (a spec swap, the game reloading your bars, Forever's dual-spec bar wipe) is never saved, so switching sets puts wiped bars back
- After a spec change the worn set's action bars come back (they follow the set, not the spec); with "on talents change" bindings each spec's set brings its own bars
- Covers the main bar, its second page, the stance and form bars and all seven extra bars. Spells saved at your highest rank stay at your highest rank after training; macros are kept by name; mounts, pets, flyouts and equipment sets work too
- A set whose action bars differ waits for the end of combat, as action bars cannot change in combat; a weapon swap whose bars already match still happens in combat

## 1.1.0

- The GearQuipper panel docks right beside the character window again with EllesmereUI 10.0.3, whose character tabs now run as a row under the window ("Use Side Tabs" off); it had opened a whole window width too far to the right. An open bank no longer gets pushed that far either
- The GearQuipper panel can be moved: drag it by its title bar. It keeps its place next to the character window (it moves along with the window) for all your characters; drop it back beside the window and it docks there again
- An open bank only makes room for the panel while the panel is docked beside the character window

## 1.0.1

- Item tooltips show one item again: hovering an equipment slot shows only that item
- Hover quick bars: an option shows beside it only the item worn in that slot ("Equipped", with the stat changes), never the other ring or trinket, also with Shift or "always compare items"
- Removed the L-Alt set comparison and its two options: GearQuipper no longer puts a set's items beside item tooltips; bag items compare with your worn gear the usual way (Shift)
- Item tooltips name an item's sets on one line: "Saved set: Tank" ("Saved sets: Tank, DPS") instead of "GearQuipper set(s):" with the names on the right; "Expected Item:" is on one line too
- The current set label now sits above the head slot: a small "Current set" caption in the set's state colour (gold complete, red incomplete, blue manual changes kept) over the set name in its set colour

## 1.0.0

First public release of GearQuipper Forever on CurseForge, for WoW Forever.

- GearQuipper revived for WoW Forever's client: full and partial gear sets, with identical rings, trinkets and weapons handled correctly
- A panel docked to the character sheet with Sets and Events tabs, set rows with icon, tick and spec badge, and a right-click menu
- Hover quick bars on the equipment slots, in the look of Blizzard's equipment flyout with rarity borders
- A set per spec, and automatic swaps on events such as mounting, battlegrounds, zones, combat, forms and stances
- Fast switching that waits for the server instead of fixed timers; armor changes in combat wait for the end of combat
- Push a set into the bank or take it back in one click
- Set colours in the set list, in item tooltips and on the character sheet
- Sell protection: at a vendor, set items in your bags are greyed out with a red cross and a right-click asks before selling; items sold another way are bought back and you are asked
- Delete protection: the delete prompt stays locked until you confirm in GearQuipper's warning
- Follows EllesmereUI's look while its character-sheet skin is on; ElvUI support included but untested
