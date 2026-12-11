# Roblox UI engine techniques for a code-built, juicy, phone-first HUD (as of December 2026)

Scope note: primary sources are the Creator Hub API reference (`create.roblox.com/docs/reference/...`, fetched as `.md` where the HTML page was thin) and DevForum staff announcements. Community DevForum posts are marked "community" and are anecdotal. Project context: `src/client/UI/Kit.luau` currently sets `Kit.Font = Enum.Font.BuilderSansBold`, `Kit.FontHeavy = Enum.Font.FredokaOne`, `Kit.FontBody = Enum.Font.BuilderSansMedium` (lines 26-28), and the client creates ~60 UI modifier / CanvasGroup / ViewportFrame instances by hand across 17 files (grep of `Instance.new("UI*" | "CanvasGroup" | "ViewportFrame")`).

## 1. Styling primitives (UIGradient, UIStroke, UICorner, UIPadding, layouts, constraints) and the 2024-2026 additions, including the UI Styling (StyleSheet) system

### Takeaway
Everything needed for a polished HUD exists as code-creatable instances, and 2025-2026 added a lot: UIStroke got scaling, inner/centre/outer positioning, offsets and multiple stacked border strokes (full release Dec 4 2025); the CSS-like UI Styling system (StyleSheet/StyleRule/StyleLink/StyleDerive + tokens/themes) went to full release Jan 20 2026, StyleQuery (responsive/device/accessibility queries) on May 11 2026 and engine-native Styling Transitions (hover/press tweens) on July 27 2026; rotated elements and Path2D now clip correctly under `ClipsDescendants` (opt-out phase from Sept 24 2026). All of it can be built from Luau with `Instance.new`, so it suits a code-built UI.

### Cited Findings

