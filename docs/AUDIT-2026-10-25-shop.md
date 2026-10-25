# Audit, 2026-10-25: the shop, saves and new cheat paths

A focused audit of the code added since the 2026-10-23 audit, where real money and player data meet: the Game Pass
shop, VIP, the tip jar, saved unlocks and cosmetics, the shot origin from the gun's muzzle, and the difficulty
picker. Roblox's current rules for paid items were checked against Roblox's own pages (sources at the end).

Status: **Fixed** means fixed and tested in Studio the same day. **Yours** means it's a step on the Creator Hub.
**Noted** means it's working as designed, written down so it stays a choice.

## Findings, worst first

1. **Fixed: a failed ownership lookup hid what someone paid for, for the whole session.** When a player joins, the
   server asks Roblox which passes they own, once per pass. One failed answer meant that pass was treated as not
   owned until they rejoined (their equipped trail stayed saved, but didn't show, and the shop offered to sell it
   again). Now each question is tried three times, and if Roblox still hasn't answered, it's asked again every
   minute.
2. **Fixed: a pass bought in the first seconds after joining could be dropped.** A purchase that finished before the
   join-time lookup did was ignored, and the lookup's answer (asked before the purchase) didn't include it. Now the
   purchase is kept and added to the lookup's answer when it arrives.
3. **Fixed: hard-coded prices could be wrong.** The shop showed the price typed into `GShared`. With Roblox's
   regional pricing (on by default for passes) or a price changed on the Creator Hub, a player could see one price
   and be charged another. The shop now shows Roblox's own price for each pass (`GetProductInfoAsync`), and the
   typed one only until Roblox answers. All 9 match today.
4. **Fixed and Yours: the tip jar has to say it gives nothing.** Roblox's Community Standards allow a tip jar only if
   it's clear the buyer gets nothing in return. The shop card now says "Just a tip to support the developer. It
   gives no items or perks". **Yours:** put the same sentence in the Tip Jar pass's description on the Creator Hub.
5. **Fixed: a shot with impossible numbers was accepted.** The server checked the shot's direction and that its
   start was near the player, but not-a-number or infinite values slipped through, making broken bullets that were
   sent to every player's screen. They're now turned down.
6. **Noted: the difficulty is shared.** Whoever unlocked Hard or Nightmare can set the portal to it, and everyone who
   goes in plays (and is rewarded) at that tier. A newer friend carried through a Nightmare run gets its trophy and
   trail. That's co-op working as designed.
7. **Noted: a dev's floor skip counts for the whole run.** The DEV "floor" jump (only for you) lets a run reach the
   Eclipse quickly, and beating it gives every runner that tier's trophy. Only matters if you skip with other people.
8. **Noted: if paid items ever change, give notice.** Roblox treats taking away or weakening something people paid
   for, without proper notice, as fraud. Keep every pass's effect for good, or announce changes ahead.

## Checked and fine

- **Equipping:** the server checks every equip against what the player owns. Nobody can wear a paid trail by
  sending the request themselves.
- **Dev controls:** they only answer to a flag the server sets for you (or anyone in Studio). Players can't set it.
- **VIP tag and chat prefix:** both read the VIP flag the server sets. Roblox's own docs use a "[VIP]" chat prefix
  as their example.
- **Unlocks:** trophies, the earned trails and difficulty tiers are all granted by the server from what really
  happened in the run. A player can't claim them.
- **Saves:** the session lock stops two servers overwriting each other, a save that failed to load is never written
  back, failed saves are retried, and leaving mid-run still costs half the run's souls.
- **The muzzle start:** a shot can start up to 7 studs from the player, never through a wall. At most a few studs
  of head start for a cheater.
- **ProcessReceipt:** the only one in the game, and only for a tip product that doesn't exist yet (id 0). If one is
  added, it gives nothing, so it can't be handed out twice.
- **Roblox's questionnaire:** no paid random items, no trading, no gambling. Earnable cosmetics alongside paid ones
  are allowed.

## Sources

- Community Standards (tip jars): https://about.roblox.com/community-standards
- Chat tags: https://create.roblox.com/docs/chat/examples/group-chat-tags
- Regional pricing: https://create.roblox.com/docs/production/monetization/regional-pricing
- Game Passes: https://create.roblox.com/docs/production/monetization/game-passes
- Developer Products and ProcessReceipt: https://create.roblox.com/docs/production/monetization/developer-products
- Maturity & Compliance questionnaire: https://create.roblox.com/docs/production/promotion/content-maturity
