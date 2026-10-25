# Blind spots, 2026-10-25

Mistakes we might be making without knowing it, checked against Roblox's own docs and other sources. Three
researchers covered Roblox platform facts, the Enter the Gungeon naming risk, and common launch mistakes. Anything
not confirmed by an official source is marked *unconfirmed*. Not legal advice.

## Confirmed, worst first

1. **Weak phones.** Roblox says Android is about 65% of a typical game's players, and 60% of those phones have only
   2–4 GB of memory ([test on hardware](https://create.roblox.com/docs/performance-optimization/test-on-hardware)).
   The game has no way of scaling effects down (checked in GClient: nothing reads the quality level), and every
   cosmetic bullet adds a halo and a sparkle emitter. Games can't read the real graphics level (`SavedQualityLevel` is
   "Automatic" for most players), so effects should scale by measured frame rate. Roblox's suggested test is 10–15
   minutes on a low-end device, watching for overheating slowdowns.
2. **The first three minutes.** Roblox's recommendations count first plays that end within 60 s, and within 61–180 s,
   against a game ([discovery](https://create.roblox.com/docs/discovery)). A new player starts in a big lobby and has to
   walk to a portal before anything happens.
   - *Corrected:* long runs are **not** the problem. Games averaging 25+ minute sessions keep players better
     (GameAnalytics, correlation only), and playtime counts in the game's favor up to 60 minutes a day.
3. **Never played as a newcomer.** The creator owns every pass, has the DEV tools, and their Studio save has unlocks.
4. **Never played with two people.** It's a co-op game. Studio can run a local server with up to 8 test players
   (Testing modes → Server & Clients, [docs](https://create.roblox.com/docs/studio/testing-modes)). Playing together is
   also a ranking signal ("intentional co-play days").
5. **Gungeon names.** Devolver Digital holds "ENTER THE GUNGEON" as a registered trademark for games
   (Reg. 8511688, Oct 2026 per [Trademarkia](https://www.trademarkia.com/enter-the-gungeon-99724916); not confirmed
   on the USPTO's own site). Names and mechanics aren't protected by copyright, but distinctive names and look are.
   Roblox acts on trademark complaints with a takedown and no counter-notice
   ([DMCA guidelines](https://create.roblox.com/docs/production/publishing/dmca-guidelines)). No takedowns by Devolver
   were found.
   - **Rename:** the Rad Gun, with its NOICE/COOL/RAD/WACK words and sunglasses-smiley bullets (medium-high risk; the
     active reload itself is fine); Master Round (medium-high); Trick Gun (medium).
   - **Fine to keep:** Vulcan Cannon (a real weapon name), Wards, the original models. Tweak the stats copied from
     the wiki so they're not one-to-one.
   - **Title:** never use "Gungeon". "Enter" is legally fine but a poor title: generic, buried in search, and it
     invites the comparison.
6. **One run per server, and servers fill up.** Roblox's matchmaking strongly favors putting friends together, and it
   also favors fuller servers ([scoring](https://create.roblox.com/docs/matchmaking/scoring)). With one run per server,
   everyone beyond a run's group waits. Lower the max players (about 4), or later give each party its own reserved
   server ([teleports](https://create.roblox.com/docs/projects/teleport)).
7. **A friend who joins mid-run lands alone in the lobby.** They can only watch. Invite prompts are worth having (6x
   more inviters, per a Roblox DevForum post); the game only shows one while you stand alone at a portal.

## New: steps on the Creator Hub before going public

- **The Maturity & Compliance questionnaire.** A game without a label is restricted for everyone. Cartoon combat
  with no blood should come out "Mild" ([content maturity](https://create.roblox.com/docs/production/promotion/content-maturity)).
- **Publishing to everyone needs** ID or parent verification, 2-step verification, and either a 1,000 Robux
  refundable fee or 2 months of Roblox Plus ([publishing](https://create.roblox.com/docs/production/publishing/publish-experiences-and-places)).
- **Thumbnails.** A custom one is required for recommendations; 2 or more turn on thumbnail testing (8.5% more plays
  on average) ([thumbnails](https://create.roblox.com/docs/production/publishing/thumbnails)).
- **Genre.** It can only be changed once every 3 months, and it decides which charts the game is in
  ([genres](https://create.roblox.com/docs/production/publishing/experience-genres)).
- **Beta mode gets no recommendations.** A friends-only or beta launch is for testing, not for growth. "Even a small
  number of people playing" can get a public game considered ([discovery](https://create.roblox.com/docs/discovery)).

## Smaller, for later

- **Accessibility:** over 5% of people are colorblind; check enemy and player bullets apart in grayscale. Offer music
  and sound volume separately (there's only a music mute). Consider a toggle for flashing effects
  ([accessibility](https://create.roblox.com/docs/production/publishing/accessibility)).
- **Auto-translate** only learns text it has seen during play.
- **Metrics:** fix day-1 retention and session time first; benchmarks need 100+ daily players. Hold off on ads until
  then ([retention](https://create.roblox.com/docs/production/analytics/retention)).

## Already handled

- The remotes check their inputs and have cooldowns (audits of 2026-10-22 and 2026-10-25).
- Player bullets on the server are plain numbers rather than parts, and enemy bullets are drawn on each player's screen.
  (Still: no published server has had a real boss fight yet.)
- Shop prices come from Roblox (fixed today).
