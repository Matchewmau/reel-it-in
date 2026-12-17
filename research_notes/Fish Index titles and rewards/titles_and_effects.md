# Player titles with visual effects (earning, claiming, equipping, rendering)

Scope: how games (Roblox first) award titles from collection milestones, how players claim and equip them, how titles render overhead / in chat / in UI, how presentation escalates by tier, and the Roblox API and performance facts needed to build it for Reel It In (6-player servers, phones first).

Project context checked in code: `src/shared/Config/MutationIndex.luau` already defines 7 titles, lowest to highest, and the comment says "a player shows the highest one earned. Pure status: no stats ride on them. Published as the Player attribute "IndexTitle"". The 7 are: Variant Spotter (Bronze on 3 species), Mutation Hunter (Silver on 3), Prismatic Angler (Gold on 1), Titan Tamer (a Colossal of a quarter of the roster, 6 of 24), Basin Naturalist (Silver on all 24), Void Curator (Gold on half, 12), Living Legend (Gold on all 24). Today the server auto-shows the highest; there is no claim or equip step.

## 1. Which Roblox games have earnable titles, and how are they shown, claimed and equipped?

### Takeaway
The dominant Roblox pattern (Fisch, Blox Fruits) is: titles unlock automatically when a milestone is met, the player picks ONE active title from a menu or NPC, and the active title shows overhead under the name and before the name in chat. Blox Fruits explicitly does not auto-equip a new title. Nothing found shows Fisch or Blox Fruits using a "claim" button; the claim step is a design choice for us, not an observed genre norm.

