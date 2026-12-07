# Classic Stencil Shadows for Roblox

A single LocalScript that recreates the hard, dark stencil shadows Roblox had from 2008 to 2013. It is
built the way the [real-time stencil shadow system on the DevForum](https://devforum.roblox.com/t/how-accurate-does-this-real-time-stencil-shadow-system-look-and-act-compared-to-the-old-stencil-shadows-roblox-used-to-have/4920633)
describes it. Shadows are exact polygons pushed along the sunlight onto every surface behind a part,
and overlapping shadows never get darker than a single shadow.

There is one script, [`src/StencilShadows.client.luau`](src/StencilShadows.client.luau). Two
settings at the top of it choose the look:

| Setting | What it's like |
| --- | --- |
| `Edition = 2008` (default) | **Classic** (2008 to early 2013). Only the sun and moon matter. Lamps are dimmed by shadows like everything else, as in the old engine. |
| `Edition = 2013` | **2013.** PointLights arrived in March 2013 and stencil shadows stayed until early 2014. Lamps (PointLight, SpotLight, SurfaceLight) light up the shadows where they shine, with a softer ring around the light. Things standing in the light of a lamp whose `Shadows` is on still cast a shadow from the lamp there. |
| `DynamicShadows = true` | **The later versions' look, with either edition.** Roblox draws the map's shadows itself, and players keep their stencil shadows. See [Dynamic shadows](#dynamic-shadows). |

(The separate 2013 script is gone: set `Edition = 2013` in this one instead.)

## Setup

1. In Studio, add a **LocalScript** to `StarterPlayer > StarterPlayerScripts` and paste the script
   in. Pick `Edition`, `DynamicShadows` and `RenderStyle` (`"Direct"` or `"Highlight"`) at the
   top of `CONFIG`.
2. Recommended: open **Game Settings > Security** and turn on **Allow Mesh / Image APIs**. Roblox
   blocks EditableMesh in published games unless this is on. Without it, the script draws the same
   shadows with thin parts instead, which works but costs more, so its default range is shorter.
3. Play. Press **9** to switch between Roblox's shadows and the stencil shadows.

A copy loaded from a link can't be edited, so its settings go in a line before it:

```lua
_G.StencilShadowsConfig = {Edition = 2013, DynamicShadows = true, RenderStyle = "Highlight"}
loadstring(game:HttpGet("https://raw.githubusercontent.com/eloredo413-hue/Stencil-shadow-recreation/ccr-ad2ac501-ls173o/src/StencilShadows.client.luau"))()
```

Any setting from `CONFIG` can go in that table; the ones left out keep their defaults.

The script switches itself off when its LocalScript is destroyed, but only where that's the game's
own copy (in PlayerScripts or ReplicatedFirst). A copy run by an executor, or one in the character
or the GUI, can be thrown away on a respawn or an avatar change, and the shadows carry on; a new
copy that starts takes over from the old one. `_G.StencilShadows.Destroy()` switches it off from
anywhere.

## What it does

- **Every opaque part casts**: blocks, wedges, corner wedges, balls, cylinders, capsules, special
  meshes (sphere, cylinder, head, wedge), unions, and MeshParts.
  - Mesh shadows use the real triangles when the mesh can be read, so concave shapes such as arches
    and L-shapes keep their holes. (In the default `"Direct"` style a mesh casts its outline.)
  - If a mesh can't be read, its outline is sampled with raycasts instead.
- **Balls and cylinders are blocky, like the old engine.** Old Roblox drew a ball with 16 x 8 flat
  facets, so a tree top's dark side ended in steps, facet by facet. Here every one of those classic
  facets is dark or lit as a whole.
  - The steps are drawn on finer facets that hug the real ball, so nothing floats off its edge.
  - The middle of a ball's dark side is one ball-shaped part. When drawing with parts, a nearby
    size-8 tree top costs about 300 parts. (In the Direct style that part and the facets sit under
    a small Highlight of their own, so they can overlap.)
  - A ball's shadow on the ground has the classic facets' outline.
  - `RoundShading = "Smooth"` gives the smooth version instead.
- **Characters cast their shadow**, R6 and R15, with packages, hats, hair and tools.
  - Each part casts its real outline, rebuilt every frame the character moves, so the shadow
    stays at its feet. That outline comes from a hidden copy of each mesh with an exact
    convex-hull collision shape, traced once with raycasts. If a mesh can only be traced as a plain
    box (its real shape couldn't be read), it gets a rounded stand-in of its size instead, so a
    package never casts a blocky shadow.
  - On a computer, a player standing still on a flat floor in the light casts their exact
    silhouette instead: a black copy of the character drawn as seen from the sun, in a
    ViewportFrame on a SurfaceGui lying on the floor. Hair spikes, hats, clothing, tools and the
    exact pose all show, and the floor can be several parts side by side (tiles, plates). Roblox
    updates that GUI a little late, so a walking player's silhouette trailed behind them and
    jumped about: it's only used while standing still (`SilhouetteOnlyWhenStill`). Phones draw it
    blocky and late, so they always use the outlines (`SilhouettesOnPhones`).
  - When the silhouette is shown, the character draws nothing else on that floor, so there is
    never a double shadow. Where it can't work (the shadow crosses an edge or stairs, or mostly
    falls inside another shadow), the outlines are used.
  - Layered clothing (3D jackets, pants, shoes) casts no shadow of its own: its mesh only takes its
    shape on the body, so its outline was a shapeless blob. The body under it casts the shadow.
  - Default blocky bodies are real boxes and are drawn exactly, with corners. R6 limbs are blocks;
    an R15 limb is taken for a box when it has no mesh, when its mesh traces as a plain box, or
    (before it's traced, or if it can't be) when the player's avatar has no package for that limb.
    The script asks Roblox which limbs of each player's avatar come from a package (once per
    player, in the background). A package limb that only traces as a plain box (its real shape
    couldn't be read) gets a rounded stand-in instead, so a package never looks blocky. (The
    HumanoidDescription isn't used: its body part ids aren't sent to players' computers, so there
    they always read 0.)
  - **Avatars changed by another script.** A script that turns avatars blocky (or changes them any
    other way) is followed: twice a second each player's parts are checked for a new mesh, a mesh
    cleared or swapped, a mesh object's type, scale or offset edited, a part's shape changed, parts
    swapped for others, CharacterMeshes and accessories taken off. The shadow, the dark-side copies
    and the floor silhouette's copies are then made afresh. A limb whose mesh was swapped after it
    arrived is judged by its new mesh alone; the player's avatar saying it's a package no longer
    counts, so a package made blocky casts a blocky shadow.
  - **Physics scripts.** Some scripts move your body while the frame is being drawn. The "2006
    Physics" script tips the body over on a landing, sinks or dips it on its root joint, and moves
    you along trusses, all in RenderStepped. Just before each frame is drawn, your own shadow is
    redrawn if anything moved it since the frame's main pass, so it's under you in that same frame
    instead of one behind. The floor silhouette waits until the body itself is still, not only its
    root part. Shadow pieces can't be touched, stood on, climbed or hit by raycasts (`CanCollide`,
    `CanTouch` and `CanQuery` are off), so a physics script's ground and climbing checks never see
    them.