**UIGradient**
- Properties: `Color` (ColorSequence), `Transparency` (NumberSequence; "the envelope values of the NumberSequenceKeypoints are ignored"), `Offset` (Vector2, a scalar fraction of the parent's AbsoluteSize, so `(1,0)` shifts by one width), `Rotation` (clockwise degrees), `Enabled`. — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)
- Performance guidance in the reference: "Avoid using more than 6 color stops on the Color sequence"; to animate, set Color/Transparency once and "animate the Offset or Rotation properties" instead of rebuilding sequences. — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)
- "Avoid using a UIGradient on any object that applies a text stroke" (legacy `TextStroke*`). Supported parents include ImageLabel/ImageButton. — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)
- Newer gradient features: `Type` = `Linear` (default), `Radial` (ignores Rotation), `Elliptical` (radii = half width/height), `Conical` (sweeps 0-360 clockwise; `Scale` < 1 shortens the sweep); `Scale` (< 1 leaves the rest filled per `TileMode`, > 1 shows part of the sequence); `TileMode` = `Clamp` (default), `Repeat` (shows a seam if first/last keys differ), `Mirror` (seamless). — [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers)
- A UIStroke can take its own child UIGradient for a gradient outline, and the parent and the stroke can each have their own UIGradient. — [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers); [UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke.md)
- Community trick (no CanvasGroup) for progress bars: inner Frame sized (1,0,1,0) with a UIGradient whose Transparency is 0 at the start, 0 at 0.999, 1 at the end, then drive `Offset.X = -0.999 + value/max`. — [DevForum community: Why I no longer recommend Canvas Groups](https://devforum.roblox.com/t/why-i-no-longer-recommend-canvas-groups-and-an-easy-alternative/3467057)

**UIStroke**
- Full property list today: `ApplyStrokeMode`, `BorderOffset` (UDim), `BorderStrokePosition`, `Color`, `Enabled`, `LineJoinMode`, `StrokeSizingMode`, `Thickness`, `Transparency`, `ZIndex`. — [UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke)
- "Improved UIStrokes": Studio beta Sept 25 2025, client beta Nov 6 2025, full release Dec 4 2025 (beta flag removed). `StrokeSizingMode.FixedSize` (default, Thickness in pixels) vs `StrokeSizingMode.ScaledSize` (Thickness is a fraction of the parent's shortest axis; values 0-1 suggested). `BorderStrokePosition.Outer` (default) / `Center` / `Inner`. `BorderOffset` scale is relative to the shortest axis, offset is pixels. Multiple border strokes per object are allowed; only one contextual (text) stroke per object. Custom positioning applies only to border strokes; contextual strokes sit only on the outer edge of glyphs. Strokes do not affect layout. Staff recommend "fewer than 300 total UIStrokes on screen for low-end devices". Known issue at release: UICorner forces `LineJoinMode` back to Round when Bevel/Miter is set (fix in progress). — [DevForum staff: UIStroke improvements](https://devforum.roblox.com/t/studio-beta-uistroke-improvements-scaling-offsets-and-more/3958036)
- On text, `ScaledSize` thickness scales relative to font size. — [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers)
- `ApplyStrokeMode` = `Contextual` (outline glyphs when parented to text) or `Border` (outline the text object's box). Two strokes on one TextLabel (one Contextual, one Border) give independent text outline and box border. Hollow text: `TextTransparency = 1`, stroke `Transparency = 0`. — [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers)
- "Avoid tweening the Thickness property of a UIStroke instance applied to text objects" (renders/stores many glyph sizes; performance problems or flicker). — [UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke.md)
- `ZIndex` orders sibling strokes; equal ZIndex = undefined order. — [UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke.md)
- Community reports: UIStrokes were blamed for heavy mobile slowdowns in one thread, and one poster believes strokes roughly double text render cost (unmeasured). — [DevForum community search results: GUI optimization / UIStroke threads](https://devforum.roblox.com/t/gui-optimization-tips/3986563); [UI strokes flickering](https://devforum.roblox.com/t/ui-strokes-flickering/3304676)

**UICorner / UIPadding**
- `CornerRadius` Scale is a fraction of the shortest edge; >= 0.5 makes a pill. Per-corner radii: `TopLeftRadius`, `TopRightRadius`, `BottomRightRadius`, `BottomLeftRadius`. Strokes and shadows follow the UICorner shape. UIPadding offsets can be negative to nudge content (example `PaddingBottom = (0,-20)`). — [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers)

**Layouts and flex**
- UIListLayout: `HorizontalFlex` / `VerticalFlex` distribute extra space (e.g. equal-width tabs that adapt to tab count), `ItemLineAlignment` (cross-axis, includes `Stretch`), `Wraps` (wrap to new lines), `Padding` (between items only; use UIPadding for outer insets). The layout overrides siblings' Position/Rotation/Size. Flex "adds a slight performance cost above non-flex", especially when resizing or adding/removing items. — [List and flex layouts guide](https://create.roblox.com/docs/ui/list-flex-layouts)
- UIFlexItem (child of a list item): `FlexMode` = `Fill`, `Grow`, `Shrink`, `Custom` (with `GrowRatio`/`ShrinkRatio`). — [List and flex layouts guide](https://create.roblox.com/docs/ui/list-flex-layouts)

**Size modifiers**
- UIScale multiplies AbsoluteSize of the parent and all children, including UIStroke and UICorner (useful for whole-HUD scaling and hover pops). UIAspectRatioConstraint (`AspectRatio`; overrides layout sizing). UISizeConstraint (`MinSize`/`MaxSize`). UITextSizeConstraint (`MinTextSize`/`MaxTextSize`; "Do not use MinTextSize property values lower than 9"). — [Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)

**UI Styling system (StyleSheet etc.)**
- Instances: `StyleSheet` (holds rules; token/theme sheets store values as attributes), `StyleRule` (`Selector` + property values), `StyleLink` (links a sheet to a ScreenGui; "Only one StyleSheet can apply to a given tree"), `StyleDerive` (sheet inheritance via `StyleDerive.StyleSheet`). Tokens are attributes referenced as `"$Name"`; themes map names to tokens and must share token sets. The guide's example is entirely code: `Instance.new("StyleSheet")`, `tokens:SetAttribute("Aqua", Color3.fromHex("0093F0"))`, `rule.Selector = "Frame"`, `rule:SetProperties({ BackgroundColor3 = "$FrameColor", Size = "$FrameSize" })`, `styleLink.StyleSheet = designSheet; styleLink.Parent = screenGui`. — [UI styling guide](https://create.roblox.com/docs/ui/styling)
- Selector kinds: class (`"Frame"`), tag (`.Tag`, CollectionService tags), name (`#Name`), UI modifier pseudo-instance (`::UICorner`, `::UIStroke`), GuiState (`:Hover`, etc.), query (`@Name`). — [UI styling guide](https://create.roblox.com/docs/ui/styling); syntax examples `#InputHint`, `::UIListLayout`, `>TextLabel #HintText` from [StyleQuery announcement](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519)
- Full release Jan 20 2026 (APIs + no-code Style Editor out of beta). Staff guidance: prefer Tag-selector StyleRules and tag instances rather than many StyleLinks; give each UIStroke a unique name/tag to style it separately. — [DevForum staff: UI Styling full release](https://devforum.roblox.com/t/full-release-ui-styling-is-officially-released/4275082)
- StyleQuery full release May 11 2026: a `StyleQuery` instance (parented to a GuiBase2d) with layout conditions `MinSize`, `MaxSize`, `AspectRatioRange`, and global device queries `ViewportDisplaySize`, `PreferredInput`, `ReducedMotionEnabled`, `PreferredTextSize`; read-only `IsActive`. Built-in selectors: `@ViewportDisplaySizeSmall/Medium/Large`, `@PreferredInputTouch`, `@PreferredInputGamepad`, `@PreferredInputKeyboardAndMouse`, `@PreferredTextSizeMedium/Large/Larger/Largest`. Nested pseudo-instances (e.g. a UIGradient under a UIStroke) and multiple same-type pseudo-instances (`::UIStroke #1`, `::UIStroke #2`, each needing a distinct border offset) are supported. Caveats: conflicting Min/Max/AspectRatio conditions with size styling in the same rule can flicker; avoid many StyleQueries under one instance. — [DevForum staff: StyleQuery full release](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519)
- Styling Transitions full release July 27 2026: `StyleRule:SetPropertyTransitions({ ["*"] = TweenInfo.new(0.25), BackgroundColor3 = TweenInfo.new(0.5, Enum.EasingStyle.Cubic, Enum.EasingDirection.Out) })`; transitions fire when tags or GuiState (hover/press) change; any styleable property (BackgroundColor3, Size, Rotation, CornerRadius...). Runs natively and is said to beat Luau tweening; only a concern at "hundreds of concurrent transitions"; per-property transitions cheaper than `"*"`. They do NOT fire for layout-driven changes. The transition rule needs higher `Priority` than the base rule. Example also shows `StyleRule:SetProperty("CornerRadius", UDim.new(0,0))` and `hoverRule.Selector = ".Tagged:Hover"`. TweenService is not deprecated. — [DevForum staff: Styling Transitions](https://devforum.roblox.com/t/full-release-styling-transitions/4646870)

**Other new primitives**
- Path2D (full release; 2D spline instance under a ScreenGui/SurfaceGui/GuiObject) for curved lines, arranging children along a path and animating along it. — [Path2D full release](https://devforum.roblox.com/t/path2d-full-release/3027288); [2D paths guide](https://create.roblox.com/docs/en-us/ui/2D-paths)
- Rotated clipping: rotated GuiObjects and Path2D are now clipped by a `ClipsDescendants` parent. Opt-in July 14 2026, on by default Sept 24 2026, property `StarterGui.ClipsDescendantsSupportsRotation` planned for removal in November 2026. Still unsupported: clipping to UICorner shape (CanvasGroup still needed) and rotated parents clipping children. "No new performance implications". — [DevForum staff: rotated clipping](https://devforum.roblox.com/t/opt-out-phase-introducing-clipping-support-for-rotated-elements-path2d/4737864)
- UIDragDetector exists (thread now titled "[Released]"), with `DragStyle` options such as `TranslateLine`; staff said UI inside UIListLayout/UIPageLayout/UIGridLayout was not supported before full release. — [UIDragDetectors thread](https://devforum.roblox.com/t/introducing-uidragdetectors-released/3109263)
- Rich text supports `<font color size face family weight transparency>`, `<stroke color thickness|th transparency|tr joins sizing="fixed|scaled">`, `<mark color transparency>`, `<b> <i> <u> <s>`, `<uc>`, `<sc>`, `<br/>`, comments; weights by name (Thin...Heavy) or 100-900. — [Rich text guide](https://create.roblox.com/docs/ui/rich-text)

### Inferences
- A good stack for this project: keep the `Kit` builder for structure, and add one code-built design StyleSheet (tokens for rarity colours, radii, stroke widths) linked to each ScreenGui with a `StyleLink`. Use tag rules (`.PrimaryButton`, `.Card`, `.RarityMythic`) plus `:Hover`/press state rules with `SetPropertyTransitions` for button feel, and `@PreferredInputTouch` / `@ViewportDisplaySizeSmall` / `@PreferredTextSizeLarger` rules for compact layout and accessibility. That moves the compact-layout switches and hover juice out of controllers into declarative rules.
- Because only one StyleSheet applies per tree, the project should use one design sheet per ScreenGui that derives a shared token/theme sheet (StyleDerive), not multiple links.
- Since `--!strict` code passes token references as strings (`"$Aqua"`), keep token names in one Luau table so typos are caught in one place.
- "Juicy cartoon" button recipe from these primitives: Frame + UICorner (Scale 0.25-0.5) + vertical UIGradient (lighter top, 2-3 stops) + Border UIStroke `Inner` dark rim + a second Border UIStroke `Outer` (ZIndex lower, darker) for a two-tone rim + a darker "shadow" Frame offset 4-6 px below; label TextLabel with a Contextual UIStroke (`ScaledSize` so it scales with the HUD). Use Mirror TileMode + animated `Offset` on a mostly transparent white gradient for a shine sweep.
- Treat UIStroke counts as a budget (< 300 on screen per staff); outlines on every text label in long lists (backpack, index) will eat this quickly.

### Gaps
- Exact GuiState enum names besides `Hover` (believed Idle/Hover/Press/NonInteractable) and full selector precedence/`Priority` semantics were not confirmed from a primary page (the `/docs/ui/styling/selectors` page 404'd).
- Whether a StyleQuery can be created purely from code (`Instance.new("StyleQuery")`) is implied but no code sample was found; built-in `@PreferredInputTouch`-style selectors appear to work without creating one.
- No official per-instance cost numbers for UIGradient, UICorner or flex layouts.
- UIDragDetector's formal full-release date and current layout support were not confirmed.

## 2. Fonts

### Takeaway
Use `FontFace = Font.new(...)` / `Font.fromName(...)` with explicit `Enum.FontWeight` instead of the legacy `Font` enum; Builder Sans is Roblox's platform font "designed for high readability in all sizes", while Gotham and Arial were deprecated (replaced by Montserrat and Arimo). A rounded display face (Fredoka One, already used) for numbers/headers plus Builder Sans for body is consistent with this.

### Cited Findings
- Constructors: `Font.new(family, weight?, style?)` (family must be `rbxasset://` or `rbxassetid://`), `Font.fromEnum(Enum.Font.X)` (errors on `Font.Unknown`), `Font.fromName("FredokaOne")` (no spaces; builds `rbxasset://fonts/families/FredokaOne.json`), `Font.fromId(number)`. Properties `Family`, `Weight` (default Regular; SemiBold+ sets `Bold=true`), `Style`, `Bold`. Font families are assets with multiple faces per weight/style. — [Font datatype reference](https://create.roblox.com/docs/reference/engine/datatypes/Font.md)
- Builder family announced Mar 15 2024; Builder Sans described as "Our platform font, designed for high readability in all sizes and for all screen conditions"; Gotham and Arial deprecated (community replies: replaced by Montserrat and Arimo). — [DevForum: Introducing Builder Font + Deprecating Gotham and Arial](https://devforum.roblox.com/t/introducing-builder-font-deprecating-gotham-and-arial/2868222)
- Rich text can switch weight inline (`weight="Heavy"` or `"800"`) and family (`family="rbxasset://fonts/families/Michroma.json"`). — [Rich text guide](https://create.roblox.com/docs/ui/rich-text)
- Outline options: UIStroke Contextual on text (with `ScaledSize`, joins Round/Bevel/Miter) or rich-text `<stroke>`; legacy TextStroke conflicts with UIGradient ("Avoid using a UIGradient on any object that applies a text stroke"). — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md); [Appearance modifiers guide](https://create.roblox.com/docs/ui/appearance-modifiers)
- `MinTextSize` below 9 is discouraged. — [Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)

### Inferences
- Prefer `UIStroke` (Contextual, ScaledSize, `LineJoinMode.Round`) over `TextStrokeTransparency` for outlined cartoon text: it supports thickness scaling, colour gradients and is compatible with UIGradient fills on the text.
- For count-up currency numbers, a heavy rounded face with a 2-3 px dark Round-joined stroke and a vertical gold UIGradient on the TextLabel reads well at small sizes; avoid tweening the stroke thickness (use UIScale for the "pop").
- Switching Kit from `Enum.Font.*` to `Font.fromName("BuilderSans", Enum.FontWeight.Bold)` etc. unlocks ExtraBold/Heavy weights for hierarchy without new assets.

### Gaps
- No primary source ranks Fredoka One / Luckiest Guy / Bangers / Cartoon / Titillium for phone legibility; this needs on-device testing.
- Custom font upload workflow (uploading a font family asset) was not documented on the pages fetched.

## 3. Images: 9-slice, sprite sheets, upload limits, EditableImage, memory

### Takeaway
9-slice (`ScaleType.Slice` + `SliceCenter` + `SliceScale`) and sprite sheets (`ImageRectOffset`/`ImageRectSize`) are the standard way to get rich, art-directed panels and icons cheaply; uploads are effectively capped at 1024x1024; EditableImage is usable but memory-heavy and has a per-device budget, so it is a poor fit for HUD art on low-end phones.

### Cited Findings
- `ScaleType` (Stretch/Slice/Tile/Fit/Crop), `SliceCenter` (Rect of slice boundaries), `SliceScale` ("Scales the 9-slice edges by the specified ratio", default 1.0), `ImageRectOffset`/`ImageRectSize` (pixel sub-rect; 0 = whole image; "can make your experience's image assets load much quicker ... especially if you use many small icons"), `ResampleMode` (`Default` smooth vs `Pixelated`), `TileSize`, `IsLoaded` ("Images declined by moderation will never load"); "transparent pixels are set to black when uploading". — [ImageLabel reference](https://create.roblox.com/docs/reference/engine/classes/ImageLabel.md)
- 9-slice concept: corners fixed, edges stretch on one axis, centre on both, so borders keep shape while the element resizes (e.g. for localized text). — [9-slice guide](https://create.roblox.com/docs/ui/9-slice)
- Texture maps are supported up to 1024x1024; community reports that larger uploads are downscaled to 1024 (a 4K claim is unverified). — [Texture specifications](https://create.roblox.com/docs/art/modeling/texture-specifications.md); [DevForum community: max image resolution](https://devforum.roblox.com/t/why-is-the-max-image-resolution-1024x1024/1679078)
- EditableImage: memory budget is per client device; a 512x512 image is ~1 MB of RGBA kept in memory; a developer reported a ~84 MB budget (unverified); "Failed to create ... due to reaching memory budget limits" errors exist. Roblox's docs warn low-end mobile devices "have severe memory limitations" and Studio's emulator "isn't accurate for memory usage". — [DevForum community: EditableImage memory](https://devforum.roblox.com/t/reducing-memory-consumption-of-editableimage-once-static/3639609); [memory budget error thread](https://devforum.roblox.com/t/failed-to-create-empty-editableimage-that-was-requested-due-to-reaching-memory-budget-limits-error/3490799); [Memory consumption docs](https://create.roblox.com/docs/projects/performance-optimization/memory)

### Inferences
- A small art kit (one 9-slice "bubbly panel" PNG with a baked inner highlight and rim, one pill button, one badge/star burst, one soft radial glow, and a 1024 sprite sheet of ~64 icons at 128 px cells) would give most of the "Pet Simulator-style" look while keeping image count and draw cost low; tint variants with `ImageColor3` rather than uploading recolours.
- `SliceScale` lets one 9-slice asset serve both large panels and small chips (scale the corner radius down) and can follow the HUD's UIScale factor.
- Keep the project's procedural look (Frames + UICorner + UIGradient + UIStroke) for anything that must scale or recolour at runtime (rarity cards); use images where shape detail matters (icons, bursts, ribbons).
- Avoid EditableImage for HUD art; it costs memory per instance and may fail on low-end phones.

### Gaps
- No official Roblox statement found on UI image memory per texture on mobile, or on whether texture streaming applies to GUI images.
- Decal/image moderation turnaround and rules for icon packs were not researched in primary sources.

## 4. Motion and juice: TweenService patterns, springs, CanvasGroup, UI particles, ViewportFrame previews

### Takeaway
Juice should be built from cheap property animation (UIScale, Position, Rotation, gradient Offset, ImageTransparency) via TweenService, a small spring module, or the new engine-native Styling Transitions for hover/press; CanvasGroup group fades are powerful but cost texture memory, degrade at low graphics quality and can render blank, so reserve them for a few short-lived panels; ViewportFrame 3D icons are fine as static renders but animating more than about one at a time is costly.

### Cited Findings
- Styling Transitions give engine-native tweens on hover/press/tag changes and are claimed faster than Luau tweens (see section 1). — [DevForum staff: Styling Transitions](https://devforum.roblox.com/t/full-release-styling-transitions/4646870)
- UIScale scales a whole subtree including strokes and corners and is suggested for "tweening hover effects". — [Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)
- Animate gradient `Offset`/`Rotation` rather than rewriting sequences. — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)
- CanvasGroup: renders descendants into a flattened texture with `GroupTransparency`/`GroupColor3`; `ClipsDescendants` always true; UICorner/UIGradient under it apply to the whole group; only flattens when the LayerCollector's `ZIndexBehavior` is `Sibling`; "consumes extra texture memory", quality and total memory are limited by the client's QualityLevel, and when the cap is exceeded "the group renders as a blank texture"; static sizes recommended (resizing creates a new texture). — [CanvasGroup reference](https://create.roblox.com/docs/reference/engine/classes/CanvasGroup.md)
- Staff reply (May 11 2026): low graphics quality making UI pixelated is expected for UI inside CanvasGroups because graphics quality "limits the amount of memory these can use"; advice: avoid CanvasGroups unless strictly necessary; improvements in progress. — [DevForum: UI quality is affected by graphics quality](https://devforum.roblox.com/t/ui-quality-is-affected-by-roblox-graphics-quality/4630198)
- Community: CanvasGroup UI visibly degrades below graphics level 3 on an older phone; "for some use cases, there is no alternative". — [DevForum community](https://devforum.roblox.com/t/why-i-no-longer-recommend-canvas-groups-and-an-easy-alternative/3467057); report of CanvasGroups not rendering on mobile — [DevForum community](https://devforum.roblox.com/t/canvasgroup-not-being-rendered-in-mobile-devices/4040119)
- Spring libraries in use: `spr` (single module, spring-driven property animation), Flipper (successor to Otter), roact-spring, Ripple (react-spring-inspired, imperative, springs and tweens), SpringV2 (May 2025), SpringService (2026 thread). Fusion 0.3 also ships Spring/Tween state objects (docs redirect to `/Fusion/0.3/`). — [spr](https://devforum.roblox.com/t/spring-driven-motion-spr/714728); [Ripple](https://github.com/littensy/ripple); [SpringV2](https://devforum.roblox.com/t/05092025-springv2/3919202); [SpringService](https://devforum.roblox.com/t/springservice-a-roblox-ui-spring-animation-solution/4634284); [roact-spring](https://devforum.roblox.com/t/bring-ui-animations-to-life-with-roact-spring-a-modern-spring-based-animation-library/1670138); [Fusion docs](https://elttob.uk/Fusion/latest/)
- ViewportFrame: "No shadows or post-processing effects are rendered"; Neon and Glass render at lowest quality; lighting via `Ambient` (default 200,200,200), `LightColor` (140,140,140), `LightDirection` (-1,-1,-1); environment specular/diffuse act as 0; a child `Sky` can supply reflections; `CurrentCamera` must be set (cameras don't replicate); `ImageColor3`/`ImageTransparency` tint/fade the render. — [ViewportFrame reference](https://create.roblox.com/docs/reference/engine/classes/ViewportFrame.md)
- ViewportFrame cost (community): refreshing is expensive, advice is to avoid more than one animated ViewportFrame; 20 frames updating 10x/s "will definitely hurt performance"; one benchmark found ~71% higher CPU/GPU time than equivalent Workspace rendering. — [ViewportFrame performance issues](https://devforum.roblox.com/t/viewportframe-performance-issues-for-displaying-items/1798310); [multiple updating ViewportFrames](https://devforum.roblox.com/t/can-multiple-updating-viewportframes-cause-performance-drops/387994); [memory/CPU comparison](https://devforum.roblox.com/t/a-comparison-of-client-memory-and-cpugpu-time-with-workspace-and-viewportframe/1900605)
- Path2D supports animating a UI object along a spline (useful for coin fly-to-counter arcs). — [2D paths guide](https://create.roblox.com/docs/en-us/ui/2D-paths)

### Inferences (patterns to implement; engineering practice, not sourced)
- Pop-in: start a panel's UIScale at 0.6 and tween to 1 with `Enum.EasingStyle.Back, Out` over ~0.25 s; for exit, `Quad, In` to 0.85 while fading text/image transparency. Use a child UIScale (not Size) so layouts don't recompute.
- Press squash: on `MouseButton1Down`/`InputBegan`, tween UIScale to 0.92 in 0.06 s; on release, spring back (or Back-Out to 1.0). Pair with a UI click sound and `HapticEffect` `UIClick`.
- Currency count-up: tween a NumberValue and write `Text` from its `.Changed`, throttled to ~20-30 updates per second; finish with a 1.15x UIScale pop on the counter. Avoid AutomaticSize/TextScaled on a label whose text changes every frame.
- Coin fly-to-counter: spawn 6-10 pooled ImageLabels at the catch screen position (WorldToViewportPoint), move each along a Bezier (or a Path2D) to the counter's AbsolutePosition with staggered delays, then pop the counter. Pool the labels to avoid instance churn.
- Shine sweep: a white UIGradient with transparency keys 1/0.4/1 over a narrow band, Rotation 20-30, tween `Offset.X` from -1 to 1 every few seconds on featured buttons only.
- UI particles: pooled ImageLabels (star/sparkle sprite from the sheet) with random velocity, Rotation and fading ImageTransparency, driven by one Heartbeat loop; cap ~30 live particles and skip on low-end/reduced-motion.
- Group fades without CanvasGroup: tween `GroupTransparency` only on small, fixed-size panels that close quickly; otherwise fade each descendant's Background/Text/Image transparency from a cached list.
- 3D icons: keep the project's ViewportFrame previews static (render once, no per-frame camera updates) and rotate only the one focused preview (e.g. the selected creature card or the gacha reveal). Use `LightDirection`/`Ambient` brighter than default and avoid Neon parts in previews since they render at lowest quality.

### Gaps
- No official number for how many static ViewportFrames are safe on low-end phones; community advice only.
- No primary benchmark of TweenService vs spring modules vs Styling Transitions on mobile.

## 5. Device handling: safe areas, topbar, input-aware hints, touch targets, scaling

### Takeaway
Use `ScreenGui.ScreenInsets` (`CoreUISafeInsets` by default, `DeviceSafeInsets` for full-bleed, `TopbarSafeInsets` for a ScreenGui that lives inside the Roblox top bar row) and read `GuiService.TopbarInset` at runtime rather than hard-coding 36/58 px. Branch input hints on `UserInputService.PreferredInput` (or `@PreferredInput*` style selectors) instead of TouchEnabled/LastInputType.

### Cited Findings
- `ScreenInsets` enum: `None` (may be hidden by notches; use only for non-interactive backgrounds), `DeviceSafeInsets` (avoids cutouts such as the camera notch), `CoreUISafeInsets` (default; also clear of Roblox top bar buttons), `TopbarSafeInsets` ("Top bar safe area insets are added to the DeviceSafeInsets area", a dynamic area within the top bar row). — [ScreenInsets enum](https://create.roblox.com/docs/en-us/reference/engine/enums/ScreenInsets.md); [ScreenGui reference](https://create.roblox.com/docs/reference/engine/classes/ScreenGui.md); [robloxapi ScreenInsets](https://robloxapi.github.io/ref-temp/enum/ScreenInsets.html)
- `IgnoreGuiInset = true` switches CoreUISafeInsets to DeviceSafeInsets; `ClipToDeviceSafeArea` (default true) clips descendants to the device safe area; `SafeAreaCompatibility` (default FullscreenExtension) is legacy and new work should use ScreenInsets instead. — [ScreenGui reference](https://create.roblox.com/docs/reference/engine/classes/ScreenGui.md)
- GuiService: `TopbarInset` (Rect, read-only; listen with GetPropertyChangedSignal), `GetGuiInset()`, `GetInsetArea(Enum.ScreenInsets)` -> Rect, `ViewportDisplaySize` (`Enum.DisplaySize` Small/Medium/Large), `PreferredTextSize`, `ReducedMotionEnabled`, `PreferredTransparency`, `MenuIsOpen`, `MenuOpened`/`MenuClosed`. — [GuiService reference](https://create.roblox.com/docs/reference/engine/classes/GuiService)
- Roblox recommends adopting `TopbarInset` and `ScreenInsets` to track where Roblox UI sits after the Experience Controls redesign; community notes the old topbar inset was 36 px and advises reading `GetGuiInset()` rather than hard-coding. — [Updated Experience Controls now live](https://devforum.roblox.com/t/updated-experience-controls-now-live); [DevForum community: new topbar inset dimensions](https://devforum.roblox.com/t/what-are-the-new-topbar-inset-dimensions/3237388)
- `UserInputService.PreferredInput` (`Enum.PreferredInput.Touch` / `KeyboardAndMouse` / `Gamepad`) addresses issues with TouchEnabled and GetLastInputType (which "frequently thrashes between MouseMovement and Keyboard"); react with `GetPropertyChangedSignal("PreferredInput")`. Touch only when a phone has no other input device. — [PreferredInput enum / input docs](https://create.roblox.com/docs/reference/engine/enums/PreferredInput.md); [Full release thread](https://devforum.roblox.com/t/full-release-introducing-preferredinput-and-improved-touch-capabilities/3750890)
- Mobile guide: respond to PreferredInput; if a gamepad is connected treat it as primary and touch as backup; orientation modes LandscapeSensor/Sensor/LandscapeLeft/LandscapeRight/Portrait via `StarterGui.ScreenOrientation` / `PlayerGui.ScreenOrientation`. — [Mobile input guide](https://create.roblox.com/docs/en-us/input/mobile.md)
- StyleQuery selectors `@ViewportDisplaySizeSmall`, `@PreferredInputTouch` etc. can drive layout per device without Luau. — [StyleQuery announcement](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519)

### Inferences
- The project's `Kit.AutoScale` (single UIScale against an 820 px reference height, with a compact floor) remains a sound approach and matches what UIScale is for; consider reading `GuiService:GetInsetArea(Enum.ScreenInsets.CoreUISafeInsets)` height instead of raw viewport height so the scale accounts for the topbar and notches.
- Custom buttons that should sit beside Roblox's top-bar controls belong in a separate ScreenGui with `ScreenInsets = TopbarSafeInsets`, sized from `GuiService.TopbarInset.Height`.
- Use `GuiService.ViewportDisplaySize == Enum.DisplaySize.Small` as an engine-provided signal for compact mode, alongside the existing `Kit.IsCompact()`.

### Gaps
- No primary Roblox number for minimum touch-target size was found (the mobile input page gives none); the project's `Kit.Compact.ButtonHeight` must rely on platform norms (Apple 44 pt / Material 48 dp), which were not re-verified here.
- Current new-topbar height in pixels per device was not found in an official source.

## 6. Sound and haptic feedback for UI

### Takeaway
UI clicks can use the Audio API (`AudioPlayer` wired to `AudioDeviceOutput`, preloaded with AutoLoad) and phone haptics now have a first-class `HapticEffect` instance with preset `UIClick`/`UIHover`/`UINotification` types that work on most iPhone, Pixel and Galaxy devices.

### Cited Findings
- `AudioPlayer`: `Asset`, `Volume` (0-10), `PlaybackSpeed` (0-20; pitch variation), `Looping`, `IsReady` (can drop to false under memory pressure), `AutoLoad` (if false, loads on first play, so the first click can lag), `Play(atTime?)` scheduling against `GetMixerTime()`, `Ended`. Route with a `Wire` (SourceInstance = player, TargetInstance = `AudioDeviceOutput`). — [AudioPlayer reference](https://create.roblox.com/docs/reference/engine/classes/AudioPlayer.md)
- `HapticEffect`: `Type` (`Enum.HapticEffectType`), `Looped`, `Position`, `Radius`, `Play()`, `Stop()`, `SetWaveformKeys({FloatCurveKey})` for `Custom`. Supported on haptic-capable Android/iOS phones (most iPhone, Pixel, Samsung Galaxy), PlayStation/Xbox gamepads, Quest controllers. HapticService "has been superseded by HapticEffect". — [HapticEffect reference](https://create.roblox.com/docs/reference/engine/classes/HapticEffect.md); [HapticService reference](https://create.roblox.com/docs/reference/engine/classes/HapticService.md)
- Preset effects introduced: Explosion, Collision, UIClick, UIHover, UINotification; publishable in live experiences (full release thread). Use enum names, not numbers (values were renumbered once). — [Studio beta: new haptics](https://devforum.roblox.com/t/3606858); [Full release: publish haptic effects](https://devforum.roblox.com/t/full-release-you-can-now-publish-haptic-effects-in-your-experience/3660577); [Mobile input guide](https://create.roblox.com/docs/en-us/input/mobile.md)
- User haptic intensity settings scale output. — [HapticService reference](https://create.roblox.com/docs/reference/engine/classes/HapticService.md)

### Inferences
- Create one HapticEffect per preset (UIClick, UINotification) once at startup and call `Play()`; fire UINotification on rare catches and gacha reveals, UIClick on primary buttons only (not every hover), and respect a settings toggle.
- Preload a small pool of AudioPlayers for click/pop/coin with AutoLoad on, and randomise `PlaybackSpeed` 0.95-1.08 for coin ticks so count-ups do not sound robotic. The project's AudioController already uses the Audio API for music, so UI SFX can share its output bus.

### Gaps
- Full `Enum.HapticEffectType` list and whether `UIHover` does anything on touch devices were not confirmed from the reference page.

## 7. Performance: what makes UI expensive, profiling, 60 fps on low-end Android

### Takeaway
The main documented costs are: UIStrokes in large numbers (< 300 on screen recommended), UIGradient colour stops (> 6 discouraged) and sequence rewrites, tweening UIStroke thickness on text, CanvasGroups (texture memory, quality-capped, can go blank), animated ViewportFrames, and flex/layout recompute when items are added/removed or resized. Engine-native Styling Transitions are cheaper than Luau tweens for hover/press states.

### Cited Findings
- < 300 UIStrokes on screen for low-end devices. — [DevForum staff: UIStroke improvements](https://devforum.roblox.com/t/studio-beta-uistroke-improvements-scaling-offsets-and-more/3958036)
- > 6 UIGradient colour stops discouraged; animate Offset/Rotation instead of sequences. — [UIGradient reference](https://create.roblox.com/docs/reference/engine/classes/UIGradient.md)
- Don't tween UIStroke Thickness on text (glyph re-rasterisation, flicker). — [UIStroke reference](https://create.roblox.com/docs/reference/engine/classes/UIStroke.md)
- CanvasGroup memory capped by QualityLevel, blank when over cap, re-texture on resize. — [CanvasGroup reference](https://create.roblox.com/docs/reference/engine/classes/CanvasGroup.md); [staff reply](https://devforum.roblox.com/t/ui-quality-is-affected-by-roblox-graphics-quality/4630198)
- Flex has "a slight performance cost above non-flex", especially on resize/add/remove. — [List and flex layouts guide](https://create.roblox.com/docs/ui/list-flex-layouts)
- Styling Transitions run natively; per-property transitions cheaper than `"*"`; only "hundreds of concurrent transitions" are a concern. — [Styling Transitions](https://devforum.roblox.com/t/full-release-styling-transitions/4646870)
- Rotated clipping adds no new performance cost. — [rotated clipping thread](https://devforum.roblox.com/t/opt-out-phase-introducing-clipping-support-for-rotated-elements-path2d/4737864)
- Sprite sheets via ImageRectOffset speed up loading of many small icons. — [ImageLabel reference](https://create.roblox.com/docs/reference/engine/classes/ImageLabel.md)
- Profiling: community guidance to use the MicroProfiler (Ctrl+F6) and look at GUI/Render labels; Roblox once moved static UI away from per-frame recomputation. — [DevForum: Static UI performance improvements](https://devforum.roblox.com/t/static-ui-performance-improvements/222557); [community guide](https://robloxstudiocanvasgroupperformance.pages.dev/) (unverified site)
- Studio's device emulator is not accurate for memory; low-end mobile is OOM-prone. — [Memory consumption docs](https://create.roblox.com/docs/projects/performance-optimization/memory)

### Inferences
- Budget for the redesign: <= ~150 UIStrokes visible on the HUD at rest (half the staff ceiling, leaving room for open panels); no more than 1-2 CanvasGroups, used briefly; 1 animated ViewportFrame at a time; all shine/particle loops paused when their panel is hidden and when `Lod`'s low-end profile or ReducedMotion is on.
- Lists (backpack, Fish Index) should virtualise or page items rather than creating every card with strokes and gradients, and reuse cards instead of destroying/recreating on each StateSync.
- Add `debug.profilebegin("RII.UI.*")` scopes around UI update functions, in line with the project's existing `RII.*` MicroProfiler tags.

### Gaps
- No official per-element GPU/CPU cost tables (UIGradient, UICorner, TextLabel updates) or official MicroProfiler tag names for UI were found.

## 8. Libraries for code-built UI (Fusion, React-Lua, Vide, springs) vs plain builders

### Takeaway
Fusion (0.3), React-Lua (Roblox-maintained port of React) and Vide (Solid-inspired, concise) are the main declarative options; all add a dependency and a mental model. For a project that already has a working `Kit` builder, strict types and a ClientState mirror, the higher-value move is adopting the native Styling system plus a small spring module, not a framework rewrite.

### Cited Findings
- Fusion: "a modern reactive UI library, built specifically for Roblox and Luau"; docs now redirect to version 0.3. — [Fusion docs](https://elttob.uk/Fusion/latest/); [DevForum: Fusion vs React-lua](https://devforum.roblox.com/t/fusion-vs-react-lua-which-one-to-use-for-long-term-development/2781328)
- React-Lua: Roblox-maintained Lua port of React; recommended in forum replies for long-term projects (mature, ports from web) but harder to start with and needs a Rojo-based workflow. — [DevForum: Fusion vs React-lua](https://devforum.roblox.com/t/fusion-vs-react-lua-which-one-to-use-for-long-term-development/2781328/2); [How To: React + Roblox](https://devforum.roblox.com/t/2964543)
- Vide: "reactive Luau UI library inspired by Solid", declarative and concise. — [Vide on GitHub](https://github.com/littensy/vide)
- Animation helpers: spr, Ripple, Flipper, roact-spring, SpringV2 (see section 4).

### Inferences
- Fusion/Vide's fine-grained reactivity maps well onto ClientState subscriptions, but migrating ~17 UI files is a large risk for a visual redesign; a thin `Spring` helper and a `Kit.Style` StyleSheet give most of the polish benefit.
- Iris (immediate-mode debug UI) would only matter for DevService QA panels; not researched here.

### Gaps
- No up-to-date head-to-head performance comparison of Fusion 0.3, Vide and React-Lua on mobile was found; current Fusion/Vide release dates were not confirmed.

## 9. Accessibility: contrast, colour-blind-safe rarity cues, text size, reduced motion, transparency

### Takeaway
Roblox exposes the player's accessibility preferences (`GuiService.PreferredTextSize`, `ReducedMotionEnabled`, `PreferredTransparency`) and StyleQuery can react to them declaratively; rarity should never be colour-only.

### Cited Findings
- `GuiService.PreferredTextSize` (`Enum.PreferredTextSize.Medium`=1 default, `Large`=2, `Larger`=3, `Largest`=4; read-only; listen with GetPropertyChangedSignal), `ReducedMotionEnabled` (read-only boolean), `PreferredTransparency` (number; docs sample multiplies default BackgroundTransparency by it). — [GuiService reference](https://create.roblox.com/docs/reference/engine/classes/GuiService); [PreferredTextSize enum](https://create.roblox.com/docs/reference/engine/enums/PreferredTextSize.md)
- StyleQuery supports `ReducedMotionEnabled` and `PreferredTextSize` conditions with built-in `@PreferredTextSizeLarge/Larger/Largest` selectors. — [StyleQuery announcement](https://devforum.roblox.com/t/full-release-stylequery-more-styling-features/4566519)
- `MinTextSize` below 9 hurts readability. — [Size modifiers guide](https://create.roblox.com/docs/ui/size-modifiers)
- Builder Sans designed for readability at all sizes. — [Builder Font announcement](https://devforum.roblox.com/t/introducing-builder-font-deprecating-gotham-and-arial/2868222)

### Inferences
- Map PreferredTextSize to a text multiplier (e.g. 1.0 / 1.15 / 1.3 / 1.45) applied in Kit text builders, with UITextSizeConstraint max values raised to match; when ReducedMotionEnabled, replace pops/shakes/shine sweeps/particles with short fades and keep count-ups instant.
- Rarity cues: pair each rarity colour with a distinct shape/icon (e.g. pip count or gem silhouette) and the rarity name; keep text on rarity-coloured backgrounds at >= 4.5:1 contrast by using dark strokes around light text.

### Gaps
- No Roblox-specific contrast guideline or official colour-blind guidance was found; WCAG 2.1 ratios (4.5:1 body text) are the usual reference but were not re-fetched here.
