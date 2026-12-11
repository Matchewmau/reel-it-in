# HUD accessibility and usability: decluttering with pop-ups while keeping onboarding visible

Context: Reel It In (Roblox, phone-heavy, young players). Current HUD shows a full Active Quests sidebar at all times. Plan: a Quests button opens a pop-up, the beginner guide step stays pinned, odds move into an Odds pop-up.

## 1. What accessibility guidelines say about HUD clutter, objective reminders, memory, text size, touch targets and modals

### Takeaway
The guidelines do not require objectives to be on screen at all times. They require that the current objective can always be recalled: "permanently displayed, on player request, or triggered automatically". Separately, they push for minimal, context-relevant HUDs, large touch targets (44 pt / 48 dp / about 9.6 mm on phones) and modals that are short, consistent and always dismissible with the same input used to open them. A pinned guide step plus an on-demand Quests pop-up fits all of these.

### Cited Findings
**Objective reminders and memory (Game Accessibility Guidelines, GAG)**
- GAG (Cognitive, Intermediate): "Indicate / allow reminder of current objectives during gameplay." Its rationale is that players lose track of what they are doing, which is hard for any player and especially for people with memory impairments or long breaks between sessions. — [GAG: objective reminders](https://gameaccessibilityguidelines.com/indicate-allow-reminder-of-current-objectives-during-gameplay/)
- The same guideline allows the reminder to be "permanently displayed, on player request, or triggered automatically", for example after a long time without progress toward the objective. It quotes a player with carpal tunnel syndrome who, after resuming, "didn't remember what my current micro-objective was". Examples cited: Assassin's Creed Syndicate and Doom wayfinding, Skyrim objective summary. The page does not discuss the HUD-clutter trade-off. — [GAG: objective reminders](https://gameaccessibilityguidelines.com/indicate-allow-reminder-of-current-objectives-during-gameplay/)
- Related GAG items (with tiers):
  - "Indicate / allow reminder of controls during gameplay" (Intermediate)
  - "Include contextual in-game help / guidance / tips" (Intermediate)
  - "Include interactive tutorials" (Basic)
  - "Allow all narrative and instructions to be replayed" (Advanced)
  - "Provide an option to turn off / hide all non interactive elements" (Advanced)
  - "Use simple clear text formatting" (Basic)
  - "Ensure no essential information is conveyed by a fixed colour alone" (Basic)
  - "Allow players to progress through text prompts at their own pace" (Basic)
  - "Avoid any sudden unexpected movement or events" (Advanced)
  - "Provide an option to turn off / hide background movement" (Intermediate)
  - "Allow interfaces to be resized" / "rearranged" (Intermediate)

  — [GAG full list](https://gameaccessibilityguidelines.com/full-list/)

**Touch targets**
- GAG (Motor/Vision, Basic): "Ensure interactive elements / virtual controls are large and well spaced, particularly on small or touch screens."
  - It cites research giving 2.4 cm as the ideal touch-screen target, impractical on phones, so it recommends 0.96 cm (about 9.6 mm) for phones.
  - These are minimums, not targets: players with reduced accuracy or low vision may need more.
  - Buttons placed close together should be made larger to compensate.

  — [GAG: large, well-spaced elements](https://gameaccessibilityguidelines.com/ensure-interactive-elements-virtual-controls-are-large-and-well-spaced-particularly-on-small-or-touch-screens/)
- Platform minimums:
  - Google: interactive controls at least 48x48 dp; the visible element can be smaller if the tappable area is 48 dp.
  - Apple: 44x44 pt.
  - WCAG 2.1 SC 2.5.5 (AAA): 44x44 CSS px.
  - A commonly cited spacing is 8 dp/pt between targets (secondary source).

  — [Google Accessibility help: Touch target size](https://support.google.com/accessibility/android/answer/7101858); [W3C mobile a11y TF: target size](https://www.w3.org/WAI/GL/mobile-a11y-tf/wiki/Proposed_SC_Target_Size)

**Text size**
- GAG (Basic): "Use an easily readable default font size."
  - Small text is a common complaint, from medical causes (long-sightedness) and situational ones (small phone screens).
  - Small text is also harder for dyslexic readers, because letter shapes are less distinct at small pixel sizes.
  - Best: let players choose the size. Fallback: a large default.
  - The only number given is 28 px at 1080p for TV (from Amazon's 10-foot UI guidance), described as a floor. No mobile minimum is given.

  — [GAG: readable default font size](https://gameaccessibilityguidelines.com/use-an-easily-readable-default-font-size/)

**Navigation, modals, consistency (Xbox Accessibility Guidelines, XAG 112: UI navigation)**
- XAG 112 requires:
  - Navigation order that is logical and consistent across the whole game.
  - UI fully navigable by controller and keyboard digital input alone.
  - Repeated components in the same relative place and order on every screen.
  - Focus order that follows the meaning of the UI, or else the visual layout.
  - Linear menus that wrap from last item to first. 2D grids need not wrap.
  - "Persistent links back to the main menu screen or the initial interactive screen on all submenus". Example: Sea of Thieves' consistent "B" to go back, always prompted bottom-left.
  - "If focus can be moved to a UI element… focus can be moved away from that element by using the same input."
  - Its impact table lists "casual players, younger players" among those helped.

  — [XAG 112 (Microsoft Learn archive, now on docs.xbox.com)](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/112)
- XAG 112 also asks for more than one way to find content in large sets of information (bestiaries, quest logs, inventories), for example tabs plus search. — [XAG 112](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/112)

**Modals (Apple Human Interface Guidelines, Modality)**
- "Present content modally only when there's a clear benefit… use modality only when it helps people focus or make choices." — [Apple HIG: Modality](https://developer.apple.com/design/human-interface-guidelines/modality)
- "Aim to keep modal tasks simple, short, and streamlined." A modal that is too complicated makes people "lose track of the task they suspended", especially "if the modal view obscures their previous context". — [Apple HIG: Modality](https://developer.apple.com/design/human-interface-guidelines/modality)
- "Always give people an obvious way to dismiss a modal view", following platform conventions. "Let people dismiss a modal view before presenting another one", and never show more than one alert at a time. — [Apple HIG: Modality](https://developer.apple.com/design/human-interface-guidelines/modality)
- Material Design 2: a dialog may be dismissed by a Cancel button, the Escape key, tapping the scrim (Android, iOS) or the Android Back button. M1 allows disabling dismissal when a choice is required. I could not fetch the official M3 page; a Material Web library README says M3 alert dialogs are not scrim-dismissible. — [Material 2 dialogs](https://m2.material.io/components/dialogs); [Material 1 dialogs](https://m1.material.io/components/dialogs.html)

**Roblox's own guidance**
- Roblox's UI/UX design page:
  - Prioritize by a "Hierarchy of Information".
  - "Irrelevant elements can cause confusion and distraction."
  - Minimalism matters most on mobile, where "small screens can easily get overwhelmed with excessive buttons, screens, and text".
  - Show only contextually relevant controls.
  - Dialog close buttons go top-right by convention (square, red, white X).
  - Gray means unusable, a lock icon means locked.
  - Keep steps low for common tasks.
  - Younger players skew to mobile/tablet.
  - Test HUD layouts with Experiments.

  — [Roblox Creator Hub: UI/UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- Roblox's accessibility page:
  - `GuiService.PreferredTextSize`: Medium (default), Large, Larger or Largest. `TextScaled` elements ignore it. `AutomaticSize`, `TextWrapped` and `TextService:GetTextSize()` respect it.
  - `GuiService.PreferredTransparency`: multiply each element's `BackgroundTransparency` by it.
  - `GuiService.ReducedMotionEnabled`: when true, reduce or remove UI tweens, either with a zero-length `TweenInfo` or a fade (`CanvasGroup.GroupTransparency`) instead of movement.
  - Pair colour with symbols (more than 5% of people have some colour blindness).
  - Pair sound cues with visual ones.
  - No numeric contrast or size minimums are given.

  — [Roblox Creator Hub: Accessibility](https://create.roblox.com/docs/production/publishing/accessibility)

### Inferences
- Moving the full Quests list into a pop-up complies with GAG as long as a reminder of the current objective stays reachable. Pinning the guide step means beginners never need recall or an extra tap; that is the "permanently displayed" option, used where memory load is highest.
- After the guide, the Quests button is the "on player request" option. An automatic nudge after a long stretch without progress would cover the third GAG mode.
- Apple's "lose track of the suspended task" warning suggests the Quests and Odds pop-ups should be light (a sheet or panel that leaves the scene partly visible), single-purpose, and never stacked: opening Odds from inside Quests should replace it, not sit on top.
- The pinned guide chip and the Quests button must meet the 44 pt / 48 dp floor after `Kit.AutoScale` on the smallest phone. That fits the project's `Kit.Compact.ButtonHeight` rule.
- Text in the pinned chip should use `AutomaticSize`/`TextWrapped` rather than `TextScaled`, so it respects `PreferredTextSize`.

### Gaps
- No primary-source numeric minimum font size for phones (GAG gives only the TV figure). Apple and Material type scales were not fetched.
- The official Material 3 dialog and badge pages render client-side and could not be fetched. Scrim-dismiss guidance comes from M2/M1.
- AbleGamers' Includification and the Microsoft/Apple game-specific HUD guidance were not reviewed, for lack of time.

## 2. Onboarding evidence: pinned first objectives, next-step indicators, when to fade the tracker, retention

### Takeaway
Roblox's own onboarding guidance says to keep short-, mid- and long-term goals visible in the UI or world as ongoing reminders. The strongest controlled study (Andersen et al., CHI 2012, more than 45,000 players) found that:
- tutorials matter only for complex or unfamiliar mechanics;
- context-sensitive (just-in-time) instruction beats up-front instruction where tutorials matter at all;
- forcing or blocking players adds nothing;
- an on-demand help button can reduce engagement.

That supports pinning the current step in context, rather than hiding beginner guidance behind a button.

### Cited Findings
- Roblox defines the FTUE as "the first few minutes of gameplay that new players experience", measured by Day 1 retention and the Player Funnel. It says to teach controls and the core loop ("what to do and why"), keep early progression thresholds low, and give starter items. — [Roblox Creator Hub: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Roblox: show short-, mid- and long-term goals "in visible places", in the world or UI, as ongoing reminders. End onboarding with deliberate "moments of joy". A/B test individual tutorial steps (example: shorter dialogue versus a guided arrow) by completion rate. — [Roblox Creator Hub: Onboarding](https://create.roblox.com/docs/production/game-design/onboarding)
- Andersen et al. (CHI 2012): eight tutorial designs in three games (Refraction, Hello Worlds, Foldit), more than 45,000 players. Tutorials increased play time by up to 29% in the most complex game (Foldit) but "did not significantly improve player engagement in the two simpler games". — [Andersen et al. 2012, PDF](https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf)
- Context-sensitivity: in Foldit, context-sensitive tutorials led to 40% more levels and 16% longer play than context-insensitive ones. There was no effect in Refraction, and about 2% lower return rate in Hello Worlds. — [Andersen et al. 2012](https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf)
- Freedom: blocking (forced) versus non-blocking context-sensitive tutorials showed no meaningful difference ("no evidence supporting the practice of restricting player freedom"). — [Andersen et al. 2012](https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf)
- On-demand help:
  - With no other tutorial, a help button gave about 12% longer play in Foldit.
  - In Hello Worlds, players returned about 3% less often.
  - In Refraction, players completed 12% fewer levels and played 15% less time.
  - Only 31% of Refraction players with the button ever used it.
  - Possible explanations the authors give: available help reduces effort, or players click help only when already frustrated.

  — [Andersen et al. 2012](https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf)
- Authors' conclusion: "players seem to learn more from exploring than from reading text". Design early levels to maximize experimentation. — [Andersen et al. 2012](https://grail.cs.washington.edu/projects/game-abtesting/chi2012/chi2012.pdf)
- Celia Hodent's GDC 2016 talk "The Gamer's Brain, Part 2: UX of Onboarding and Player Engagement" covers onboarding pitfalls and "active tutorials" based on how the brain learns. Only the course listing was found, not the slides or transcript. — [Class Central listing of the GDC talk](https://classcentral.com/course/youtube-the-gamer-s-brain-part-2-ux-of-onboarding-and-player-engagement-158058)

### Inferences
- Reel It In's guide is a chain of actions (catch, place, sell, gacha, expand), not complex mechanics to read about. The evidence favours a pinned one-line "current step + one-tap action" in context, over text panels or a help button the player must open.
- Hiding the beginner step behind the Quests button would turn contextual guidance into on-demand help, the condition that hurt engagement in two of three games.
- Fade-out rule: GAG and Roblox both treat goal reminders as ongoing, so once the guide completes the pinned slot should become a compact "next goal" line (the project's NEXT GOALS) or collapse into the Quests button, not disappear. This is an inference; no source gives a timing for removing a tracker.

### Gaps
- No primary quantitative study found on when to fade out a tutorial objective tracker, or on pinned trackers versus quest-log-only and their effect on D1 retention.
- No Roblox-published retention benchmark for tutorial completion.
- Hodent's specific claims (book or slides) could not be verified from primary text.

## 3. HUD clutter evidence, progressive disclosure, notification badges, and age-appropriate design

### Takeaway
Empirical HUD research finds that task relevance and player expertise matter more than HUD presence. A permanent HUD can aid understanding, but players dislike overcrowding. This supports keeping core-loop information (gold, CAST, current step) persistent and moving secondary lists (full quests, odds) behind disclosure.

For badges and urgency, the UK Children's Code (ICO) warns against nudges and time-limited offers aimed at children. Dark-pattern research names temporal and monetary manipulation. A claimable-reward badge should therefore be factual (a dot or count backed by text), never a countdown or false scarcity.

### Cited Findings
- Caroux & Isbister (two experiments): "displaying a permanent HUD within the visual interface may improve the understanding of this environment by players"; composition and spatial organization particularly influence player experience. — [Caroux & Isbister, IJHCS preprint](https://hal.archives-ouvertes.fr/hal-01455547/file/Caroux&Isbister-IJHCS-InPress-PrePrint.pdf)
- A human-factors study (Behaviour & Information Technology, 2022; four experiments) found performance and experience changed mainly when HUD elements tied to the core task were manipulated, with experts most affected. Taken from the search-result summary; the full text was not read. — [Taylor & Francis, BIT 2022](https://informahealthcare.com/doi/abs/10.1080/0144929X.2022.2081609)
- In MacKenzie et al. (FPS displays), diegetic ammo displays performed best while health worked better on the HUD. Participants fired 35% fewer shots after running out of ammo with the best display than with the worst. The York paper cites Llanos and Jørgensen: players get annoyed when HUDs show excessive information. — [York University, EC 2018](https://www.yorku.ca/mack/ec2018.html); [GEM 2015 HUDs](https://www.csit.carleton.ca/~rteather/pdfs/GEM2015_HUDs.pdf)
- Iacovides et al. compared Battlefield 3 with and without its HUD for novices and experts. Expertise changed how the HUD affected involvement and sense of control. — [UCL, Iacovides et al.](https://discovery-pp.ucl.ac.uk/1470398/1/chip0179-iacovidesA.pdf)
- Bonn study: 30 Game-of-the-Year nominees plus a within-subject study (N = 59) of perceived minimalism, clarity and preference. This measures perception, not cognitive load. — [Bonn, "Toward Minimalist HUDs?"](https://bonndoc.ulb.uni-bonn.de/xmlui/handle/20.500.11811/14207?show=full)
- UK Children's Code (ICO) Standard 13, nudge techniques: nudges are "design features which lead or encourage users to follow the designer's preferred paths". Do not use them to push children toward weaker privacy. Age-banded advice includes nudging 10-12 year olds toward wellbeing (breaks, pause-and-save). — [ICO Standard 13](https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/13-nudge-techniques/)
- The ICO's games-designer tips (summarized from search results; the page returned 403 to direct fetch) flag time-limited or one-time offers aimed at children as a risk and recommend positive nudges in the child's best interest. — [ICO: Top tips for games designers](https://ico.org.uk/for-organisations/childrens-code-hub/top-tips-for-games-designers-how-to-comply-with-the-children-s-code)
- Zagal, Björk & Lewis (FDG 2013), "Dark Patterns in the Design of Games", define temporal, monetary and social-capital dark patterns. Deterding et al. (DiGRA 2020) critique the framework. — [Zagal et al. 2013, PDF](https://gup.ub.gu.se/file/101018); [Deterding et al., DiGRA 2020](https://eprints.whiterose.ac.uk/156460/1/DiGRA_2020_paper_189.pdf)
- Badge conventions from secondary and other design systems (I could not fetch the official Material 3 badge page):
  - Material 3 has a small dot badge and a large numeric badge, with overflow truncated (for example "99+"). This comes from a secondary source.
  - Other systems cap counts at 999+.
  - When colour signals badge status, add visible or visually hidden text.
  - A truncated "max+" value is what gets announced, so surface the exact number elsewhere if it matters.

  — [Red Hat design system: badge](https://ux.redhat.com/elements/badge/guidelines); [Temenos: badge usage](https://developer.temenos.com/uux/docs/components/badge/usage); [Vuetify badge](https://0.vuetifyjs.com/systems/emerald/badge)

### Inferences
- Progressive disclosure fits the evidence. Keep persistent what the core task needs every few seconds: gold, CAST, reel bar, pinned guide step. Put behind a button what is consulted occasionally: the full quest list, odds tables, leaderboards.
- Because experts and novices react differently, the pinned guide step suits novices, and the collapsed post-guide state suits experienced players.
- Quests badge:
  - A dot or small count meaning "reward ready / quest complete", cleared when the pop-up is opened or the reward claimed.
  - Paired with a non-colour cue (icon change or "!" plus text inside the pop-up), per GAG's colour rule.
  - No countdown on the badge unless the timer is real (daily reset), and even then not styled as urgent. This matches the project's existing "no fake urgency" rule and ICO guidance.
- The Odds pop-up is a disclosure obligation, not clutter, so moving it behind a button is fine as long as the button sits next to every randomized purchase. Roblox policy compliance for paid random items is outside this note's scope.

### Gaps
- No direct study of cognitive load from cluttered versus minimal HUDs (for example dual-task measures) was found.
- No study of how children specifically read game HUDs or notification badges was found. Roblox-specific guidance for younger audiences beyond "younger players skew mobile" was not found.
- The official Apple HIG and Material 3 badge pages were not fetched (client-rendered).

## 4. Pop-up panel conventions on mobile and Roblox: animation, backdrop, reduced motion, gamepad, keeping CAST reachable

### Takeaway
The conventions converge:
- an obvious close control (top-right X on Roblox), plus scrim tap and Back/B to dismiss non-critical panels;
- one modal at a time;
- consistent placement;
- focus moved into the panel for gamepad and keyboard, and returned on close;
- motion reduced to a snap or fade when `GuiService.ReducedMotionEnabled` is true.

No primary source found gives a specific open/close duration.

### Cited Findings
- Dismissal: Apple says "Always give people an obvious way to dismiss a modal view". Material 2 lists Cancel, Escape, scrim tap and Android Back. Roblox convention is a top-right close button (square, red, white X). — [Apple HIG: Modality](https://developer.apple.com/design/human-interface-guidelines/modality); [Material 2 dialogs](https://m2.material.io/components/dialogs); [Roblox: UI/UX design](https://create.roblox.com/docs/production/game-design/ui-ux-design)
- One at a time: Apple says "Let people dismiss a modal view before presenting another one." — [Apple HIG: Modality](https://developer.apple.com/design/human-interface-guidelines/modality)
- Gamepad and keyboard: XAG 112 requires full digital-input navigation, a consistent Back ("B") everywhere, focus that can leave an element by the same input, and logical focus order. — [XAG 112](https://learn.microsoft.com/en-us/gaming/accessibility/xbox-accessibility-guidelines/112)
- GAG (Basic): "Ensure that all areas of the user interface can be accessed using the same input method as the gameplay." — [GAG full list](https://gameaccessibilityguidelines.com/full-list/)
- Roblox engine APIs:
  - `GuiService.SelectedObject`: the current gamepad selection; the docs' sample watches it change.
  - `GuiService:Select(selectionParent)`: selects within a parent.
  - `GuiNavigationEnabled` and `AutoSelectGuiEnabled`: read/write booleans.
  - `AddSelectionParent`, `AddSelectionTuple`, `RemoveSelectionGroup` and `IsModalDialog` are deprecated.
  - The reference page gives little prose on current modal behaviour.

  — [Roblox API: GuiService](https://create.roblox.com/docs/reference/engine/classes/GuiService)
- Reduced motion: `GuiService.ReducedMotionEnabled` maps to the Roblox app's Reduce Motion setting (introduced with Background Transparency and the keyboard-navigation shortcut). The recommended handling is a zero-duration tween, or a fade in place of a fly-in, with `GetPropertyChangedSignal` to react to changes. — [Roblox Creator Hub: Accessibility](https://create.roblox.com/docs/production/publishing/accessibility); [DevForum: Introducing Accessibility Settings](https://devforum.roblox.com/t/introducing-accessibility-settings/2723187)
- GAG (Advanced): "Avoid any sudden unexpected movement or events". GAG (Intermediate): option to hide background movement. — [GAG full list](https://gameaccessibilityguidelines.com/full-list/)
- Backdrop: on Roblox, `GuiService.PreferredTransparency` should scale backgrounds (0 = fully opaque), so a dim scrim or panel background should multiply its transparency by it. — [Roblox Creator Hub: Accessibility](https://create.roblox.com/docs/production/publishing/accessibility)

### Inferences
Specific to Reel It In:
- Quests and Odds pop-ups:
  - Top-right X, at least 44 pt / 48 dp after scaling.
  - Dismiss on scrim tap, gamepad B / `ButtonB`, and the Escape key, since none of them is a destructive confirm.
  - Set `GuiService.SelectedObject` to the first quest row on open when a gamepad is the preferred input. Restore the previous selection, or the Quests button, on close.
  - Opening one pop-up closes any other.
- Keep CAST reachable: per Apple's "suspended task" warning and the project's phones-first rule, a quest panel should not cover the CAST button or the reel bar. Better a side sheet or partial-height panel that leaves CAST tappable, or close the panel automatically when the player casts or a bite arrives.
- The pinned guide chip should never be hidden by a pop-up during the guide. If Quests opens over it, the chip's step should appear at the top of the Quests panel so the objective stays visible.
- Motion: when `ReducedMotionEnabled` is true, open and close panels as instant or short fades rather than slides or bounces. Any badge pulse should stop too.
- Animation length: no primary-source figure was found. Fast transitions in the 150-300 ms range are a common industry convention, but this is an unsourced practitioner norm; verify against the Material motion tokens or Apple guidance before quoting.

### Gaps
- No fetched primary source specifies open/close animation durations or scrim opacity values. The Material 3 motion and scrim specs were not retrievable.
- Roblox has no current documented API for modal focus trapping; the deprecated `IsModalDialog` is the only modal-related member. Focus containment has to be built with `SelectionGroup`/`NextSelection*` properties, which were not researched here.
- No quantitative study found on pop-up versus persistent quest lists and their effect on completion or retention in mobile games.