- **Players have dark sides, and shadows land on them too.** Every visible part of an avatar gets
  its dark side from a copy of itself, about one part each, that just follows it. (In-game, the
  flat dark pieces drawn on avatars before didn't show at all, so the head and body looked
  unshaded. The copies are drawn far enough off the surface to show on phones and while the
  avatar animates.)
  - A block (R6 limbs and torso, the default blocky R15 body) gets a block that reaches out of
    every side facing away from the sun and stays just inside the sides facing it. Each dark side
    is darkened evenly, by the same rule as the old shadow volumes.
  - The classic head gets a copy of the head pushed away from the sun and turned to the nearest
    edge between the old head mesh's 16 sides (one facing straight ahead, like the chest). Its
    dark side steps round facet by facet as the sun or the player turns, and the face goes dark
    exactly when the chest does.
  - Package bodies, other heads, hair, hats and glasses get a copy of their real mesh, pushed away
    from the sun, so only the side facing away from it darkens.
  - Parts under layered clothing (a jacket over the torso and upper arms, pants over the legs,
    shoes) reach out further (`LayeredClothingThickness`), past the clothing. Shadows landing on
    them are drawn out past the clothing too, so the jacket doesn't hide them.
  - Shadows landing on a player are drawn exactly, for the three nearest players: a roof's edge
    or another player's shadow cuts right across them, so it doesn't stop at the neck or at a limb.
    Blocks and the classic head take them on their own faces. Any other head shape (MeshPart heads,
    package heads on R6, dynamic heads) and package limbs take them on a shell fitted round the
    mesh's traced outline: the solid made by the flat planes that just touch the outline from 74
    directions for a head (26 for a limb). It holds the whole mesh, so a shadow drawn on it never
    hides inside the head, and it hugs a round head within a few hundredths of a stud. A part that
    is wholly inside a shadow is darkened by one copy a hair bigger than it instead, which is much
    cheaper on phones.
  - A MeshPart head whose mesh is really a box (a box-shaped head) is a box, not a rounded blob.
  - Dynamic heads keep their face bones in that copy, so it follows the face.
  - A character that is entirely in shade (indoors, under a roof) is darkened by one Highlight on
    the real avatar instead, so face, hair, hands and glasses all darken exactly. Only the nearest
    three get one (`MaxShadeHighlights`): Roblox draws 31 Highlights at most, the game's own
    included. Everyone else is darkened part by part.
  - Hair and hats don't shadow their own head. Their outline is a blob around the head, so that
    shadow used to black out the whole head.
  - Zoomed into first person, your own character's shadows disappear along with it.
- **Shadows land on everything behind the caster**: floors, walls, roofs, slopes, round parts,
  meshes, terrain, and other players.
  - A shadow continues from the floor up a wall and over a box, and is cut exactly at each
    surface's edge. Shadows on two faces that meet at an edge meet exactly, with no lit line.
  - Glowing (Neon) parts give off light, so shadows don't darken them.
- **Smooth shadow edges.** Shadows are drawn as plain see-through geometry, which Roblox
  anti-aliases. Wherever two shadows would overlap on a surface, one is cut away, so nothing is ever
  darker than one shadow. That includes a player's shadow over a building's shadow, one shadow
  across two floor tiles, and shadows from two things landing on a player. The pieces are as thin
  as Roblox allows (0.001 studs), so their sides don't show as lines along the seams. The old way,
  one Highlight, is still there (`RenderStyle = "Highlight"`), but Roblox draws Highlights without
  anti-aliasing, so their edges look jagged on phones.
- **Roblox's own shadows stay off.** `Lighting.GlobalShadows` goes off while the stencil shadows
  are on, and so does `Shadows` on lamps (PointLight, SpotLight, SurfaceLight), so Roblox's soft
  shadows never lie on top of these. This happens the moment the script starts. If the game
  switches either back on, it goes off again (checked every second as well). Key 9 (or removing the
  script) gives everything back.
