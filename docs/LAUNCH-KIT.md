# Launch kit, 2026-10-25

Everything to paste into the Creator Hub before going public. **The name is Spire of Souls** (chosen 2026-10-26; see
the end of section 1).
Never use "Gungeon" anywhere (see `docs/BLIND-SPOTS-2026-10-25.md`). Not legal advice.

## 1. Name shortlist

Checked with Roblox's public search API
([omni-search](https://apis.roblox.com/search-api/omni-search?searchQuery=Spook%20Spire&pageType=all&sessionId=1),
worked without login: no title among the top 40 results contained the name) and a `site:roblox.com/games` web
search. Roblox search favors active games, so "looks free" means nothing turned up, not a guarantee.

| Name | Why it works | On Roblox? |
| --- | --- | --- |
| **Spook Spire** | Short, alliterative, easy to say. "Spire" means a tower climb, "Spook" sets the cartoon-spooky tone. | Looks free. A Bitsy game called [Spook Tower](https://ayolland.itch.io/spook-tower) is on itch.io, but no trademark found. |
| **Haunt Hop** | You hop from body to body and up the floors. Cute, and one tap to type. | Looks free. Search results fill with "wall hop" obbies, so add a subtitle. |
| **Hauntower** | One made-up word, so search results show only you. | Looks free. A Steam game is called [Haunted Tower](https://www.steamspy.com/app/2242930) (tower defense). The names differ, but they're close. |
| **Boolet Hell** | Boo + bullet hell, a pun people remember. | Looks free. An old Roblox game is called [Bullet Hell](https://rowatcher.com/games/503495717/bullet-hell), and people will type "bullet". Some parents dislike "Hell" (though Tower of Hell is huge). |
| **Possessed Tower** | Says exactly what the game is. | Looks free. Plain, so it's harder to remember. |
| **Soul Swap Tower** | Swapping bodies, plus souls, the game's money. | Looks free. Small itch.io games are called [soul swap](https://skynemu.itch.io/soul-swap). |
| **Phantom Spire** | Sounds like an adventure. | Looks free, but Phantom Forces fills the search results. |
| **Spirit Spire** | Rhymes, easy to say. | Looks free. **Flag:** it clashes with the Spirit Halloween brand, which has [its own Roblox lobby](https://www.roblox.com/games/98123558119552/Spirit-Halloween-2026-Lobby). Avoid. |
| **Wraithbound** | Cool and dark. | Looks free on Roblox, but [WraithBound](https://drakon4ik-coder.itch.io/wraithbound) is already an itch.io roguelite. Also hard for kids to spell. |
| **Ghost Gunner** | Ghost + guns. | Looks free on Roblox. **Flag:** [Ghost Gunner](https://en.wikipedia.org/wiki/Ghost_Gunner) is a real machine for milling untraceable guns. Avoid. |

Also avoid: "Haunted House" (Atari has fought over that name, per
[Techdirt](https://www.techdirt.com/2016/04/21/ex-game-maker-atari-to-argue-to-us-pto-that-only-it-can-make-haunted-house-games)).
None of these searches covered trademark databases. Before you settle on one, search
[USPTO Trademark Search](https://tmsearch.uspto.gov/) for it.

**Top 3:** 1. **Spook Spire** 2. **Haunt Hop** 3. **Hauntower**. All three looked free.

**Chosen: Spire of Souls** (2026-10-26). Nothing by that name on Roblox or elsewhere; the nearest are *Spire of
Sorcery* (an unrelated RPG) and *Soul Spire* (a 2024 Apple Vision Pro puzzle game, which is why "Soul Spire" itself
was passed over). "Tower of Souls" was also considered: Roblox's "Tower of…" names are nearly all obbies, and a 1995
RPG had the name. Still to do: search [USPTO](https://tmsearch.uspto.gov/) for it before announcing.

## 2. Store description

The 1,000-character limit came from the brief. Roblox's docs don't state it, so the Creator Hub box will show the real
limit. This text is about 920 characters. Roblox's advice is to sum up the game in the first sentence
([publishing](https://create.roblox.com/docs/production/publishing/publish-experiences-and-places)).

```
Shoot a monster until it glows purple, then jump inside it and fight with its body!

Spire of Souls is a spooky cartoon bullet-hell for 1-4 players. Climb a haunted spire, possess your enemies and take down a boss on every floor.

- Possess 13 kinds of monsters, each with its own attack
- 3 floors: The Crypt, The Hollow Cathedral, The Starlit Observatory
- 3 bosses: The Crypt Keeper, The Great Bell, The Eclipse
- Upgrade cards and a ghost merchant between floors
- Unlock new guns at the Soul Forge
- Daily challenge with streak rewards
- Normal, Hard and Nightmare modes
- Fill the Hall of Souls and earn badges

PC: WASD move, mouse aim, click shoot, Space roll, E possess, Q ward, R reload
Phone: left stick moves, drag on the right side to aim and shoot, tap ROLL, POSSESS or WARD
Controller: left stick moves, right stick aims and shoots, LT roll, Y possess, LB ward, RB reload

Cartoon fun, no blood. Monsters just pop!
```

**Short version:** Shoot spooky monsters, possess their bodies, and climb the Spire of Souls with up to 3 friends.

## 3. Genre

**Shooter → PvE Shooter.** Roblox describes it as battling computer-controlled enemies with ranged weapons, which is
this game's core ([genres](https://create.roblox.com/docs/production/publishing/experience-genres)). Roblox has no
roguelike, co-op or horror genre. The runner-up is **RPG → Action RPG** (real-time combat with progression), but the
game is mostly shooting. The genre decides which Charts lists the game appears in. **It can only be changed
once every 3 months**, and Roblox may change a genre it thinks is wrong.

## 4. Badges

From `BADGES` and `awardBadge(` in `GServer.server.lua`. Badges with ID 0 don't exist yet. Create them in the Creator
Hub, then put their IDs in the table.

| Key | Name | Description (paste this) | Status |
| --- | --- | --- | --- |
| possess | Body Snatcher | Possess an enemy for the first time: weaken it until it glows purple, then jump in. | Made |
| keeper | Crypt Cleared | Defeat The Crypt Keeper, the boss of The Crypt. | Made |
| master | Untouchable | Defeat The Crypt Keeper unscathed, without taking a single hit in the fight. | Made |
| buddy | Buddy System | Defeat The Crypt Keeper with a Roblox friend in your run. | Made |
| streak | Night Owl | Beat the daily challenge 7 days in a row. | Made |
| collector | Hall of Souls | Fill the whole Hall of Souls: possess every enemy, beat every boss, find every golden enemy and earn the Unscathed trophy. | Made (1226372222953346) |
| normal | Spire Conquered | Defeat The Eclipse at the top of the spire. | **ID 0, needs making** |
| hard | Hard Conquered | Defeat The Eclipse on Hard. | **ID 0, needs making** |
| nightmare | Nightmare Conquered | Defeat The Eclipse on Nightmare. | **ID 0, needs making** |

"Untouchable" is about beating the Keeper unscathed. Never use the old "Master Round" wording (a Gungeon term). The
`master` key in the code is fine, since players never see it.

## 5. Maturity & Compliance questionnaire

You'll find it in the Creator Dashboard under Publish settings → Content rating. A game without a label is restricted
for everyone ([content maturity](https://create.roblox.com/docs/production/promotion/content-maturity)). Likely
answers:

| Question | Answer | Why |
| --- | --- | --- |
| Violence | **Yes: mild, repeated** | Roblox calls bodies that disappear at zero health "unrealistic" (mild) violence. Fights happen all the time, so it's repeated, which gives a Mild label. |
| Blood | **No** | Enemies pop or fade. |
| Fear | **Probably yes: mild** | Roblox lists "creepy-looking NPCs" and "ominous music" as mild fear. Banshees, skeletons and a dark crypt may count. Mild fear still gives a Mild label. |
| Crude humor | No | None. |
| Unplayable gambling | No | No betting or casino scenes. |
| Strong language | No | None in the game's own text. Chat is filtered by Roblox and doesn't count as your content. |
| Romantic themes | No | None. |
| Alcohol | No | Ghost Broth is soup. |
| Social hangout | No | The main activity is fighting, not chatting. |
| Free-form user creation | No | Players can't draw or write things others see. |
| Sensitive issues | No | The cathedral is a setting, not the theme. Roblox says a religious building alone doesn't need disclosing. |
| Paid random items | No | Every pass is a fixed cosmetic. |
| Paid item trading | No | No trading. |
| Media (share media, autoplay feeds, view other games' content) | No to all three | No in-game sharing tools. The scrying mirror only shows this game's own runs. |
| AI interaction | No | No generative AI. |

**Expected label: Mild.** That allows the youngest Roblox Kids accounts later on
([Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)).

**Check these yourself:** whether to answer Fear "occasional" or "repeated" (play a floor and judge). Also check that
no uploaded image or sound goes beyond cartoon level, since uploads are moderated separately. Wrong answers can get
the label replaced or the game moderated.

## 6. Launch checklist

1. **Rename the game to "Spire of Souls"** (Creator Dashboard → the game → Game details). A short subtitle is
   optional, e.g. "Spire of Souls 👻 Possess & Shoot". The game's own text already says Spire of Souls.
2. **Fill in the Maturity & Compliance questionnaire** (section 5).
3. **Set the genre** to Shooter → PvE Shooter (section 3).
4. **Paste the description** (section 2).
5. **Upload the icon**: square, 512×512, and still clear at 150×150
   ([icons](https://create.roblox.com/docs/production/publishing/experience-icons)).
6. **Upload 3 or more thumbnails**: real gameplay screenshots at 1920×1080 (16:9). Keep text away from the bottom
   edge, where player counts cover it. 2 to 5 active thumbnails switch on Roblox's thumbnail testing
   ([thumbnails](https://create.roblox.com/docs/production/publishing/thumbnails)). Try: a possession, a boss
   fight, the card pick, the lobby.
7. **Create the 4 missing badges** (section 4) and put their IDs in `BADGES`.
8. **Tip Jar pass description:** "Just a tip to support the developer. It gives no items or perks." Roblox's
   [Community Standards](https://about.roblox.com/community-standards) allow tips only when it's clear the buyer gets
   nothing (see `docs/AUDIT-2026-10-25-shop.md`).
9. **Max players: about 16.** The lobby server is now just a meeting place. Each run gets its own server of up to 4,
   so a bigger lobby doesn't make anyone wait. Roblox's matchmaking prefers fuller servers and puts friends together
   ([scoring](https://create.roblox.com/docs/matchmaking/scoring)), and a busy graveyard looks alive in screenshots
   and makes portals fill faster. Don't go above about 20. Most players are on Android phones, many with little
   memory ([test on hardware](https://create.roblox.com/docs/performance-optimization/test-on-hardware)), and every
   player in the lobby adds avatars and effects. (BLIND-SPOTS' "about 4" predates per-run servers.)
10. **Audience settings** (Audience tab): test first with Playtest → Early testers or Playtesters. Then turn on Public
    with "Friends" for a test with friends. Finally turn "Friends" off so anyone can play. Leave "exclude from
    recommendations" off
    ([publishing](https://create.roblox.com/docs/production/publishing/publish-experiences-and-places)).
11. **Requirements to publish to everyone**, per the
    [publishing page](https://create.roblox.com/docs/production/publishing/publish-experiences-and-places) today:
    - An age check: government ID if you're 18 or older, or facial age estimation if you're under 18. The page no
      longer mentions **parent verification**, so check this in the Creator Hub.
    - 2-step verification turned on.
    - **A one-time, refundable 1,000 Robux fee**, or Roblox Plus or Premium for 2 months in a row.
    - A Minimal, Mild or Moderate rating from the questionnaire.
    - **Passing the Kids and Select evaluation.** Until then, only age-checked players 16+ can play. The game needs
      250 unique plays from "highly engaged" players within 60 days, then a safety review. Track it on the Audience
      Reach dashboard ([Kids and Select](https://create.roblox.com/docs/production/publishing/kids-and-select)). Get
      friends and testers playing early.
    - Refund rules for the fee don't agree between the two pages: one says 25 highly engaged players for 60 days,
      the other says 90 days after the game becomes eligible. Read the current wording before you pay.