### Cited Findings
- Fisch: level and fish-count milestones are awarded automatically; rod-mastery titles are tied to individual rods; others come from quests, tutorials, events and codes. "Open the Titles section in the Menu to equip an earned title." One active title at a time, switchable any time. — [Bloxodes Fisch titles wiki](https://bloxodes.com/wiki/fisch/titles)
- Fisch: the title "sits under your nametag and appears before your name in chat." — [Bloxodes Fisch titles wiki](https://bloxodes.com/wiki/fisch/titles)
- Fisch title families and counts: Player Level (27), Fish Caught (20), Rod Mastery (39), Pirate Faction (15), Miscellaneous (76), Limited Time (134), Exclusive (15), Retired Level (2), Unobtainable (2). Examples: Rookie (Level 2), Master of the Waters (Level 2000), The Clever (finish tutorial). — [Bloxodes Fisch titles wiki](https://bloxodes.com/wiki/fisch/titles)
- Fisch catch-count titles range from Novice Fisher ("Catch 3 fish") to Fish Overlord ("Catch 10,000 fish"); other titles tie to specific catches (The Hunter: a Legendary fish; Shark Slayer: a shark). Equip path on PC: Menu button, scroll to Titles, click a title, close the menu; there is no save button. After equipping, "you should be able to see the new title above your character's head." — [GamerTweak Fisch titles](https://gamertweak.com/get-equip-titles-fisch-list/)
- Fisch has bestiary-linked rewards: bobbers such as Anchor (Ocean bestiary) and Frozen (Snowcap Island bestiary); a title (Volcanic Helper) needs one of each Ashfall Event fish handed to an NPC. — [Destructoid](https://www.destructoid.com/how-to-get-all-fisch-titles-amp-bobbers/), [DroidGamers](https://www.droidgamers.com/guides/fisch-titles/) (search-result summaries; pages not fetched in full)
- One guide counts 50 unlockable Fisch titles, against several hundred in the Bloxodes list, which shows how fast the list has grown with events. — [Pro Game Guides](https://progameguides.com/?p=905995) vs [Bloxodes](https://bloxodes.com/wiki/fisch/titles)
- Blox Fruits: titles are equipped through an NPC (Title Specialist) in the Second Sea (The Cafe basement) or Third Sea (The Mansion), not from a menu; titles cannot be changed in the First Sea; "Titles are not automatically equipped to your character once you receive them"; only one title at a time; the title "will appear next to your name in the chatbox." Guides disagree on the count (156 to 177) and on the NPC name. — [search summary of Gfinity, WePC, RobloxDen, GamerJournalist guides](https://www.gfinityesports.com/roblox/blox-fruits-equip-title)
- Bee Swarm Simulator uses tiered badges instead of titles: about 155 badges in five tiers (Cadet, Hotshot, Ace, Master, Grandmaster), tied to milestones such as pollen totals, with in-game bonuses. No overhead-title evidence found. — [Bee Swarm Simulator wiki: Badges](https://bee-swarm-simulator.fandom.com/wiki/Badges) (search summary)

### Inferences
- "Highest title auto-shown" (our current design) differs from Fisch/Blox Fruits, where the player chooses. A choice matters because the most prestigious title is not always the one a player identifies with (Titan Tamer vs Basin Naturalist are different achievements, not strictly ordered in difficulty).
- A sensible hybrid for Reel It In: auto-equip a newly earned title only if it outranks the equipped one (so new players see it work), with a Titles list in the Fish Index to switch or hide. This is a design proposal, not an observed pattern.
- Fisch's "close the menu to apply" with no save button is a good friction-free equip model on phones.

### Gaps
- No reliable source found for Pet Simulator 99, Anime Defenders, Grow a Garden or Fishing Simulator title systems (searches returned only general pages). Not covered.
- No source describes visual effects on Fisch or Blox Fruits titles (colour, gradient, animation); the wiki pages list requirements only.
- No source found for a Roblox game that uses an explicit "Claim" button for titles.

## 2. How do games escalate title presentation by tier?

### Takeaway
The clearest documented escalation is Destiny 2: a base title shows in purple, the "gilded" (repeat-mastery) version in gold, with a gilding count and a gold frame on the seal. Roblox developers build tiers from colour -> UIGradient -> animated gradient -> UIStroke -> 2D particles, but no source documents a specific game's tier ladder.

### Cited Findings
- Destiny 2: "Gilded titles show under your name in gold rather than purple, along with a count of how many times you've gilded that title." — [TheGamer, Dredgen gilding guide](https://www.thegamer.com/destiny-2-gilding-dredgen-title-guide/) (search summary)
- Destiny 2 Season 13 added "a new border around the Seal in the Triumphs UI, and a pip tracking how many times in your career that you've gilded a given Title"; gilding adds a golden frame around the seal. — [GameRant, Season 13 gilding](https://gamerant.com/destiny-2-season-13-title-gilding/); [Mein-MMO](https://mein-mmo.de/en/destiny-2-will-finally-give-you-more-opportunities-to-show-off,640508) (search summaries)
- Destiny 2: gilding is a second set of seasonal objectives on a title already earned; once per season per title; gildable titles include Glorious, Iron Lord, Deadeye, Flawless, Conqueror and Dredgen. — [Destinypedia: Triumph](https://www.destinypedia.com/Triumph) (search summary)
- Destiny 2 published rarity: Chronicler 8.3%, Enlightened about 6.4%, Omen 4.9% of recorded players (Warmind.io data, date not stated, treat as stale). — [Mein-MMO title ranking](https://mein-mmo.de/en/all-18-titles-of-destiny-2-in-ranking-how-rare-is-yours,471780/2)
- Roblox community effect modules offer UIGradient and UIStroke effects for nametags; the EZVisualz author advises hiding "all effects that are not directly visible to the user" and limiting effects to about 3 screen components (the nametag elements). A commenter reported 5-10 KB/s receive bandwidth and "a lot of performance" with that module. — [DevForum: EZVisualz](https://devforum.roblox.com/t/ezvisualz-uigradient-and-uistroke-effects-made-easy/2470313?page=2) (search summary)
- One nametag author sizes in Offset plus a UIScale (1/1080 x the smaller viewport side) partly so 2D particle effects (a module that works in Offset) scale with the tag. — [DevForum: A short guide to making better nametags](https://devforum.roblox.com/t/a-short-guide-to-making-better-nametags/3631058)

### Inferences
- A ladder that fits our 7 titles and the existing rarity palette (Uncommon green, Rare blue, Epic purple, Legendary orange, Mythic rose-magenta with prismatic rim; Coral reserved for alerts):
  1. Variant Spotter: plain colour text (one solid colour, no stroke).
  2. Mutation Hunter: solid colour + thin UIStroke.
  3. Prismatic Angler: static 2-3 stop UIGradient.
  4. Titan Tamer: static gradient + a small icon (Colossal mark) beside the text.
  5. Basin Naturalist: slowly animated gradient (Offset sweep, period >= 3 s).
  6. Void Curator: animated gradient + stroke + a soft glow frame (ImageLabel behind the text), dark Void palette (matches the Void-Touched mutation badge 60,40,80 with a light rim).
  7. Living Legend: prismatic animated gradient (the Mythic UI rim treatment) + 1-2 slow 2D sparkles per second.
  Each step adds one new kind of feedback, the same principle the project already used for rod finishes.
- Destiny's "gilded count" idea maps onto our tiers if titles are ever repeatable (for example per Tide run); not needed now.
- Showing the title's requirement and earn rate on inspect (Destiny shows the seal and its triumphs) is what makes it read as prestigious; we can show the requirement and the player's own progress, and, once there is data, the share of players who hold it.

### Gaps
- No source gives a concrete, documented tier-by-tier effect ladder from a named Roblox game.
- No current percentage data for Destiny gilded titles.

## 3. Non-Roblox references: what makes a title feel prestigious?

### Takeaway
WoW and Destiny both let players earn many titles but display one at a time, chosen from a list. Destiny adds visible rarity (colour change on mastery, a count) and a seal page that shows the requirement.

### Cited Findings
- World of Warcraft: "while a character may have earned multiple titles, only one can be displayed at a time"; the title is set in the Titles tab of the character info frame and appears before or after the name; most titles come from achievements. — [Warcraft Wiki: Titles](https://warcraft.wiki.gg/wiki/Titles) (search summary)
- WoW players reported the selected title sometimes showed only on mouseover instead of above the character (a display setting or bug; no official cause found). — [Blizzard EU forums](https://eu.forums.blizzard.com/en/wow/t/where-are-the-titles-above-our-characters/445661) (search summary)
- Destiny 2 seals are found in the Journey menu as of Lightfall; base and gilded versions reward separate title colours and seal symbols. — [Destinypedia: Triumph](https://www.destinypedia.com/Triumph); [Sportskeeda Conqueror guide](https://widgets.sportskeeda.com/mmo/destiny-2-conqueror-seal-guide) (search summaries)

### Inferences
- Prestige comes from (a) scarcity that others can see, (b) a requirement anyone can look up, and (c) a visual difference you can read at a glance (colour shift). Tapping another player's title to see "Gold on all 24 species" serves (b) cheaply.

### Gaps
- Apex/Valorant player cards and Genshin namecards were not researched (search budget); no sourced findings.

## 4. Roblox implementation facts

### Takeaway
Overhead: a client-built BillboardGui on each character's head with a capped MaxDistance; size the tag so it does not balloon with distance. Chat: a client `TextChatService.OnIncomingMessage` callback that reads a replicated attribute and prepends rich-text `PrefixText` (must not yield); gradients in chat need `OnChatWindowAdded` + `ChatWindowMessageProperties.PrefixTextProperties` with a cloned UIGradient, because rich text cannot do gradients. Fixed developer-written title names do not need TextService filtering.

### Cited Findings
BillboardGui
- Class: "A container for GuiObjects that renders in 3D space facing the camera." — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- MaxDistance default `inf`: "how far from the camera the BillboardGui will be displayed before it stops rendering"; 0 also means no limit. — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- AlwaysOnTop default `false`: "whether the BillboardGui will always render on top of other 3D objects." — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- Size: "the scale components of this property set the billboard's stud size in 3D space" (scale = world studs, so it shrinks on screen with distance; offset = pixels, constant on screen). — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- StudsOffset is relative to camera orientation; StudsOffsetWorldSpace is relative to global axes. — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- LightInfluence (0-1) controls how much environmental lighting affects it; Brightness (default 1) scales its light when LightInfluence is 0. — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md)
- PlayerToHideFrom: "Used by scripts to hide the BillboardGui from a specific player." ClipsDescendants default `true`. DistanceLowerLimit / DistanceUpperLimit are deprecated. — [BillboardGui reference](https://create.roblox.com/docs/reference/engine/classes/BillboardGui.md); [class page](https://create.roblox.com/docs/reference/engine/classes/BillboardGui)
- The docs state BillboardGui appearance is cached until a descendant is added/removed or a property changes, so animating a gradient property every frame forces re-rendering. Roblox staff in a bug report: "there is some performance overhead to using BillboardGui." — [search summary citing BillboardGui docs and a DevForum bug report](https://devforum.roblox.com/t/billboard-gui-causing-fps-lag/3542255)
- Scale-sized billboards make text and strokes "look weird"; UIStroke thickness does not scale with the billboard, so strokes "get larger depending on how close or far you are"; constantly changing UIStroke thickness is described as expensive (no measurements). Workaround: Offset size + UIScale = smaller viewport side / 1080. — [DevForum: better nametags](https://devforum.roblox.com/t/a-short-guide-to-making-better-nametags/3631058)
- Proximity fade-in instead of MaxDistance pop: poll distance every ~0.1 s and tween only on state change; a per-billboard magnitude check is "probably negligible unless there are thousands." No staff reply, no benchmarks. — [DevForum: Optimizations for BillboardGui animations](https://devforum.roblox.com/t/optimizations-for-billboardgui-animations/4912691)

Default name display
- `HumanoidDisplayDistanceType.None` hides both name and health bar in every case. Community workarounds to hide only the name: `Subject` with `NameDisplayDistance = 0`, or a blank `DisplayName` (not officially confirmed). — [Character name/health display docs](https://create.roblox.com/docs/characters/name-health-display); [DevForum thread](https://devforum.roblox.com/t/how-do-i-hide-the-player-nametag/1047286) (search summary)

TextChatService chat tags
- Official sample: server sets a player attribute on join; a LocalScript sets `TextChatService.OnIncomingMessage`, checks `message.TextSource`, looks up the player, and returns a `TextChatMessageProperties` with `PrefixText = "[VIP] " .. message.PrefixText`; returning nil leaves the message unchanged. — [Assign chat tags](https://create.roblox.com/docs/chat/examples/group-chat-tags)
- Text chat callbacks must not yield; querying group membership inside `OnIncomingMessage` "may cause chat to hang", so cache data first (attribute). — [Assign chat tags](https://create.roblox.com/docs/chat/examples/group-chat-tags)
- `TextChatMessageProperties` overrides PrefixText / Text / Translation and is "useful for customizing the appearance of a message with rich text tags"; empty strings are ignored. — [TextChatMessageProperties](https://create.roblox.com/docs/reference/engine/classes/TextChatMessageProperties.md)
- Rich text does not support gradients. The official "Gradient User Name Colors" sample uses `TextChatService.OnChatWindowAdded`, sets `properties.PrefixTextProperties = chatWindowConfiguration:DeriveNewMessageProperties()` and parents `gradient:Clone()` to `PrefixTextProperties`; it applies only when `message.TextSource` exists. This affects the chat window only; bubble chat is customised separately. — [Customize the chat window](https://create.roblox.com/docs/chat/chat-window); [ChatWindowMessageProperties](https://create.roblox.com/docs/reference/engine/classes/ChatWindowMessageProperties.md); [DevForum announcement: UI Gradient in TextChatService](https://devforum.roblox.com/t/channel-tabs-ui-gradient-now-available-in-textchatservice/3249560) (search summary)
- Because the callback runs on each client, a tag set only by local logic is visible only to that client; an exploiter changing their own tag only sees it themselves. Drive tags from a server-set, replicated attribute. — [DevForum threads (search summary)](https://devforum.roblox.com/t/textchatservice-relies-on-client/2089923)

Filtering
- "Players can't alter it, and static text you write yourself doesn't need text filtering." Player-written text must be filtered before display; filtering alone is "required, but it isn't sufficient" for editable text. — [Chat system guidelines](https://create.roblox.com/docs/chat/guidelines)
- Roblox may remove an experience that does not filter text it is required to filter; filtering is `TextService:FilterStringAsync()` on the server. — [Text filtering](https://create.roblox.com/docs/ui/text-filtering) (search summary)

### Inferences
- Our title names are fixed strings in `Config/MutationIndex.luau`, so no filtering is needed, provided the overhead tag never includes custom player text. The player's own name comes from Roblox (DisplayName) and is already moderated by Roblox; this is an inference, not a quoted rule.
- Reuse the `IndexTitle` attribute (already server-set) as the chat-tag source; the callback reads `player:GetAttribute("IndexTitle")` and a local lookup table of colours. Non-yielding by construction.
- If a player chooses a title, store the choice server-side and publish it through the same attribute, so every client renders the same thing (matches the project rule that others' visuals come from replicated attributes).
- Use `LightInfluence = 0` so the tag stays readable at night and in the Ember Grotto grade (inference from the property's definition).
- AlwaysOnTop is a trade-off: readable through foliage but drawn through walls; the project already notes `screen_capture` does not draw AlwaysOnTop billboards, so test with it off.

### Gaps
- Defaults for Size / StudsOffset / LightInfluence were not stated on the fetched reference.
- No official statement on whether `OnChatWindowAdded` may yield.
- No official source on title tags being allowed or disallowed by policy; nothing found suggests they are restricted, and the official docs ship a tag sample.

## 5. Performance and mobile budget for animated overhead titles

### Takeaway
No published benchmark gives a safe number of animated BillboardGuis; sources agree cost scales with how many tags change properties each frame, so cull by distance and visibility and throttle animation. In a 6-player server at most 5 other tags are ever visible, which is small.

### Cited Findings
- Effects module author: hide effects not directly visible, keep to about 3 components per nametag. — [DevForum: EZVisualz](https://devforum.roblox.com/t/ezvisualz-uigradient-and-uistroke-effects-made-easy/2470313?page=2) (search summary)
- One user ran a rainbow name tag in a 24-player server with TweenService and saw no performance issues (anecdotal, low count). — [DevForum: looping rainbow colour](https://devforum.roblox.com/t/best-way-to-make-a-looping-rainbow-color/531368) (search summary)
- BillboardGui re-renders when a property changes; staff confirm BillboardGui has some performance overhead. — [DevForum bug thread](https://devforum.roblox.com/t/billboard-gui-causing-fps-lag/3542255) (search summary)
- Changing UIStroke thickness repeatedly is described as costly. — [DevForum: better nametags](https://devforum.roblox.com/t/a-short-guide-to-making-better-nametags/3631058)

### Inferences
- Budget proposal: at most 6 title billboards (5 others + optional own), each with at most one animated UIGradient (Offset or Rotation tweened, never UIStroke thickness), animation updated from one shared loop at 15-30 Hz rather than per-tag RenderStepped, paused when off-screen or past ~60-80 studs, and static under the project's Low VFX profile. Reuse `Visual/Lod` (low-end profile, frustum test) and the FinishFx pattern of fading others' effects with distance.
- Sparkle particles (top tier only) should be 2D ImageLabels in the billboard, 1-2 per second, not 3D ParticleEmitters, to stay inside the existing per-player particle budget (`Config/FinishFx` caps 25 particles/s per player).
- Profile with MicroProfiler scopes (`RII.*`) on the phone presets before shipping; no source gives device numbers.

### Gaps
- No benchmark of UIGradient Offset tweening cost on mobile; no Roblox official guidance on a BillboardGui count limit.

## 6. Accessibility and safety

### Takeaway
Keep every title animation well under 3 flashes per second (WCAG 2.3.1, Level A), avoid saturated red transitions, and never rely on colour alone (the title text itself carries the meaning).

### Cited Findings
- WCAG 2.3.1: content must not flash more than three times in any one-second period unless below the general and red flash thresholds. — [W3C Understanding SC 2.3.1 (WCAG 2.2)](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html)
- Red flash is a separate, stricter test: a pair of opposing transitions involving saturated red (R/(R+G+B) above a cutoff in WCAG 2.2). General flash: opposing relative-luminance changes of 10% or more where the darker state is below 0.80. — [W3C Understanding SC 2.3.1](https://www.w3.org/WAI/WCAG22/Understanding/three-flashes-or-below-threshold.html) (search summary)
- Simplified brightness guide: about 20 cd/m2 for general flashes and 6 cd/m2 for red flashes (simplification; use the normative definitions). — [BC Gov digital accessibility: physical reactions](https://digital.gov.bc.ca/design/wcag/physical-reactions) (search summary)

### Inferences
- Gradient sweeps at a 3-6 s period and sparkles at 1-2 per second are far from the 3 Hz limit; avoid alternating bright/dark pulses on the whole tag. This matches the project's existing rule (loops at 1 Hz or slower, red share under 0.8 for rod finishes).
- Keep red off titles (Coral is the project's alert colour); the Living Legend prismatic gradient should keep saturated red out of its stops or keep it a small share.
- Offer a setting to hide other players' titles or their animation (Low VFX already exists); include the title name as text in UI so colour never carries meaning alone.

### Gaps
- No Roblox-specific photosensitivity policy found beyond general guidance.