- **Only where Roblox would have a shadow.**
  - A game that has its own shadows switched off (`Lighting.GlobalShadows` off when the script
    starts) gets no sun shadows from the script either, and a notice titled "Stencil Shadows" asks:
    "This game doesn't have shadows enabled. This script cannot work without shadows. Enable
    shadows anyway?" with Yes and No buttons. Yes draws the stencil shadows anyway; No (or letting
    the notice go) leaves the game without them. (`FollowGameShadows = false` always draws them.)
    If the game switches its shadows on later, the stencil shadows appear.
  - Parts with `CastShadow` off, see-through parts, ForceField parts, and parts a game hides on
    your screen only (`LocalTransparencyModifier`, like a roof that fades when you walk in) cast
    nothing.
  - Lamps (2013 edition) cast shadows only if their own `Shadows` is on, like in Roblox (it's off
    by default on new lights). A lamp with `Shadows` off still lights things up.
- **The whole map loads, in the background.** There is no start-up pause and no loading screen:
  the shadows near you appear within the first moments, and the rest of the map follows, nearest
  first, a little each frame, so the game doesn't freeze. Once a map is built it's kept, so
  nothing loads while you walk around. A map bigger than the limits (`WholeMapParts`, 12,000
  parts with EditableMesh; `PartsWholeMapParts`, 4,000 parts without) loads around you as you
  walk instead.
  - While it loads, a counter like Roblox's own notification boxes sits on the right of the screen
    (above the jump button on phones): "Stencil Shadows", "Loading shadows... 63%", how many
    parts are done ("1,234 of 1,950 parts") and a bar. Its Hide button puts it away; it slides
    away by itself once everything is built (`LoadingCounter = false` never shows it).
  - When everything is built, a notice titled "Stencil Shadows" says so: "Loading complete: the
    whole map's shadows are ready (12 s)." (On a map too big for that: "Loading complete: the
    shadows around you are ready (5 s). This map is too big to load all at once, so farther
    shadows load as you walk.") `LoadingMessage = false` turns it off.
  - The start-up pause from earlier versions is still there as `LoadPause`, off: freezing the game
    while loading made it laggy.
  - Floors made of parts with `CanQuery` off (often roads, decorations, or a visible floor over an
    invisible one) take shadows too. Roblox's spatial queries skip such parts, so the script keeps
    a grid of its own for them.
  - If a part's shadow fails to build (something unusual about it), it's tried again a few seconds
    later instead of being skipped for good.
  - Loading is fast: until the first load is complete, the script starts at 9 ms a frame
    (`LoadingBudget`; 6 ms on phones, `MobileLoadingBudget`) and grows that while the game keeps
    running smoothly (about 48 fps on a computer, 27 on a phone), up to twice as much. It shrinks
    step by step when frames slow down (below about 36 fps, or 21 on a phone), down to the normal
    budget, never below. The frame rate it goes by is smoothed over several frames, so one slow
    frame doesn't throw it off. After that it goes back to a small budget (`FrameBudget`, 4.2 ms;
    `MobileFrameBudget`, 2.5 ms on phones), so walking into new areas of a big map doesn't stutter.
  - **A turning sun doesn't start the load over.** In a game with a day/night cycle the sun moves
    all the time, and every small move (`LightUpdateAngle`, 0.6 degrees) used to start the whole
    map again: on a phone in a 1,800-part lobby the counter sat at "1 of 1,832 parts" for most of a
    minute. Now, while the map is still loading, the light is only taken again once it has turned
    25 degrees (`LoadingLightAngle`); after that, 8 degrees while a rebuild is still going
    (`RebuildLightAngle`). Once everything is built it
    follows the sun as closely as before.
  - **Players walking about don't hold the map up.** Your own shadow and the nearest player's are
    redrawn every frame they move. On a phone with a detailed avatar (a jacket, hair, glasses) that
    took the whole frame, so the counter stood still for as long as you walked. Now the map always
    gets a share of each frame (60% of the budget while loading, 30% after) however long the players
    took. While the map's shadows are first being built, only your own shadow is redrawn every frame
    (other players' when there's time), and the shadows that land *on* players come once the map's
    are built; until then a part of a player standing in a shadow is darkened whole, as for players
    further away.
  - **Fewer pieces where nobody looks.** The faces of a block that lie flat against another block
    (the ends of walls that meet, the top of a block under another) get no shadows drawn on them.
    Overlapping shadows are cut against bigger parts' shadows first, so a big wall's shadow stays
    whole and small things are cut instead (fewer pieces). In a test lobby of 1,835 parts on a
    phone, the whole map now loads in about 5 seconds with 68,000 pieces; before, it had made
    71,000 pieces by the time 1,093 parts were done.
  - **Huge maps.** When the sun moves, every still part is filed again by where it's seen from the
    sun. On a map of tens of thousands of parts that froze the game for a moment each time; it's
    now done a slice at a time inside the frame's budget (moving characters' shadows carry on
    meanwhile).
  - **Round-based games.** Games that keep their maps in ReplicatedStorage or Lighting until a round
    starts (`PreloadFolders`) get those maps' meshes read and their round parts' shapes worked out
    ahead of time, in the background after the first load (`PreloadMaps`), so a new map's shadows
    build fast. When a new map arrives (`NewMapParts`, 150 still parts within `NewMapSeconds`, 3, after the
    first load), it loads like the first one did: the loading budget, the counter starting over,
    and its own notice ("Loading complete: the new map's shadows are ready", `NewMapBoost`).
  - Shadow pieces in parts mode are made by cloning one ready-made piece (one call instead of a
    dozen property changes each) and are moved into place all at once with `BulkMoveTo`.
  - Each shadow only looks at the parts actually in its way. Seen along the sunlight, a part can
    only shadow what lies right behind its own outline, so still parts are filed in a grid by where
    they are seen from the sun, and a shadow looks up a few grid cells. (It used to ask Roblox for
    every part in a box reaching 600 studs toward the sun; seen from the side that box covers most
    of a map, so Roblox tested nearly every part each time. In a test town of 800 parts loading is
    about 3.5 times faster, with exactly the same shadows.)
- **Phones and slower devices (`Performance`).** On a phone or tablet drawing with parts (no
  EditableMesh), every piece of shadow is a part, so `Performance = "Auto"` switches to `"Fast"`
  there: a ball's dark side is one smooth piece instead of a few hundred facets (a tree top costs
  40 parts instead of 300), balls take no shadows on them, and round shadows have fewer sides.
  Computers and games with EditableMesh keep `"Quality"`. Either can be forced.
- **Pixelated shadows.** `ShadowShape = "Pixelated"` draws every shadow as square pixels on a world
  grid (`PixelSize` studs), like a low-resolution shadow map. The exact silhouette is off then, so
  players' shadows are pixels like the rest.
- **Lamps controlled by the script.** `LampBrightness` and `LampRange` multiply every lamp's
  Brightness and Range, and `LampColor` (a Color3) recolors them all, including lamps added later
  and lamps the game changes itself (a flickering light keeps the setting on its new values).
  Switching the shadows off, or removing the script, puts every lamp back. With
  `LampBrightness = 0` Roblox's own lamp light is off and, in the 2013 edition, only the stencil
  system's pools of light show. `LightFade` is the faded edge of those pools.
- **Localized ambient light.** Roblox has one ambient light for the whole game, so a dark room is as
  bright as outdoors. Put a part (usually invisible, `CanCollide` off) over a room and give it the
  attribute `AmbientZone = true` (or the CollectionService tag `AmbientZone`), plus any of the
  attributes `Ambient`, `OutdoorAmbient` (Color3), `Brightness`, `ExposureCompensation` (numbers).
  While the camera is inside it, the lighting fades over to those values in `AmbientFadeTime`
  seconds, and back outside (the smallest zone wins where they overlap). `IndoorAmbient` (a Color3)
  does it without zones: it's used whenever there's a roof over the camera. The game's own values
  are kept up to date if the game changes them, and come back when the shadows are switched off.
- **Baked shadows.** The map's still shadows can be saved into the place, so they don't have to be
  built every time (see [Baking shadows](#baking-shadows)).
- **Building tools work.** Parts spawned, cloned, dragged, resized or deleted (BTools, F3X, scripts)
  get their shadows updated by the next frame.
- **Works next to retro texture scripts.** Stud scripts (like the "Fast Textures" addon for the
  Bloxy Paradox project) put a stud texture on every part whose surfaces aren't smooth, and some
  retro scripts give every new part studded surfaces. Shadows stay plain: every shadow piece has
  smooth surfaces, goes on the stud script's list of parts it has already done
  (`_G.RetroTrackedParts`), and any texture or decal another script puts on a shadow is taken off
  again.
- **Shadows keep their material.** Scripts that set every part's material (all SmoothPlastic, say)
  can't change the shadows': each shadow piece sets its material straight back (Neon, which stays
  flat black whatever the light; plastic would be lit and shiny), while the map's own parts change
  as that script wants. Against a script that keeps setting it, a piece gives up after 20 times a
  second rather than the two fighting forever.
- **Moving things update every frame**: characters, unanchored parts, vehicles (one shadow job per
  assembly) and tweened parts. You, the nearest other player and the two nearest moving things are
  redrawn every frame they move, however little time there is to spare, so their shadows never
  trail behind them; the rest when there's time. A part that stops moving goes back into the
  map's shadows. Faces of an avatar's blocks tucked inside another block (the legs' tops under
  the torso) get no shadows worked out, which keeps walking smooth.
- **Sun and moon.** Shadows follow the sun, or the moon at night. When neither is up they hide.
- **Lamps (2013 edition).** PointLights shine all around; SpotLights and SurfaceLights only inside
  their cone (`Angle`, `Face`). Where a lamp shines strongly (`LightPoolSize` of its Range), the
  sun's shadow is taken away, with a ring at half darkness around it (`LightFade`). If the light
  has `Shadows` on, parts between the lamp and a surface keep a full shadow there, pointing away
  from the lamp, and the ring doesn't stack on it. The same goes for shadows on terrain, round parts' dark sides, and
  characters: a player standing in a lamp's light gets no dark sides and no sun silhouette there.
  Switching, moving or changing a lamp redraws what it reaches.
- **Smooth while walking around.** Shadows that look the same at every level of detail (blocks on
  blocks) aren't rebuilt when you walk closer or further away, still parts' shadows under a moving
  player are worked out once instead of every frame, and the silhouette's floor check runs only
  when the shadow has moved.
- **Toggle** with 9. Turning it off hides the shadows and restores `Lighting.GlobalShadows`.
- **Something looks wrong?** Set `ShowDiagnostics = true` at the top of the script. A small box in
  the corner then says what the script sees: whether the sun (or the game's shadow setting) allows
  shadows, your avatar's parts and head, how many dark-side copies are showing, whether your floor
  shadow is the exact silhouette (and if not, why not), the number of Highlights in the game, and
  the last error. A screenshot of it shows what's going on.

## Dynamic shadows

`DynamicShadows = true` gives the look of the versions after 2013. Roblox's own shadows
(`Lighting.GlobalShadows`) stay on and draw everything except characters. That covers the map,
moving parts, vehicles, and lamps' shadows (lamps keep their `Shadows`). Characters (players, and
NPCs with a Humanoid) keep their stencil shadow: their real outlines, and on a computer the exact
silhouette while standing still. It works with both editions.

- **No double shadows of players.** Roblox's shadow of a character is switched off on your screen
  only (its parts' `CastShadow`) while it has a stencil shadow. It comes back for characters out of
  range (`DynamicDistance`, `MaxCharacters`), when you press 9, and when the script stops. Each
  part's own setting is kept, so a part the game gave no shadow casts none, and a game switching
  one on is followed.
- **No darker patch inside the map's shadow.** The script still knows where every map part is, so a
  player's stencil shadow isn't drawn where the map's shadow already lies, in both styles.
  Roblox's shadows are softer and depend on the game's lighting technology, so the edges may not
  meet exactly. (The Voxel technology's shadows are blocky.)
- **Nothing is built for the map,** so loading is quick.
- **Avatars are lit by Roblox.** There are no dark-side copies, and the map's shadows on players
  are Roblox's. Another player's stencil shadow can still land on you.
- **With `Edition = 2013`,** lamps light up players' stencil shadows; Roblox draws lamps' shadows of
  everything.
- **A game with its shadows off** gets the same notice as always. Yes switches Roblox's shadows on
  for the map too; the game's setting comes back when the script stops. If the game switches its
  shadows off later, the stencil shadows go too.
- **Both styles work.** `"Direct"` draws players' shadows as see-through pieces with smooth edges;
  `"Highlight"` merges them with one Highlight. Either way the map's shadows are Roblox's.
- Baked shadows aren't used.

## Settings

All settings are in the `CONFIG` table at the top of the script.

| Setting | Default | What it does |
| --- | --- | --- |
| `Edition` | `2008` | `2008`: the classic look. `2013`: lamps light up the shadows and cast their own there. |
| `DynamicShadows` | `false` | Roblox's own shadows for the map, stencil shadows for players (see [Dynamic shadows](#dynamic-shadows)). |
| `RenderStyle` | `"Direct"` | `"Direct"`: see-through geometry with smooth edges, overlaps cut apart. `"Highlight"`: merged by one Highlight (jagged edges on phones; balls cost fewer parts). |
| `ShadowTransparency` | `0.6` | Shadow darkness with the Highlight style. Lower is darker. |
| `DirectTransparency` | `0.62` | Shadow darkness with the Direct style. |
| `ShadowColor` | black | Shadow color. |
| `RoundShading` | `"Blocky"` | Dark sides of balls and cylinders. `"Blocky"`: in steps, like the old engine. `"Smooth"`: along the real curve. `false`: Roblox's own shading. |
| `LightPoolSize` | `0.6` | How much of a lamp's Range takes the shadow away fully. |
| `LightFade` | `true` | A ring at half darkness around each pool of light. |
| `LoadPause` | `false` | Freeze at the start until nearby shadows are built (off: it made joining laggy). |
| `LoadWholeMap` | `true` | Build the whole map in the background and keep it, unless it's bigger than the limits below. |
| `LoadingMessage` | `true` | A notice once the shadows have finished loading. |
| `LoadingCounter` | `true` | A counter (with a Hide button) on the right of the screen while they load. |
| `WholeMapParts` | `12000` | Most parts for a whole-map load with EditableMesh. |
| `PartsWholeMapParts` | `4000` | The same when drawing with parts. |
| `WholeMapPauseMax` | `20` | The longest the pause may last for a whole map, in seconds (`LoadPauseMax`, 5, otherwise). |
| `ShadowDistance` | `520` | On bigger maps, map shadows are kept within this many studs of the camera. |
| `PartsShadowDistance` | `300` | The same, when drawing with parts because EditableMesh is off. |
| `FollowGameShadows` | `true` | A game with its own shadows switched off (`Lighting.GlobalShadows`) gets no sun shadows either. |
| `ShadeBackFaces` | `true` | Darken the sides of parts that face away from the sun. |
| `GlowingPartsStayLit` | `true` | Neon parts are never darkened. |
| `ExactSilhouettes` | `true` | On flat lit floors, characters cast their exact silhouette (ViewportFrame). |
| `SilhouetteOnlyWhenStill` | `true` | Only while the player stands still (a walking player's would trail behind). |
| `SilhouettesOnPhones` | `false` | Phones draw it blocky and late, so they use the outlines. |
| `MaxSilhouettes` | `4` | How many characters (nearest first) can have one at a time. |
| `AvatarOutlines` | `true` | Elsewhere, cast avatars' real outlines, using hidden hull copies of their meshes. |
| `ShadowsOnAvatars` | `true` | Avatars' dark sides, and darkening where they stand in shadow. |
| `MaxShadeHighlights` | `3` | Characters (nearest first) fully in shade that get one Highlight; the rest are darkened part by part. |
| `CharacterSurfaceOffset` | `0.035` | How far shadows landing on characters float off them, plus 0.001 per stud of camera distance (the map uses `SurfaceOffset`, 0.04). |
| `CharacterShadeOffset` | `0.04` | How far a body part's dark side reaches out of it, plus 0.001 per stud of camera distance. |
| `LayeredClothingThickness` | `0.1` | How far it reaches out of parts under layered clothing. |
| `TransparentShadows` | `false` | See-through parts cast lighter shadows tinted with their color. |
| `MinShadowElevation` | `8` | A sun lower than this many degrees is raised, so shadows don't stretch forever. |
| `MaxShadowLength` | `600` | How far past its caster a shadow can reach. |
| `Backend` | `"Auto"` | `"EditableMesh"`, `"Parts"`, or automatic. |
| `FrameBudget` | `4.2` | Milliseconds of shadow work per frame. |
| `MobileFrameBudget` | `2.5` | The same on phones and tablets. |
| `LoadingBudget` | `9` | Milliseconds of work per frame until the first load is complete; grows up to twice this while the game runs smoothly, shrinks toward the normal budget when it doesn't. |
| `MobileLoadingBudget` | `6` | The same on phones and tablets. |
| `LoadingLightAngle` | `25` | While the map first loads, degrees the sun must turn before the load starts over. |
| `RebuildLightAngle` | `8` | The same while a later rebuild is still going (`LightUpdateAngle`, 0.6, otherwise). |
| `HideBuriedFaces` | `true` | No shadows on faces lying flat against other blocks (wall ends, a block's top under another). |
| `Performance` | `"Auto"` | `"Fast"`: far fewer shadow pieces (balls' dark sides as one piece, no shadows on balls). `"Quality"`: everything. `"Auto"`: Fast on phones and tablets drawing with parts. |
| `ShadowShape` | `"Smooth"` | `"Pixelated"`: shadows made of square pixels on a world grid. |
| `PixelSize` | `1` | Pixel size in studs for `"Pixelated"`. |
| `LampBrightness` | `1` | Every lamp's Brightness times this (put back when switched off). |
| `LampRange` | `1` | Every lamp's Range times this (at most 60). |
| `LampColor` | `false` | A Color3 for every lamp (`false`: their own colors). |
| `MaxLampRange` | `60` | `LampRange` never takes a lamp past this. |
| `AmbientZones` | `true` | Parts with the attribute or tag `AmbientZone` set the ambient light while the camera is inside. |
| `IndoorAmbient` | `false` | A Color3: the ambient light whenever there's a roof over the camera. |
| `IndoorOutdoorAmbient` | `false` | The outdoor ambient there (`false`: the same as `IndoorAmbient`). |
| `IndoorRoofHeight` | `120` | How far above the camera a roof can be for `IndoorAmbient`. |
| `AmbientFadeTime` | `0.8` | Seconds the ambient light takes to change over. |
| `PreloadMaps` | `true` | Read the meshes of maps kept in `PreloadFolders` ahead of time. |
| `PreloadFolders` | `{"ReplicatedStorage", "Lighting"}` | Where round-based games keep their maps. |
| `NewMapBoost` | `true` | A new map arriving after the first load loads like the first one (budget, counter, notice). |
| `NewMapParts` | `150` | Still parts arriving within `NewMapSeconds` that count as a new map. |
| `NewMapSeconds` | `3` | The time window for `NewMapParts`, in seconds. |
| `UseBakedShadows` | `true` | Use a baked shadows model in the Workspace while the sun is where it was baked... |
| `BakedLightAngle` | `1.5` | ...within this many degrees. |
| `ExportBothSides` | `true` | `ExportObj` writes each triangle facing both ways. |
| `IgnoreAttribute` | `"NoStencilShadow"` | Set this attribute to `true` on a part or model to leave it out. |
| `ShowDiagnostics` | `false` | A small box in the corner says what the script sees (to screenshot when something looks wrong). |

On phones, lower `MobileFrameBudget` or `PartsShadowDistance` if the game still feels heavy.

Other scripts can control it through `_G.StencilShadows`: `SetEnabled(bool)`, `Toggle()`,
`IsEnabled()`, `Rebuild()`, `GetStats()`, `Bake(parent)`, `ExportObj()` and `Destroy()`.
`GetStats().backend` says whether shadows are drawn with `"EditableMesh"` or `"Parts"`,
`GetStats().wholeMap` whether the whole map is kept, and `GetStats().detail` whether it runs at
`"Fast"` or `"Quality"`.

## Baking shadows

A map whose sun doesn't move can have its still shadows saved into the place: no building them
when players join, and they show even without the script. (Moving things, characters and anything
added later still get live shadows.)

1. In Studio, press **Play** and wait for "Loading complete".
2. In the command bar (switch it to the client side), run `_G.StencilShadows.Bake()`. A model named
   `StencilShadowsBaked` appears in **ReplicatedStorage**. It holds every still shadow as plain
   parts, one model per shadow layer, each with the Humanoid and Highlight the look needs already
   set up. It also notes the sun's direction and which parts it has the shadows of.
3. Copy it, press **Stop**, and paste it into the **Workspace**. Publish.

With the script running and `UseBakedShadows` on, the bake is used while the sun is within 1.5
degrees (`BakedLightAngle`) of where it was baked: nothing is built for the parts it has, and its pieces are drawn
under the same Highlight as the live shadows (so a player's shadow over them doesn't get darker in
the Highlight style). If the sun moves away (or `UseBakedShadows` is off), the bake is hidden and
the shadows are built live as usual; when the sun comes back, the bake is used again. A part that
moved, or was added after baking, gets live shadows; bake again after changing the map. (Bake
with the same `RenderStyle` the game uses: a bake made in another style is shown on its own.)

`_G.StencilShadows.ExportObj()` gives the same shadows as a Wavefront `.obj` file's text (one object
per shadow layer, at most 10,000 triangles each, both sides of every triangle unless `ExportBothSides` is off), and copies it to the
clipboard where that's possible (executors with `setclipboard`). Save it as a `.obj` file to bring
it into Studio's 3D importer or any 3D program. Imported meshes need a shadow look of their own:
put them in a model with a Humanoid and a Highlight (as in a baked model), or give them a dark
transparent material.

## How it works

1. **Light.** The script reads `Lighting:GetSunDirection()`, or the moon at night. It only rebuilds the
   map when the light moves more than `LightUpdateAngle` degrees.
2. **Casting.** Each caster's corners or curves give its outline as seen from the sun.
   - For every surface behind the caster (found with one `GetPartBoundsInBox` along the light),
     that outline is projected onto the surface's plane and clipped to the face.
   - If the caster sticks into the surface, only the part in front of it casts.
   - Shadows on terrain are draped over a small grid of raycasts.
3. **No stacking.** In the Direct style, each still part has a fixed place in line. A shadow on a
   surface has the shadows of the parts before it on that surface cut out of it (a polygon
   difference), and a moving part's shadow gives way to all still ones. When a part moves, the
   shadows that gave way to it are redrawn.
4. **Drawing.** The shadow polygons are split into triangles and written into EditableMesh pages,
   one per 256-stud cell. Without EditableMesh, each triangle becomes two wedge parts, each
   rectangle one thin block, and each trapezoid (a ball's facet) one block and two wedges.
   - Direct style: 62% transparent black Neon.
   - Highlight style: 99.9% transparent, painted by a Highlight (black fill, 0.6 transparency,
     Occluded). A Humanoid in the model makes the Highlight draw on such transparent parts.
5. **Lamps (2013 edition).** For each shadow polygon near a lamp, the lamp's pool of light on that
   plane is worked out (a disc, cut to the cone for spot and surface lights). The pool is cut out
   of the shadow, except where a part between the lamp and the surface casts a shadow from the
   lamp (projected from the lamp's position).
6. **Scheduling.** Still parts are bucketed into 64-stud chunks that load nearest-first, a few
   milliseconds each frame. Maps within the whole-map limits are built completely and kept; on
   bigger ones, chunks unload when far away. To find what a shadow falls on (and what else
   shadows the same spot), still parts are also filed in a 16-stud grid in light space (across the
   sunlight), refiled when the sun moves.
   Moving parts and characters have their own per-frame jobs.

## Indoors: how the old stencil shadows behaved

Sources:

- Roblox's 2012 engineering blog post
  ["Shadows on ROBLOX: Past, Present, and Future"](https://blogarchive.pages.dev/2012/10/shadows-on-roblox-past-present-and-future)
  describes the old shadow as "a darkened shadow with pixel-perfect edges", "essentially an extruded
  version of an object that darkens everything within it".
- The [Ogre 3D manual](https://www.ogre3d.org/docs/manual.old/manual_73.html) covers the engine
  family these shadows came from. It says this kind of shadow works "by darkening an already
  rendered scene with a fixed colour", and that it darkens "the areas of shadow uniformly,
  irrespective of the amount of light which would have fallen on the shadow area anyway".
- On the DevForum thread, PointLights are dated to March 2013 and the stencil shadows to early
  2014, so both were in the game for most of 2013.

What that means inside a building:

- **The roof's shadow covers the whole room.** Everything under it sits inside one shadow volume,
  so floors, walls, furniture and players all get the same, even darkening.
- **Shadows inside don't stack.** A player's shadow on a floor that is already in the roof's shadow
  doesn't show, because a spot is either in shadow or not.
- **Sunlight through windows and doors makes sharp bright patches.** These are the only lit areas
  indoors in the classic script.
- **Lamps.** In the classic script lamps are dimmed along with everything else, as the fixed-colour
  darkening did. The 2013 edition lets lamps light up the shadows around them.
- **Roblox's own lighting goes off.** Many games make interiors dark with Roblox's own shadows,
  which this script turns off (`DisableRobloxShadows`) so they don't double up outdoors.

## Known limits

- **Parts with `CanQuery` off** take and cast shadows, but the raycast checks (whether a player
  stands in shade, whether a spot is lit) don't see them.
- **Direct style.**
  - Shadows on terrain, and shadows from several parts landing on a character, can still overlap
    and look darker there.
  - Balls' dark sides use a small Highlight of their own (with parts), so their stepped edge isn't
    anti-aliased.
  - Building takes about twice the CPU time, because overlaps are cut on the CPU.
- **Highlight style.** Roblox draws at most 31 Highlights at once, and draws them without
  anti-aliasing ([DevForum feature request](https://devforum.roblox.com/t/anti-aliasing-for-highlight-instances/1862811)).
  A fully shaded character uses a Highlight in both styles (the nearest three at most). If the
  game itself uses many Highlights, the balls' dark-side layer (one Highlight) may not be drawn.
- **Mesh data.** Reading a MeshPart's mesh needs permission for that asset, usually yours or your
  group's. Other meshes fall back to a raycast-sampled outline, which is convex, so holes in such
  meshes are filled in.
- **Receiving shadows on meshes.** MeshParts only receive shadows on their own surface when their
  mesh can be read and is small enough (`MeshReceiverTriangles`). Otherwise, flat meshes and unions
  use their bounding box.
- **Avatars.**
  - Each body part casts its convex outline, so a gap inside one part (between hair spikes, say)
    is filled in. That's the shadow on phones, and on a computer while the player walks or stands
    off a flat floor.
  - The exact silhouette (computers, standing still) is a texture, so its edges are a little
    softer. Layered clothing isn't part of it.
  - Layered clothing has no copy of its own (it only takes its shape on the body). The parts under
    it reach out by `LayeredClothingThickness` instead: a puffier coat can still hide that, and a
    tight shirt shows it floating a hair off the cloth up close.
  - A pushed copy pokes out past the outline of a head or mesh a little on its dark side
    (about 0.05 studs up close).
  - Shadows landing on a mesh head or package limb sit on its shell, a few hundredths of a stud
    off the mesh (more over a face's dips, like the eyes). A limb whose mesh can't be traced at all
    (its rounded stand-in) still darkens as a whole or only on its dark side. Hair and hats take
    no shadows of their own.
  - Hair and hats don't cast shadows on their own character.
  - Dynamic heads: Roblox's skinning wasn't available to test here. If a dynamic head's copy
    still doesn't draw, the whole-character Highlight still covers it in shade.
- **Lamps (2013 edition).** Only still parts cast shadows from lamps (not players), and only lamps
  whose `Shadows` was on. A lamp's pool is a disc or cone with one softer ring, not Roblox's exact
  falloff. Lamps' own Roblox shadows are switched off, since these replace them (not with
  `DynamicShadows`, where Roblox draws them).
- **Following the game's shadows.** Only the game's setting when the script starts, or switching
  shadows on later, is seen: a game that switches its shadows off later (say at night) keeps the
  stencil shadows, because the script keeps Roblox's own off already. (With `DynamicShadows` the
  game's setting is followed all along.)
- **Not tested in Roblox itself.** The requester tests each version in a real game on a phone. The
  fixes in this version were checked with the Luau parser, linter and simulation suite below, on a
  rebuilt copy of the requester's avatar (R15 blocky body, classic head, spiky hair, sunglasses,
  layered jacket).

## Testing

The script was run unmodified in a simulated Roblox runtime: a Luau interpreter plus mocked engine
APIs whose property and method checks follow Roblox's API dump.

The 115 scenarios compare the shadow triangles it draws against independently computed projections.
They cover:

- Every shape, clipping, parts sunk into the floor, shadows falling 450 studs.
- Moving and resting parts, vehicles, removal, building tools.
- Characters: R6, R15, packages, blocky bodies (found by their missing meshes, not the
  HumanoidDescription), the classic head, first person, avatar outlines from hull copies, package
  avatars darkening in shadow. Dark sides: block copies reaching out of exactly the sides facing
  away from the sun, the head's copy turned to a facet edge with the face going dark together with
  the chest, no flat pieces on dark sides, and a full avatar with spiky hair, sunglasses and a
  layered jacket (parts under the jacket reach past it, the jacket casts no blob). A roof's
  shadow edge crossing a MeshPart head, a package head on R6 and a dynamic head (it lands on the
  lit side, only inside the roof's shadow, and close to the head), a head wholly in shadow
  getting one bigger copy instead, a box-shaped MeshPart head, and shadows on a jacket drawn out
  past it.
- The exact silhouette (every body point's shadow lands at the same spot on the canvas and in the
  camera image), its fallbacks, and a floor made of two parts.
- Hair not blacking out its own head, hair getting its own shading, dynamic heads keeping their
  bones, the one Highlight for a character entirely in shade (the nearest three at most).
- Blocky balls (each classic facet dark or lit as a whole, tight on the ball, the classic outline,
  dark all over under a roof), with EditableMesh and with parts.
- The Direct style: no overlaps anywhere on the floor, across floor tiles, after a part moves, on
  players, and between a lamp's ring and its shadows; the same coverage as the Highlight style;
  0.001-stud pieces; balls with their ball-shaped middle.
- Lamps in the 2013 edition (lit pool, softer ring, a crate's shadow from the lamp, switching off,
  spot and surface lights lighting only their cone, a player in a lamp's light, a light with
  `Shadows` off lighting things up without casting shadows), the classic edition ignoring them, and
  lamps' own Roblox shadows switched off and back on with key 9.
- A game with its own shadows off getting none, with the notice's exact words (and getting them
  once it switches them on), and the diagnostics box.
- A walking player's shadow at their feet every frame (the silhouette only once they stand
  still), phones using the outlines, the nearest moving thing's shadow keeping up with it with no
  time to spare, a package whose meshes can only be traced as boxes not casting a blocky shadow,
  and hidden faces of an avatar's blocks skipped.
- The whole map loading in the background with no pause (far islands too), the "Loading complete"
  notice said exactly once, and a map too big for that saying so; the loading counter counting up,
  hiding with its button, and going once loading is complete.
- The no-shadows notice's Yes and No buttons.
- A physics script moving your body while the frame is drawn: the shadow is under the body that
  same frame, and the silhouette waits for the body, not only its root, to be still.
- `DynamicShadows`, with both styles and both backends: Roblox's shadows left on for the map, moving
  parts and lamps, and only characters casting stencil shadows. Roblox's shadow of them is switched
  off, then put back out of range, with key 9 and on Destroy. A part's own `CastShadow` is kept, a
  player's shadow isn't drawn inside the map's, and a game with its shadows off is handled. With
  the 2013 edition, a lamp lights up a player's stencil shadow. Settings given through
  `_G.StencilShadowsConfig` before it starts, including either style with dynamic shadows.
- Loading a town of 800 parts without a single box query (the light-space grid).
- A stud script's textures kept off the shadows, and an "all SmoothPlastic" script unable to change
  the shadows' material.
- A blocky player whose limbs have box meshes casting boxes, whether the meshes can be traced or
  not, and a package limb that only traces as a box casting a rounded stand-in.
- Walking around a kept map: only shadows that depend on the level of detail are rebuilt.
- A sun that keeps turning while a map loads (it used to never finish), phones in parts mode using
  far fewer pieces (`Performance`), no shadows on faces buried against other blocks, pixelated
  shadows lying on their grid at about the smooth shadow's size, lamps' brightness, range and
  color set and put back (lamps added later too), an ambient zone fading in and back out, the next
  round's map loading with its own notice, a huge map filed again a slice at a time with the same
  shadows, and baking: the model's layers with their Humanoid and Highlight, the `.obj` export,
  the bake used under the live Highlight with nothing built for its parts, hidden while the sun is
  elsewhere, used again when it returns, and put back when the script stops.
- No pause by default (shadows and Roblox's shadows switched off from the first frames), Roblox's
  shadows switched back off within a second when a script sneaks them on, floors with `CanQuery`
  off taking shadows, ForceField and locally hidden parts casting nothing, the silhouette coming
  back after a game clears the PlayerGui; and, switched on, the start-up pause, whole-map loading
  and huge maps still streaming.
- The wedge-part fallback, exact concave meshes, ray-sampled meshes, terrain, sun, moon and night,
  oversized shadows split across pages, tight time budgets, streaming, EditableMesh memory running
  out, failed mesh loads, edges meeting without gaps, and Neon parts.
