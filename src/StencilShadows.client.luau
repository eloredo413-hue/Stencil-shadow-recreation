--!optimize 2
--[[
	============================================================================================
	 CLASSIC STENCIL SHADOWS - a real-time recreation of Roblox's old (2008-2013) stencil shadows
	============================================================================================
	 Setup: put this in a LocalScript in StarterPlayer > StarterPlayerScripts.
	        Press 9 to switch between Roblox's shadows and the stencil shadows.
	        Pick the look at the top of CONFIG: Edition 2008 (the classic look: only the sun and
	        moon) or 2013 (lamps light up the shadows too), and DynamicShadows (Roblox's own
	        shadows for the map, as in later versions, while players keep stencil shadows).

	 How it works (the same approach as the "real-time stencil shadow system" on the DevForum):

	 * Every opaque part is a shadow caster. Its outline is pushed along the light direction onto
	   every surface behind it (a shadow volume), cut to fit each surface exactly, split into
	   triangles and written into EditableMeshes (or, where EditableMesh isn't allowed, thin wedge
	   parts and blocks). Blocks use their corners, meshes their real triangles or a sampled
	   outline, balls and cylinders the old engine's 16 x 8 facets (their dark side in steps).
	 * Shadows are drawn as plain see-through geometry with smooth edges ("Direct"); where two
	   shadows overlap on a surface one is cut away, so nothing is ever darker than one shadow -
	   which is exactly what made stencil shadows look the way they did. ("Highlight" instead
	   merges everything with one Highlight, whose edges look jagged on phones.)
	 * Shadows near you appear right away and the rest of the map loads in the background (nearest
	   first, inside a small per-frame time budget, no pause), with a notice when it's done. Moving parts, vehicles and characters are rebuilt whenever
	   they move. Shadows also land on players and loose parts, drape over terrain, and the sides
	   of parts that face away from the light are dark, as if inside the old shadow volumes.
	   Only parts Roblox would give a shadow cast one (CastShadow on, not see-through or hidden),
	   and only in games that have shadows switched on (FollowGameShadows).
	 * Characters cast their real outlines, rebuilt every frame they move (and, on a computer,
	   their exact silhouette - a black copy seen from the light - while standing still on a flat
	   floor). Their dark sides come from copies of their parts: a
	   block that reaches out of a body block's dark sides, and copies of heads (in the old head's
	   facet steps), hair and meshes pushed away from the light; a character fully in shade is
	   darkened by one Highlight.
	 * Shadows follow the sun, and the moon at night. In the 2013 edition (Edition = 2013) lamps
	   light up shadows where they shine and cast stencil shadows of their own there (lights
	   with Shadows off just light things up, like in Roblox).
	 * DynamicShadows: Roblox draws the map's shadows itself (the later versions' look), and only
	   characters cast stencil shadows - Roblox's shadow of a character is switched off on this
	   screen while it has a stencil one.
	 * Something looks wrong? Set ShowDiagnostics = true and screenshot the box it shows.

	 * Round-based games: maps kept in ReplicatedStorage / Lighting are prepared ahead of time, and
	   a new map loads like the first one. Phones drawing with parts use fewer pieces
	   (Performance). Extras: pixelated shadows (ShadowShape), lamps turned up / recolored by the
	   script (LampBrightness, LampRange, LampColor), localized ambient light (AmbientZones,
	   IndoorAmbient), and baked shadows (Bake / ExportObj, UseBakedShadows - see the README).

	 Other scripts can use _G.StencilShadows:  SetEnabled(bool), Toggle(), IsEnabled(),
	 Rebuild(), GetStats(), Bake(parent), ExportObj(), Destroy(). Settings can also be given
	 before it starts: _G.StencilShadowsConfig = {Edition = 2013, DynamicShadows = true}.
	============================================================================================
]]

local CONFIG = {
	-- Which Roblox ------------------------------------------------------------------------------
	Edition = 2008,                       -- 2008: the classic look (2008 to early 2013): only the
	                                      --       sun and moon matter, lamps are shadowed too
	                                      -- 2013: lamps (PointLights, SpotLights, SurfaceLights)
	                                      --       light up the shadows where they shine and cast
	                                      --       their own there, as in 2013
	DynamicShadows = false,               -- true: Roblox's own (dynamic) shadows for the map and
	                                      -- everything in it, like the later versions; players
	                                      -- keep their stencil shadows (Roblox's shadow of them
	                                      -- is switched off on your screen). Works with either
	                                      -- Edition

	-- Controls ----------------------------------------------------------------------------------
	ToggleKey = Enum.KeyCode.Nine,        -- switches between Roblox shadows and stencil shadows
	StartEnabled = true,

	-- Look --------------------------------------------------------------------------------------
	ShadowColor = Color3.new(0, 0, 0),
	ShadowTransparency = 0.6,             -- Highlight fill transparency (0.6 = the classic darkness)
	RenderStyle = "Direct",               -- "Direct":    plain see-through geometry with smooth
	                                      --              (anti-aliased) edges; overlapping shadows
	                                      --              are cut apart so they never stack
	                                      -- "Highlight": merged by one Highlight (Roblox draws
	                                      --              Highlights without anti-aliasing, so
	                                      --              their edges look jagged on phones)
	DirectTransparency = 0.62,            -- part transparency used by the "Direct" style
	SurfaceOffset = 0.04,                 -- how far shadows float off a surface (stops z-fighting)
	CharacterSurfaceOffset = 0.035,       -- the same for shadows landing on characters (+ a bit
	                                      -- more the farther away they are)
	CharacterShadeOffset = 0.04,          -- how far a body part's dark side reaches out of it
	LayeredClothingThickness = 0.1,       -- ...out of parts under layered clothing (a jacket)
	ShadeBackFaces = true,                -- sides facing away from the light are shadowed too
	RoundShading = "Blocky",              -- dark sides of balls / cylinders: "Blocky" = in steps,
	                                      -- facet by facet, like the old engine's low-poly balls;
	                                      -- "Smooth" = along the real curve (balls only with
	                                      -- EditableMesh); false = left to Roblox's own shading
	GlowingPartsStayLit = true,           -- Neon parts give off light: shadows don't darken them
	TransparentShadows = false,           -- TRANSPARENT_SHADOWS_ENABLED: see-through parts cast
	TransparentShadowTransparency = 0.75, -- ...lighter shadows tinted with their own color
	ShadowShape = "Smooth",               -- "Smooth" | "Pixelated": shadows made of square pixels
	                                      -- PixelSize studs wide, like a low-resolution shadow map
	PixelSize = 1,

	-- Lamps (Edition = 2013 lights up the shadows with them) ------------------------------------
	LightPoolSize = 0.6,                  -- how much of a lamp's Range takes the shadow away fully
	LightFade = true,                     -- a lighter ring around each pool of light (faded edges)
	LampBrightness = 1,                   -- every lamp's Brightness times this. 0: Roblox's own lamp
	                                      -- light is off and only the stencil system lights things
	                                      -- up (in the 2013 edition the pools of light stay)
	LampRange = 1,                        -- every lamp's Range times this
	LampColor = false,                    -- a Color3 for every lamp (false = their own colors)
	MaxLampRange = 60,                    -- LampRange never takes a lamp past this (Roblox's own limit)

	-- Ambient light -----------------------------------------------------------------------------
	AmbientZones = true,                  -- localized ambient light: a part tagged "AmbientZone"
	                                      -- (CollectionService) or with the attribute AmbientZone =
	                                      -- true sets the ambient light while the camera is inside
	                                      -- it, from its attributes Ambient / OutdoorAmbient (Color3),
	                                      -- Brightness / ExposureCompensation (numbers) - any of them
	IndoorAmbient = false,                -- a Color3: the ambient light under a roof, found by itself
	                                      -- (false = off). E.g. Color3.fromRGB(40, 40, 48)
	IndoorOutdoorAmbient = false,         -- ...and the outdoor ambient there (false: IndoorAmbient)
	IndoorRoofHeight = 120,               -- studs above the camera a roof can be for IndoorAmbient
	AmbientFadeTime = 0.8,                -- seconds the ambient light takes to change over

	-- Renderer ----------------------------------------------------------------------------------
	Backend = "Auto",                     -- "Auto" | "EditableMesh" | "Parts"
	                                      -- EditableMesh needs Game Settings > Security >
	                                      -- "Allow Mesh / Image APIs". Auto falls back to parts.

	-- Light -------------------------------------------------------------------------------------
	UseMoon = true,
	MinLightElevation = 1.5,              -- degrees; sun AND moon lower than this = no shadows
	MinShadowElevation = 8,               -- degrees; a lower light is raised to this angle
	LightUpdateAngle = 0.6,               -- degrees the light must move before map shadows rebuild
	LoadingLightAngle = 25,               -- ...while the map first loads (a day/night cycle's sun
	                                      -- used to keep it from ever finishing)
	RebuildLightAngle = 8,                -- ...while a rebuild after that is still going
	MaxShadowLength = 600,                -- studs a shadow can reach past its caster

	-- Range & detail ----------------------------------------------------------------------------
	ShadowDistance = 520,                 -- map shadows are kept within this distance of the camera
	PartsShadowDistance = 300,            -- the same when drawing with parts (no EditableMesh)
	ChunkSize = 64,                       -- studs; map shadows load and unload per chunk
	NearDetail = 140,                     -- full detail (smooth curves, exact mesh shadows) within this
	MidDetail = 320,
	CurveSegments = {24, 16, 10},         -- sides used for round shadows: near / mid / far

	-- What casts and receives -------------------------------------------------------------------
	FollowGameShadows = true,             -- a game that has its own shadows switched off
	                                      -- (Lighting.GlobalShadows) gets no sun shadows either
	RespectCastShadow = true,             -- parts with CastShadow off don't cast stencil shadows
	MinPartSize = 0.15,                   -- skip parts whose largest side is smaller than this
	OpaqueThreshold = 0.05,               -- Transparency above this counts as a transparent part
	MeshShadows = true,                   -- read real mesh data for MeshParts / FileMeshes
	ExactMeshTriangles = 1200,            -- meshes up to this many triangles get exact (concave) shadows
	MeshReceiverTriangles = 600,          -- meshes up to this many triangles receive shadows on them
	RaySampleMeshes = true,               -- if mesh data can't be read, sample the shape with raycasts
	MissingMeshFallback = "None",         -- "None" (like the original) or "Box" when all else fails
	UnionShadows = true,
	TerrainShadows = true,
	CharacterShadows = true,
	AccessoryShadows = true,
	AvatarOutlines = true,                -- real avatar outlines from hidden hull copies of their meshes
	ExactSilhouettes = true,              -- on flat lit floors, characters cast their exact silhouette
	SilhouetteOnlyWhenStill = true,       -- ...only while standing still: drawn through a GUI, it
	                                      -- trails behind a walking player (polygons don't)
	SilhouettesOnPhones = false,          -- phones draw it blocky and late: they use polygons
	MaxSilhouettes = 4,                   -- characters (nearest first) that can have one at a time
	ShadowsOnAvatars = true,              -- avatars get their dark sides and darken in shadow
	MaxShadeHighlights = 3,               -- characters (nearest first) darkened by one Highlight
	                                      -- when fully in shade (Roblox draws 31 Highlights at most)
	IgnoreAttribute = "NoStencilShadow",  -- set this attribute to true on a part / model to skip it

	-- Moving things -----------------------------------------------------------------------------
	DynamicDistance = 260,                -- moving parts and characters cast shadows within this range
	MaxCharacters = 8,
	MaxMovingShadows = 150,               -- moving objects with shadows (a whole vehicle counts once)
	RestTime = 1.5,                       -- seconds a moved part must stay still to rejoin the map
	ReceiverDistance = 120,               -- players / loose parts this close get shadows drawn on them
	MaxCharacterReceivers = 3,
	MaxLooseReceivers = 24,

	-- Performance -------------------------------------------------------------------------------
	Performance = "Auto",                 -- "Auto": "Fast" on phones and tablets drawing with parts
	                                      -- (every piece of shadow is a part there), "Quality"
	                                      -- everywhere else. "Fast": a ball's dark side is one smooth
	                                      -- piece instead of a few hundred facets, balls get no
	                                      -- shadows on them, round shadows have fewer sides
	FrameBudget = 4.2,                    -- milliseconds of work per frame
	MobileFrameBudget = 2.5,              -- the same on phones and tablets (they have less to spare)
	LoadingBudget = 9,                    -- milliseconds per frame until the first load is complete (up
	                                      -- to twice this while the game runs smoothly)
	MobileLoadingBudget = 6,              -- the same on phones (both shrink back toward the normal
	                                      -- budget when the game drops below ~48 / ~21 fps)
	HideBuriedFaces = true,               -- no shadows on faces lying flat against other blocks
	                                      -- (wall ends, the top of a block under another)
	RegisterPerFrame = 4000,              -- instances scanned per frame at startup (also time-limited)
	PollPerFrame = 250,                   -- resting unanchored parts checked for movement per frame

	-- Roblox's own shadows ----------------------------------------------------------------------
	DisableRobloxShadows = true,          -- Lighting.GlobalShadows is off while this is enabled
	                                      -- (not with DynamicShadows: Roblox draws the map's then)

	-- Troubleshooting ---------------------------------------------------------------------------
	ShowDiagnostics = false,              -- a small box in the corner says what the script sees
	                                      -- (your avatar, its floor shadow, errors): screenshot it

	-- Start-up ----------------------------------------------------------------------------------
	LoadPause = false,                    -- freeze the game at the start until nearby shadows are
	                                      -- built (off: it made the start laggy)
	LoadPauseMax = 5,                     -- seconds the start-up pause may last at most
	LoadPauseSlice = 1.2,                 -- it freezes in slices this long, with one frame between
	LoadWholeMap = true,                  -- maps up to the size below are built completely, in the
	                                      -- background (no pause), and kept: nothing loads while
	                                      -- you walk around (bigger maps load around you as you go)
	LoadingMessage = true,                -- a notice once the shadows have finished loading
	LoadingCounter = true,                -- a counter at the top of the screen while they load
	WholeMapParts = 12000,                -- most parts for a whole-map load with EditableMesh...
	PartsWholeMapParts = 4000,            -- ...and when drawing with parts
	WholeMapPauseMax = 20,                -- seconds the pause may last for a whole-map load

	-- Round-based games -------------------------------------------------------------------------
	PreloadMaps = true,                   -- maps kept in the folders below (where round-based games
	                                      -- keep them) get their meshes read ahead of time, so their
	                                      -- shadows build fast once a map is loaded into the game
	PreloadFolders = {"ReplicatedStorage", "Lighting"},
	NewMapBoost = true,                   -- a new map loading in (lots of parts at once) loads with
	                                      -- the loading budget and counter, like at the start
	NewMapParts = 150,                    -- this many parts arriving within NewMapSeconds = a new map
	NewMapSeconds = 3,

	-- Baked shadows -----------------------------------------------------------------------------
	UseBakedShadows = true,               -- a "StencilShadowsBaked" model in the workspace (made by
	                                      -- _G.StencilShadows.Bake() - see the README) is used for the
	                                      -- map's shadows instead of building them, while the light is
	                                      -- where it was when they were baked
	BakedLightAngle = 1.5,                -- ...within this many degrees
	ExportBothSides = true,               -- ExportObj writes each triangle facing both ways
}

-- Settings given before it starts, for a copy loaded from a link that can't be edited:
-- _G.StencilShadowsConfig = {Edition = 2013, DynamicShadows = true} (or in getgenv()).
do
	local envs = {_G}
	if typeof(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" and env ~= _G then
			envs[2] = env
		end
	end
	for _, env in ipairs(envs) do
		local given = rawget(env, "StencilShadowsConfig")
		if type(given) == "table" then
			for k, v in pairs(given) do
				if CONFIG[k] ~= nil or k == "DynamicLights" then
					CONFIG[k] = v
				end
			end
		end
	end
end

-- The 2013 edition: lamps light up the shadows (DynamicLights). With DynamicShadows Roblox lights
-- and shades avatars itself, and a bake (the map's stencil shadows) isn't wanted.
CONFIG.DynamicLights = CONFIG.DynamicLights == true or tostring(CONFIG.Edition) == "2013"
if CONFIG.DynamicShadows then
	CONFIG.ShadowsOnAvatars = false
	CONFIG.UseBakedShadows = false
end

----------------------------------------------------------------------------------------------------
-- Services, shortcuts, constants
----------------------------------------------------------------------------------------------------
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")
local Workspace = game:GetService("Workspace")
local UserInputService = game:GetService("UserInputService")
local AssetService = game:GetService("AssetService")

local LocalPlayer = Players.LocalPlayer

local abs, sqrt, min, max, floor, ceil = math.abs, math.sqrt, math.min, math.max, math.floor, math.ceil
local cos, sin, atan2, rad, pi, huge = math.cos, math.sin, math.atan2, math.rad, math.pi, math.huge
local clock = os.clock
local V3 = Vector3.new
local ZERO = Vector3.zero
local XAXIS, YAXIS, ZAXIS = Vector3.xAxis, Vector3.yAxis, Vector3.zAxis
local tsort, tcreate = table.sort, table.create

local CONTAINER_NAME = "__StencilShadows"
local TINT_CONTAINER_NAME = "__StencilShadowsTinted"
local NAMES = {probe = "__StencilShadowsProbe", silhouettes = "__StencilShadowsSilhouettes",
	lampRing = "__StencilShadowsLampRing", round = "__StencilShadowsRound", silhouetteGui = "StencilSilhouette",
	castAttr = "StencilShadowsCastShadow"}
local SAVED_SHADOWS_ATTR = "StencilShadowsSavedGlobalShadows"

local CONTACT = 0.01       -- studs; caster points this close to a surface count as touching it
local MIN_LIT = 0.02       -- a face must face the light at least this much (cosine) to receive
local MIN_AREA = 4e-4      -- shadow pieces smaller than this (studs^2) are dropped
local MARGIN = 0.25        -- studs added around spatial queries
-- Shadow pieces drawn as parts are this thick. Drawn as plain see-through parts ("Direct"), their
-- sides would show as faint lines along every seam, so there they're as thin as Roblox allows.
local WEDGE_THICKNESS = CONFIG.RenderStyle == "Direct" and 0.001 or 0.01

----------------------------------------------------------------------------------------------------
-- Stop a previous copy of this script (or the older SurfaceGui engine) if one is running
----------------------------------------------------------------------------------------------------
do
	-- the older engine kept its cleanup in getgenv() when it was run from an executor
	local envs = {_G}
	if typeof(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and type(env) == "table" and env ~= _G then
			envs[2] = env
		end
	end
	for _, env in ipairs(envs) do
		for _, key in ipairs({"__StencilShadowsCleanup", "__StencilShadowEngineCleanup"}) do
			local fn = env[key]
			if type(fn) == "function" then
				pcall(fn)
				env[key] = nil
			end
		end
	end
	local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		for _, child in ipairs(playerGui:GetChildren()) do
			if child.Name == NAMES.silhouetteGui then
				pcall(child.Destroy, child)
			end
		end
	end
	for _, child in ipairs(Workspace:GetChildren()) do
		local name = child.Name
		if name == CONTAINER_NAME or name == TINT_CONTAINER_NAME or name == NAMES.probe or name == NAMES.silhouettes
			or name == NAMES.lampRing or name == NAMES.round
			or name == "__StencilShadowReceivers" then
			pcall(child.Destroy, child)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Runtime state
----------------------------------------------------------------------------------------------------
local alive = true
local enabled = CONFIG.StartEnabled ~= false
local frameId = 0
local connections = {}

local states = {}              -- BasePart -> state
local characters = {}          -- character Model -> info
local chunks = {}              -- chunk key -> chunk of still casters
local dynamicStates = {}       -- moving (non-character) states
local physList = {}            -- resting unanchored parts that are polled for movement
local physCursor = 1
local nextStateId = 0
local terrainPresent = false
local initialScanDone = false
local wholeMap = false        -- the whole map is built and kept (LoadWholeMap)
local savedGlobalShadows = true
local errorCount = 0
local rebuildRequested = false
local refreshSoon = false      -- a new map chunk appeared: activate it next frame
local meshMode = false         -- shadows are drawn into EditableMesh pages (not parts)
local fastMode = false         -- Performance "Fast": fewer, bigger shadow pieces (see Render.setDetail)
local holdHidden = false       -- shadows stay hidden while the start-up pause builds them
local started = false          -- the start-up pause is over
local newCharacter = false     -- a character appeared since the last character refresh

local stats = {parts = 0, records = 0, pages = 0, wedges = 0, meshLoads = 0, frameMs = 0, backend = "Parts", loadPauseMs = 0,
	builds = 0, lastBuildAt = 0, burstAt = 0, burst = 0, newMaps = 0}

-- Functions shared between sections. Each section below is its own do-block so the script stays
-- far below Luau's limit of 200 locals per function.
local getShape, onShapeChanged, onPartChanged
local markDirty, markDependentsDirty, addToChunk, removeFromChunk, queueUpstream
local convexHull, clipLine, clipByLines, polyArea, reversePoly, edgeLines, setLine
local updateLight, supportPoints, waitForMesh, getGeom, getWorldFaces
local Ambient = {}             -- localized ambient light (see its section)
local CharShadow = {active = false} -- DynamicShadows: Roblox's own shadow of characters (see below)
local resetOut, emitFace, emitPlain, emitWorld, emitCore, lightOverlap, castOnFace, drapeOnTerrain, grownFace
local queryBox, dropRecord, buildStaticCaster, buildDynamicCaster, buildReceiverRecord, safeCall
local register, unregister, processChanges, processRemovals, processAdds, processCharacterChanges
local processMeshReady, processProbeReady, processUpstream, pollPhysics, refreshCharacters, step, lateStep

-- DynamicShadows: Roblox draws the map's shadows, characters keep their stencil ones. Roblox's own
-- shadow of a character that has a stencil shadow is switched off (on this screen only: CastShadow
-- set here), and put back when it has none (too far, too many) or the stencil shadows are switched
-- off. Each part's own value is kept (also in an attribute, for a copy of the script that's stopped
-- without cleaning up), and that is what the script itself goes by.
do
	local own = setmetatable({}, {__mode = "k"}) -- part -> its own CastShadow, while switched off

	function CharShadow.original(part)
		local v = own[part]
		if v ~= nil then
			return v
		end
		local ok, attr = pcall(part.GetAttribute, part, NAMES.castAttr)
		if ok and type(attr) == "boolean" then
			return attr
		end
		return part.CastShadow
	end

	function CharShadow.hide(part)
		pcall(function()
			if own[part] == nil then
				local v = CharShadow.original(part)
				own[part] = v
				part:SetAttribute(NAMES.castAttr, v)
			elseif part.CastShadow then
				-- (the game switched it back on: that's its own value now)
				own[part] = true
				part:SetAttribute(NAMES.castAttr, true)
			end
			if part.CastShadow then
				part.CastShadow = false
			end
		end)
	end

	function CharShadow.show(part)
		local v = own[part]
		if v ~= nil then
			own[part] = nil
			pcall(function()
				part.CastShadow = v
				part:SetAttribute(NAMES.castAttr, nil)
			end)
		end
	end

	-- A character's Roblox shadow off (on = true: it has a stencil shadow) or back on.
	function CharShadow.set(info, on)
		on = on and CharShadow.active
		local n = #info.members
		if on == (info.engineOff or false) and (not on or n == info.engineN) then
			return
		end
		info.engineOff, info.engineN = on, n
		for _, st in ipairs(info.members) do
			if on then
				CharShadow.hide(st.part)
			else
				CharShadow.show(st.part)
			end
		end
	end

	function CharShadow.setActive(on)
		CharShadow.active = on and CONFIG.DynamicShadows
		if not CharShadow.active then
			for part in pairs(own) do
				CharShadow.show(part)
			end
			for _, info in pairs(characters) do
				info.engineOff = false
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Little helpers
----------------------------------------------------------------------------------------------------
local function newQueue()
	return {head = 1, tail = 0, items = {}}
end

local function qpush(q, v)
	local t = q.tail + 1
	q.tail = t
	q.items[t] = v
end

local function qpop(q)
	local h = q.head
	if h > q.tail then
		return nil
	end
	local items = q.items
	local v = items[h]
	items[h] = nil
	if h >= q.tail then
		q.head = 1
		q.tail = 0
	else
		q.head = h + 1
	end
	return v
end

local addQ, removeQ, changeQ, charQ, urgentQ, upstreamQ =
	newQueue(), newQueue(), newQueue(), newQueue(), newQueue(), newQueue()

local function connect(signal, fn)
	local c = signal:Connect(fn)
	connections[#connections + 1] = c
	return c
end

local warnOnce
do
	local warned = {}
	function warnOnce(key, msg)
		if not warned[key] then
			warned[key] = true
			warn("[StencilShadows] " .. msg)
		end
	end
end

-- Packs three integers (+-32767) into one number key.
local function cellKey(ix, iy, iz)
	return ((ix + 32768) * 65536 + (iy + 32768)) * 65536 + (iz + 32768)
end

----------------------------------------------------------------------------------------------------
-- 2D polygon helpers (flat x / y arrays, counter-clockwise polygons)
----------------------------------------------------------------------------------------------------
do
	-- points are sorted on coordinates rounded to 1e-5 studs, so points that land on (almost) the
	-- same spot sit next to each other and are merged
	local QX, QY = {}, {}
	local function hullLess(i, j)
		local a, b = QX[i], QX[j]
		if a ~= b then
			return a < b
		end
		return QY[i] < QY[j]
	end

	local hullOrder = {}
	-- Monotone chain convex hull. Writes the CCW hull as indices into `out` and returns the count.
	function convexHull(px, py, n, out)
		if n < 3 then
			for i = 1, n do
				out[i] = i
			end
			return n
		end
		local order = hullOrder
		for i = 1, n do
			order[i] = i
		end
		for i = #order, n + 1, -1 do
			order[i] = nil
		end
		for i = 1, n do
			QX[i] = floor(px[i] * 1e5 + 0.5)
			QY[i] = floor(py[i] * 1e5 + 0.5)
		end
		tsort(order, hullLess)
		-- points that land on the same spot (the top and bottom of an upright prism seen from
		-- straight above) would trip the chains below: keep one of each
		local m, lx, ly = 0, nil, nil
		for t = 1, n do
			local i = order[t]
			local x, y = QX[i], QY[i]
			if x ~= lx or y ~= ly then
				m += 1
				order[m] = i
				lx, ly = x, y
			end
		end
		n = m
		if n < 3 then
			for i = 1, n do
				out[i] = order[i]
			end
			return n
		end
		local k = 0
		for t = 1, n do
			local i = order[t]
			local x, y = px[i], py[i]
			while k >= 2 do
				local o, a = out[k - 1], out[k]
				local ox, oy = px[o], py[o]
				if (px[a] - ox) * (y - oy) - (py[a] - oy) * (x - ox) <= 1e-9 then
					k -= 1
				else
					break
				end
			end
			k += 1
			out[k] = i
		end
		local lowerEnd = k + 1
		for t = n - 1, 1, -1 do
			local i = order[t]
			local x, y = px[i], py[i]
			while k >= lowerEnd do
				local o, a = out[k - 1], out[k]
				local ox, oy = px[o], py[o]
				if (px[a] - ox) * (y - oy) - (py[a] - oy) * (x - ox) <= 1e-9 then
					k -= 1
				else
					break
				end
			end
			k += 1
			out[k] = i
		end
		return k - 1
	end

	-- Keeps the part of a polygon where A*x + B*y + C >= 0. Writes into (ox, oy), returns the count.
	function clipLine(ix, iy, n, A, B, C, ox, oy)
		if n == 0 then
			return 0
		end
		local m = 0
		local px, py = ix[n], iy[n]
		local pd = A * px + B * py + C
		for i = 1, n do
			local cx, cy = ix[i], iy[i]
			local cd = A * cx + B * cy + C
			if cd >= 0 then
				if pd < 0 then
					local t = pd / (pd - cd)
					m += 1
					ox[m] = px + (cx - px) * t
					oy[m] = py + (cy - py) * t
				end
				m += 1
				ox[m] = cx
				oy[m] = cy
			elseif pd >= 0 then
				local t = pd / (pd - cd)
				m += 1
				ox[m] = px + (cx - px) * t
				oy[m] = py + (cy - py) * t
			end
			px, py, pd = cx, cy, cd
		end
		return m
	end

	local clipAX, clipAY, clipBX, clipBY = {}, {}, {}, {}
	-- Clips a polygon by lines {A, B, C, A, B, C, ...}. The input must not be one of the clip buffers.
	function clipByLines(sx, sy, n, lines, nLines)
		local inX, inY, outX, outY = sx, sy, clipAX, clipAY
		for l = 0, nLines - 1 do
			local base = l * 3
			n = clipLine(inX, inY, n, lines[base + 1], lines[base + 2], lines[base + 3], outX, outY)
			if n < 3 then
				return 0, outX, outY
			end
			if outX == clipAX then
				inX, inY, outX, outY = clipAX, clipAY, clipBX, clipBY
			else
				inX, inY, outX, outY = clipBX, clipBY, clipAX, clipAY
			end
		end
		return n, inX, inY
	end

	function polyArea(xs, ys, n)
		local a = 0
		local jx, jy = xs[n], ys[n]
		for i = 1, n do
			local x, y = xs[i], ys[i]
			a += jx * y - x * jy
			jx, jy = x, y
		end
		return a * 0.5
	end

	function reversePoly(xs, ys, n)
		local i, j = 1, n
		while i < j do
			xs[i], xs[j] = xs[j], xs[i]
			ys[i], ys[j] = ys[j], ys[i]
			i += 1
			j -= 1
		end
	end

	-- Unit-length inward edge lines of a CCW convex polygon.
	function edgeLines(xs, ys, n)
		local lines = {}
		for i = 1, n do
			local ax, ay = xs[i], ys[i]
			local j = i % n + 1
			local ex, ey = xs[j] - ax, ys[j] - ay
			local len = sqrt(ex * ex + ey * ey)
			if len > 1e-7 then
				local A, B = -ey / len, ex / len
				lines[#lines + 1] = A
				lines[#lines + 1] = B
				lines[#lines + 1] = -(A * ax + B * ay)
			end
		end
		return lines, #lines / 3
	end

	function setLine(lines, idx, ax, ay, bx, by)
		local ex, ey = bx - ax, by - ay
		local len = sqrt(ex * ex + ey * ey)
		if len < 1e-9 then
			len = 1e-9
		end
		local A, B = -ey / len, ex / len
		local base = idx * 3
		lines[base + 1] = A
		lines[base + 2] = B
		lines[base + 3] = -(A * ax + B * ay)
	end
end

----------------------------------------------------------------------------------------------------
-- Light: the sun, or the moon at night
----------------------------------------------------------------------------------------------------
local Light = {
	valid = false,
	version = 0,
	dir = YAXIS,   -- points toward the light
	L = -YAXIS,    -- the direction light travels
	a = XAXIS,     -- a and b are perpendicular to L, with a:Cross(b) == L
	b = ZAXIS,
	-- while the map's shadows are still being rebuilt, the light has to move this many degrees
	-- (not LightUpdateAngle) before they start over (false = not rebuilding)
	busy = false,
}

do
	local function readLightDirection()
		-- the game has its own shadows switched off: it gets no sun shadows from us either
		Light.gameOff = CONFIG.FollowGameShadows and not savedGlobalShadows
		if Light.gameOff then
			return nil
		end
		local minY = sin(rad(CONFIG.MinLightElevation))
		local dir = Lighting:GetSunDirection()
		if dir.Y < minY then
			if not CONFIG.UseMoon then
				return nil
			end
			dir = Lighting:GetMoonDirection()
			if dir.Y < minY then
				return nil
			end
		end
		local floorY = sin(rad(CONFIG.MinShadowElevation))
		if dir.Y < floorY then
			local hx, hz = dir.X, dir.Z
			local h = sqrt(hx * hx + hz * hz)
			if h < 1e-6 then
				hx, hz, h = 1, 0, 1
			end
			local c = sqrt(1 - floorY * floorY)
			dir = V3(hx / h * c, floorY, hz / h * c)
		end
		return dir.Unit
	end

	local function setLight(dir)
		local L = -dir
		local ref = abs(L.Y) < 0.9 and YAXIS or XAXIS
		local a = ref:Cross(L).Unit
		Light.dir = dir
		Light.L = L
		Light.a = a
		Light.b = L:Cross(a).Unit
		Light.version += 1
	end

	-- Returns true when the map shadows have to be rebuilt.
	function updateLight()
		local dir = readLightDirection()
		if not dir then
			if Light.valid then
				Light.valid = false
				return true
			end
			return false
		end
		local moved = dir:Dot(Light.dir) < cos(rad(CONFIG.LightUpdateAngle))
		if moved and Light.busy and Light.valid and dir:Dot(Light.dir) > cos(rad(Light.busy)) then
			-- the map is still being rebuilt for the last move: that finishes first. (A sun that
			-- keeps turning - a day/night cycle - restarted it every few seconds, so on a phone
			-- it never got far: shadows stuck at the first few parts.)
			moved = false
		end
		if not Light.valid then
			Light.valid = true
			if moved or Light.version == 0 then
				setLight(dir)
			end
			return true
		end
		if moved then
			setLight(dir)
			return true
		end
		return false
	end
end

----------------------------------------------------------------------------------------------------
-- Shape library: local-space caster geometry and receiving faces, cached and shared
----------------------------------------------------------------------------------------------------
local Shapes = {}
do
	local shapeCache = setmetatable({}, {__mode = "v"})

	local function vkey(v)
		return string.format("%.3f,%.3f,%.3f", v.X, v.Y, v.Z)
	end

	local function averageOf(verts)
		local s = ZERO
		for i = 1, #verts do
			s += verts[i]
		end
		return s / #verts
	end

	local function newellNormal(verts)
		local nx, ny, nz = 0, 0, 0
		local count = #verts
		for i = 1, count do
			local p, q = verts[i], verts[i % count + 1]
			nx += (p.Y - q.Y) * (p.Z + q.Z)
			ny += (p.Z - q.Z) * (p.X + q.X)
			nz += (p.X - q.X) * (p.Y + q.Y)
		end
		return V3(nx, ny, nz)
	end

	local function angleLess(p, q)
		return p[3] < q[3]
	end

	-- A flat convex face: origin, normal, in-plane axes (u, v, n right-handed) and its 2D outline.
	local function makeFace(n, verts)
		local count = #verts
		if count < 3 then
			return nil
		end
		local o = averageOf(verts)
		local u = verts[1] - o
		u -= n * u:Dot(n)
		if u.Magnitude < 1e-7 then
			u = (abs(n.Y) < 0.9 and YAXIS or XAXIS):Cross(n)
		end
		u = u.Unit
		local v = n:Cross(u)
		local items = tcreate(count)
		for i = 1, count do
			local d = verts[i] - o
			local x, y = d:Dot(u), d:Dot(v)
			items[i] = {x, y, atan2(y, x)}
		end
		tsort(items, angleLess)
		local xs, ys = tcreate(count), tcreate(count)
		for i = 1, count do
			xs[i] = items[i][1]
			ys[i] = items[i][2]
		end
		local area = polyArea(xs, ys, count)
		if area < 1e-6 then
			return nil
		end
		local lines, nLines = edgeLines(xs, ys, count)
		if nLines < 3 then
			return nil
		end
		return {o = o, n = n, u = u, v = v, xs = xs, ys = ys, count = count, lines = lines, nLines = nLines}
	end

	-- Shadows float a little off a face (`lift`). Where two faces meet at an edge, their lifted
	-- shadows would leave a thin lit line along it, so each face's shadow area is grown past its
	-- edges until it meets the neighbour's: by lift * tan(half the angle between the two faces'
	-- normals), which is exactly `lift` at a right-angled edge. ks: that tangent per edge line
	-- (nil = 1 for every edge).
	local function growFace(face, ks)
		face.ks = ks or false
	end

	-- The face's outline and edge lines grown for a lift (cached per lift: one shape can be shared
	-- by a map part and a character part, which use different lifts).
	grownFace = function(face, lift)
		if face.ks == nil or lift <= 0 then
			return face
		end
		local cache = face.grown
		if not cache then
			cache = {n = 0}
			face.grown = cache
		end
		local g = cache[lift]
		if g then
			return g
		end
		-- (lifts are rounded to a few steps, but a face shared by many parts at many distances
		-- could still collect them: the cache is emptied now and then so it never grows for good)
		if cache.n >= 12 then
			table.clear(cache)
			cache.n = 0
		end
		cache.n += 1
		local ks = face.ks
		local lines, nLines = face.lines, face.nLines
		local el = tcreate(nLines * 3)
		for l = 0, nLines - 1 do
			local b = l * 3
			el[b + 1] = lines[b + 1]
			el[b + 2] = lines[b + 2]
			el[b + 3] = lines[b + 3] + lift * (ks and ks[l + 1] or 1)
		end
		-- the grown outline: where consecutive grown edge lines cross
		local exs, eys, m = {}, {}, 0
		for l = 0, nLines - 1 do
			local p = ((l - 1) % nLines) * 3
			local q = l * 3
			local A1, B1, C1 = el[p + 1], el[p + 2], el[p + 3]
			local A2, B2, C2 = el[q + 1], el[q + 2], el[q + 3]
			local det = A1 * B2 - A2 * B1
			if abs(det) > 1e-9 then
				m += 1
				exs[m] = (B1 * C2 - B2 * C1) / det
				eys[m] = (A2 * C1 - A1 * C2) / det
			end
		end
		if m < 3 then
			g = face
		else
			g = {lines = el, nLines = nLines, xs = exs, ys = eys, count = m}
		end
		cache[lift] = g
		return g
	end

	-- tan(half the angle) between each face and the face across each of its edges
	local function growFaces(faces)
		for fi = 1, #faces do
			local f = faces[fi]
			local o, u, v, n = f.o, f.u, f.v, f.n
			local xs, ys, count = f.xs, f.ys, f.count
			local ks = {}
			for i = 1, count do
				local j = i % count + 1
				local ax, ay, bx, by = xs[i], ys[i], xs[j], ys[j]
				local ex, ey = bx - ax, by - ay
				if sqrt(ex * ex + ey * ey) > 1e-7 then -- the same edges edgeLines keeps
					local pa, pb = o + u * ax + v * ay, o + u * bx + v * by
					local tol = 1e-4 * (1 + pa.Magnitude + pb.Magnitude)
					local k = 1
					for gi = 1, #faces do
						local g = faces[gi]
						if gi ~= fi and abs((pa - g.o):Dot(g.n)) < tol and abs((pb - g.o):Dot(g.n)) < tol then
							local c = n:Dot(g.n)
							k = min(4, n:Cross(g.n).Magnitude / max(1 + c, 1e-3))
							break
						end
					end
					ks[#ks + 1] = k
				end
			end
			growFace(f, ks)
		end
	end

	-- Convex polyhedron from vertices and face index loops (outward normals worked out here).
	local function makePolyhedron(verts, faceLists, skipGrowth)
		local centroid = averageOf(verts)
		local edges, seen, faces = {}, {}, {}
		local radius = 0
		for i = 1, #verts do
			radius = max(radius, verts[i].Magnitude)
		end
		for _, list in ipairs(faceLists) do
			local fv = tcreate(#list)
			for k = 1, #list do
				fv[k] = verts[list[k]]
			end
			local nrm = newellNormal(fv)
			if nrm.Magnitude > 1e-9 then
				nrm = nrm.Unit
				if nrm:Dot(averageOf(fv) - centroid) < 0 then
					nrm = -nrm
				end
				local face = makeFace(nrm, fv)
				if face then
					faces[#faces + 1] = face
				end
			end
			for k = 1, #list do
				local i, j = list[k], list[k % #list + 1]
				if i > j then
					i, j = j, i
				end
				local key = i * 65536 + j
				if not seen[key] then
					seen[key] = true
					edges[#edges + 1] = i
					edges[#edges + 1] = j
				end
			end
		end
		if not skipGrowth then
			growFaces(faces)
		end
		return {kind = "poly", verts = verts, edges = edges, faces = faces, radius = radius, shade = true}
	end

	local function translated(shape, offset)
		local copy = {}
		for k, v in pairs(shape) do
			copy[k] = v
		end
		local function moved(list)
			local out = tcreate(#list)
			for i = 1, #list do
				out[i] = list[i] + offset
			end
			return out
		end
		if shape.verts then
			copy.verts = moved(shape.verts)
		end
		if shape.points then
			copy.points = moved(shape.points)
		end
		if shape.tris then
			copy.tris = moved(shape.tris)
		end
		if shape.core then
			copy.core = {c = shape.core.c + offset, r = shape.core.r}
		end
		if shape.ellipsoids then
			local es = {}
			for i, e in ipairs(shape.ellipsoids) do
				es[i] = {c = e.c + offset, e1 = e.e1, e2 = e.e2, e3 = e.e3}
			end
			copy.ellipsoids = es
		end
		if shape.faces then
			local fs = tcreate(#shape.faces)
			for i, f in ipairs(shape.faces) do
				local nf = {}
				for k, v in pairs(f) do
					nf[k] = v
				end
				nf.o = f.o + offset
				fs[i] = nf
			end
			copy.faces = fs
		end
		if shape.terms then
			local ts = {}
			for i, t in ipairs(shape.terms) do
				ts[i] = {c = t.c + offset, axis = t.axis, rinv2 = t.rinv2}
			end
			copy.terms = ts
		end
		copy.radius = shape.radius + offset.Magnitude
		return copy
	end

	local function cached(key, offset, build)
		local base = shapeCache[key]
		if not base then
			base = build()
			shapeCache[key] = base
		end
		if not offset or offset.Magnitude < 1e-6 then
			return base
		end
		local full = key .. "@" .. vkey(offset)
		local s = shapeCache[full]
		if not s then
			s = translated(base, offset)
			shapeCache[full] = s
		end
		return s
	end

	function Shapes.box(size, offset)
		return cached("B" .. vkey(size), offset, function()
			local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
			return makePolyhedron({
				V3(-x, -y, -z), V3(x, -y, -z), V3(x, y, -z), V3(-x, y, -z),
				V3(-x, -y, z), V3(x, -y, z), V3(x, y, z), V3(-x, y, z),
			}, {
				{1, 2, 3, 4}, {5, 8, 7, 6}, {1, 4, 8, 5}, {2, 6, 7, 3}, {1, 5, 6, 2}, {4, 3, 7, 8},
			})
		end)
	end

	-- WedgePart: full bottom and back (+Z) faces, the slope runs from the front-bottom edge up to
	-- the back-top edge.
	function Shapes.wedge(size, offset)
		return cached("W" .. vkey(size), offset, function()
			local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
			return makePolyhedron({
				V3(-x, -y, -z), V3(x, -y, -z), V3(x, -y, z), V3(-x, -y, z), V3(x, y, z), V3(-x, y, z),
			}, {
				{1, 2, 3, 4}, {4, 3, 5, 6}, {1, 6, 5, 2}, {2, 5, 3}, {1, 4, 6},
			})
		end)
	end

	-- CornerWedgePart: square bottom, peak above the right-front (+X, -Z) corner.
	function Shapes.cornerWedge(size, offset)
		return cached("C" .. vkey(size), offset, function()
			local x, y, z = size.X / 2, size.Y / 2, size.Z / 2
			return makePolyhedron({
				V3(-x, -y, -z), V3(x, -y, -z), V3(x, -y, z), V3(-x, -y, z), V3(x, y, -z),
			}, {
				{1, 2, 3, 4}, {2, 5, 3}, {1, 5, 2}, {1, 4, 5}, {4, 3, 5},
			})
		end)
	end

	-- Cylinder outline: a prism whose flat sides touch the real curve (`phase` 0: its corners sit at
	-- whole steps around instead of half steps).
	local function prism(len, r, segs, axis, phase)
		local rc = r / cos(pi / segs)
		local h = len / 2
		local verts = {}
		for i = 0, segs - 1 do
			local t = (i + (phase or 0.5)) * 2 * pi / segs
			local c, s = cos(t) * rc, sin(t) * rc
			if axis == "X" then
				verts[2 * i + 1] = V3(-h, c, s)
				verts[2 * i + 2] = V3(h, c, s)
			else
				verts[2 * i + 1] = V3(c, -h, s)
				verts[2 * i + 2] = V3(c, h, s)
			end
		end
		local faces, capA, capB = {}, {}, {}
		for i = 0, segs - 1 do
			local j = (i + 1) % segs
			capA[i + 1] = 2 * i + 1
			capB[i + 1] = 2 * i + 2
			faces[#faces + 1] = {2 * i + 1, 2 * j + 1, 2 * j + 2, 2 * i + 2}
		end
		faces[#faces + 1] = capA
		faces[#faces + 1] = capB
		return makePolyhedron(verts, faces, true)
	end

	-- Round surfaces get their own facets that wrap the real curve from just outside it. The
	-- corners sit only as far out as needed for every facet to clear the curve, neighbouring
	-- facets share their corners (so there are no cracks), and every facet knows the true surface
	-- normal there ("term"), so a dark side is cut exactly where the real surface turns away from
	-- the light instead of following the facets.
	local SURFACE_FLOAT = {0.07, 0.15, 0.35} -- studs a facet corner may float off the curve: near / mid / far

	local FAST_SEGMENTS = {12, 10, 8}
	local function outlineSegments(lod)
		local list = CONFIG.CurveSegments
		local n = list[lod] or list[#list] or 12
		return fastMode and min(n, FAST_SEGMENTS[lod] or 8) or n
	end

	-- How many facets go around a curve (largest radius R, smallest r), and the clearance they
	-- keep from it as a fraction of r.
	local function surfaceSegments(R, r, lod, sphere)
		local mrel = max(0.004, 0.012 / max(r, 1e-3))
		local slack = (SURFACE_FLOAT[lod] or 0.3) / max(R, 1e-3) - mrel
		-- with parts every facet costs parts of its own, so fewer of them
		local most = sphere and (meshMode and 36 or 20) or (meshMode and 64 or 24)
		local m = huge
		if slack > 1e-4 then
			-- a facet's corners are about this angle away from its middle
			local delta = sqrt(2 * slack)
			m = ceil(2 * pi / (delta * (sphere and 1.4142 or 2)))
		end
		-- (the third value: how many it would take, before the caps)
		return max(sphere and 16 or 12, min(most, m)), mrel, m
	end

	-- Smallest distance from the centre to the plane of any facet of a unit lat-long sphere
	-- (m facets around, k rows from pole to pole).
	local function sphereClearance(m, k)
		local dmin = 1
		local c, s = cos(2 * pi / m), sin(2 * pi / m)
		for i = 0, k - 1 do
			local t1, t2 = pi * i / k, pi * (i + 1) / k
			local p1 = V3(sin(t1), cos(t1), 0)
			local p2 = V3(sin(t1) * c, cos(t1), sin(t1) * s)
			local p3 = V3(sin(t2) * c, cos(t2), sin(t2) * s)
			local p4 = V3(sin(t2), cos(t2), 0)
			local loop
			if i == 0 then
				loop = {p1, p3, p4}
			elseif i == k - 1 then
				loop = {p1, p2, p3}
			else
				loop = {p1, p2, p3, p4}
			end
			local nrm = newellNormal(loop)
			if nrm.Magnitude > 1e-12 then
				local d = abs(nrm.Unit:Dot(p1))
				if d < dmin then
					dmin = d
				end
			end
		end
		return dmin
	end

	-- A facet whose corners are already in order around it (either way round). `inside` is any
	-- point inside the (convex) shape.
	local function quickFace(verts, inside, term)
		local count = #verts
		local o = averageOf(verts)
		local nrm = newellNormal(verts)
		local mag = nrm.Magnitude
		if mag < 1e-12 then
			return nil
		end
		nrm /= mag
		if nrm:Dot(o - inside) < 0 then
			nrm = -nrm
			local flipped = tcreate(count)
			for i = 1, count do
				flipped[i] = verts[count + 1 - i]
			end
			verts = flipped
		end
		local u = verts[2] - verts[1]
		u -= nrm * u:Dot(nrm)
		local um = u.Magnitude
		if um < 1e-9 then
			return nil
		end
		u /= um
		local v = nrm:Cross(u)
		local xs, ys = tcreate(count), tcreate(count)
		for i = 1, count do
			local d = verts[i] - o
			xs[i], ys[i] = d:Dot(u), d:Dot(v)
		end
		if polyArea(xs, ys, count) < 1e-9 then
			return nil
		end
		local lines, nLines = edgeLines(xs, ys, count)
		if nLines < 3 then
			return nil
		end
		-- lift 0: the facets already float just off the curve
		return {o = o, n = nrm, u = u, v = v, xs = xs, ys = ys, count = count, lines = lines, nLines = nLines,
			lift = 0, term = term}
	end

	-- Facets of a surface of revolution around `axis` (e1, e2 complete the frame). rings:
	-- {t, rho, term} from one end to the other, t = position along the axis, rho = radius
	-- (0 = a pole); `term` belongs to the facets between that ring and the next. An end ring with
	-- rho > 0 gets a flat cap with no term. `scale` (optional) stretches everything (ellipsoids).
	local function latheShell(axis, e1, e2, rings, m, scale, faces, tag)
		local verts = {}
		local nr = #rings
		for i = 1, nr do
			local t, rho = rings[i][1], rings[i][2]
			local list = {}
			if rho <= 0 then
				list[0] = axis * t
			else
				for j = 0, m - 1 do
					local phi = 2 * pi * j / m
					list[j] = axis * t + (e1 * cos(phi) + e2 * sin(phi)) * rho
				end
			end
			if scale then
				for j, p in pairs(list) do
					list[j] = p * scale
				end
			end
			verts[i] = list
		end
		for i = 1, nr - 1 do
			local A, B = verts[i], verts[i + 1]
			local aPole, bPole = rings[i][2] <= 0, rings[i + 1][2] <= 0
			local term = rings[i][3]
			if not (aPole and bPole) then
				for j = 0, m - 1 do
					local j2 = (j + 1) % m
					local loop
					if aPole then
						loop = {A[0], B[j], B[j2]}
					elseif bPole then
						loop = {A[j], A[j2], B[0]}
					else
						loop = {A[j], A[j2], B[j2], B[j]}
					end
					local f = quickFace(loop, ZERO, term)
					if f then
						faces[#faces + 1] = f
						if tag then
							tag(f, i, j, loop)
						end
					end
				end
			end
		end
		for _, i in ipairs({1, nr}) do
			if rings[i][2] > 0 then
				local cap = tcreate(m)
				for j = 0, m - 1 do
					cap[j + 1] = verts[i][j]
				end
				local f = quickFace(cap, ZERO, nil)
				if f then
					faces[#faces + 1] = f
				end
			end
		end
	end

	-- "Blocky" round parts. The old engine drew balls with 16 x 8 flat facets (and cylinders with 16
	-- sides), so their dark side came in steps, facet by facet. Here each of those classic facets
	-- decides dark or lit for a patch of finer facets that hug the real curve (so nothing floats
	-- off it), and the shadow a ball casts has the classic facets' outline.
	local BLOCKY = CONFIG.RoundShading == "Blocky"
	local CLASSIC_SIDES, CLASSIC_ROWS = 16, 8
	-- Looser than SURFACE_FLOAT further away: those facets are a pixel or less off the curve
	-- there, and every finer facet costs parts.
	local BLOCKY_FLOAT = {0.07, 0.25, 0.5}

	-- How many times finer than the classic facets the drawn ones are.
	local function blockyRefine(R, r, lod, sphere)
		local mrel = max(0.004, 0.012 / max(r, 1e-3))
		local slack = (BLOCKY_FLOAT[lod] or 0.5) / max(R, 1e-3) - mrel
		local want = huge
		if slack > 1e-4 then
			want = 2 * pi / (sqrt(2 * slack) * (sphere and 1.4142 or 2))
		end
		local most = fastMode and 1 or (sphere and (meshMode and 3 or 2) or (meshMode and 4 or 2))
		return max(1, min(most, ceil(want / CLASSIC_SIDES - 1e-6))), mrel
	end

	local function unitPoint(th, ph)
		local s = sin(th)
		return V3(s * cos(ph), cos(th), s * sin(ph))
	end

	-- Largest angle between a unit direction and any of `points` (seen from the centre).
	local function angularRadius(dir, points)
		local worst = 1
		for i = 1, #points do
			local c = dir:Dot(points[i].Unit)
			if c < worst then
				worst = c
			end
		end
		return math.acos(max(-1, min(1, worst)))
	end

	local function blockyCylinder(len, r, axisName, lod, offset)
		local q, mrel = blockyRefine(r, r, lod, false)
		local m = CLASSIC_SIDES * q
		return cached(string.format("U%s%.3f,%.3f/%d", axisName, len, r, q), offset, function()
			-- the outline: the classic 16 sides, corners on the curve
			local shape = prism(len, r * cos(pi / CLASSIC_SIDES), CLASSIC_SIDES, axisName, 0)
			local axis, e1, e2 = YAXIS, ZAXIS, XAXIS
			if axisName == "X" then
				axis, e1, e2 = XAXIS, YAXIS, ZAXIS
			end
			local rv = r * (1 + mrel) / cos(pi / m)
			local h = len / 2 + CONFIG.SurfaceOffset
			local faces = {}
			latheShell(axis, e1, e2, {{-h, rv}, {h, rv}}, m, nil, faces, function(f, _, j)
				local phi = 2 * pi * (floor(j / q) + 0.5) / CLASSIC_SIDES
				f.cn = e1 * cos(phi) + e2 * sin(phi)
			end)
			shape.faces = faces
			shape.blocky = true
			return shape
		end)
	end

	local function cylinderShape(len, r, axisName, lod, offset)
		r = max(r, 1e-3)
		if BLOCKY then
			return blockyCylinder(len, r, axisName, lod, offset)
		end
		local segs = outlineSegments(lod)
		local m, mrel = surfaceSegments(r, r, lod, false)
		local key = string.format("%s%.3f,%.3f/%d/%d", axisName, len, r, segs, m)
		return cached(key, offset, function()
			local shape = prism(len, r, segs, axisName)
			local axis, e1, e2 = YAXIS, ZAXIS, XAXIS
			if axisName == "X" then
				axis, e1, e2 = XAXIS, YAXIS, ZAXIS
			end
			-- the round side floats just off the curve; the flat ends float SurfaceOffset like
			-- any flat face, and the side reaches out to meet them
			local rv = r * (1 + mrel) / cos(pi / m)
			local h = len / 2 + CONFIG.SurfaceOffset
			local faces = {}
			latheShell(axis, e1, e2, {{-h, rv, 1}, {h, rv, 1}}, m, nil, faces)
			shape.faces = faces
			shape.terms = {{c = ZERO, axis = axis}}
			return shape
		end)
	end

	function Shapes.cylinderX(size, lod, offset)
		return cylinderShape(size.X, min(size.Y, size.Z) / 2, "X", lod, offset)
	end

	function Shapes.cylinderY(height, diameter, lod, offset)
		return cylinderShape(height, diameter / 2, "Y", lod, offset)
	end

	local function sphereAt(c, r)
		return {c = c, e1 = V3(r, 0, 0), e2 = V3(0, r, 0), e3 = V3(0, 0, r)}
	end

	local function ellipsoidAt(c, radii)
		return {c = c, e1 = V3(radii.X, 0, 0), e2 = V3(0, radii.Y, 0), e3 = V3(0, 0, radii.Z)}
	end

	local MIN_RADII = V3(1e-3, 1e-3, 1e-3)

	-- A classic 16 x 8 ball (see blockyCylinder), stretched to `radii`.
	local function blockyEllipsoid(radii, lod, offset)
		local R, r = max(radii.X, radii.Y, radii.Z), min(radii.X, radii.Y, radii.Z)
		local q, mrel = blockyRefine(R, r, lod, true)
		return cached("Q" .. vkey(radii) .. "/" .. q, offset, function()
			local SIDES, ROWS = CLASSIC_SIDES, CLASSIC_ROWS
			local round = R - r < 1e-4 * R
			-- the classic facets: their outline casts the shadow, their normals decide dark or lit
			local verts = {V3(0, radii.Y, 0), V3(0, -radii.Y, 0)}
			local function vid(i, j)
				if i == 0 then
					return 1
				elseif i == ROWS then
					return 2
				end
				return 3 + (i - 1) * SIDES + j % SIDES
			end
			for i = 1, ROWS - 1 do
				for j = 0, SIDES - 1 do
					verts[vid(i, j)] = unitPoint(pi * i / ROWS, 2 * pi * j / SIDES) * radii
				end
			end
			local loops, cells = {}, {}
			for i = 0, ROWS - 1 do
				for j = 0, SIDES - 1 do
					local loop
					if i == 0 then
						loop = {vid(0, 0), vid(1, j + 1), vid(1, j)}
					elseif i == ROWS - 1 then
						loop = {vid(i, j), vid(i, j + 1), vid(ROWS, 0)}
					else
						loop = {vid(i, j), vid(i, j + 1), vid(i + 1, j + 1), vid(i + 1, j)}
					end
					loops[#loops + 1] = loop
					local pts = {}
					for t = 1, #loop do
						pts[t] = verts[loop[t]]
					end
					local nrm = newellNormal(pts).Unit
					if nrm:Dot(averageOf(pts)) < 0 then
						nrm = -nrm
					end
					local cell = {n = nrm}
					if round then
						-- where it sits on the ball, and how far it reaches from there (radians)
						local t1, t2 = pi * i / ROWS, pi * (i + 1) / ROWS
						local p1, p2 = 2 * pi * j / SIDES, 2 * pi * (j + 1) / SIDES
						cell.d = unitPoint((t1 + t2) / 2, (p1 + p2) / 2)
						cell.r = angularRadius(cell.d, {unitPoint(t1, p1), unitPoint(t1, p2), unitPoint(t2, p1),
							unitPoint(t2, p2), unitPoint(t1, (p1 + p2) / 2), unitPoint(t2, (p1 + p2) / 2)})
					end
					cells[i * SIDES + j + 1] = cell
				end
			end
			local shape = makePolyhedron(verts, loops, true)
			-- the drawn facets: q x q of them per classic facet, just off the curve
			local m, k = SIDES * q, ROWS * q
			local push = (1 + mrel) / sphereClearance(m, k)
			local rings = {}
			for i = 0, k do -- unit sphere, +Y pole to -Y pole
				local th = pi * i / k
				rings[i + 1] = {cos(th) * push, (i == 0 or i == k) and 0 or sin(th) * push}
			end
			local faces = {}
			latheShell(YAXIS, XAXIS, ZAXIS, rings, m, radii, faces, function(f, i, j, loop)
				local cell = cells[floor((i - 1) / q) * SIDES + floor(j / q) + 1]
				f.cn = cell.n
				if round then
					f.cd = f.o.Unit
					f.cr = angularRadius(f.cd, loop)
				end
			end)
			shape.faces = faces
			shape.cells = cells
			shape.blocky = true
			shape.radius = R * push
			-- a round ball's dark middle is drawn by one ball-shaped part (see emitBackFaces)
			shape.core = round and {c = ZERO, r = R} or nil
			return shape
		end)
	end

	function Shapes.ellipsoid(radii, lod, offset)
		radii = radii:Max(MIN_RADII)
		if BLOCKY then
			return blockyEllipsoid(radii, lod, offset)
		end
		local R = max(radii.X, radii.Y, radii.Z)
		local m, mrel = surfaceSegments(R, min(radii.X, radii.Y, radii.Z), lod, true)
		local segs = outlineSegments(lod)
		return cached("E" .. vkey(radii) .. "/" .. segs .. "/" .. m, offset, function()
			local k = max(2, ceil(m / 2))
			local push = (1 + mrel) / sphereClearance(m, k)
			local rings = {}
			for i = 0, k do -- unit sphere, +Y pole to -Y pole
				local th = pi * i / k
				rings[i + 1] = {cos(th) * push, (i == 0 or i == k) and 0 or sin(th) * push, 1}
			end
			local faces = {}
			latheShell(YAXIS, XAXIS, ZAXIS, rings, m, radii, faces)
			return {
				kind = "round",
				segs = segs,
				shade = true,
				ellipsoids = {ellipsoidAt(ZERO, radii)},
				faces = faces,
				terms = {{c = ZERO, rinv2 = V3(1 / (radii.X * radii.X), 1 / (radii.Y * radii.Y), 1 / (radii.Z * radii.Z))}},
				radius = R * push,
			}
		end)
	end

	function Shapes.ball(size, lod)
		local r = min(size.X, size.Y, size.Z) / 2
		return Shapes.ellipsoid(V3(r, r, r), lod)
	end

	-- Facets around a cylinder between two half-ellipsoid ends, along the X or Y axis: a capsule
	-- (round ends) or the classic head (flatter ends). half: half the straight middle, r: radius,
	-- depth: how far each end sticks out past the middle.
	local function cappedShell(axisName, half, r, depth, m, mrel, turn, tag)
		local kh = max(1, ceil(m / 4))
		local p = (1 + mrel) / sphereClearance(m, kh * 2)
		local rings = {}
		for i = 0, kh do -- the negative end, from its pole to its rim
			local th = (pi / 2) * i / kh
			rings[#rings + 1] = {-half - cos(th) * depth * p, i == 0 and 0 or sin(th) * r * p, 2}
		end
		rings[#rings][3] = 3 -- the straight middle
		for i = kh, 0, -1 do -- the positive end, from its rim to its pole
			local th = (pi / 2) * i / kh
			rings[#rings + 1] = {half + cos(th) * depth * p, i == 0 and 0 or sin(th) * r * p, 1}
		end
		local axis, e1, e2 = YAXIS, ZAXIS, XAXIS
		local endInv = V3(1 / (r * r), 1 / (depth * depth), 1 / (r * r))
		if axisName == "X" then
			axis, e1, e2 = XAXIS, YAXIS, ZAXIS
			endInv = V3(1 / (depth * depth), 1 / (r * r), 1 / (r * r))
		end
		if turn then
			-- turn the facets around the axis (so one faces straight ahead, another straight back)
			local c0, s0 = cos(turn), sin(turn)
			e1, e2 = e1 * c0 + e2 * s0, e2 * c0 - e1 * s0
		end
		local faces = {}
		latheShell(axis, e1, e2, rings, m, nil, faces, tag)
		local terms = {
			{c = axis * half, rinv2 = endInv},
			{c = axis * -half, rinv2 = endInv},
			{c = ZERO, axis = axis},
		}
		return faces, terms, p
	end

	function Shapes.capsule(size, lod)
		local r = min(size.Y, size.Z) / 2
		local half = size.X / 2 - r
		if half < 0.01 then
			return Shapes.ball(size, lod)
		end
		local segs = outlineSegments(lod)
		local m, mrel = surfaceSegments(r, r, lod, true)
		return cached("K" .. vkey(size) .. "/" .. segs .. "/" .. m, nil, function()
			local faces, terms, p = cappedShell("X", half, r, r, m, mrel)
			return {
				kind = "round",
				segs = segs,
				shade = true,
				ellipsoids = {sphereAt(V3(-half, 0, 0), r), sphereAt(V3(half, 0, 0), r)},
				faces = faces,
				terms = terms,
				radius = half + r * p,
			}
		end)
	end

	-- Outline-only shapes (no facets, so no dark sides and nothing drawn on them) for parts whose
	-- exact look isn't known, like avatar parts and hats when their meshes can't be read.
	function Shapes.solidEllipsoid(radii, lod, offset)
		radii = radii:Max(MIN_RADII)
		local segs = outlineSegments(lod)
		return cached("S" .. vkey(radii) .. "/" .. segs, offset, function()
			return {kind = "round", segs = segs, shade = false, ellipsoids = {ellipsoidAt(ZERO, radii)},
				radius = max(radii.X, radii.Y, radii.Z)}
		end)
	end

	-- The classic head: a cylinder with rounded top and bottom. Its real mesh isn't exactly this,
	-- so it gets no dark side of its own, but it does take shadows (a roof's, a hat's) on facets
	-- that fit it closely.
	function Shapes.classicHead(height, diameter, lod, offset)
		local segs = outlineSegments(lod)
		local r, depth = max(diameter * 0.49, 1e-3), max(height * 0.3, 1e-3)
		local half = max(height * 0.5 - depth, 0)
		if BLOCKY then
			-- The old head mesh: 16 flat sides and rounded ends in four rows, each facet dark or lit
			-- as a whole - by the same rule as the body's faces (one side faces straight ahead, like
			-- the torso's front), so the face goes dark exactly when the chest does, and the
			-- rounded top ends in steps (as old screenshots show).
			return cached(string.format("HB%.3f,%.3f/%d", height, diameter, segs), offset, function()
				local faces = cappedShell("Y", half, r, depth, CLASSIC_SIDES, max(0.004, 0.012 / r),
					-pi / CLASSIC_SIDES, function(f)
						f.cn = f.n
					end)
				return {
					kind = "round",
					segs = segs,
					shade = true,
					blocky = true,
					ellipsoids = {ellipsoidAt(V3(0, half, 0), V3(r, depth, r)), ellipsoidAt(V3(0, -half, 0), V3(r, depth, r))},
					faces = faces,
					radius = max(r, height * 0.5) * 1.42,
				}
			end)
		end
		local m, mrel = surfaceSegments(max(r, depth), min(r, depth), lod, true)
		return cached(string.format("H%.3f,%.3f/%d/%d", height, diameter, segs, m), offset, function()
			local faces, terms = cappedShell("Y", half, r, depth, m, mrel)
			return {
				kind = "round",
				segs = segs,
				shade = false,
				ellipsoids = {ellipsoidAt(V3(0, half, 0), V3(r, depth, r)), ellipsoidAt(V3(0, -half, 0), V3(r, depth, r))},
				faces = faces,
				terms = terms,
				radius = max(r, height * 0.5) * 1.42,
			}
		end)
	end

	-- A block with rounded edges that fills `size`: k sets the rounding (as a fraction of the
	-- smallest side). Used for avatar parts whose mesh can't be read: it keeps each part's real
	-- size and bulk, so the shadow still has the avatar's build.
	local OCTANT = {
		V3(1, 0, 0), V3(0, 1, 0), V3(0, 0, 1),
		V3(0.7071, 0.7071, 0), V3(0.7071, 0, 0.7071), V3(0, 0.7071, 0.7071),
		V3(0.5774, 0.5774, 0.5774),
	}

	function Shapes.roundedBlock(size, k)
		return cached(string.format("R%s/%.2f", vkey(size), k), nil, function()
			local hx, hy, hz = size.X / 2, size.Y / 2, size.Z / 2
			local rho = min(k * min(size.X, size.Y, size.Z), hx, hy, hz)
			local pts = {}
			for sx = -1, 1, 2 do
				for sy = -1, 1, 2 do
					for sz = -1, 1, 2 do
						local c = V3(sx * (hx - rho), sy * (hy - rho), sz * (hz - rho))
						for _, d in ipairs(OCTANT) do
							pts[#pts + 1] = c + V3(sx * d.X, sy * d.Y, sz * d.Z) * rho
						end
					end
				end
			end
			return {kind = "mesh", points = pts, shade = false, radius = (size * 0.5).Magnitude}
		end)
	end

	local function isFlat(size)
		local lo = min(size.X, size.Y, size.Z)
		local mid = size.X + size.Y + size.Z - lo - max(size.X, size.Y, size.Z)
		return lo <= mid * 0.35
	end

	-- Shape from a sampled point cloud (normalized to -0.5..0.5 of the bounds).
	function Shapes.fromPoints(id, points, mul, add, receive)
		return cached("P" .. id .. "|" .. vkey(mul) .. "|" .. vkey(add) .. (receive and "r" or ""), nil, function()
			local pts = tcreate(#points)
			for i = 1, #points do
				pts[i] = points[i] * mul + add
			end
			local size = mul:Abs()
			return {
				kind = "mesh",
				points = pts,
				faces = (receive and isFlat(size)) and Shapes.box(size, add).faces or nil,
				shade = false,
				radius = (size * 0.5).Magnitude + add.Magnitude,
			}
		end)
	end

	-- Shape from real mesh data. Vertices are normalized; mul / add place them in part space.
	function Shapes.fromMesh(entry, mul, add)
		return cached("M" .. entry.id .. "|" .. vkey(mul) .. "|" .. vkey(add), nil, function()
			local verts, tris, hull = entry.verts, entry.tris, entry.hull
			local size = mul:Abs()
			local pts = tcreate(#hull)
			for i = 1, #hull do
				pts[i] = hull[i] * mul + add
			end
			local shape = {kind = "mesh", points = pts, shade = false, radius = (size * 0.5).Magnitude + add.Magnitude}
			local triCount = entry.triCount
			if verts and triCount <= CONFIG.ExactMeshTriangles then
				local tv = tcreate(#tris)
				for i = 1, #tris do
					tv[i] = verts[tris[i]] * mul + add
				end
				shape.tris = tv
			end
			if verts and triCount <= CONFIG.MeshReceiverTriangles then
				local faces = {}
				for t = 1, #tris, 3 do
					local A = verts[tris[t]] * mul + add
					local B = verts[tris[t + 1]] * mul + add
					local C = verts[tris[t + 2]] * mul + add
					local nrm = (B - A):Cross(C - A)
					if nrm.Magnitude > 1e-9 then
						local f = makeFace(nrm.Unit, {A, B, C})
						if f then
							growFace(f, nil)
							faces[#faces + 1] = f
						end
					end
				end
				shape.faces = faces
			elseif isFlat(size) then
				shape.faces = Shapes.box(size, add).faces
			end
			return shape
		end)
	end

	-- Only the outline of real mesh data (avatar parts: cheap to redo every frame, no dark sides).
	function Shapes.fromMeshHull(entry, mul, add)
		return cached("O" .. entry.id .. "|" .. vkey(mul) .. "|" .. vkey(add), nil, function()
			local hull = entry.hull
			local pts = tcreate(#hull)
			for i = 1, #hull do
				pts[i] = hull[i] * mul + add
			end
			return {kind = "mesh", points = pts, shade = false, radius = (mul:Abs() * 0.5).Magnitude + add.Magnitude}
		end)
	end

	-- Directions for receiving shells (below): the 6 sides, 12 edges and 8 corners of a cube (a
	-- limb), and for heads 48 more spread evenly round a sphere.
	local CUBE_DIRS, HEAD_DIRS = {}, {}
	for x = -1, 1 do
		for y = -1, 1 do
			for z = -1, 1 do
				if x ~= 0 or y ~= 0 or z ~= 0 then
					CUBE_DIRS[#CUBE_DIRS + 1] = V3(x, y, z).Unit
					HEAD_DIRS[#HEAD_DIRS + 1] = V3(x, y, z).Unit
				end
			end
		end
	end
	do
		local golden = pi * (3 - sqrt(5))
		for i = 0, 47 do
			local y = 1 - (i + 0.5) * 2 / 48
			local r = sqrt(1 - y * y)
			HEAD_DIRS[#HEAD_DIRS + 1] = V3(cos(golden * i) * r, y, sin(golden * i) * r)
		end
	end

	-- The part of a flat convex outline (points in 3D) on the inner side of a plane (n . p <= h).
	local function clipToPlane(poly, n, h)
		local out = {}
		local count = #poly
		for i = 1, count do
			local a, b = poly[i], poly[i % count + 1]
			local da, db = a:Dot(n) - h, b:Dot(n) - h
			if da <= 0 then
				out[#out + 1] = a
			end
			if (da < 0 and db > 0) or (da > 0 and db < 0) then
				out[#out + 1] = a + (b - a) * (da / (da - db))
			end
		end
		return out
	end

	-- A shape known only by points on its outside (an avatar's head or package limb, traced from a
	-- copy of its mesh) gets faces to take shadows on: the solid cut out by the flat planes that
	-- just touch the points from many directions. It holds the whole mesh, so a shadow drawn on
	-- it is never hidden inside the head, and with 74 directions it hugs a round head within a few
	-- hundredths of a stud: any head shape takes the shadows that cross it (a roof's edge, another
	-- player), instead of being lit or dark all at once. pad: extra room for a traced outline
	-- that may miss the very tip of a curve.
	function Shapes.shell(id, points, mul, add, head, pad)
		local dirs = head and HEAD_DIRS or CUBE_DIRS
		return cached(string.format("L%s|%s|%s|%d|%.3f", id, vkey(mul), vkey(add), #dirs, pad), nil, function()
			local pts = tcreate(#points)
			local radius = 0
			for i = 1, #points do
				local q = points[i] * mul + add
				pts[i] = q
				radius = max(radius, q.Magnitude)
			end
			local shape = {kind = "mesh", points = pts, shade = false, radius = radius}
			if #pts < 4 then
				return shape
			end
			local hs = tcreate(#dirs)
			for d = 1, #dirs do
				local n, best = dirs[d], -huge
				for i = 1, #pts do
					local v = pts[i]:Dot(n)
					if v > best then
						best = v
					end
				end
				hs[d] = best + pad
			end
			local big = radius * 4 + 1
			local faces = {}
			for d = 1, #dirs do
				local n = dirs[d]
				local u = (abs(n.Y) < 0.9 and YAXIS or XAXIS):Cross(n).Unit
				local v = n:Cross(u)
				local c = n * hs[d]
				local poly = {c + (u + v) * big, c + (v - u) * big, c - (u + v) * big, c + (u - v) * big}
				for e = 1, #dirs do
					if e ~= d then
						poly = clipToPlane(poly, dirs[e], hs[e])
						if #poly < 3 then
							break
						end
					end
				end
				if #poly >= 3 then
					-- (drop corners that came out on top of each other)
					local kept = {}
					for i = 1, #poly do
						local q = poly[i]
						if #kept == 0 or (q - kept[#kept]).Magnitude > 1e-5 then
							kept[#kept + 1] = q
						end
					end
					if #kept >= 3 and (kept[1] - kept[#kept]).Magnitude <= 1e-5 then
						kept[#kept] = nil
					end
					local f = #kept >= 3 and makeFace(n, kept) or nil
					if f then
						faces[#faces + 1] = f
					end
				end
			end
			growFaces(faces)
			shape.faces = faces
			shape.shell = true
			return shape
		end)
	end
end

----------------------------------------------------------------------------------------------------
-- Mesh data: real mesh triangles read with EditableMesh, cached per mesh, retried with backoff
----------------------------------------------------------------------------------------------------
local MeshData = {allowed = false, entries = {}, queue = newQueue(), ready = newQueue(), running = false, nextId = 0}

do
	local SUPPORT_DIRS = {}
	do
		local n = 48
		local golden = pi * (3 - sqrt(5))
		for i = 0, n - 1 do
			local y = 1 - (i + 0.5) * 2 / n
			local r = sqrt(1 - y * y)
			local t = golden * i
			SUPPORT_DIRS[i + 1] = V3(cos(t) * r, y, sin(t) * r)
		end
	end

	-- The extreme points of a cloud in many directions: a small set with nearly the same hull.
	function supportPoints(verts, canYield)
		local n = #verts
		if n <= 48 then
			return verts
		end
		local picked, out = {}, {}
		local work = 0
		for d = 1, #SUPPORT_DIRS do
			local dir = SUPPORT_DIRS[d]
			local dx, dy, dz = dir.X, dir.Y, dir.Z
			local best, bi = -huge, 1
			for i = 1, n do
				local p = verts[i]
				local s = p.X * dx + p.Y * dy + p.Z * dz
				if s > best then
					best, bi = s, i
				end
			end
			if not picked[bi] then
				picked[bi] = true
				out[#out + 1] = verts[bi]
			end
			work += n
			if canYield and work > 60000 then
				work = 0
				task.wait()
			end
		end
		return out
	end

	local function meshKey(content)
		if content == nil then
			return nil
		end
		local sourceType = content.SourceType
		if sourceType == Enum.ContentSourceType.Uri then
			local uri = content.Uri
			if uri and uri ~= "" then
				return uri
			end
		elseif sourceType == Enum.ContentSourceType.Object then
			return content.Object
		end
		return nil
	end

	local function readMesh(entry)
		local em = AssetService:CreateEditableMeshAsync(entry.content, {FixedSize = true})
		if not em then
			error("no EditableMesh returned", 0)
		end
		local ok, err = pcall(function()
			local size, center = em:GetSize(), em:GetCenter()
			local sx, sy, sz = max(size.X, 1e-4), max(size.Y, 1e-4), max(size.Z, 1e-4)
			local vids = em:GetVertices()
			local index, verts = {}, tcreate(#vids)
			for i = 1, #vids do
				local p = em:GetPosition(vids[i])
				verts[i] = V3((p.X - center.X) / sx, (p.Y - center.Y) / sy, (p.Z - center.Z) / sz)
				index[vids[i]] = i
				if i % 4000 == 0 then
					task.wait()
				end
			end
			local fids = em:GetFaces()
			local tris, nt = tcreate(#fids * 3), 0
			for i = 1, #fids do
				local fv = em:GetFaceVertices(fids[i])
				local a, b, c = index[fv[1]], index[fv[2]], index[fv[3]]
				if a and b and c then
					tris[nt + 1], tris[nt + 2], tris[nt + 3] = a, b, c
					nt += 3
					local d = fv[4] and index[fv[4]]
					if d then
						tris[nt + 1], tris[nt + 2], tris[nt + 3] = a, c, d
						nt += 3
					end
				end
				if i % 4000 == 0 then
					task.wait()
				end
			end
			entry.size, entry.center = V3(sx, sy, sz), center
			entry.hull = supportPoints(verts, true)
			entry.triCount = nt / 3
			-- big meshes only ever use their outline points: don't keep all their triangles in memory
			if entry.triCount <= max(CONFIG.ExactMeshTriangles, CONFIG.MeshReceiverTriangles) then
				entry.verts, entry.tris = verts, tris
			end
		end)
		pcall(em.Destroy, em)
		if not ok then
			error(err, 0)
		end
	end

	local function meshLoader()
		while alive do
			local entry = qpop(MeshData.queue)
			if not entry then
				break
			end
			entry.status = "loading"
			local ok = pcall(readMesh, entry)
			if ok then
				entry.status = "ready"
				stats.meshLoads += 1
			else
				entry.fails += 1
				if entry.fails >= 3 then
					entry.status = "dead"
				else
					entry.status = "failed"
					entry.retryAt = clock() + 8 * 4 ^ (entry.fails - 1)
				end
			end
			qpush(MeshData.ready, entry)
			task.wait()
		end
		MeshData.running = false
	end

	MeshData.keyOf = meshKey

	function MeshData.get(content)
		if not CONFIG.MeshShadows then
			return nil
		end
		local key = meshKey(content)
		if key == nil then
			return nil
		end
		local entry = MeshData.entries[key]
		if not entry then
			MeshData.nextId += 1
			entry = {id = MeshData.nextId, key = key, content = content, status = "new", fails = 0, retryAt = 0}
			MeshData.entries[key] = entry
		end
		if entry.status == "new" or (entry.status == "failed" and clock() >= entry.retryAt) then
			if MeshData.allowed then
				entry.status = "queued"
				qpush(MeshData.queue, entry)
				if not MeshData.running and alive then
					MeshData.running = true
					task.spawn(meshLoader)
				end
			else
				entry.status = "dead"
			end
		end
		return entry
	end

	-- True (and remembers the part) while a mesh is still loading.
	-- Remembers the part so it updates when the mesh arrives. Only the first load attempt makes
	-- the part wait (no shadow); while a failed load is retried it keeps its fallback shadow.
	function waitForMesh(entry, state)
		local s = entry.status
		if s == "queued" or s == "loading" or s == "new" or s == "failed" then
			entry.users = entry.users or setmetatable({}, {__mode = "k"})
			entry.users[state] = true
			return entry.fails == 0 and s ~= "failed"
		end
		return false
	end
end

----------------------------------------------------------------------------------------------------
-- Raycast sampling: when mesh data can't be read, rays find the part's real outline instead
----------------------------------------------------------------------------------------------------
local RaySample = {byKey = {}, byPart = setmetatable({}, {__mode = "k"}), budget = 0}
do
	local sampleParams = RaycastParams.new()
	sampleParams.FilterType = Enum.RaycastFilterType.Include
	sampleParams.IgnoreWater = true

	local function sampleShape(part)
		local cf, size = part.CFrame, part.Size
		sampleParams.FilterDescendantsInstances = {part}
		local pts = {}
		local G = 6
		for axis = 1, 3 do
			for sign = -1, 1, 2 do
				for i = 0, G - 1 do
					local s = -0.495 + 0.99 * i / (G - 1)
					for j = 0, G - 1 do
						local t = -0.495 + 0.99 * j / (G - 1)
						local o, d
						if axis == 1 then
							o = V3(sign * (size.X / 2 + 1), s * size.Y, t * size.Z)
							d = V3(-sign * (size.X + 2), 0, 0)
						elseif axis == 2 then
							o = V3(s * size.X, sign * (size.Y / 2 + 1), t * size.Z)
							d = V3(0, -sign * (size.Y + 2), 0)
						else
							o = V3(s * size.X, t * size.Y, sign * (size.Z / 2 + 1))
							d = V3(0, 0, -sign * (size.Z + 2))
						end
						local hit = Workspace:Raycast(cf * o, cf:VectorToWorldSpace(d), sampleParams)
						if hit then
							local lp = cf:PointToObjectSpace(hit.Position)
							pts[#pts + 1] = V3(lp.X / size.X, lp.Y / size.Y, lp.Z / size.Z)
						end
					end
				end
			end
		end
		if #pts < 4 then
			return nil
		end
		-- Hits that all land on the faces of one box mean the part only has box collisions (the
		-- usual avatar setting), which says nothing about how the mesh really looks.
		local lo, hi = pts[1], pts[1]
		for i = 2, #pts do
			lo = lo:Min(pts[i])
			hi = hi:Max(pts[i])
		end
		local tol = (hi - lo) * 0.02
		local onBox = 0
		for i = 1, #pts do
			local p = pts[i]
			if p.X - lo.X <= tol.X or hi.X - p.X <= tol.X or p.Y - lo.Y <= tol.Y or hi.Y - p.Y <= tol.Y
				or p.Z - lo.Z <= tol.Z or hi.Z - p.Z <= tol.Z then
				onBox += 1
			end
		end
		local out = supportPoints(pts, false)
		out.boxy = onBox >= #pts * 0.95
		return out
	end

	-- Normalized outline points, or nil. The second result is true when it should be asked again.
	function RaySample.get(part, key)
		local cache = key and RaySample.byKey or RaySample.byPart
		local k = key or part
		local hit = cache[k]
		if hit ~= nil then
			return hit or nil, false
		end
		if not part.CanQuery or not part:IsDescendantOf(Workspace) then
			return nil, false
		end
		if RaySample.budget <= 0 then
			return nil, true
		end
		RaySample.budget -= 1
		local pts = sampleShape(part)
		cache[k] = pts or false
		return pts, false
	end
end

----------------------------------------------------------------------------------------------------
-- Avatar outlines. Games rarely let scripts read avatar meshes, and usually give avatars plain box
-- collisions. But any script may create a MeshPart from a mesh with an exact convex-hull collision
-- shape: raycasting such a hidden copy (once per mesh) gives the mesh's real outline.
----------------------------------------------------------------------------------------------------
local MeshProbe = {entries = {}, queue = newQueue(), first = newQueue(), ready = newQueue(), running = false,
	busy = 0, model = nil}
do
	local probeParams = RaycastParams.new()
	probeParams.FilterType = Enum.RaycastFilterType.Include
	probeParams.IgnoreWater = true
	local SPOT = CFrame.new(0, 4000, 0) -- far away from everything else

	-- 6 sides, 12 edges, 8 corners: rays come at the copy from all of them
	local DIRS = {}
	for x = -1, 1 do
		for y = -1, 1 do
			for z = -1, 1 do
				if x ~= 0 or y ~= 0 or z ~= 0 then
					DIRS[#DIRS + 1] = V3(x, y, z).Unit
				end
			end
		end
	end

	local function probeModel()
		local m = MeshProbe.model
		if m == nil or m.Parent == nil then
			m = Instance.new("Model")
			m.Name = NAMES.probe
			m.Parent = Workspace
			MeshProbe.model = m
		end
		return m
	end

	-- Points on the copy's surface, normalized to -0.5..0.5 of its size.
	local function sampleCopy(part)
		local cf, size = part.CFrame, part.Size
		probeParams.FilterDescendantsInstances = {part}
		local R = size.Magnitude * 0.5 + 0.5
		local pts = {}
		local G = 7
		local cast = 0
		for _, d in ipairs(DIRS) do
			local p = (abs(d.Y) < 0.9 and YAXIS or XAXIS):Cross(d).Unit
			local q = d:Cross(p)
			for i = 0, G - 1 do
				local s = (i / (G - 1) * 2 - 1) * R
				for j = 0, G - 1 do
					local t = (j / (G - 1) * 2 - 1) * R
					local o = d * (R + 1) + p * s + q * t
					local hit = Workspace:Raycast(cf * o, cf:VectorToWorldSpace(d * -(2 * R + 2)), probeParams)
					if hit then
						local lp = cf:PointToObjectSpace(hit.Position)
						pts[#pts + 1] = V3(lp.X / size.X, lp.Y / size.Y, lp.Z / size.Z)
					end
					cast += 1
					if cast % 500 == 0 then
						task.wait() -- spread over a few frames
					end
				end
			end
		end
		if #pts < 4 then
			return nil
		end
		-- a plain box? (every point it hit lies on the box's surface: no rounded edges or corners)
		local boxy = true
		for _, p in ipairs(pts) do
			if max(abs(p.X), abs(p.Y), abs(p.Z)) < 0.47 then
				boxy = false
				break
			end
		end
		return supportPoints(pts, true), boxy
	end

	local function probe(entry)
		local part = AssetService:CreateMeshPartAsync(entry.content, {
			CollisionFidelity = Enum.CollisionFidelity.Hull,
			RenderFidelity = Enum.RenderFidelity.Performance,
		})
		if not part then
			error("no MeshPart returned", 0)
		end
		local ok, err = pcall(function()
			part.Anchored = true
			part.CanCollide = false
			part.CanTouch = false
			part.CanQuery = true
			part.CastShadow = false
			part.Transparency = 1
			part.CFrame = SPOT
			entry.size = part.Size
			part.Parent = probeModel()
			entry.pts, entry.boxy = sampleCopy(part)
		end)
		pcall(part.Destroy, part)
		if not ok then
			error(err, 0)
		end
		if not entry.pts then
			error("the copy had no collision shape", 0)
		end
	end

	local function loader()
		while alive do
			-- your own character's meshes go first
			local entry = qpop(MeshProbe.first) or qpop(MeshProbe.queue)
			if not entry then
				break
			end
			entry.status = "loading"
			local ok = pcall(probe, entry)
			entry.status = ok and "ready" or "dead"
			MeshProbe.busy -= 1
			qpush(MeshProbe.ready, entry)
			task.wait()
		end
		MeshProbe.running = false
	end

	-- The outline entry for a mesh (nil when it can't be had); `state` is redrawn when it's done.
	function MeshProbe.get(content, state)
		if not CONFIG.AvatarOutlines then
			return nil
		end
		local key = MeshData.keyOf(content)
		if type(key) ~= "string" then
			return nil
		end
		local entry = MeshProbe.entries[key]
		if not entry then
			entry = {key = key, content = content, status = "queued", users = setmetatable({}, {__mode = "k"})}
			MeshProbe.entries[key] = entry
			MeshProbe.busy += 1
			local info = state and state.charInfo
			qpush((info and info.isLocal) and MeshProbe.first or MeshProbe.queue, entry)
			if not MeshProbe.running and alive then
				MeshProbe.running = true
				task.spawn(loader)
			end
		end
		if state then
			state.probe = entry
			if entry.status ~= "ready" and entry.status ~= "dead" then
				entry.users[state] = true
			end
		end
		return entry
	end
end

----------------------------------------------------------------------------------------------------
-- Which shape a part has
----------------------------------------------------------------------------------------------------
do
	local PART_CAPSULE = nil
	pcall(function()
		PART_CAPSULE = Enum.PartType.Capsule
	end)

	-- Avatar parts whose mesh can't be read become blocks with rounded edges that fill the part
	-- (so the shadow keeps the avatar's real build). How round, as a fraction of the smallest side:
	-- limbs are nearly round across, torsos are boxier.
	local BODY_ROUNDING = {
		Head = 0.42, UpperTorso = 0.24, LowerTorso = 0.24, Torso = 0.2,
		LeftUpperArm = 0.42, RightUpperArm = 0.42, LeftLowerArm = 0.44, RightLowerArm = 0.44,
		LeftHand = 0.45, RightHand = 0.45,
		LeftUpperLeg = 0.4, RightUpperLeg = 0.4, LeftLowerLeg = 0.42, RightLowerLeg = 0.42,
		LeftFoot = 0.4, RightFoot = 0.4,
		["Left Arm"] = 0.4, ["Right Arm"] = 0.4, ["Left Leg"] = 0.38, ["Right Leg"] = 0.38,
	}
	-- R15 body part -> the HumanoidDescription field that says which body is worn there
	local DESC_FIELD = {
		UpperTorso = "Torso", LowerTorso = "Torso",
		LeftUpperArm = "LeftArm", LeftLowerArm = "LeftArm", LeftHand = "LeftArm",
		RightUpperArm = "RightArm", RightLowerArm = "RightArm", RightHand = "RightArm",
		LeftUpperLeg = "LeftLeg", LeftLowerLeg = "LeftLeg", LeftFoot = "LeftLeg",
		RightUpperLeg = "RightLeg", RightLowerLeg = "RightLeg", RightFoot = "RightLeg",
	}
	-- R6 body part -> the CharacterMesh body part that swaps its block for a package mesh
	local R6_MESH = {
		Torso = "Torso", ["Left Arm"] = "LeftArm", ["Right Arm"] = "RightArm",
		["Left Leg"] = "LeftLeg", ["Right Leg"] = "RightLeg",
	}

	local function fallbackMeshShape(state, size, offset, lod)
		if state.character then
			-- a hat, hair or tool mesh that can't be read: a smooth blob filling most of it
			return Shapes.solidEllipsoid(size * 0.47, lod, offset)
		end
		if CONFIG.MissingMeshFallback == "Box" then
			return Shapes.box(size, offset)
		end
		return nil
	end

	local function rayKey(part, content)
		local uri = content and content.Uri
		return (uri and uri ~= "") and (uri .. "|" .. tostring(part.CollisionFidelity)) or nil
	end

	-- A MeshPart of a character: body part, hat, hair or tool. Its shadow is the real outline of
	-- its mesh whenever that can be had; dark sides and shadows on it come from mesh copies (see
	-- BodyShade), so nothing ever sticks out of the avatar.
	local function avatarMeshShape(state, part, size, lod)
		local name = part.Name
		local field = DESC_FIELD[name]
		local bodyPart = field ~= nil and not state.accessory
		local head = name == "Head" and not state.accessory
		state.polyReceive = nil
		local content = part.MeshContent
		local uri = content and content.Uri
		-- is this limb from a package (by the player's avatar), or the default blocky body?
		-- (nil: not known yet)
		local info = state.charInfo
		local packages = (bodyPart and info) and info.packages or nil
		local fromPackage = nil
		-- (a limb whose mesh a script has since swapped - to make the avatar blocky, say - is no
		-- longer what the player's avatar says it is)
		local first = state.firstUri
		if first == nil then
			first = uri or ""
			state.firstUri = first
		end
		if type(packages) == "table" and (uri or "") == first then
			fromPackage = packages[field] == true
		end
		local function blockyPart()
			-- the default blocky R15 body: its parts really are boxes (dark sides from block
			-- copies, shadows on them drawn exactly)
			state.shadeKind = "box"
			state.polyReceive = true
			return Shapes.box(size)
		end
		if bodyPart and (uri == nil or uri == "") then
			return blockyPart() -- (no mesh at all)
		end
		-- body parts, hair and hats: dark sides and shade from copies of their real mesh
		state.shadeKind = "mesh"
		-- the head and body (not hats or hair) take the shadows crossing them on a shell round
		-- their real outline, whatever their shape (see Shapes.shell)
		local function outline(id, pts, pad)
			if (head or bodyPart) and CONFIG.ShadowsOnAvatars then
				state.polyReceive = true
				return Shapes.shell(id, pts, size, ZERO, head, pad * max(size.X, size.Y, size.Z))
			end
			return Shapes.fromPoints(id, pts, size, ZERO, false)
		end
		-- 1. the real mesh, when the game lets meshes be read
		local entry = MeshData.allowed and MeshData.get(content) or nil
		if entry then
			if entry.status == "ready" then
				if head or bodyPart then
					return outline("m" .. entry.id, entry.hull, 0.002)
				end
				return Shapes.fromMeshHull(entry, size, ZERO)
			end
			waitForMesh(entry, state) -- redrawn when it arrives
		end
		-- 2. a hidden copy of the mesh with an exact hull collision shape, raycast once per mesh
		local probe = MeshProbe.get(content, state)
		if probe and probe.status == "ready" then
			if not probe.boxy then
				return outline("h" .. probe.key, probe.pts, 0.012)
			elseif (bodyPart and not fromPackage) or head then
				-- its mesh really is a box: the default blocky body, or a box-shaped head
				return blockyPart()
			end
			-- (a package limb that traced as a plain box: its real shape couldn't be read - it
			-- gets the rounded stand-in below, not a blocky outline)
		elseif bodyPart and fromPackage == false then
			return blockyPart() -- not traced yet, but the avatar has no package there
		end
		-- 3. the avatar's own collision shape, unless that's just a box (it usually is)
		if CONFIG.RaySampleMeshes and (probe == nil or probe.status == "dead") then
			local key = rayKey(part, content)
			local pts, busy = RaySample.get(part, key)
			if pts and not pts.boxy then
				return outline(key or ("i" .. state.id), pts, 0.02)
			elseif busy then
				return nil, true
			end
		end
		-- 4. a stand-in with the part's real size (until the outline arrives, or if it never can)
		if state.accessory then
			return Shapes.solidEllipsoid(size * 0.47, lod)
		end
		return Shapes.roundedBlock(size, BODY_ROUNDING[name] or 0.3)
	end

	-- Character Parts that aren't the plain blocks they look like: the classic head, and R6 limbs
	-- dressed in a package mesh (CharacterMesh). nil = use the normal (exact) rules.
	local function avatarPartShape(state, part, size, lod)
		local name = part.Name
		state.charMesh = nil
		state.shadeKind = nil
		state.polyReceive = nil
		state.classicHead = nil
		if name == "Head" then
			local mesh = part:FindFirstChildWhichIsA("DataModelMesh")
			if mesh and mesh:IsA("SpecialMesh") and mesh.MeshType == Enum.MeshType.Head then
				-- shadows land on it as polygons; its dark side comes from a copy of it whose dark
				-- half steps round facet by facet like the old 16-sided head (see BodyShade)
				state.shadeKind = "part"
				state.classicHead = true
				state.polyReceive = true
				local scale = mesh.Scale
				return Shapes.classicHead(size.Y * scale.Y, min(size.X, size.Y, size.Z) * scale.X, lod, mesh.Offset)
			end
		end
		local info = state.charInfo
		local bodyPart = R6_MESH[name]
		local meshId = bodyPart and info and info.charMeshes and info.charMeshes[bodyPart]
		if meshId then
			-- the package mesh is drawn at its own size, centred on the limb
			state.charMesh = meshId
			state.shadeKind = "charmesh"
			local okContent, content = pcall(Content.fromUri, "rbxassetid://" .. tostring(meshId))
			local probe = okContent and MeshProbe.get(content, state) or nil
			if probe and probe.status == "ready" and not probe.boxy then
				local sz = probe.size
				if CONFIG.ShadowsOnAvatars then
					-- (shadows crossing the limb land on a shell round its mesh)
					state.polyReceive = true
					return Shapes.shell("h" .. probe.key, probe.pts, sz, ZERO, false, 0.012 * max(sz.X, sz.Y, sz.Z))
				end
				return Shapes.fromPoints("h" .. probe.key, probe.pts, sz, ZERO, false)
			end
			return Shapes.roundedBlock(size, BODY_ROUNDING[name] or 0.35)
		end
		return nil
	end

	local function meshPartShape(state, part, size, lod)
		if state.character then
			return avatarMeshShape(state, part, size, lod)
		end
		local content = part.MeshContent
		local entry = MeshData.get(content)
		if entry then
			if entry.status == "ready" then
				return Shapes.fromMesh(entry, size, ZERO)
			elseif waitForMesh(entry, state) then
				return nil, true
			end
		end
		if CONFIG.RaySampleMeshes then
			local key = rayKey(part, content)
			local pts, busy = RaySample.get(part, key)
			if pts then
				return Shapes.fromPoints(key or ("i" .. state.id), pts, size, ZERO, true)
			elseif busy then
				return nil, true
			end
		end
		return fallbackMeshShape(state, size, nil, lod)
	end

	local function unionShape(state, part, size)
		if not CONFIG.UnionShadows then
			return nil
		end
		if CONFIG.RaySampleMeshes then
			local pts, busy = RaySample.get(part, nil)
			if pts then
				return Shapes.fromPoints("u" .. state.id, pts, size, ZERO, true)
			elseif busy then
				return nil, true
			end
		end
		return Shapes.box(size)
	end

	local function specialMeshShape(state, mesh, size, lod)
		local scale, offset = mesh.Scale, mesh.Offset
		if mesh:IsA("SpecialMesh") then
			local meshType = mesh.MeshType
			if meshType == Enum.MeshType.FileMesh then
				local character = state.character
				local entry = (not character or MeshData.allowed) and MeshData.get(mesh.MeshContent) or nil
				if entry then
					if entry.status == "ready" then
						local mul, add = entry.size * scale, entry.center * scale + offset
						if character then
							return Shapes.fromMeshHull(entry, mul, add)
						end
						return Shapes.fromMesh(entry, mul, add)
					elseif waitForMesh(entry, state) and not character then
						return nil, true
					end
				end
				if character then
					-- a classic hat or package head: the outline of its mesh, at the mesh's own size,
					-- and its shading from copies of it (see BodyShade)
					state.shadeKind = "part"
					local probe = MeshProbe.get(mesh.MeshContent, state)
					if probe and probe.status == "ready" and not probe.boxy then
						local sz = probe.size * scale
						if state.part.Name == "Head" and not state.accessory and CONFIG.ShadowsOnAvatars then
							-- a package head: shadows crossing it land on a shell round its mesh
							state.polyReceive = true
							return Shapes.shell("h" .. probe.key, probe.pts, sz, offset, true,
								0.012 * max(abs(sz.X), abs(sz.Y), abs(sz.Z)))
						end
						return Shapes.fromPoints("h" .. probe.key, probe.pts, sz, offset, false)
					end
				end
				return fallbackMeshShape(state, size * scale, offset, lod)
			elseif meshType == Enum.MeshType.Sphere then
				return Shapes.ellipsoid(size * scale * 0.5, lod, offset)
			elseif meshType == Enum.MeshType.Cylinder then
				return Shapes.cylinderY(size.Y * scale.Y, min(size.X * scale.X, size.Z * scale.Z), lod, offset)
			elseif meshType == Enum.MeshType.Head then
				return Shapes.cylinderY(size.Y * scale.Y, min(size.X, size.Y, size.Z) * scale.X, lod, offset)
			elseif meshType == Enum.MeshType.Wedge then
				return Shapes.wedge(size * scale, offset)
			elseif meshType == Enum.MeshType.CornerWedge then
				return Shapes.cornerWedge(size * scale, offset)
			end
			return Shapes.box(size * scale, offset)
		elseif mesh:IsA("CylinderMesh") then
			return Shapes.cylinderY(size.Y * scale.Y, min(size.X * scale.X, size.Z * scale.Z), lod, offset)
		end
		return Shapes.box(size * scale, offset)
	end

	local function resolveShape(state, lod)
		local part = state.part
		local size = part.Size
		if part:IsA("MeshPart") then
			return meshPartShape(state, part, size, lod)
		end
		if state.character then
			-- (everything on a character gets its dark side from a copy: see BodyShade)
			state.shadeKind, state.polyReceive, state.classicHead = "part", nil, nil
		end
		if part:IsA("PartOperation") then
			return unionShape(state, part, size)
		end
		local className = part.ClassName
		if className == "WedgePart" then
			return Shapes.wedge(size)
		elseif className == "CornerWedgePart" then
			return Shapes.cornerWedge(size)
		elseif part:IsA("Part") then
			local mesh = part:FindFirstChildWhichIsA("DataModelMesh")
			if state.character then
				local s = avatarPartShape(state, part, size, lod)
				if s then
					return s
				end
				if not mesh and part.Shape == Enum.PartType.Block then
					-- a plain block (an R6 limb or torso): a block copy darkens its dark sides
					state.shadeKind = "box"
					state.polyReceive = true
					return Shapes.box(size)
				end
				state.shadeKind = "part"
			end
			if mesh then
				return specialMeshShape(state, mesh, size, lod)
			end
			local shape = part.Shape
			if shape == Enum.PartType.Ball then
				return Shapes.ball(size, lod)
			elseif shape == Enum.PartType.Cylinder then
				return Shapes.cylinderX(size, lod)
			elseif shape == Enum.PartType.Wedge then
				return Shapes.wedge(size)
			elseif shape == Enum.PartType.CornerWedge then
				return Shapes.cornerWedge(size)
			elseif PART_CAPSULE and shape == PART_CAPSULE then
				return Shapes.capsule(size, lod)
			end
		end
		return Shapes.box(size)
	end

	-- Shape for a part at a level of detail (1 = near, 3 = far). Returns shape, pending.
	getShape = function(state, lod)
		local cache = state.shapes
		if not cache or state.shapesVersion ~= state.shapeVersion then
			cache = {}
			state.shapes = cache
			state.shapesVersion = state.shapeVersion
		end
		local s = cache[lod]
		if s ~= nil then
			return s or nil, false
		end
		local shape, pending = resolveShape(state, lod)
		if pending then
			return nil, true
		end
		cache[lod] = shape or false
		return shape, false
	end
end

----------------------------------------------------------------------------------------------------
-- Caster geometry in world space, and its outline as seen from the light
----------------------------------------------------------------------------------------------------
do
	-- The silhouette of an ellipsoid c + e1*x + e2*y + e3*z (|xyz| <= 1) seen along L.
	local function ellipsoidRing(c, e1, e2, e3, L, segs, pts, n)
		local s1, s2, s3 = e1:Dot(e1), e2:Dot(e2), e3:Dot(e3)
		if s1 < 1e-12 or s2 < 1e-12 or s3 < 1e-12 then
			return n
		end
		local d = V3(L:Dot(e1) / s1, L:Dot(e2) / s2, L:Dot(e3) / s3)
		local dm = d.Magnitude
		if dm < 1e-12 then
			return n
		end
		d /= dm
		local p = (abs(d.X) < 0.9 and XAXIS or YAXIS):Cross(d).Unit
		local q = d:Cross(p)
		for k = 0, segs - 1 do
			local t = 2 * pi * k / segs
			local ct, st = cos(t), sin(t)
			n += 1
			pts[n] = c + e1 * (ct * p.X + st * q.X) + e2 * (ct * p.Y + st * q.Y) + e3 * (ct * p.Z + st * q.Z)
		end
		return n
	end

	local function computeGeom(state, shape, lod, g)
		g = g or {pts = {}, lx = {}, ly = {}, lz = {}, hull = {}}
		local cf = state.part.CFrame
		local L, a, b = Light.L, Light.a, Light.b
		local pts = g.pts
		local n = 0
		local kind = shape.kind
		g.kind = kind
		g.state = state
		g.edges = nil
		g.tris = nil
		g.ellCount = 0
		if kind == "poly" then
			local verts = shape.verts
			for i = 1, #verts do
				pts[i] = cf * verts[i]
			end
			n = #verts
			g.edges = shape.edges
		elseif kind == "round" then
			local ells = g.ells or {}
			g.ells = ells
			local segs = shape.segs
			for i, e in ipairs(shape.ellipsoids) do
				local we = ells[i] or {}
				ells[i] = we
				we.c = cf * e.c
				we.e1 = cf:VectorToWorldSpace(e.e1)
				we.e2 = cf:VectorToWorldSpace(e.e2)
				we.e3 = cf:VectorToWorldSpace(e.e3)
				we.first = n + 1
				n = ellipsoidRing(we.c, we.e1, we.e2, we.e3, L, segs, pts, n)
				we.last = n
				g.ellCount = i
			end
			g.segs = segs
		else
			local points = shape.points
			for i = 1, #points do
				pts[i] = cf * points[i]
			end
			n = #points
			if shape.tris and lod == 1 and CONFIG.RenderStyle ~= "Direct" then
				local src = shape.tris
				local tv = g.triStore or {}
				g.triStore = tv
				for i = 1, #src do
					tv[i] = cf * src[i]
				end
				for i = #tv, #src + 1, -1 do
					tv[i] = nil
				end
				g.tris = tv
			end
		end
		for i = #pts, n + 1, -1 do
			pts[i] = nil
		end
		g.n = n
		local lx, ly, lz = g.lx, g.ly, g.lz
		local ax, ay, az = a.X, a.Y, a.Z
		local bx, by, bz = b.X, b.Y, b.Z
		local Lx, Ly, Lz = L.X, L.Y, L.Z
		local minX, maxX, minY, maxY, minZ, maxZ = huge, -huge, huge, -huge, huge, -huge
		for i = 1, n do
			local p = pts[i]
			local px, py, pz = p.X, p.Y, p.Z
			local x = px * ax + py * ay + pz * az
			local y = px * bx + py * by + pz * bz
			local z = px * Lx + py * Ly + pz * Lz
			lx[i], ly[i], lz[i] = x, y, z
			if x < minX then
				minX = x
			end
			if x > maxX then
				maxX = x
			end
			if y < minY then
				minY = y
			end
			if y > maxY then
				maxY = y
			end
			if z < minZ then
				minZ = z
			end
			if z > maxZ then
				maxZ = z
			end
		end
		if kind == "round" then
			-- the silhouette ring sits in the middle of the body: extend depth to its real front/back
			for i = 1, g.ellCount do
				local we = g.ells[i]
				local cz = we.c:Dot(L)
				local ext = sqrt(L:Dot(we.e1) ^ 2 + L:Dot(we.e2) ^ 2 + L:Dot(we.e3) ^ 2)
				if cz - ext < minZ then
					minZ = cz - ext
				end
				if cz + ext > maxZ then
					maxZ = cz + ext
				end
			end
		end
		g.minX, g.maxX, g.minY, g.maxY, g.minZ, g.maxZ = minX, maxX, minY, maxY, minZ, maxZ
		g.hullCount = n >= 3 and convexHull(lx, ly, n, g.hull) or 0
		g.tint = state.tint
		return g
	end

	function getGeom(state, shape, lod)
		local g = state.geom
		if g and g.shape == shape and g.lod == lod and g.lightVersion == Light.version then
			if state.dynamic then
				if g.frame == frameId then
					return g
				end
			elseif g.cfVersion == state.cfVersion then
				return g
			end
		end
		g = computeGeom(state, shape, lod, g)
		g.shape, g.lod, g.lightVersion, g.frame, g.cfVersion = shape, lod, Light.version, frameId, state.cfVersion
		state.geom = g
		return g
	end
end

----------------------------------------------------------------------------------------------------
-- Receiving faces in world space
----------------------------------------------------------------------------------------------------
do
	local function buildWorldFace(lf, cf, wf, lift)
		local o = cf * lf.o
		local nrm = cf:VectorToWorldSpace(lf.n)
		local u = cf:VectorToWorldSpace(lf.u)
		local v = cf:VectorToWorldSpace(lf.v)
		local L, a, b = Light.L, Light.a, Light.b
		local s = -nrm:Dot(L)
		local lu, lv = L:Dot(u), L:Dot(v)
		wf.lf, wf.o, wf.n, wf.u, wf.v, wf.s, wf.lu, wf.lv = lf, o, nrm, u, v, s, lu, lv
		if s > 1e-6 then
			wf.ku, wf.kv = lu / s, lv / s
		else
			wf.ku, wf.kv = 0, 0
		end
		local oa, ob, oz = o:Dot(a), o:Dot(b), o:Dot(L)
		wf.zo = oz
		local ua, ub, va, vb = u:Dot(a), u:Dot(b), v:Dot(a), v:Dot(b)
		lift = lf.lift or lift
		wf.lift = lift
		local grown = grownFace(lf, lift)
		local xs, ys = grown.xs, grown.ys
		local minX, maxX, minY, maxY, minZ, maxZ = huge, -huge, huge, -huge, huge, -huge
		for i = 1, grown.count do
			local x, y = xs[i], ys[i]
			local px = oa + ua * x + va * y
			local py = ob + ub * x + vb * y
			local pz = oz + lu * x + lv * y
			if px < minX then
				minX = px
			end
			if px > maxX then
				maxX = px
			end
			if py < minY then
				minY = py
			end
			if py > maxY then
				maxY = py
			end
			if pz < minZ then
				minZ = pz
			end
			if pz > maxZ then
				maxZ = pz
			end
		end
		wf.minX, wf.maxX, wf.minY, wf.maxY, wf.minZ, wf.maxZ = minX, maxX, minY, maxY, minZ, maxZ
		return wf
	end

	function getWorldFaces(state, shape)
		if state.wfShape == shape and state.wfLight == Light.version then
			-- moving parts: once per frame; still parts: until they move (round parts have many faces)
			if state.dynamic then
				if state.wfFrame == frameId then
					return state.wf
				end
			elseif state.wfCf == state.cfVersion then
				return state.wf
			end
		end
		local list = state.wf or {}
		local faces = shape.faces
		local cf = state.part.CFrame
		-- characters are seen up close: shadows sit tighter on them (but far enough off to stay
		-- visible on phones and while the avatar animates)
		local info = state.character and state.charInfo
		local lift = CONFIG.SurfaceOffset
		if state.character then
			-- (farther away, a little more; out past layered clothing (a jacket) on parts it covers.
			-- Rounded up to steps of 0.005 so the grown outlines are worked out once per step, not
			-- again every frame the distance changes)
			local far = (info and info.dist or 0) * 0.001
			lift = CONFIG.CharacterSurfaceOffset + far
			if state.covered then
				lift = max(lift, CONFIG.LayeredClothingThickness + far)
			end
			lift = ceil(lift * 200) / 200
		end
		local dl = shape.blocky and cf:VectorToObjectSpace(Light.dir)
		for i = 1, #faces do
			local lf = faces[i]
			local wf = buildWorldFace(lf, cf, list[i] or {}, lift)
			list[i] = wf
			if dl and lf.cn and lf.cn:Dot(dl) < MIN_LIT then
				-- part of a dark classic facet: drawn dark already, no shadows go on it
				wf.s = -1
			end
		end
		for i = #list, #faces + 1, -1 do
			list[i] = nil
		end
		state.wf, state.wfFrame, state.wfShape, state.wfLight, state.wfCf = list, frameId, shape, Light.version, state.cfVersion
		return list
	end
end

----------------------------------------------------------------------------------------------------
-- Output: the shadow polygons produced by one job (world space)
----------------------------------------------------------------------------------------------------
-- (lightShadows: lights whose own Roblox shadows were on before this script switched them off;
-- watched: lights whose Shadows property is being watched)
local Lamps = {active = false, rec = nil, version = 0, lightShadows = setmetatable({}, {__mode = "k"}),
	watched = setmetatable({}, {__mode = "k"})}
-- Still parts with CanQuery off (spatial queries skip them), on a coarse grid of their own.
local NoQuery = {count = 0, cells = {}, where = {}}
do
	local CELL = 64
	local function cellsOf(part)
		local cf, size = part.CFrame, part.Size
		local half = (cf.RightVector * size.X):Abs() + (cf.UpVector * size.Y):Abs() + (cf.LookVector * size.Z):Abs()
		local lo, hi = cf.Position - half * 0.5, cf.Position + half * 0.5
		return lo, hi
	end

	function NoQuery.remove(part)
		local keys = NoQuery.where[part]
		if not keys then
			return
		end
		NoQuery.where[part] = nil
		NoQuery.count -= 1
		for _, key in ipairs(keys) do
			local cell = NoQuery.cells[key]
			if cell then
				cell[part] = nil
				if next(cell) == nil then
					NoQuery.cells[key] = nil
				end
			end
		end
	end

	function NoQuery.update(state)
		local part = state.part
		NoQuery.remove(part)
		if state.dead or state.dynamic or not state.isReceiver or part.CanQuery then
			return
		end
		local lo, hi = cellsOf(part)
		local keys = {}
		local x0, x1 = floor(lo.X / CELL), floor(hi.X / CELL)
		local y0, y1 = floor(lo.Y / CELL), floor(hi.Y / CELL)
		local z0, z1 = floor(lo.Z / CELL), floor(hi.Z / CELL)
		if (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1) > 4096 then
			-- (huge: kept in one list that's always looked at)
			x0, x1, y0, y1, z0, z1 = 0, 0, 0, 0, 0, 0
			keys[1] = "huge"
		else
			for x = x0, x1 do
				for y = y0, y1 do
					for z = z0, z1 do
						keys[#keys + 1] = x .. "," .. y .. "," .. z
					end
				end
			end
		end
		for _, key in ipairs(keys) do
			local cell = NoQuery.cells[key]
			if not cell then
				cell = {}
				NoQuery.cells[key] = cell
			end
			cell[part] = true
		end
		NoQuery.where[part] = keys
		NoQuery.count += 1
	end

	-- Parts with CanQuery off whose bounds touch a box (CFrame + size).
	function NoQuery.inBox(cf, size)
		local half = (cf.RightVector * size.X):Abs() + (cf.UpVector * size.Y):Abs() + (cf.LookVector * size.Z):Abs()
		local lo, hi = cf.Position - half * 0.5, cf.Position + half * 0.5
		local out, seen = {}, {}
		local function take(cell)
			for part in pairs(cell) do
				if not seen[part] then
					seen[part] = true
					local plo, phi = cellsOf(part)
					if phi.X >= lo.X and plo.X <= hi.X and phi.Y >= lo.Y and plo.Y <= hi.Y and phi.Z >= lo.Z and plo.Z <= hi.Z then
						out[#out + 1] = part
					end
				end
			end
		end
		if NoQuery.cells.huge then
			take(NoQuery.cells.huge)
		end
		local x0, x1 = floor(lo.X / CELL), floor(hi.X / CELL)
		local y0, y1 = floor(lo.Y / CELL), floor(hi.Y / CELL)
		local z0, z1 = floor(lo.Z / CELL), floor(hi.Z / CELL)
		if (x1 - x0 + 1) * (y1 - y0 + 1) * (z1 - z0 + 1) > 20000 then
			for _, cell in pairs(NoQuery.cells) do
				take(cell)
			end
			return out
		end
		for x = x0, x1 do
			for y = y0, y1 do
				for z = z0, z1 do
					local cell = NoQuery.cells[x .. "," .. y .. "," .. z]
					if cell then
						take(cell)
					end
				end
			end
		end
		return out
	end
end
-- Still parts filed by where they are seen from the light. Seen along the light, a part can only
-- shadow what lies right behind its own outline, and only be shadowed by what lies right in front of
-- it - so "what could shadow this / what could this shadow" is a few cells of a flat grid, not a
-- box query reaching 600 studs toward the sun (which had Roblox test most of the map every time:
-- that's what made loading slow). Filed again when the light moves.
local LightGrid = {cells = {}, big = {}, entries = {}, lightVersion = -1, stamp = 0}
do
	local CELL = 16
	local MAX_CELLS = 256      -- a part covering more cells than this goes on the "big" list

	-- the part's box in light space (with room for a special mesh bigger than its part)
	local function lightBox(st)
		local part = st.part
		local cf, size = part.CFrame, part.Size
		local a, b, L = Light.a, Light.b, Light.L
		local r, u, l = cf.RightVector * (size.X * 0.5), cf.UpVector * (size.Y * 0.5), cf.LookVector * (size.Z * 0.5)
		local p = cf.Position
		local pad = 0.05
		if not part:IsA("MeshPart") and part:FindFirstChildWhichIsA("DataModelMesh") then
			pad = max(4, size.Magnitude)
		end
		local ca, cb, cl = p:Dot(a), p:Dot(b), p:Dot(L)
		local ea = abs(r:Dot(a)) + abs(u:Dot(a)) + abs(l:Dot(a)) + pad
		local eb = abs(r:Dot(b)) + abs(u:Dot(b)) + abs(l:Dot(b)) + pad
		local el = abs(r:Dot(L)) + abs(u:Dot(L)) + abs(l:Dot(L)) + pad
		return {ca - ea, ca + ea, cb - eb, cb + eb, cl - el, cl + el}
	end

	local function file(st)
		local e = lightBox(st)
		local ix0, ix1 = floor(e[1] / CELL), floor(e[2] / CELL)
		local iy0, iy1 = floor(e[3] / CELL), floor(e[4] / CELL)
		if (ix1 - ix0 + 1) * (iy1 - iy0 + 1) > MAX_CELLS then
			e.big = true
			LightGrid.big[st] = true
		else
			local keys = {}
			local cells = LightGrid.cells
			for ix = ix0, ix1 do
				for iy = iy0, iy1 do
					local k = (ix + 32768) * 65536 + (iy + 32768)
					local cell = cells[k]
					if not cell then
						cell = {}
						cells[k] = cell
					end
					cell[st] = true
					keys[#keys + 1] = k
				end
			end
			e.keys = keys
		end
		LightGrid.entries[st] = e
	end

	local function fileable(st)
		return not st.dead and not st.dynamic and not st.character and (st.isCaster or st.isReceiver)
	end

	function LightGrid.remove(st)
		local e = LightGrid.entries[st]
		if not e then
			return
		end
		LightGrid.entries[st] = nil
		if e.big then
			LightGrid.big[st] = nil
		else
			local cells = LightGrid.cells
			for _, k in ipairs(e.keys) do
				local cell = cells[k]
				if cell then
					cell[st] = nil
					if next(cell) == nil then
						cells[k] = nil
					end
				end
			end
		end
	end

	-- A still part appeared, changed or came to rest (or stopped being one).
	function LightGrid.update(st)
		LightGrid.remove(st)
		local job = LightGrid.job
		if fileable(st) and (LightGrid.lightVersion == Light.version or (job and job.version == Light.version)) then
			file(st)
		end
	end

	-- After the light moves every part is filed again. On a huge map that's thousands of parts -
	-- a freeze of a second or more on a phone, every time the sun moved - so it's done a slice
	-- at a time, within the frame's budget; nothing still is built until it's done. Returns true
	-- once the grid is ready.
	function LightGrid.prepare(deadline)
		if LightGrid.lightVersion == Light.version then
			return true
		end
		local job = LightGrid.job
		if not job or job.version ~= Light.version then
			LightGrid.cells, LightGrid.big, LightGrid.entries = {}, {}, {}
			local list = {}
			for _, st in pairs(states) do
				list[#list + 1] = st
			end
			job = {version = Light.version, list = list, i = 1}
			LightGrid.job = job
		end
		local list, i, entries = job.list, job.i, LightGrid.entries
		while i <= #list do
			local st = list[i]
			i += 1
			if not entries[st] and fileable(st) then
				file(st)
			end
			if i % 64 == 0 and clock() > deadline then
				break
			end
		end
		job.i = i
		if i > #list then
			LightGrid.lightVersion, LightGrid.job = Light.version, nil
			stats.refiling = 0
			return true
		end
		stats.refiling = #list - i + 1
		return false
	end

	-- Still parts (their states) whose light-space box overlaps this one (in Light.a / b / L
	-- coordinates, as queryBox takes them).
	function LightGrid.query(minX, maxX, minY, maxY, minZ, maxZ)
		if LightGrid.lightVersion ~= Light.version then
			local job = LightGrid.job
			if job and job.version == Light.version then
				-- being filed again a slice at a time (a moving character's shadow, meanwhile):
				-- Roblox's own query
				local out = {}
				for _, p in ipairs(queryBox(minX, maxX, minY, maxY, minZ, maxZ)) do
					local st = states[p]
					if st and fileable(st) then
						out[#out + 1] = st
					end
				end
				return out
			end
			LightGrid.prepare(huge) -- (the light moved: everything filed again)
		end
		local stamp = LightGrid.stamp + 1
		LightGrid.stamp = stamp
		local entries = LightGrid.entries
		local out, n = {}, 0
		local function take(st)
			if st.lgStamp ~= stamp then
				st.lgStamp = stamp
				local e = entries[st]
				if e and e[2] >= minX and e[1] <= maxX and e[4] >= minY and e[3] <= maxY and e[6] >= minZ
					and e[5] <= maxZ then
					n += 1
					out[n] = st
				end
			end
		end
		for st in pairs(LightGrid.big) do
			take(st)
		end
		local ix0, ix1 = floor(minX / CELL), floor(maxX / CELL)
		local iy0, iy1 = floor(minY / CELL), floor(maxY / CELL)
		if (ix1 - ix0 + 1) * (iy1 - iy0 + 1) > 4096 then
			for st in pairs(entries) do
				take(st)
			end
		else
			local cells = LightGrid.cells
			for ix = ix0, ix1 do
				for iy = iy0, iy1 do
					local cell = cells[(ix + 32768) * 65536 + (iy + 32768)]
					if cell then
						for st in pairs(cell) do
							take(st)
						end
					end
				end
			end
		end
		return out
	end
end

local Out = {pts = {}, sizes = {}, tints = {}, np = 0, nPoly = 0, cores = {}, nCores = 0}

do
	function resetOut()
		Out.np = 0
		Out.nPoly = 0
		Out.nCores = 0
	end

	-- The dark middle of a round ball, drawn as one ball-shaped part (see emitBackFaces): centre c,
	-- radius r, `a` the way to the dark side, k = 1 - cos(how far from `a` it reaches).
	function emitCore(c, a, r, k)
		local n = Out.nCores + 1
		Out.nCores = n
		local t = Out.cores[n]
		if not t then
			t = {}
			Out.cores[n] = t
		end
		t.c, t.a, t.r, t.k = c, a, r, k
	end

	-- A polygon in a face's 2D coordinates, lifted slightly off the face (facets of round parts
	-- already float off the curve: lift 0). tint "dim": the lighter ring around a lamp's light.
	local function emitRaw(wf, xs, ys, n, tint)
		local o = wf.o + wf.n * wf.lift
		local u, v = wf.u, wf.v
		local pts = Out.pts
		local np = Out.np
		for i = 1, n do
			np += 1
			pts[np] = o + u * xs[i] + v * ys[i]
		end
		Out.np = np
		local k = Out.nPoly + 1
		Out.nPoly = k
		Out.sizes[k] = n
		Out.tints[k] = tint or false
	end

	emitPlain = emitRaw

	function emitFace(wf, xs, ys, n, tint)
		if Lamps.active and (not tint or tint == "round") then
			local mark, markPts = Out.nPoly, Out.np
			local ok, done = pcall(Lamps.carve, wf, xs, ys, n, emitRaw, tint)
			if ok and done then
				return -- lamps light some of it up (see Lamps)
			end
			Out.nPoly, Out.np = mark, markPts -- (if it failed halfway, drop what it drew)
		end
		emitRaw(wf, xs, ys, n, tint)
	end

	-- A world-space polygon, wound so its front faces `normal`.
	local TWX, TWY, TWF = {}, {}, {o = ZERO, n = YAXIS, u = XAXIS, v = ZAXIS, lift = 0}
	function emitWorld(poly, n, normal, tint)
		if Lamps.active and not tint and n >= 3 then
			-- (a terrain piece: lamps light it up like any face)
			local o = poly[1]
			local u = (poly[2] - o)
			u -= normal * u:Dot(normal)
			if u.Magnitude > 1e-6 then
				u = u.Unit
				local v = normal:Cross(u)
				for i = 1, n do
					local d = poly[i] - o
					TWX[i], TWY[i] = d:Dot(u), d:Dot(v)
				end
				if polyArea(TWX, TWY, n) < 0 then
					reversePoly(TWX, TWY, n)
				end
				TWF.o, TWF.n, TWF.u, TWF.v = o, normal, u, v
				if Lamps.carve(TWF, TWX, TWY, n, emitRaw, false) then
					return
				end
			end
		end
		local nx, ny, nz = 0, 0, 0
		for i = 1, n do
			local p, q = poly[i], poly[i % n + 1]
			nx += (p.Y - q.Y) * (p.Z + q.Z)
			ny += (p.Z - q.Z) * (p.X + q.X)
			nz += (p.X - q.X) * (p.Y + q.Y)
		end
		local flip = nx * normal.X + ny * normal.Y + nz * normal.Z < 0
		local pts = Out.pts
		local np = Out.np
		for i = 1, n do
			np += 1
			pts[np] = flip and poly[n + 1 - i] or poly[i]
		end
		Out.np = np
		local k = Out.nPoly + 1
		Out.nPoly = k
		Out.sizes[k] = n
		Out.tints[k] = tint or false
	end
end

----------------------------------------------------------------------------------------------------
-- Projection: push a caster along the light onto one face, then cut it to fit that face
----------------------------------------------------------------------------------------------------
do
	local PX, PY = {}, {}    -- projected outline
	local SX, SY = {}, {}    -- loose points when the caster cuts through the face plane
	local SH = {}            -- hull indices
	local DD = {}            -- signed distance of each caster point to the face plane
	local LX, LY = {}, {}    -- output of the shadow-length clip
	local RING = {}          -- where a face plane slices an ellipsoid
	local TV, TDV = {}, {}   -- triangle being clipped
	local TRI_P, TRI_D = {}, {}

	function lightOverlap(g, wf)
		return g.maxX >= wf.minX and g.minX <= wf.maxX and g.maxY >= wf.minY and g.minY <= wf.maxY
			and wf.maxZ > g.minZ and wf.minZ < g.maxZ + CONFIG.MaxShadowLength
	end

	local RX, RY = {}, {}    -- one row of pixels (ShadowShape "Pixelated")

	local function clipAndEmit(px, py, count, wf, g, tint)
		local lf = wf.lf
		-- cut to the face, grown past its edges so shadows on neighbouring faces meet
		local grown = grownFace(lf, wf.lift)
		local n, xs, ys = clipByLines(px, py, count, grown.lines, grown.nLines)
		if n < 3 then
			return
		end
		local zLimit = g.maxZ + CONFIG.MaxShadowLength
		if wf.maxZ > zLimit then
			n = clipLine(xs, ys, n, -wf.lu, -wf.lv, zLimit - wf.zo, LX, LY)
			if n < 3 then
				return
			end
			xs, ys = LX, LY
		end
		if polyArea(xs, ys, n) < MIN_AREA then
			return
		end
		emitFace(wf, xs, ys, n, tint)
	end

	-- ShadowShape "Pixelated": the shadow is redrawn as square pixels of PixelSize studs on a grid
	-- fixed to the world (on a sloped face, the grid of the world plane it faces most), one strip
	-- of pixels per row. A pixel is in when its middle is in the shadow, so shadows that touch
	-- share their pixels without gaps or overlaps.
	local function pixelate(count, wf, g, tint)
		local nrm, o, u, v = wf.n, wf.o, wf.u, wf.v
		local ax, ay, az = abs(nrm.X), abs(nrm.Y), abs(nrm.Z)
		local P, Q
		if ay >= ax and ay >= az then
			P, Q = XAXIS, ZAXIS
		elseif ax >= az then
			P, Q = ZAXIS, YAXIS
		else
			P, Q = XAXIS, YAXIS
		end
		-- face (x, y) -> grid (p, q) = (op + x*a + y*b, oq + x*c + y*d), and back
		local op, oq = o:Dot(P), o:Dot(Q)
		local a, b, c, d = u:Dot(P), v:Dot(P), u:Dot(Q), v:Dot(Q)
		local det = a * d - b * c
		if abs(det) < 1e-6 then
			return clipAndEmit(PX, PY, count, wf, g, tint)
		end
		local size = max(CONFIG.PixelSize, 0.05)
		if count < 3 then
			return
		end
		local qMin, qMax = huge, -huge
		for i = 1, count do
			local q = oq + PX[i] * c + PY[i] * d
			SX[i], SY[i] = op + PX[i] * a + PY[i] * b, q
			qMin, qMax = min(qMin, q), max(qMax, q)
		end
		local first, last = floor(qMin / size), floor(qMax / size)
		if last - first > 400 then
			return clipAndEmit(PX, PY, count, wf, g, tint) -- (far too many rows: drawn smooth)
		end
		local flip = det < 0
		for row = first, last do
			local qc = (row + 0.5) * size
			local lo, hi = huge, -huge
			for i = 1, count do
				local j = i % count + 1
				local q1, q2 = SY[i], SY[j]
				if (q1 <= qc) ~= (q2 <= qc) then
					local p = SX[i] + (SX[j] - SX[i]) * (qc - q1) / (q2 - q1)
					lo, hi = min(lo, p), max(hi, p)
				end
			end
			local c0, c1 = 0, -1
			if lo <= hi then -- (a row through the shape: the pixels whose middles are in it)
				c0, c1 = ceil(lo / size - 0.5), floor(hi / size - 0.5)
			end
			if c0 <= c1 then
				local p0, p1 = c0 * size - op, (c1 + 1) * size - op
				local q0, q1 = row * size - oq, (row + 1) * size - oq
				-- corners in face coordinates, counter-clockwise on the face
				for k = 1, 4 do
					local pp = (k == 1 or k == 4) and p0 or p1
					local qq = k <= 2 and q0 or q1
					local idx = flip and (5 - k) or k
					RX[idx] = (d * pp - b * qq) / det
					RY[idx] = (a * qq - c * pp) / det
				end
				clipAndEmit(RX, RY, 4, wf, g, tint)
			end
		end
	end

	local function finishPolygon(count, wf, g, tint)
		if CONFIG.ShadowShape == "Pixelated" then
			return pixelate(count, wf, g, tint)
		end
		clipAndEmit(PX, PY, count, wf, g, tint)
	end

	-- Points where the plane through `o` with normal `nrm` cuts an ellipsoid.
	local function planeRing(we, o, nrm, segs, out)
		local e1, e2, e3 = we.e1, we.e2, we.e3
		local m = V3(nrm:Dot(e1), nrm:Dot(e2), nrm:Dot(e3))
		local mm = m.Magnitude
		if mm < 1e-9 then
			return 0
		end
		local delta = nrm:Dot(o - we.c) / mm
		if delta <= -1 or delta >= 1 then
			return 0
		end
		local mh = m / mm
		local rho = sqrt(1 - delta * delta)
		local p = (abs(mh.X) < 0.9 and XAXIS or YAXIS):Cross(mh).Unit
		local q = mh:Cross(p)
		local c0 = mh * delta
		for k = 1, segs do
			local t = 2 * pi * k / segs
			local w = c0 + (p * cos(t) + q * sin(t)) * rho
			out[k] = we.c + e1 * w.X + e2 * w.Y + e3 * w.Z
		end
		return segs
	end

	local function projectCaster(g, wf, tint)
		local o, nrm, u, v = wf.o, wf.n, wf.u, wf.v
		local ox, oy, oz = o.X, o.Y, o.Z
		local nx, ny, nz = nrm.X, nrm.Y, nrm.Z
		local ux, uy, uz = u.X, u.Y, u.Z
		local vx, vy, vz = v.X, v.Y, v.Z
		local ku, kv = wf.ku, wf.kv
		local pts, n = g.pts, g.n
		local minD, maxD = huge, -huge
		for i = 1, n do
			local p = pts[i]
			local d = (p.X - ox) * nx + (p.Y - oy) * ny + (p.Z - oz) * nz
			DD[i] = d
			if d < minD then
				minD = d
			end
			if d > maxD then
				maxD = d
			end
		end
		local kind = g.kind
		if kind == "round" then
			-- the ring is only the middle of a round body: use each ellipsoid's true extent
			for i = 1, g.ellCount do
				local we = g.ells[i]
				local c = we.c
				local dc = (c.X - ox) * nx + (c.Y - oy) * ny + (c.Z - oz) * nz
				local ext = sqrt(nrm:Dot(we.e1) ^ 2 + nrm:Dot(we.e2) ^ 2 + nrm:Dot(we.e3) ^ 2)
				if dc - ext < minD then
					minD = dc - ext
				end
				if dc + ext > maxD then
					maxD = dc + ext
				end
			end
		end
		if maxD <= CONTACT then
			return
		end
		local count
		if minD >= -CONTACT then
			-- the whole caster is in front of the face: project its outline (stays convex)
			local hull, hc = g.hull, g.hullCount
			if hc < 3 then
				return
			end
			for k = 1, hc do
				local i = hull[k]
				local p = pts[i]
				local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
				local d = DD[i]
				PX[k] = rx * ux + ry * uy + rz * uz + d * ku
				PY[k] = rx * vx + ry * vy + rz * vz + d * kv
			end
			count = hc
			if polyArea(PX, PY, count) < 0 then
				reversePoly(PX, PY, count)
			end
		else
			-- the caster cuts through the face plane: only the part in front of it casts
			local m = 0
			for i = 1, n do
				local d = DD[i]
				if d >= -CONTACT then
					local p = pts[i]
					local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
					if d < 0 then
						d = 0
					end
					m += 1
					SX[m] = rx * ux + ry * uy + rz * uz + d * ku
					SY[m] = rx * vx + ry * vy + rz * vz + d * kv
				end
			end
			if kind == "mesh" and not g.tris then
				-- an outline point cloud (convex): where it crosses the surface is the hull of the
				-- crossings of every line between a point in front and a point behind (so a foot
				-- that sinks a little into the floor still casts right up to it)
				local behind, nb = SH, 0
				for i = 1, n do
					if DD[i] < -CONTACT then
						nb += 1
						behind[nb] = i
					end
				end
				local stepB = max(1, ceil(nb * (m + 1) / 600)) -- keeps it to a few hundred pairs
				for i = 1, n do
					local di = DD[i]
					if di > CONTACT then
						local front = pts[i]
						for k = 1, nb, stepB do
							local j = behind[k]
							local p = front:Lerp(pts[j], di / (di - DD[j]))
							local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
							m += 1
							SX[m] = rx * ux + ry * uy + rz * uz
							SY[m] = rx * vx + ry * vy + rz * vz
						end
					end
				end
			elseif kind == "poly" then
				local edges = g.edges
				for e = 1, #edges, 2 do
					local i, j = edges[e], edges[e + 1]
					local di, dj = DD[i], DD[j]
					if (di > CONTACT and dj < -CONTACT) or (dj > CONTACT and di < -CONTACT) then
						local p = pts[i]:Lerp(pts[j], di / (di - dj))
						local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
						m += 1
						SX[m] = rx * ux + ry * uy + rz * uz
						SY[m] = rx * vx + ry * vy + rz * vz
					end
				end
			elseif kind == "round" then
				for e = 1, g.ellCount do
					local we = g.ells[e]
					local first, last = we.first, we.last
					for i = first, last do
						local j = i == last and first or i + 1
						local di, dj = DD[i], DD[j]
						if (di > CONTACT and dj < -CONTACT) or (dj > CONTACT and di < -CONTACT) then
							local p = pts[i]:Lerp(pts[j], di / (di - dj))
							local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
							m += 1
							SX[m] = rx * ux + ry * uy + rz * uz
							SY[m] = rx * vx + ry * vy + rz * vz
						end
					end
					local rc = planeRing(we, o, nrm, g.segs, RING)
					for k = 1, rc do
						local p = RING[k]
						local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
						m += 1
						SX[m] = rx * ux + ry * uy + rz * uz
						SY[m] = rx * vx + ry * vy + rz * vz
					end
				end
			end
			if m < 3 then
				return
			end
			local hc = convexHull(SX, SY, m, SH)
			if hc < 3 then
				return
			end
			for k = 1, hc do
				local i = SH[k]
				PX[k] = SX[i]
				PY[k] = SY[i]
			end
			count = hc
		end
		finishPolygon(count, wf, g, tint)
	end

	-- Exact mesh shadows: every lit triangle is projected on its own. Overlaps don't matter because
	-- the Highlight merges everything.
	local function projectTriangles(g, wf, tint)
		local o, nrm, u, v = wf.o, wf.n, wf.u, wf.v
		local ox, oy, oz = o.X, o.Y, o.Z
		local nx, ny, nz = nrm.X, nrm.Y, nrm.Z
		local ux, uy, uz = u.X, u.Y, u.Z
		local vx, vy, vz = v.X, v.Y, v.Z
		local ku, kv = wf.ku, wf.kv
		local dir = Light.dir
		local tv = g.tris
		for t = 1, #tv - 2, 3 do
			local A, B, C = tv[t], tv[t + 1], tv[t + 2]
			if (B - A):Cross(C - A):Dot(dir) > 1e-9 then
				local da = (A.X - ox) * nx + (A.Y - oy) * ny + (A.Z - oz) * nz
				local db = (B.X - ox) * nx + (B.Y - oy) * ny + (B.Z - oz) * nz
				local dc = (C.X - ox) * nx + (C.Y - oy) * ny + (C.Z - oz) * nz
				if da > CONTACT or db > CONTACT or dc > CONTACT then
					local count = 0
					if da >= -CONTACT and db >= -CONTACT and dc >= -CONTACT then
						TRI_P[1], TRI_P[2], TRI_P[3] = A, B, C
						TRI_D[1], TRI_D[2], TRI_D[3] = max(da, 0), max(db, 0), max(dc, 0)
						count = 3
					else
						TV[1], TV[2], TV[3] = A, B, C
						TDV[1], TDV[2], TDV[3] = da, db, dc
						local pv, pd = C, dc
						for i = 1, 3 do
							local cv, cd = TV[i], TDV[i]
							if cd >= 0 then
								if pd < 0 then
									count += 1
									TRI_P[count] = pv:Lerp(cv, pd / (pd - cd))
									TRI_D[count] = 0
								end
								count += 1
								TRI_P[count] = cv
								TRI_D[count] = cd
							elseif pd >= 0 then
								count += 1
								TRI_P[count] = pv:Lerp(cv, pd / (pd - cd))
								TRI_D[count] = 0
							end
							pv, pd = cv, cd
						end
					end
					if count >= 3 then
						for k = 1, count do
							local p = TRI_P[k]
							local d = TRI_D[k]
							local rx, ry, rz = p.X - ox, p.Y - oy, p.Z - oz
							PX[k] = rx * ux + ry * uy + rz * uz + d * ku
							PY[k] = rx * vx + ry * vy + rz * vz + d * kv
						end
						local area = polyArea(PX, PY, count)
						if area < 0 then
							reversePoly(PX, PY, count)
							area = -area
						end
						if area > 1e-6 then
							finishPolygon(count, wf, g, tint)
						end
					end
				end
			end
		end
	end

	function castOnFace(g, wf)
		if g.tris then
			projectTriangles(g, wf, g.tint)
		else
			projectCaster(g, wf, g.tint)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Terrain: shadows are draped over the terrain surface using a small grid of raycasts
----------------------------------------------------------------------------------------------------
do
	local terrainParams = RaycastParams.new()
	terrainParams.FilterType = Enum.RaycastFilterType.Include
	terrainParams.IgnoreWater = true
	terrainParams.FilterDescendantsInstances = {Workspace.Terrain}

	local TERRAIN_STEP = {1.25, 2.5, 5}
	local gDepth, gX, gY = {}, {}, {}
	local HX, HY = {}, {}
	local TL = {}
	local DRAPE = {}

	local function drapeTriangle(ka, kb, kc, hc, tint)
		local da, db, dc = gDepth[ka], gDepth[kb], gDepth[kc]
		if not (da and db and dc) then
			return
		end
		local L, a, b = Light.L, Light.a, Light.b
		local xa, ya, xb, yb, xc, yc = gX[ka], gY[ka], gX[kb], gY[kb], gX[kc], gY[kc]
		local Pa = a * xa + b * ya + L * da
		local Pb = a * xb + b * yb + L * db
		local Pc = a * xc + b * yc + L * dc
		local nrm = (Pb - Pa):Cross(Pc - Pa)
		local nm = nrm.Magnitude
		if nm < 1e-9 then
			return
		end
		nrm /= nm
		local facing = -nrm:Dot(L)
		if facing < 0 then
			nrm = -nrm
			facing = -facing
		end
		if facing < 0.12 then
			return -- a cliff or step between samples, not a surface
		end
		setLine(TL, 0, xa, ya, xb, yb)
		setLine(TL, 1, xb, yb, xc, yc)
		setLine(TL, 2, xc, yc, xa, ya)
		local n, xs, ys = clipByLines(HX, HY, hc, TL, 3)
		if n < 3 then
			return
		end
		local det = (yb - yc) * (xa - xc) + (xc - xb) * (ya - yc)
		if abs(det) < 1e-12 then
			return
		end
		local off = nrm * 0.12 -- (studs above the terrain)
		for k = 1, n do
			local x, y = xs[k], ys[k]
			local wa = ((yb - yc) * (x - xc) + (xc - xb) * (y - yc)) / det
			local wb = ((yc - ya) * (x - xc) + (xa - xc) * (y - yc)) / det
			local wc = 1 - wa - wb
			DRAPE[k] = a * x + b * y + L * (wa * da + wb * db + wc * dc) + off
		end
		emitWorld(DRAPE, n, nrm, tint)
	end

	-- geoms: caster geometries sharing one ray grid (one part, or a whole character).
	function drapeOnTerrain(geoms, ng, minX, maxX, minY, maxY, minZ, maxZ, lod)
		local w, h = maxX - minX, maxY - minY
		if w <= 0 or h <= 0 then
			return
		end
		local step = max(TERRAIN_STEP[lod] or 5, w / 14, h / 14)
		local nx = max(1, ceil(w / step - 1e-6))
		local ny = max(1, ceil(h / step - 1e-6))
		local sx, sy = w / nx, h / ny
		local L, a, b = Light.L, Light.a, Light.b
		local z0 = minZ - 0.5
		local ray = L * ((maxZ - minZ) + CONFIG.MaxShadowLength + 1)
		local cols = nx + 1
		local any = false
		for j = 0, ny do
			local y = minY + j * sy
			for i = 0, nx do
				local x = minX + i * sx
				local k = j * cols + i + 1
				gX[k], gY[k] = x, y
				local hit = Workspace:Raycast(a * x + b * y + L * z0, ray, terrainParams)
				if hit then
					gDepth[k] = hit.Position:Dot(L)
					any = true
				else
					gDepth[k] = false
				end
			end
		end
		if not any then
			return
		end
		for gi = 1, ng do
			local g = geoms[gi]
			local hc = g.hullCount
			if hc >= 3 then
				local hull, glx, gly = g.hull, g.lx, g.ly
				for k = 1, hc do
					local idx = hull[k]
					HX[k], HY[k] = glx[idx], gly[idx]
				end
				for j = 0, ny - 1 do
					for i = 0, nx - 1 do
						local k00 = j * cols + i + 1
						local k10, k01, k11 = k00 + 1, k00 + cols, k00 + cols + 1
						if gX[k10] >= g.minX and gX[k00] <= g.maxX and gY[k01] >= g.minY and gY[k00] <= g.maxY then
							drapeTriangle(k00, k10, k11, hc, g.tint)
							drapeTriangle(k00, k11, k01, hc, g.tint)
						end
					end
				end
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Rendering: Highlight-merged layers, EditableMesh pages, wedge-part fallback
----------------------------------------------------------------------------------------------------
local Render = {meshOk = false, batch = false, layers = {}, lastSweep = 0, cores = {}, camPos = Vector3.zero}
local BodyShade = {}
local Silhouette = {holder = nil}
do
	local PAGE_CELL = 256      -- pages cover a 256-stud grid cell...
	local PAGE_HALF = 256      -- ...plus up to 128 studs of overhang, inside fixed +-256 bounds
	local PAGE_TRIS = 18000    -- EditableMesh limits are 20,000 triangles / 60,000 vertices
	local PAGE_VERTS = 50000
	local BATCH_TRIS = 3000
	local PAGE_OPTIONS = {CollisionFidelity = Enum.CollisionFidelity.Box, RenderFidelity = Enum.RenderFidelity.Precise}
	local pageSets = {}
	local dirtyPages = {}
	local allPages = {}

	local SMOOTH = Enum.SurfaceType.Smooth

	-- Moving many parts with one Workspace:BulkMoveTo is much quicker than setting each one's
	-- CFrame (it's how the pieces of a big shadow, and the avatar copies, are put in place).
	local Bulk = {parts = {}, cfs = {}, n = 0, ok = true, templates = {}}
	function Bulk.move(p, cf)
		local n = Bulk.n + 1
		Bulk.n = n
		Bulk.parts[n] = p
		Bulk.cfs[n] = cf
	end
	function Bulk.flush()
		local n = Bulk.n
		if n == 0 then
			return
		end
		local parts, cfs = Bulk.parts, Bulk.cfs
		Bulk.n = 0
		local done = Bulk.ok and pcall(Workspace.BulkMoveTo, Workspace, parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
		if not done then
			Bulk.ok = false -- (not available here: one at a time)
			for i = 1, n do
				parts[i].CFrame = cfs[i]
			end
		end
		table.clear(parts)
		table.clear(cfs)
	end
	Render.bulkMove, Render.bulkFlush = Bulk.move, Bulk.flush

	-- What every shadow piece looks like (copied as a whole when a piece is cloned from a template).
	function Bulk.style(p, layer)
		p.Anchored = true
		p.CanCollide = false
		p.CanTouch = false
		p.CanQuery = false
		p.CastShadow = false
		p.Massless = true
		p.Locked = true
		p.Material = layer.material
		p.Color = layer.color
		p.Transparency = layer.transparency
		-- retro stud scripts put stud textures on every part whose surfaces aren't smooth: a
		-- shadow has smooth surfaces
		p.TopSurface, p.BottomSurface = SMOOTH, SMOOTH
		p.FrontSurface, p.BackSurface = SMOOTH, SMOOTH
		p.LeftSurface, p.RightSurface = SMOOTH, SMOOTH
	end

	-- What each piece needs of its own (a clone doesn't bring it along).
	function Bulk.guard(p, layer)
		local material = layer.material
		-- a script that sets every part's material (all SmoothPlastic, say) can't change a shadow's:
		-- it's set straight back. (At most 20 times a second, so it never fights such a script
		-- forever.)
		local fixes, since = 0, 0
		p:GetPropertyChangedSignal("Material"):Connect(function()
			if p.Material ~= material then
				local now = clock()
				if now - since > 1 then
					since, fixes = now, 0
				end
				fixes += 1
				if fixes <= 20 then
					p.Material = material
				end
			end
		end)
		-- (and it goes on a stud script's list of parts it has done)
		local done = rawget(_G, "RetroTrackedParts")
		if type(done) == "table" then
			done[p] = true
		end
	end

	local function styleShadowPart(p, layer)
		Bulk.style(p, layer)
		Bulk.guard(p, layer)
	end


	-- Shadows stay plain shadows: a texture or decal another script puts on one of them (studs
	-- from a retro stud script, say) is taken off again.
	local function keepPlain(model)
		connect(model.DescendantAdded, function(d)
			if d:IsA("Decal") then -- (a Texture is a Decal too)
				task.defer(function()
					if d.Parent then
						pcall(d.Destroy, d)
					end
				end)
			end
		end)
	end
	Render.keepPlain = keepPlain

	local function makeLayer(name, containerName, highlight, transparency, material, color)
		local model = Instance.new("Model")
		model.Name = containerName
		keepPlain(model)
		if highlight then
			-- A Humanoid makes the Highlight draw on these 99.9% transparent parts.
			local hum = Instance.new("Humanoid")
			hum.Name = "HighlightHost"
			pcall(function()
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				hum.NameDisplayDistance = 0
				hum.HealthDisplayDistance = 0
				hum.RequiresNeck = false
				hum.BreakJointsOnDeath = false
				hum.EvaluateStateMachine = false
			end)
			hum.Parent = model
			local hl = Instance.new("Highlight")
			hl.Name = "StencilFill"
			hl.FillColor = CONFIG.ShadowColor
			hl.FillTransparency = CONFIG.ShadowTransparency
			hl.OutlineTransparency = 1
			hl.DepthMode = Enum.HighlightDepthMode.Occluded
			hl.Adornee = model
			hl.Parent = model
		end
		local layer = {name = name, model = model, transparency = transparency, material = material, color = color,
			pool = {}, blockPool = {}, orbPool = {}}
		Render.layers[name] = layer
		return layer
	end

	-- Two specks at opposite corners pin the mesh bounds, so the MeshPart never rescales the mesh.
	local function addAnchors(em)
		local h, e = PAGE_HALF, 0.002
		local a1 = em:AddVertex(V3(-h, -h, -h))
		local a2 = em:AddVertex(V3(-h + e, -h, -h))
		local a3 = em:AddVertex(V3(-h, -h + e, -h))
		em:AddTriangle(a1, a2, a3)
		local b1 = em:AddVertex(V3(h, h, h))
		local b2 = em:AddVertex(V3(h - e, h, h))
		local b3 = em:AddVertex(V3(h, h - e, h))
		em:AddTriangle(b1, b2, b3)
	end

	local function createPage(layer, setKey, key, center)
		local okMesh, em = pcall(function()
			return AssetService:CreateEditableMesh()
		end)
		if not okMesh or not em then
			return nil -- memory budget used up
		end
		local ok, part = pcall(function()
			addAnchors(em)
			return AssetService:CreateMeshPartAsync(Content.fromObject(em), PAGE_OPTIONS)
		end)
		if not ok or not part then
			pcall(em.Destroy, em)
			warnOnce("page", "Couldn't create a shadow mesh (" .. tostring(part) .. "), using parts instead.")
			return nil
		end
		part.Name = "ShadowPage"
		styleShadowPart(part, layer)
		pcall(function()
			part.DoubleSided = true
		end)
		part.Size = V3(PAGE_HALF * 2, PAGE_HALF * 2, PAGE_HALF * 2)
		part.CFrame = CFrame.new(center)
		part.Parent = layer.model
		local page = {mesh = em, part = part, center = center, tris = 2, verts = 6, garbage = 0,
			setKey = setKey, key = key, alive = true, emptySince = nil}
		local set = pageSets[setKey]
		if not set then
			set = {}
			pageSets[setKey] = set
		end
		local list = set[key]
		if not list then
			list = {}
			set[key] = list
		end
		list[#list + 1] = page
		allPages[page] = true
		stats.pages += 1
		return page
	end

	local function destroyPage(pg)
		pg.alive = false
		allPages[pg] = nil
		dirtyPages[pg] = nil
		local set = pageSets[pg.setKey]
		local list = set and set[pg.key]
		if list then
			for i = #list, 1, -1 do
				if list[i] == pg then
					table.remove(list, i)
				end
			end
			if #list == 0 then
				set[pg.key] = nil
			end
		end
		pcall(pg.part.Destroy, pg.part)
		pcall(pg.mesh.Destroy, pg.mesh)
		stats.pages -= 1
	end

	local function flushPage(pg)
		if pg.garbage > 0 and pg.alive then
			pcall(pg.mesh.RemoveUnused, pg.mesh)
			pg.garbage = 0
		end
	end

	local function pageFor(layer, pool, ix, iy, iz, center, tris, verts)
		local setKey = layer.name .. pool
		local key = cellKey(ix, iy, iz)
		local set = pageSets[setKey]
		local list = set and set[key]
		if list then
			for i = 1, #list do
				local pg = list[i]
				if pg.alive and pg.tris + tris <= PAGE_TRIS then
					if pg.verts + pg.garbage + verts > PAGE_VERTS then
						flushPage(pg)
					end
					if pg.verts + verts <= PAGE_VERTS then
						return pg
					end
				end
			end
		end
		return createPage(layer, setKey, key, center)
	end

	local function pageAdd(pg, pts, sizes, nPoly, np)
		local mesh, center = pg.mesh, pg.center
		local positions = tcreate(np)
		for i = 1, np do
			positions[i] = pts[i] - center
		end
		local faces = {}
		local base = 0
		for p = 1, nPoly do
			local k = sizes[p]
			for j = 2, k - 1 do
				faces[#faces + 1] = {base + 1, base + j, base + j + 1}
			end
			base += k
		end
		local fids
		if Render.batch then
			local vids = mesh:BatchAdd(Enum.MeshAttribute.Vertex, positions)
			for i = 1, #faces do
				local f = faces[i]
				f[1], f[2], f[3] = vids[f[1]], vids[f[2]], vids[f[3]]
			end
			fids = mesh:BatchAdd(Enum.MeshAttribute.Face, faces)
		else
			local vids = tcreate(np)
			for i = 1, np do
				vids[i] = mesh:AddVertex(positions[i])
			end
			fids = tcreate(#faces)
			for i = 1, #faces do
				local f = faces[i]
				fids[i] = mesh:AddTriangle(vids[f[1]], vids[f[2]], vids[f[3]])
			end
		end
		pg.tris += #fids
		pg.verts += np
		pg.emptySince = nil
		return fids
	end

	local function releaseMesh(rec)
		local handles = rec.mesh
		for i = #handles, 1, -1 do
			local h = handles[i]
			handles[i] = nil
			local pg = h.page
			if pg.alive then
				local mesh = pg.mesh
				local ok = Render.batch and pcall(mesh.BatchRemove, mesh, h.fids)
				if not ok then
					for _, fid in ipairs(h.fids) do
						pcall(mesh.RemoveFace, mesh, fid)
					end
				end
				pg.tris -= #h.fids
				pg.verts -= h.verts
				pg.garbage += h.verts
				dirtyPages[pg] = true
			end
		end
	end

	-- kind "w": a WedgePart (half of a triangle), kind "b": a thin block (a whole rectangle),
	-- kind "o": a ball (the dark middle of a round ball)
	local function poolOf(layer, kind)
		return kind == "b" and layer.blockPool or (kind == "o" and layer.orbPool or layer.pool)
	end

	-- New pieces are clones of one styled piece per layer and kind: one call instead of a dozen
	-- property sets each (a big map needs thousands of them while it loads).
	local function newPiece(layer, kind)
		local key = layer.name .. kind
		local templates = Bulk.templates
		local t = templates[key]
		if t == nil then
			t = Instance.new(kind == "w" and "WedgePart" or "Part")
			t.Name = kind == "b" and "ShadowQuad" or (kind == "o" and "ShadowCore" or "ShadowTri")
			if kind == "o" then
				t.Shape = Enum.PartType.Ball
			end
			Bulk.style(t, layer)
			t.Archivable = true
			templates[key] = t
		end
		local ok, w = pcall(t.Clone, t)
		if not ok or not w then
			w = Instance.new(t.ClassName)
			w.Name = t.Name
			if kind == "o" then
				w.Shape = Enum.PartType.Ball
			end
			Bulk.style(w, layer)
		end
		Bulk.guard(w, layer)
		return w
	end

	local function acquirePart(layer, kind)
		local pool = poolOf(layer, kind)
		local w = pool[#pool]
		if w then
			pool[#pool] = nil
		else
			w = newPiece(layer, kind)
			stats.wedges += 1
		end
		w.Parent = layer.model
		return w
	end

	local function releasePart(layer, kind, w)
		local pool = poolOf(layer, kind)
		if kind == "o" then
			Render.cores[w] = nil
		end
		if #pool < 4000 then
			w.Parent = nil
			pool[#pool + 1] = w
		else
			w:Destroy()
			stats.wedges -= 1
		end
	end

	-- Any triangle = two right-angled wedges.
	local function placeTriangle(w1, w2, a, b, c)
		local ab, ac, bc = b - a, c - a, c - b
		local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
		if abd > acd and abd > bcd then
			c, a = a, c
		elseif acd > bcd and acd > abd then
			a, b = b, a
		end
		ab, ac, bc = b - a, c - a, c - b
		local r = ac:Cross(ab)
		local rm, bm = r.Magnitude, bc.Magnitude
		if rm < 1e-6 or bm < 1e-6 then
			return false
		end
		local right = r / rm
		local back = bc / bm
		local up = back:Cross(right)
		local height = abs(ab:Dot(up))
		w1.Size = V3(WEDGE_THICKNESS, height, abs(ab:Dot(back)))
		Bulk.move(w1, CFrame.fromMatrix((a + b) * 0.5, right, up, back))
		w2.Size = V3(WEDGE_THICKNESS, height, abs(ac:Dot(back)))
		Bulk.move(w2, CFrame.fromMatrix((a + c) * 0.5, -right, up, -back))
		return true
	end

	-- One wedge for a right-angled triangle: right angle at P, Q and R the other two corners.
	local function placeRight(w, P, Q, R)
		local back, up = P - Q, R - P
		local d, h = back.Magnitude, up.Magnitude
		if d < 1e-6 or h < 1e-6 then
			return false
		end
		back /= d
		up /= h
		w.Size = V3(WEDGE_THICKNESS, h, d)
		Bulk.move(w, CFrame.fromMatrix((Q + R) * 0.5, up:Cross(back), up, back))
		return true
	end

	-- A 4-point polygon with two parallel sides (p1p2 and p4p3): a rectangle with a right-angled
	-- triangle at either end, or nil. Returns the rectangle (CFrame, X size, Z size) and the two
	-- triangles as {P, Q, R} lists (right angle at P; either may be false).
	local TRAP_L, TRAP_R = {}, {}
	local function trapezoidOf(p1, p2, p3, p4)
		local e = p2 - p1
		local a2 = e.Magnitude
		if a2 < 1e-4 then
			return nil
		end
		e /= a2
		local top = p3 - p4
		local tl = top.Magnitude
		if tl < 1e-4 or e:Cross(top).Magnitude > 1e-4 * tl or e:Dot(top) < 0 then
			return nil
		end
		local s4 = p4 - p1
		local a4 = s4:Dot(e)
		local hv = s4 - e * a4
		local H = hv.Magnitude
		if H < 1e-4 then
			return nil
		end
		hv /= H
		local a3 = (p3 - p1):Dot(e)
		local lo, hi = max(0, a4), min(a2, a3)
		if hi - lo < 1e-4 then
			return nil
		end
		local left, right = false, false
		if a4 > 1e-5 then
			TRAP_L[1], TRAP_L[2], TRAP_L[3] = p1 + e * a4, p1, p4
			left = TRAP_L
		elseif a4 < -1e-5 then
			TRAP_L[1], TRAP_L[2], TRAP_L[3] = p4 - e * a4, p4, p1
			left = TRAP_L
		end
		if a3 < a2 - 1e-5 then
			TRAP_R[1], TRAP_R[2], TRAP_R[3] = p1 + e * a3, p2, p3
			right = TRAP_R
		elseif a3 > a2 + 1e-5 then
			TRAP_R[1], TRAP_R[2], TRAP_R[3] = p3 - e * (a3 - a2), p3, p2
			right = TRAP_R
		end
		local center = p1 + e * ((lo + hi) * 0.5) + hv * (H * 0.5)
		return CFrame.fromMatrix(center, e, e:Cross(hv)), hi - lo, H, left, right
	end

	-- A 4-point polygon that is a rectangle: its CFrame (X along the first edge, Y = normal) and size.
	local function rectangleOf(p1, p2, p3, p4)
		local e1, e2 = p2 - p1, p4 - p1
		local l1, l2 = e1.Magnitude, e2.Magnitude
		if l1 < 1e-4 or l2 < 1e-4 or abs(e1:Dot(e2)) > 1e-4 * l1 * l2 then
			return nil
		end
		if (p1 + e1 + e2 - p3).Magnitude > 1e-4 * (l1 + l2) then
			return nil
		end
		return CFrame.fromMatrix((p1 + p3) * 0.5, e1 / l1, e1:Cross(e2) / (l1 * l2)), l1, l2
	end

	local function partList(rec, layer, kind)
		local parts = rec.parts
		if not parts then
			parts = {}
			rec.parts = parts
		end
		local key = layer.name .. kind
		local list = parts[key]
		if not list then
			list = {layer = layer, kind = kind}
			parts[key] = list
		end
		return list
	end

	-- polys: {start, count, start, count, ...} into pts; colors: one Color3 per polygon or nil.
	-- Rectangles become one thin block, everything else two wedges per triangle.
	local function commitParts(rec, layer, pts, polys, colors)
		if #polys == 0 and not rec.parts then
			return
		end
		local wl, bl = partList(rec, layer, "w"), partList(rec, layer, "b")
		local nw, nb = 0, 0
		for i = 1, #polys - 1, 2 do
			local s, k = polys[i], polys[i + 1]
			local color = colors and colors[(i + 1) / 2]
			local placed = false
			if k == 4 then
				local p1, p2, p3, p4 = pts[s], pts[s + 1], pts[s + 2], pts[s + 3]
				local cf, sx, sz = rectangleOf(p1, p2, p3, p4)
				local left, right = false, false
				if not cf then
					-- a trapezoid (like the facets of a ball): one block and two wedges, not four
					cf, sx, sz, left, right = trapezoidOf(p1, p2, p3, p4)
					if not cf then
						cf, sx, sz, left, right = trapezoidOf(p2, p3, p4, p1)
					end
				end
				if cf then
					local b = bl[nb + 1]
					if not b then
						b = acquirePart(layer, "b")
						bl[nb + 1] = b
					end
					b.Size = V3(sx, WEDGE_THICKNESS, sz)
					Bulk.move(b, cf)
					if color then
						b.Color = color
					end
					nb += 1
					for _, tri in ipairs({left, right}) do
						if tri then
							local w = wl[nw + 1]
							if not w then
								w = acquirePart(layer, "w")
								wl[nw + 1] = w
							end
							if placeRight(w, tri[1], tri[2], tri[3]) then
								if color then
									w.Color = color
								end
								nw += 1
							end
						end
					end
					placed = true
				end
			end
			if not placed then
				for j = 1, k - 2 do
					local w1 = wl[nw + 1]
					if not w1 then
						w1 = acquirePart(layer, "w")
						wl[nw + 1] = w1
					end
					local w2 = wl[nw + 2]
					if not w2 then
						w2 = acquirePart(layer, "w")
						wl[nw + 2] = w2
					end
					if placeTriangle(w1, w2, pts[s], pts[s + j], pts[s + j + 1]) then
						if color then
							w1.Color = color
							w2.Color = color
						end
						nw += 2
					end
				end
			end
		end
		Bulk.flush()
		for i = #wl, nw + 1, -1 do
			releasePart(layer, "w", wl[i])
			wl[i] = nil
		end
		for i = #bl, nb + 1, -1 do
			releasePart(layer, "b", bl[i])
			bl[i] = nil
		end
	end

	-- Binning: each mesh page covers one grid cell; big polygons are cut along cell borders.
	local cellBatches = {}
	local cellOrder = {}
	local commitRec, commitPool = nil, nil
	local fallbackPts, fallbackPolys = {}, {}   -- polygons that couldn't go into a mesh page
	local CA, CB = {}, {}

	local function flushBatch(batch)
		if batch.n == 0 then
			return
		end
		local main = Render.layers.main
		local pg = Render.meshOk and pageFor(main, commitPool, batch.ix, batch.iy, batch.iz, batch.center, batch.tris, batch.np)
		local done = false
		if pg then
			local ok, fids = pcall(pageAdd, pg, batch.pts, batch.sizes, batch.n, batch.np)
			if ok then
				local handles = commitRec.mesh
				handles[#handles + 1] = {page = pg, fids = fids, verts = batch.np}
				done = true
			else
				-- something is badly wrong with EditableMesh here: switch to parts for good
				warnOnce("pageAdd", "EditableMesh write failed (" .. tostring(fids) .. "), switching to parts.")
				Render.meshOk = false
				meshMode = false
				stats.backend = "Parts"
				Render.setDetail()
				destroyPage(pg)
				rebuildRequested = true
			end
		end
		if not done then
			local s = 1
			for p = 1, batch.n do
				local k = batch.sizes[p]
				local base = #fallbackPts
				for j = 0, k - 1 do
					fallbackPts[base + j + 1] = batch.pts[s + j]
				end
				fallbackPolys[#fallbackPolys + 1] = base + 1
				fallbackPolys[#fallbackPolys + 1] = k
				s += k
			end
		end
		batch.n, batch.np, batch.tris = 0, 0, 0
	end

	local function addToCell(ix, iy, iz, center, pts, s, k)
		local key = cellKey(ix, iy, iz)
		local batch = cellBatches[key]
		if not batch then
			batch = {ix = ix, iy = iy, iz = iz, center = center, pts = {}, sizes = {}, n = 0, np = 0, tris = 0, listed = false}
			cellBatches[key] = batch
		end
		if not batch.listed then
			batch.listed = true
			cellOrder[#cellOrder + 1] = batch
		end
		if batch.tris + k - 2 > BATCH_TRIS then
			flushBatch(batch)
		end
		local bp = batch.pts
		local np = batch.np
		for i = 0, k - 1 do
			bp[np + i + 1] = pts[s + i]
		end
		batch.np = np + k
		batch.n += 1
		batch.sizes[batch.n] = k
		batch.tris += k - 2
	end

	local function clipAxis(src, n, axis, bound, keepBelow, dst)
		if n == 0 then
			return 0
		end
		local m = 0
		local prev = src[n]
		local pv = axis == 1 and prev.X or (axis == 2 and prev.Y or prev.Z)
		local pd = keepBelow and (bound - pv) or (pv - bound)
		for i = 1, n do
			local cur = src[i]
			local cv = axis == 1 and cur.X or (axis == 2 and cur.Y or cur.Z)
			local cd = keepBelow and (bound - cv) or (cv - bound)
			if cd >= 0 then
				if pd < 0 then
					m += 1
					dst[m] = prev:Lerp(cur, pd / (pd - cd))
				end
				m += 1
				dst[m] = cur
			elseif pd >= 0 then
				m += 1
				dst[m] = prev:Lerp(cur, pd / (pd - cd))
			end
			prev, pd = cur, cd
		end
		return m
	end

	local function binPolygon(pts, s, k)
		local p0 = pts[s]
		local minV, maxV, sum = p0, p0, ZERO
		for i = s, s + k - 1 do
			local p = pts[i]
			minV = minV:Min(p)
			maxV = maxV:Max(p)
			sum += p
		end
		local c = sum / k
		local ix, iy, iz = floor(c.X / PAGE_CELL), floor(c.Y / PAGE_CELL), floor(c.Z / PAGE_CELL)
		local center = V3((ix + 0.5) * PAGE_CELL, (iy + 0.5) * PAGE_CELL, (iz + 0.5) * PAGE_CELL)
		local lim = PAGE_HALF - 1
		local lo, hi = minV - center, maxV - center
		if lo.X > -lim and lo.Y > -lim and lo.Z > -lim and hi.X < lim and hi.Y < lim and hi.Z < lim then
			addToCell(ix, iy, iz, center, pts, s, k)
			return
		end
		-- too big for one page: cut it along the cell grid
		for cx = floor(minV.X / PAGE_CELL), floor(maxV.X / PAGE_CELL) do
			for cy = floor(minV.Y / PAGE_CELL), floor(maxV.Y / PAGE_CELL) do
				for cz = floor(minV.Z / PAGE_CELL), floor(maxV.Z / PAGE_CELL) do
					for i = 1, k do
						CA[i] = pts[s + i - 1]
					end
					local m = clipAxis(CA, k, 1, cx * PAGE_CELL, false, CB)
					m = clipAxis(CB, m, 1, (cx + 1) * PAGE_CELL, true, CA)
					m = clipAxis(CA, m, 2, cy * PAGE_CELL, false, CB)
					m = clipAxis(CB, m, 2, (cy + 1) * PAGE_CELL, true, CA)
					m = clipAxis(CA, m, 3, cz * PAGE_CELL, false, CB)
					m = clipAxis(CB, m, 3, (cz + 1) * PAGE_CELL, true, CA)
					if m >= 3 then
						local cc = V3((cx + 0.5) * PAGE_CELL, (cy + 0.5) * PAGE_CELL, (cz + 0.5) * PAGE_CELL)
						addToCell(cx, cy, cz, cc, CA, 1, m)
					end
				end
			end
		end
	end

	local NO_POLYS = {}

	-- A core ball pokes out of the real ball by `h` in the middle of its dark side and meets it
	-- exactly where the classic facets' steps begin (see emitBackFaces). Further away, `h` grows,
	-- so the two never fight over the same pixels.
	local function fitCore(part, info, camPos)
		local R, k = info.r, info.k
		local h = min(0.02 + (info.c - camPos).Magnitude * 0.0004, R * 0.1)
		local d = h * (h + 2 * R) / (2 * R * k + 2 * h)
		local r2 = 2 * (R + h - d)
		part.Size = V3(r2, r2, r2)
		part.CFrame = CFrame.new(info.c + info.a * d)
		info.h = h
	end

	local function commitCores(rec, layer, out)
		local n = out.nCores
		local parts = rec.parts
		if n == 0 and not (parts and parts[layer.name .. "o"]) then
			return
		end
		local list = partList(rec, layer, "o")
		local camPos = Render.camPos
		for i = 1, n do
			local part = list[i]
			if not part then
				part = acquirePart(layer, "o")
				list[i] = part
			end
			local src = out.cores[i]
			local info = Render.cores[part] or {}
			info.c, info.a, info.r, info.k = src.c, src.a, src.r, src.k
			Render.cores[part] = info
			fitCore(part, info, camPos)
		end
		for i = #list, n + 1, -1 do
			releasePart(layer, "o", list[i])
			list[i] = nil
		end
	end

	-- Keeps every core's bulge right for how far away the camera is now.
	function Render.updateCores(camPos)
		Render.camPos = camPos
		for part, info in pairs(Render.cores) do
			local want = min(0.02 + (info.c - camPos).Magnitude * 0.0004, info.r * 0.1)
			if abs(want - info.h) > 0.2 * info.h then
				fitCore(part, info, camPos)
			end
		end
	end

	-- Replaces everything a record drew with the polygons in `out`.
	function Render.commit(rec, out, pool)
		releaseMesh(rec)
		local nPoly = out.nPoly
		local pts, sizes, tints = out.pts, out.sizes, out.tints
		local mainPolys, tintPolys, tintColors, dimPolys, roundPolys = {}, nil, nil, nil, nil
		commitRec, commitPool = rec, pool
		table.clear(fallbackPts)
		table.clear(fallbackPolys)
		local s = 1
		local useMesh = Render.meshOk
		for p = 1, nPoly do
			local k = sizes[p]
			local tint = tints[p]
			if tint == "round" and Render.layers.round then
				roundPolys = roundPolys or {}
				roundPolys[#roundPolys + 1] = s
				roundPolys[#roundPolys + 1] = k
			elseif tint == "dim" then
				dimPolys = dimPolys or {}
				dimPolys[#dimPolys + 1] = s
				dimPolys[#dimPolys + 1] = k
			elseif tint and tint ~= "round" then
				tintPolys = tintPolys or {}
				tintColors = tintColors or {}
				tintPolys[#tintPolys + 1] = s
				tintPolys[#tintPolys + 1] = k
				tintColors[#tintColors + 1] = tint
			elseif useMesh then
				binPolygon(pts, s, k)
			else
				mainPolys[#mainPolys + 1] = s
				mainPolys[#mainPolys + 1] = k
			end
			s += k
		end
		if useMesh then
			for i = 1, #cellOrder do
				local batch = cellOrder[i]
				flushBatch(batch)
				batch.listed = false
				cellOrder[i] = nil
			end
			commitParts(rec, Render.layers.main, fallbackPts, fallbackPolys, nil)
		else
			commitParts(rec, Render.layers.main, pts, mainPolys, nil)
		end
		commitParts(rec, Render.layers.tint, pts, tintPolys or NO_POLYS, tintColors)
		if Render.layers.dim then
			commitParts(rec, Render.layers.dim, pts, dimPolys or NO_POLYS, nil)
		end
		if Render.layers.round then
			commitParts(rec, Render.layers.round, pts, roundPolys or NO_POLYS, nil)
		end
		commitCores(rec, Render.layers.round or Render.layers.main, out)
		commitRec = nil
	end

	function Render.clear(rec)
		releaseMesh(rec)
		local parts = rec.parts
		if parts then
			for _, list in pairs(parts) do
				for i = #list, 1, -1 do
					releasePart(list.layer, list.kind, list[i])
					list[i] = nil
				end
			end
		end
	end

	function Render.flush(now)
		for pg in pairs(dirtyPages) do
			dirtyPages[pg] = nil
			flushPage(pg)
			if pg.tris <= 2 then
				pg.emptySince = pg.emptySince or now
			end
		end
		if now - Render.lastSweep > 5 then
			Render.lastSweep = now
			for pg in pairs(allPages) do
				if pg.tris <= 2 and pg.emptySince and now - pg.emptySince > 15 then
					destroyPage(pg)
				end
			end
		end
	end

	-- Is this one of the shadow models' own instances (shadow pieces, copies, cores)?
	function Render.owns(inst)
		for _, layer in pairs(Render.layers) do
			if inst:IsDescendantOf(layer.model) then
				return true
			end
		end
		return next(Render.baked.roots) ~= nil and Render.baked.owns(inst)
	end

	-- A copy of an avatar part, darkened by the Highlight like any shadow (see BodyShade).
	function Render.styleShade(part)
		styleShadowPart(part, Render.layers.main)
	end

	function Render.setVisible(on)
		on = on and not holdHidden
		for _, layer in pairs(Render.layers) do
			local target = on and Workspace or nil
			if layer.model.Parent ~= target then
				layer.model.Parent = target
			end
		end
	end

	function Render.init()
		local direct = CONFIG.RenderStyle == "Direct"
		makeLayer("main", CONTAINER_NAME, not direct, direct and CONFIG.DirectTransparency or 0.999,
			Enum.Material.Neon, CONFIG.ShadowColor)
		makeLayer("tint", TINT_CONTAINER_NAME, false, CONFIG.TransparentShadowTransparency,
			Enum.Material.SmoothPlastic, Color3.new(0.5, 0.5, 0.5))
		if direct and CONFIG.RoundShading == "Blocky" then
			-- Direct style: balls' dark sides (drawn with parts) under a Highlight of their own
			makeLayer("round", NAMES.round, true, 0.999, Enum.Material.Neon, CONFIG.ShadowColor)
		end
		if CONFIG.DynamicLights then
			-- the lighter ring around a lamp's light: half as dark as a shadow
			local layer = makeLayer("dim", NAMES.lampRing, not direct,
				direct and (1 - (1 - CONFIG.DirectTransparency) * 0.5) or 0.999, Enum.Material.Neon, CONFIG.ShadowColor)
			local hl = layer.model:FindFirstChildOfClass("Highlight")
			if hl then
				hl.FillTransparency = 1 - (1 - CONFIG.ShadowTransparency) * 0.5
			end
		end
		Render.setDetail()
		local ok, em = pcall(function()
			return AssetService:CreateEditableMesh()
		end)
		if not ok or not em then
			warnOnce("api", "EditableMesh isn't available in this game (Game Settings > Security > "
				.. "Allow Mesh / Image APIs), so shadows are drawn with parts.")
			return
		end
		MeshData.allowed = true
		local okBatch, batchFn = pcall(function()
			return em.BatchAdd
		end)
		Render.batch = okBatch and type(batchFn) == "function"
		if CONFIG.Backend ~= "Parts" then
			local okPart, part = pcall(function()
				addAnchors(em)
				return AssetService:CreateMeshPartAsync(Content.fromObject(em), PAGE_OPTIONS)
			end)
			if okPart and part then
				Render.meshOk = true
				meshMode = true
				stats.backend = "EditableMesh"
				part:Destroy()
			else
				warnOnce("meshpart", "Couldn't create EditableMesh parts (" .. tostring(part) .. "), using parts.")
			end
		end
		pcall(em.Destroy, em)
		Render.setDetail()
	end

	-- Performance: "Fast" on phones and tablets that draw with parts ("Auto"), where every shadow
	-- piece is a part of its own: a round ball's dark side is one smooth piece instead of the
	-- classic facets (about 300 parts a tree top), fewer sides on round shadows.
	function Render.setDetail()
		local mode = CONFIG.Performance
		fastMode = mode == "Fast" or (mode ~= "Quality" and not meshMode and UserInputService.TouchEnabled
			and not UserInputService.KeyboardEnabled)
		stats.detail = fastMode and "Fast" or "Quality"
	end

	-- Baking (see API.Bake / API.ExportObj): the map's still shadows as they are drawn now.
	-- Every static record's pieces, per layer (parts), or its mesh pages (EditableMesh).
	local function staticRecords()
		local out = {}
		for _, st in pairs(states) do
			local rec = st.casterRec
			if rec and rec.pool == "static" and not st.dead then
				out[#out + 1] = rec
			end
		end
		return out
	end

	-- The triangles of a shadow piece (a wedge, a thin block), in world space, into `out`.
	local function pieceTriangles(w, out)
		local cf, size = w.CFrame, w.Size
		if w.ClassName == "WedgePart" then
			local h, d = size.Y / 2, size.Z / 2
			out[#out + 1] = cf * V3(0, -h, -d)
			out[#out + 1] = cf * V3(0, -h, d)
			out[#out + 1] = cf * V3(0, h, d)
		elseif w.Name == "ShadowQuad" then
			local x, z = size.X / 2, size.Z / 2
			local c1, c2, c3, c4 = cf * V3(-x, 0, -z), cf * V3(x, 0, -z), cf * V3(x, 0, z), cf * V3(-x, 0, z)
			out[#out + 1], out[#out + 2], out[#out + 3] = c1, c2, c3
			out[#out + 1], out[#out + 2], out[#out + 3] = c1, c3, c4
		elseif w.Name == "ShadowCore" then
			-- a ball: a low sphere (8 around, 6 up) is plenty for a dark middle
			local r = min(size.X, size.Y, size.Z) / 2
			local function at(i, j)
				local th, ph = i / 8 * 2 * pi, j / 6 * pi
				return cf * V3(r * sin(ph) * cos(th), r * cos(ph), r * sin(ph) * sin(th))
			end
			for j = 0, 5 do
				for i = 0, 7 do
					local a, b, c, d = at(i, j), at(i + 1, j), at(i + 1, j + 1), at(i, j + 1)
					if j > 0 then
						out[#out + 1], out[#out + 2], out[#out + 3] = a, b, c
					end
					if j < 5 then
						out[#out + 1], out[#out + 2], out[#out + 3] = a, c, d
					end
				end
			end
		end
	end

	-- The pieces of the bake in use now (if any) in this layer: they're part of the map's still
	-- shadows too (the parts it has get none of their own).
	local function bakedPieces(name)
		local out = {}
		local baked = Render.baked
		local root = baked.active and baked.root
		for _, sub in ipairs(root and baked.subs[root] or {}) do
			if sub.Name == name then
				for _, c in ipairs(sub:GetChildren()) do
					if c:IsA("BasePart") then
						out[#out + 1] = c
					end
				end
			end
		end
		return out
	end

	-- Every triangle of the map's still shadows: {a, b, c, a, b, c, ...} per layer name (only
	-- the mesh pages' ones with `pagesOnly`).
	function Render.staticTriangles(pagesOnly)
		local byLayer = {}
		local function list(name)
			local t = byLayer[name]
			if not t then
				t = {}
				byLayer[name] = t
			end
			return t
		end
		for pg in pairs(allPages) do
			if pg.alive and string.sub(pg.setKey, -6) == "static" then
				local em, c = pg.mesh, pg.center
				local out = list(string.sub(pg.setKey, 1, -7))
				local ok, faces = pcall(em.GetFaces, em)
				for _, fid in ipairs(ok and faces or {}) do
					local vs = em:GetFaceVertices(fid)
					local a, b, d = em:GetPosition(vs[1]), em:GetPosition(vs[2]), em:GetPosition(vs[3])
					if (b - a):Cross(d - a).Magnitude > 1e-5 then -- (not the specks pinning its bounds)
						out[#out + 1], out[#out + 2], out[#out + 3] = c + a, c + b, c + d
					end
				end
			end
		end
		for _, rec in ipairs(pagesOnly and {} or staticRecords()) do
			for _, pl in pairs(rec.parts or {}) do
				local out = list(pl.layer.name)
				for i = 1, #pl do
					pieceTriangles(pl[i], out)
				end
			end
		end
		if not pagesOnly then
			for name in pairs(Render.layers) do
				for _, w in ipairs(bakedPieces(name)) do
					pieceTriangles(w, list(name))
				end
			end
		end
		return byLayer
	end

	-- A model holding a copy of the map's still shadows as plain parts (with the Highlight a layer
	-- uses, set up again): saved into a place, it shows them without building anything.
	function Render.bake()
		local model = Instance.new("Model")
		model.Name = "StencilShadowsBaked"
		local byLayer = Render.staticTriangles(true)
		for name, layer in pairs(Render.layers) do
			local sub = Instance.new("Model")
			sub.Name = name
			for _, child in ipairs(layer.model:GetChildren()) do
				if child:IsA("Humanoid") or child:IsA("Highlight") then
					local c = child:Clone()
					if c:IsA("Highlight") then
						c.Adornee = sub
					end
					c.Parent = sub
				end
			end
			local count = 0
			-- parts: copies of the pieces as they are (cores - balls - included); mesh pages:
			-- their triangles, two wedges each
			for _, rec in ipairs(staticRecords()) do
				for _, pl in pairs(rec.parts or {}) do
					if pl.layer == layer then
						for i = 1, #pl do
							local c = pl[i]:Clone()
							c.Archivable = true
							c.Parent = sub
							count += 1
						end
					end
				end
			end
			for _, w in ipairs(bakedPieces(name)) do -- (a bake in use: its shadows come along)
				local c = w:Clone()
				if c then
					c.Parent = sub
					count += 1
				end
			end
			do
				local tris = byLayer[name] or {}
				for t = 1, #tris - 2, 3 do
					local w1, w2 = newPiece(layer, "w"), newPiece(layer, "w")
					local placed = placeTriangle(w1, w2, tris[t], tris[t + 1], tris[t + 2])
					for i = 1, Bulk.n do
						Bulk.parts[i].CFrame = Bulk.cfs[i] -- (not in the workspace yet: one at a time)
					end
					Bulk.n = 0
					if placed then
						w1.Archivable, w2.Archivable = true, true
						w1.Parent, w2.Parent = sub, sub
						count += 2
					end
				end
				table.clear(Bulk.parts)
				table.clear(Bulk.cfs)
			end
			if count > 0 then
				sub.Parent = model
			end
		end
		-- which parts it has the shadows of (a part added later, or moved, gets live ones)
		local keys, chunk, size = {}, 0, 0
		local function flushKeys()
			if #keys > 0 then
				chunk += 1
				local v = Instance.new("StringValue")
				v.Name = "BakedParts"
				v.Value = table.concat(keys, " ")
				v.Parent = model
				table.clear(keys)
				size = 0
			end
		end
		for _, rec in ipairs(staticRecords()) do
			local key = Render.bakeKey(rec.owner.part)
			keys[#keys + 1] = key
			size += #key + 1
			if size > 90000 then
				flushKeys()
			end
		end
		flushKeys()
		model:SetAttribute(CONFIG.IgnoreAttribute, true)
		model:SetAttribute("LightDirection", Light.dir)
		model:SetAttribute("BakedRenderStyle", CONFIG.RenderStyle)
		return model
	end

	-- A part, as a bake knows it: where it is and how big (to a twentieth of a stud).
	function Render.bakeKey(part)
		local p, s = part.Position, part.Size
		return string.format("%d,%d,%d,%d,%d,%d", floor(p.X * 20 + 0.5), floor(p.Y * 20 + 0.5),
			floor(p.Z * 20 + 0.5), floor(s.X * 20 + 0.5), floor(s.Y * 20 + 0.5), floor(s.Z * 20 + 0.5))
	end

	-- Baked shadows (CONFIG.UseBakedShadows): a "StencilShadowsBaked" model made by API.Bake and
	-- saved into the place. While the light is where it was baked, the still shadows of the
	-- parts it lists come from it - nothing to build for them - and its pieces sit in the live
	-- shadow models (under the same Highlight: a character's shadow over them doesn't darken
	-- twice). Any other time it's hidden. Each layer model inside is "home" (in the bake, as
	-- saved), "live" (in the matching live layer) or "hidden" (nowhere).
	local Baked = {roots = {}, where = {}, subs = {}, keys = {}, root = nil, active = false, checkedAt = -1}
	Render.baked = Baked

	function Baked.consider(inst)
		if inst.Name == "StencilShadowsBaked" and inst:IsA("Model")
			and typeof(inst:GetAttribute("LightDirection")) == "Vector3" then
			Baked.roots[inst] = true
		end
	end

	-- Is this part of a bake (a piece, its Highlight)? (Once in a live layer, Render.owns says so.)
	function Baked.owns(inst)
		for root in pairs(Baked.roots) do
			if inst:IsDescendantOf(root) then
				return true
			end
		end
		return false
	end

	-- Does the bake have this part's still shadows?
	function Baked.has(part)
		local root = Baked.root
		local set = root and Baked.keys[root]
		if root and not set then
			set = {}
			for _, v in ipairs(root:GetChildren()) do
				if v.Name == "BakedParts" and v:IsA("StringValue") then
					for _, key in ipairs(string.split(v.Value, " ")) do
						set[key] = true
					end
				end
			end
			Baked.keys[root] = set
		end
		return set ~= nil and set[Render.bakeKey(part)] == true
	end

	local function place(root, where)
		if Baked.where[root] == where then
			return
		end
		local list = Baked.subs[root]
		if not list then
			list = {}
			for _, sub in ipairs(root:GetChildren()) do
				if sub:IsA("Model") then
					list[#list + 1] = sub
				end
			end
			Baked.subs[root] = list
		end
		Baked.where[root] = where
		for _, sub in ipairs(list) do
			local layer = Render.layers[sub.Name]
			local target = root
			if where == "hidden" then
				target = nil
			elseif where == "live" and layer then
				target = layer.model
			end
			for _, d in ipairs(sub:GetChildren()) do
				if d:IsA("Highlight") then
					d.Enabled = not (layer and target == layer.model) -- (the live layer's draws it)
				end
			end
			if not pcall(function()
				sub.Parent = target
			end) then
				pcall(sub.Destroy, sub) -- (the bake itself is gone: so are its shadows)
			end
		end
	end
	Baked.place = place

	-- Which bake (if any) draws the still shadows now. Returns true when that changed: the
	-- map's still shadows are built again (for the parts the bake has: empty).
	function Baked.update(now, on)
		if now - Baked.checkedAt < 0.25 or next(Baked.roots) == nil then
			return false
		end
		Baked.checkedAt = now
		local best, bestDot = nil, cos(rad(CONFIG.BakedLightAngle))
		if on and CONFIG.UseBakedShadows and Light.valid then
			for root in pairs(Baked.roots) do
				local d = root:GetAttribute("LightDirection")
				if root:IsDescendantOf(Workspace) and typeof(d) == "Vector3" and d.Magnitude > 0 then
					local dot = d.Unit:Dot(Light.dir)
					if dot >= bestDot then
						best, bestDot = root, dot
					end
				end
			end
		end
		for root in pairs(Baked.roots) do
			if root == best then
				place(root, root:GetAttribute("BakedRenderStyle") == CONFIG.RenderStyle and "live" or "home")
			elseif root:IsDescendantOf(Workspace) then
				place(root, "hidden")
			else
				-- (a map put away until its round goes with its shadows; it's picked up again when
				-- it's back)
				place(root, "home")
				Baked.roots[root], Baked.where[root], Baked.subs[root], Baked.keys[root] = nil, nil, nil, nil
			end
		end
		local changed = best ~= Baked.root
		Baked.root, Baked.active = best, best ~= nil
		return changed
	end

	-- Shadows switched off: a bake shown on its own goes too (one in a live layer goes with it).
	function Baked.hide()
		for root, where in pairs(Baked.where) do
			if where == "home" and root:IsDescendantOf(Workspace) then
				place(root, "hidden")
			end
		end
		Baked.checkedAt = -1
	end

	-- Everything back the way the place had it.
	function Baked.restore()
		for root in pairs(Baked.roots) do
			place(root, "home")
		end
		Baked.root, Baked.active = nil, false
	end

	function Render.destroyAll()
		for pg in pairs(allPages) do
			pcall(pg.mesh.Destroy, pg.mesh)
		end
		table.clear(allPages)
		for _, layer in pairs(Render.layers) do
			pcall(layer.model.Destroy, layer.model)
			for _, pool in ipairs({layer.pool, layer.blockPool, layer.orbPool}) do
				for _, w in ipairs(pool) do
					pcall(w.Destroy, w)
				end
				table.clear(pool)
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Shadow jobs ("records"): each one owns the shadow geometry it produced last
----------------------------------------------------------------------------------------------------
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

do
	local function newRecord(owner, pool)
		stats.records += 1
		return {owner = owner, pool = pool, mesh = {}, parts = nil, receivers = nil, lightVersion = -1, lod = 0, cfVersion = -1}
	end

	local function unlinkReceivers(rec)
		local list = rec.receivers
		if not list then
			return
		end
		for i = #list, 1, -1 do
			local r = list[i]
			list[i] = nil
			local deps = r.dependents
			if deps then
				deps[rec] = nil
			end
		end
	end

	function dropRecord(rec)
		if not rec then
			return
		end
		unlinkReceivers(rec)
		Render.clear(rec)
		stats.records -= 1
	end

	-- Every part whose bounds touch a box given in light space (x along a, y along b, z along L).
	function queryBox(minX, maxX, minY, maxY, minZ, maxZ)
		local a, b, L = Light.a, Light.b, Light.L
		local center = a * ((minX + maxX) * 0.5) + b * ((minY + maxY) * 0.5) + L * ((minZ + maxZ) * 0.5)
		local size = V3(max(maxX - minX, 0.05), max(maxY - minY, 0.05), max(maxZ - minZ, 0.05))
		local box = CFrame.fromMatrix(center, a, b, L)
		local found = Workspace:GetPartBoundsInBox(box, size, overlapParams)
		if NoQuery.count > 0 then
			-- parts with CanQuery off aren't found by that: floors made of them still get shadows
			local extra = NoQuery.inBox(box, size)
			if #extra > 0 then
				local list = table.clone(found)
				for _, p in ipairs(extra) do
					list[#list + 1] = p
				end
				return list
			end
		end
		return found
	end

	-- Which round surfaces get their dark side drawn. Cylinder sides are cheap even with parts
	-- (each facet is one thin block); ball-like surfaces need many triangles, so with parts they
	-- keep Roblox's own shading unless CurvedShading is true.
	local function curvedShading(term)
		if CONFIG.RoundShading == false then
			return false
		end
		return term.axis ~= nil or Render.meshOk
	end

	local sunParams = RaycastParams.new()
	sunParams.FilterType = Enum.RaycastFilterType.Exclude
	sunParams.IgnoreWater = true
	local sunSkip = {}

	-- The still shadow caster between this point and the light, if any (sunParams set by the caller).
	local function sunBlocker(origin)
		local dir = Light.dir
		local len = CONFIG.MaxShadowLength
		for _ = 1, 4 do
			local hit = Workspace:Raycast(origin, dir * len, sunParams)
			if not hit then
				return nil
			end
			local st = states[hit.Instance]
			if st and st.isCaster and not st.dead and not st.dynamic and not st.character then
				return st
			end
			local step = hit.Distance + 0.05
			len -= step
			if len <= 0 then
				return nil
			end
			origin += dir * step
		end
		return nil
	end

	local CORE_EDGE = rad(6) -- facets are still drawn this far inside the core's edge
	local arccos = math.acos

	-- Blocky round parts (see blockyEllipsoid): each classic facet is dark or lit as a whole, so
	-- the dark side ends in steps. A round ball's dark middle (everything up to the nearest lit
	-- classic facet) is one ball-shaped part that pokes out of it a hair; facets do the rest.
	-- Still blocks the part being built rests on or against (set by buildStaticCaster): a dark
	-- side flat against one of them can't be seen, so it isn't drawn (the bottom of everything
	-- standing on the ground, 28 pieces for a tree trunk drawn with parts).
	local HIDE_CF, HIDE_H = {}, {}
	local nHide = 0

	-- Which of the boxes (cfs / half sizes) the face lies flat against or inside, if any.
	local function faceInside(wf, cfs, hs, count)
		local lf = wf.lf
		local xs, ys, cnt = lf.xs, lf.ys, lf.count
		local o = wf.o + wf.n * 0.03
		local u, v = wf.u, wf.v
		for b = 1, count do
			local cf, h = cfs[b], hs[b]
			local p = cf:PointToObjectSpace(o) -- (o: the middle of the face)
			if abs(p.X) <= h.X and abs(p.Y) <= h.Y and abs(p.Z) <= h.Z then
				local inside = true
				for k = 1, cnt do
					p = cf:PointToObjectSpace(o + u * xs[k] + v * ys[k])
					if abs(p.X) > h.X or abs(p.Y) > h.Y or abs(p.Z) > h.Z then
						inside = false
						break
					end
				end
				if inside then
					return b
				end
			end
		end
		return nil
	end

	local function faceHidden(wf)
		return faceInside(wf, HIDE_CF, HIDE_H, nHide) ~= nil
	end

	-- The faces of a still part that lie flat against (or inside) still blocks next to it - the
	-- ends of walls that meet, the top of a part under another: nobody sees them, so no shadows
	-- are drawn on them. Worked out once per part (until it or a block next to it changes).
	local BX_CF, BX_H, BX_ST = {}, {}, {}
	local NONE_HIDDEN = {}
	local pad = 0.2
	local function buriedFaces(r, rshape, faces)
		if not CONFIG.HideBuriedFaces or rshape.kind == "round" or rshape.blocky or #faces > 12 then
			return NONE_HIDDEN
		end
		local hid = r.hidFaces
		if hid and hid.cf == r.cfVersion and hid.sv == r.shapeVersion then
			return hid
		end
		-- its neighbours, from the light grid (its own box there, a little bigger)
		local e = LightGrid.entries[r]
		if not e or LightGrid.lightVersion ~= Light.version then
			return NONE_HIDDEN
		end
		hid = {cf = r.cfVersion, sv = r.shapeVersion}
		r.hidFaces = hid
		local part = r.part
		local found = LightGrid.query(e[1] - pad, e[2] + pad, e[3] - pad, e[4] + pad, e[5] - pad, e[6] + pad)
		local n = 0
		for _, pst in ipairs(found) do
			local p = pst.part
			if p ~= part and p.ClassName == "Part" and p.Shape == Enum.PartType.Block
				and p.Transparency <= CONFIG.OpaqueThreshold and not pst.dynamic and not pst.dead then
				n += 1
				BX_CF[n], BX_H[n], BX_ST[n] = p.CFrame, p.Size * 0.5 + V3(0.01, 0.01, 0.01), pst
			end
		end
		for f = 1, n > 0 and #faces or 0 do
			local b = faceInside(faces[f], BX_CF, BX_H, n)
			if b then
				hid[f] = true
				-- (that block moving or going shows the face again: see markDependentsDirty)
				local pst = BX_ST[b]
				pst.hides = pst.hides or setmetatable({}, {__mode = "k"})
				pst.hides[r] = true
			end
		end
		table.clear(BX_ST)
		return hid
	end

	local function emitBlocky(state, shape, faces, rec)
		local cf = state.part.CFrame
		local dl = cf:VectorToObjectSpace(Light.dir)
		-- (Direct style drawn with parts: a ball's dark side goes into its own small Highlight layer,
		-- so the ball-shaped middle can be used - about 300 parts a tree top instead of 750)
		local layer = Render.layers.round ~= nil and not Render.meshOk and "round" or false
		local core, a, reach = shape.core, -dl, nil
		if core and (CONFIG.RenderStyle ~= "Direct" or layer) and not (Lamps.active and Lamps.lights(cf * core.c, state.part)) then
			local nearest = pi
			for _, cell in ipairs(shape.cells) do
				if cell.n:Dot(dl) >= MIN_LIT then
					local ang = arccos(max(-1, min(1, cell.d:Dot(a)))) - cell.r
					if ang < nearest then
						nearest = ang
					end
				end
			end
			local theta0 = nearest - rad(1)
			if fastMode then
				-- (Performance "Fast": the core reaches the real edge of the dark side, smooth,
				-- and no facets are drawn - one part instead of a few hundred)
				-- (just past the edge: where the two balls meet they'd fight over the same pixels)
				emitCore(cf * core.c, cf:VectorToWorldSpace(a), core.r, 1 - cos(rad(92)))
				reach = pi
			elseif theta0 > rad(35) then
				emitCore(cf * core.c, cf:VectorToWorldSpace(a), core.r, 1 - cos(theta0))
				reach = theta0 - CORE_EDGE
			end
		end
		local filterSet = false
		for i = 1, #faces do
			local wf = faces[i]
			local lf = wf.lf
			local cn = lf.cn
			if cn then
				if cn:Dot(dl) < MIN_LIT then
					if not (reach and reach > lf.cr and lf.cd:Dot(a) > cos(reach - lf.cr)) then
						emitFace(wf, lf.xs, lf.ys, lf.count, layer)
					end
				elseif wf.s < MIN_LIT and rec and not state.dynamic and reach ~= pi then
					-- a lit classic facet where the real curve already turns from the light: shadows
					-- can't be cast onto it, so look for something in the way of the light directly
					if not filterSet then
						filterSet = true
						sunSkip[1], sunSkip[2], sunSkip[3] = state.part, Render.layers.main.model, Render.layers.tint.model
						sunParams.FilterDescendantsInstances = sunSkip
					end
					local blocker = sunBlocker(wf.o + wf.n * 0.05)
					if blocker then
						emitFace(wf, lf.xs, lf.ys, lf.count, layer)
						-- redraw when that blocker moves or goes
						local deps = blocker.dependents
						if not deps then
							deps = {}
							blocker.dependents = deps
						end
						if not deps[rec] then
							deps[rec] = true
							local touched = rec.receivers
							if not touched then
								touched = {}
								rec.receivers = touched
							end
							touched[#touched + 1] = blocker
						end
					end
				end
			elseif wf.s < MIN_LIT and not (nHide > 0 and faceHidden(wf)) then
				local grown = grownFace(lf, wf.lift)
				emitFace(wf, grown.xs, grown.ys, grown.count, false)
			end
		end
	end

	local DX, DY = {}, {}
	-- The sides of a part that face away from the light are inside its own shadow volume.
	local function emitBackFaces(state, shape, rec)
		local faces = getWorldFaces(state, shape)
		if shape.blocky then
			emitBlocky(state, shape, faces, rec)
			return
		end
		local terms = shape.terms
		local planes = nil
		if terms then
			-- where each round surface turns away from the light: a plane through its centre
			planes = {}
			local cf = state.part.CFrame
			local dl = cf:VectorToObjectSpace(Light.dir)
			for i, t in ipairs(terms) do
				if curvedShading(t) then
					local nl = t.axis and (dl - t.axis * t.axis:Dot(dl)) or dl * t.rinv2
					planes[i] = {cf * t.c, cf:VectorToWorldSpace(nl)}
				else
					planes[i] = false
				end
			end
		end
		for i = 1, #faces do
			local wf = faces[i]
			local lf = wf.lf
			local ti = lf.term
			if ti then
				local plane = planes and planes[ti]
				if plane then
					-- cut the facet exactly where the real curve turns away (a smooth edge)
					local nw = plane[2]
					local A, B, C = wf.u:Dot(nw), wf.v:Dot(nw), (wf.o - plane[1]):Dot(nw)
					local xs, ys, cnt = lf.xs, lf.ys, lf.count
					local lit = 0
					for k = 1, cnt do
						if A * xs[k] + B * ys[k] + C >= 0 then
							lit += 1
						end
					end
					if lit == 0 then
						emitFace(wf, xs, ys, cnt, false)
					elseif lit < cnt then
						local n = clipLine(xs, ys, cnt, -A, -B, -C, DX, DY)
						if n >= 3 and polyArea(DX, DY, n) > MIN_AREA then
							emitFace(wf, DX, DY, n, false)
						end
					end
				end
			elseif wf.s < MIN_LIT and not (nHide > 0 and faceHidden(wf)) then
				local grown = grownFace(lf, wf.lift)
				emitFace(wf, grown.xs, grown.ys, grown.count, false)
			end
		end
	end

	local GEOMS = {}

	------------------------------------------------------------------------------------------------
	-- "Direct" style: shadows are plain see-through parts, so where two overlap they'd be darker.
	-- Every shadow polygon on a face has the shadows that come before it on that face cut out of
	-- it (still parts in a fixed order, then moving ones): the face ends up shaded once.
	------------------------------------------------------------------------------------------------
	local DIRECT = CONFIG.RenderStyle == "Direct"
	local UX, UY, VX, VY = {}, {}, {}, {}
	local PLANES = {}          -- this record's polygons so far, per plane (cleared per record)
	local coverLodDep = false  -- a round caster cut into this record's shadows
	local function ALWAYS_FIRST()
		return true
	end
	local function NEVER_FIRST()
		return false
	end

	-- Polygons Out holds from index `from` on, taken back out, in the face's 2D coordinates:
	-- {xs, ys, n, tint}.
	local function takeOut(wf, from)
		local o = wf.o + wf.n * wf.lift
		local u, v = wf.u, wf.v
		local list = {}
		local start = Out.np + 1
		for k = from, Out.nPoly do
			start -= Out.sizes[k]
		end
		local s = start
		for k = from, Out.nPoly do
			local n = Out.sizes[k]
			local xs, ys = tcreate(n), tcreate(n)
			for i = 1, n do
				local d = Out.pts[s + i - 1] - o
				xs[i], ys[i] = d:Dot(u), d:Dot(v)
			end
			list[#list + 1] = {xs, ys, n, Out.tints[k]}
			s += n
		end
		Out.nPoly = from - 1
		Out.np = start - 1
		return list
	end

	-- P minus a convex Q (both CCW 2D): appends P's pieces outside Q to `out`.
	local function cutAway(xs, ys, n, qx, qy, qn, tint, out)
		local curX, curY, cn = xs, ys, n
		for i = 1, qn do
			local j = i % qn + 1
			local ax, ay, bx, by = qx[i], qy[i], qx[j], qy[j]
			local A, B = -(by - ay), bx - ax
			local C = -(A * ax + B * ay)
			local k = clipLine(curX, curY, cn, -A, -B, -C, UX, UY)
			if k >= 3 and polyArea(UX, UY, k) > MIN_AREA then
				local px, py = tcreate(k), tcreate(k)
				for t = 1, k do
					px[t], py[t] = UX[t], UY[t]
				end
				out[#out + 1] = {px, py, k, tint}
			end
			cn = clipLine(curX, curY, cn, A, B, C, VX, VY)
			if cn < 3 then
				return
			end
			local nx, ny = tcreate(cn), tcreate(cn)
			for t = 1, cn do
				nx[t], ny[t] = VX[t], VY[t]
			end
			curX, curY = nx, ny
		end
	end

	local function ccwPoly(pc)
		if polyArea(pc[1], pc[2], pc[3]) < 0 then
			reversePoly(pc[1], pc[2], pc[3])
		end
	end

	-- A polygon's bounding box (kept with it): pieces that can't touch aren't cut against each
	-- other (on a character, most shadows on one plane - say every front face - are far apart).
	local function boundsOf(pc)
		local b = pc.b
		if not b then
			local xs, ys = pc[1], pc[2]
			local x0, x1, y0, y1 = huge, -huge, huge, -huge
			for i = 1, pc[3] do
				local x, y = xs[i], ys[i]
				if x < x0 then
					x0 = x
				end
				if x > x1 then
					x1 = x
				end
				if y < y0 then
					y0 = y
				end
				if y > y1 then
					y1 = y
				end
			end
			b = {x0, x1, y0, y1}
			pc.b = b
		end
		return b
	end

	local function apart(p, q)
		local a, b = boundsOf(p), boundsOf(q)
		return a[2] <= b[1] or b[2] <= a[1] or a[4] <= b[3] or b[4] <= a[3]
	end

	-- The polygons this caster just put on `wf` (Out from `from` on) lose whatever earlier ones
	-- on the same face already cover: `others` (casters that come first) and its own earlier ones.
	-- `first(c)`: does caster c come before this one? `rec` (still records) is redrawn when they move.
	local unstackInner
	local function unstack(wf, from, receiver, first, lod, rec)
		if Out.nPoly < from then
			return
		end
		local keepN, keepNp = Out.nPoly, Out.np
		local basePts = keepNp
		for k = from, keepN do
			basePts -= Out.sizes[k]
		end
		local saved = takeOut(wf, from)
		Out.nPoly, Out.np = keepN, keepNp -- (takeOut only moved the counts back: put them back)
		local ok = pcall(unstackInner, wf, from, receiver, first, lod, rec)
		if not ok then
			-- (something odd in this geometry: better a shadow drawn twice than none)
			Out.nPoly, Out.np = from - 1, basePts
			for _, pc in ipairs(saved) do
				emitPlain(wf, pc[1], pc[2], pc[3], pc[4])
			end
		end
	end

	unstackInner = function(wf, from, receiver, first, lod, rec)
		if Out.nPoly < from then
			return
		end
		-- where these polygons are, seen from the light (only casters over them matter)
		local a, b = Light.a, Light.b
		local x0, x1, y0, y1 = huge, -huge, huge, -huge
		local start = Out.np + 1
		for k = from, Out.nPoly do
			start -= Out.sizes[k]
		end
		for i = start, Out.np do
			local p = Out.pts[i]
			local x, y = p:Dot(a), p:Dot(b)
			x0, x1 = min(x0, x), max(x1, x)
			y0, y1 = min(y0, y), max(y1, y)
		end
		local mine = takeOut(wf, from)
		-- the shadows that come first on this face: still casters between it and the light, over
		-- these polygons (a query around them, so a huge baseplate costs no more than a small part)
		local cover = {}
		local near = LightGrid.query(x0 - MARGIN, x1 + MARGIN, y0 - MARGIN, y1 + MARGIN,
			wf.minZ - CONFIG.MaxShadowLength, wf.maxZ + MARGIN)
		for i = 1, #near do
			local c = near[i]
			if c and c ~= receiver and c.isCaster and not c.dead and not c.dynamic and first(c) then
				local cshape = getShape(c, lod)
				if cshape then
					local g = getGeom(c, cshape, lod)
					if g.hullCount >= 3 and g.maxX >= x0 and g.minX <= x1 and g.maxY >= y0 and g.minY <= y1
						and lightOverlap(g, wf) then
						-- its polygons on this face, worked out once per light / position
						local cache = c.coverCache
						if not cache then
							cache = setmetatable({}, {__mode = "k"})
							c.coverCache = cache
						end
						local entry = cache[wf]
						local rcf = receiver and receiver.cfVersion or 0
						if not (entry and entry.light == Light.version and entry.ccf == c.cfVersion and entry.rcf == rcf
							and entry.lod == lod and entry.lamps == Lamps.version) then
							local mark = Out.nPoly + 1
							castOnFace(g, wf)
							entry = {light = Light.version, ccf = c.cfVersion, rcf = rcf, lod = lod, lamps = Lamps.version,
								polys = Out.nPoly >= mark and takeOut(wf, mark) or {}}
							cache[wf] = entry
						end
						if cshape.kind == "round" or cshape.blocky then
							coverLodDep = true -- (its outline changes with detail: so does this cut)
						end
						if #entry.polys > 0 then
							for _, pc in ipairs(entry.polys) do
								cover[#cover + 1] = pc
							end
							if rec then
								local deps = c.dependents
								if not deps then
									deps = {}
									c.dependents = deps
								end
								if not deps[rec] then
									deps[rec] = true
									rec.receivers = rec.receivers or {}
									rec.receivers[#rec.receivers + 1] = c
								end
							end
						end
					end
				end
			end
		end
		-- this record's polygons on other faces in the same plane (floor tiles side by side:
		-- each one's shadow reaches a hair past its edge), in this face's coordinates
		local o = wf.o + wf.n * wf.lift
		local key = string.format("%.3f,%.3f,%.3f|%.2f", wf.n.X, wf.n.Y, wf.n.Z, o:Dot(wf.n))
		local sameRec = PLANES[key]
		if not sameRec then
			sameRec = {}
			PLANES[key] = sameRec
		end
		local done = {}
		for _, wp in ipairs(sameRec) do
			local n = #wp - 1
			local xs, ys = tcreate(n), tcreate(n)
			for i = 1, n do
				local d = wp[i] - o
				xs[i], ys[i] = d:Dot(wf.u), d:Dot(wf.v)
			end
			done[#done + 1] = {xs, ys, n, wp[n + 1]}
		end
		-- cut, piece by piece (a ring piece only gives way to ring pieces, a shadow to shadows)
		for _, pc in ipairs(mine) do
			ccwPoly(pc)
			local pieces = {pc}
			local against = {}
			for _, q in ipairs(cover) do
				against[#against + 1] = q
			end
			for _, q in ipairs(done) do
				against[#against + 1] = q
			end
			for _, q in ipairs(against) do
				if (q[4] == "dim") == (pc[4] == "dim") and not apart(pc, q) then
					ccwPoly(q)
					local nextPieces = {}
					for _, piece in ipairs(pieces) do
						if apart(piece, q) then
							nextPieces[#nextPieces + 1] = piece
						else
							cutAway(piece[1], piece[2], piece[3], q[1], q[2], q[3], piece[4], nextPieces)
						end
					end
					pieces = nextPieces
					if #pieces == 0 then
						break
					end
				end
			end
			done[#done + 1] = pc
			local wp = tcreate(pc[3] + 1)
			for i = 1, pc[3] do
				wp[i] = o + wf.u * pc[1][i] + wf.v * pc[2][i]
			end
			wp[pc[3] + 1] = pc[4]
			sameRec[#sameRec + 1] = wp
			for _, piece in ipairs(pieces) do
				emitPlain(wf, piece[1], piece[2], piece[3], piece[4])
			end
		end
	end

	-- A still part: shadows onto still parts and terrain, plus its own dark sides. (DynamicShadows:
	-- Roblox draws those - the part only stands in the way of players' shadows, see unstack.)
	function buildStaticCaster(state, lod)
		local shape, pending = nil, false
		if not CONFIG.DynamicShadows then
			shape, pending = getShape(state, lod)
		end
		if pending then
			return false
		end
		stats.builds += 1
		local rec = state.casterRec
		if not rec then
			rec = newRecord(state, "static")
			state.casterRec = rec
		end
		unlinkReceivers(rec)
		resetOut()
		table.clear(PLANES)
		coverLodDep = false
		Lamps.rec = rec
		-- does anything here change with the level of detail? (round parts, meshes, terrain)
		local lodDep = shape ~= nil and (shape.kind == "round" or shape.blocky == true or shape.tris ~= nil)
		-- (a bake has this part's shadows, drawn as they'd be built now: nothing to do)
		local baked = Render.baked.active and Render.baked.has(state.part)
		if shape and state.isCaster and Light.valid and not baked then
			local g = getGeom(state, shape, lod)
			if g.hullCount >= 3 then
				local touched = rec.receivers
				if not touched then
					touched = {}
					rec.receivers = touched
				end
				local parts = LightGrid.query(g.minX - MARGIN, g.maxX + MARGIN, g.minY - MARGIN, g.maxY + MARGIN,
					g.minZ - MARGIN, g.maxZ + CONFIG.MaxShadowLength)
				nHide = 0
				local box = state.part
				local reach = box.Size.Magnitude * 0.5 + 0.1
				for i = 1, #parts do
					local r = parts[i]
					if r and r ~= state and r.isReceiver and not r.dynamic then
						local rp = r.part
						if CONFIG.HideBuriedFaces and not r.tint and rp.ClassName == "Part" and rp.Shape == Enum.PartType.Block
							and (rp.Position - box.Position).Magnitude < reach + rp.Size.Magnitude * 0.5 then
							nHide += 1
							HIDE_CF[nHide], HIDE_H[nHide] = rp.CFrame, rp.Size * 0.5 + V3(0.01, 0.01, 0.01)
						end
						local rshape = getShape(r, lod)
						if rshape and (rshape.kind == "round" or rshape.blocky) then
							lodDep = true
						end
						-- (Performance "Fast": balls get no shadows on them - a hundred pieces or more
						-- each - only their own dark side)
						if rshape and rshape.faces and not (fastMode and (rshape.kind == "round" or rshape.cells)) then
							local before = Out.nPoly
							local faces = getWorldFaces(r, rshape)
							local hid = buriedFaces(r, rshape, faces)
							for f = 1, #faces do
								local wf = faces[f]
								if wf.s > MIN_LIT and not hid[f] and lightOverlap(g, wf) then
									local from = Out.nPoly + 1
									castOnFace(g, wf)
									if DIRECT and Out.nPoly >= from then
										local myId, myOrder = state.id, state.order
										unstack(wf, from, r, function(c)
											return c.order < myOrder or (c.order == myOrder and c.id < myId)
										end, lod, rec)
									end
								end
							end
							if Out.nPoly > before then
								touched[#touched + 1] = r
								local deps = r.dependents
								if not deps then
									deps = {}
									r.dependents = deps
								end
								deps[rec] = true
							end
						end
					end
				end
				if terrainPresent and CONFIG.TerrainShadows then
					lodDep = true
					GEOMS[1] = g
					drapeOnTerrain(GEOMS, 1, g.minX, g.maxX, g.minY, g.maxY, g.minZ, g.maxZ, lod)
					GEOMS[1] = nil
				end
			end
			if CONFIG.ShadeBackFaces and shape.shade and not state.tint and not state.glow then
				emitBackFaces(state, shape, rec)
			end
			nHide = 0
		end
		Lamps.rec = nil
		rec.lodDep = lodDep or coverLodDep
		Render.commit(rec, Out, "static")
		rec.lightVersion = Light.version
		rec.lod = lod
		state.dirty = false
		return true
	end

	-- Moving casters (a character, or one moving part): shadows onto still parts and terrain.
	function buildDynamicCaster(owner, members, lod)
		local rec = owner.casterRec
		if not rec then
			rec = newRecord(owner, "dynamic")
			owner.casterRec = rec
		end
		resetOut()
		table.clear(PLANES)
		owner.retry = false
		if Light.valid then
			local geoms, ng = {}, 0
			local minX, maxX, minY, maxY, minZ, maxZ = huge, -huge, huge, -huge, huge, -huge
			for i = 1, #members do
				local st = members[i]
				-- ltmLevel: the camera is fading this body part out (1) or has hidden it (2, first person)
				local fade = st.ltmLevel or 0
				if st.isCaster and not st.dead and fade < 2 then
					local shape, pending = getShape(st, lod)
					if pending then
						owner.retry = true -- its shape isn't known yet (raycasts are rationed): redo next frame
					end
					if shape then
						local g = getGeom(st, shape, lod)
						if g.hullCount >= 3 then
							ng += 1
							geoms[ng] = g
							minX, maxX = min(minX, g.minX), max(maxX, g.maxX)
							minY, maxY = min(minY, g.minY), max(maxY, g.maxY)
							minZ, maxZ = min(minZ, g.minZ), max(maxZ, g.maxZ)
						end
						-- (a character's dark sides come from copies of its parts: see BodyShade)
						if CONFIG.ShadeBackFaces and shape.shade and not st.tint and not st.glow and fade == 0
							and not owner.fullShade and not st.character then
							emitBackFaces(st, shape)
						end
					end
				end
			end
			if ng > 0 then
				local parts = LightGrid.query(minX - MARGIN, maxX + MARGIN, minY - MARGIN, maxY + MARGIN,
					minZ - MARGIN, maxZ + CONFIG.MaxShadowLength)
				-- the floor plane showing the exact silhouette gets no polygons from this character
				local plane = owner.silPlane
				local pn, pd = plane and plane.n, plane and plane.d
				for i = 1, #parts do
					local r = parts[i]
					if r and r.isReceiver and not r.dynamic then
						local rshape = getShape(r, lod)
						if rshape and rshape.faces then
							local faces = getWorldFaces(r, rshape)
							local hid = buriedFaces(r, rshape, faces)
							for f = 1, #faces do
								local wf = faces[f]
								if wf.s > MIN_LIT and not hid[f]
									and not (pn and wf.n:Dot(pn) > 0.999 and abs(wf.o:Dot(pn) - pd) < 0.03) then
									local from = Out.nPoly + 1
									for k = 1, ng do
										local g = geoms[k]
										if lightOverlap(g, wf) then
											castOnFace(g, wf)
										end
									end
									-- (DynamicShadows: whatever style, a shadow isn't drawn inside
									-- the map's, which Roblox draws underneath)
									if (DIRECT or CONFIG.DynamicShadows) and Out.nPoly >= from then
										unstack(wf, from, r, ALWAYS_FIRST, lod, nil)
									end
								end
							end
						end
					end
				end
				if terrainPresent and CONFIG.TerrainShadows then
					drapeOnTerrain(geoms, ng, minX, maxX, minY, maxY, minZ, maxZ, lod)
				end
			end
		end
		Render.commit(rec, Out, "dynamic")
		rec.lightVersion = Light.version
		rec.lod = lod
	end

	local RECV = {}
	-- Is this face of an avatar's block tucked inside another of its blocks (the top of a leg under
	-- the torso, the end of a forearm in the hand)? Nothing would show there, so no shadows are
	-- worked out for it. (Checked a few times a second: joints don't come apart while walking.)
	local function buried(owner, st, f, wf, now)
		local list = st.buriedList
		if not list or now - (st.buriedAt or 0) > 0.3 then
			list = st.buriedList or {}
			table.clear(list)
			st.buriedList, st.buriedAt = list, now
		end
		local known = list[f]
		if known ~= nil then
			return known
		end
		local p = wf.o + wf.n * 0.06
		local inside = false
		for _, q in ipairs(owner.members) do
			local kind = q.shadeKind
			if q ~= st and (kind == "box" or kind == "mesh" or kind == "charmesh") and not q.dead and q.isReceiver then
				local part = q.part
				local lp = part.CFrame:PointToObjectSpace(p)
				-- (a mesh limb doesn't fill all of its box: only well inside it counts)
				local hs = part.Size * (kind == "box" and 0.5 or 0.375)
				if abs(lp.X) < hs.X and abs(lp.Y) < hs.Y and abs(lp.Z) < hs.Z then
					inside = true
					break
				end
			end
		end
		list[f] = inside
		return inside
	end

	-- Hair (or a helmet) wraps around the head: its outline is a blob holding the whole head, so
	-- its "shadow" would black out the head and lie like a dark collar on the shoulders. Hair and
	-- hats don't shadow their own character (they still shadow everything else).
	local function wrapsAround(c, st)
		return c.accessory == true and c.charInfo ~= nil and c.charInfo == st.charInfo
	end

	-- Shadows that land ON a character or a loose part, from anything between it and the light.
	function buildReceiverRecord(owner, members, lod)
		local rec = owner.recvRec
		if not rec then
			rec = newRecord(owner, "dynamic")
			owner.recvRec = rec
		end
		resetOut()
		table.clear(PLANES)
		if Light.valid and not owner.fullShade then -- (a whole shaded character has one Highlight)
			local nr = 0
			local minX, maxX, minY, maxY, minZ, maxZ = huge, -huge, huge, -huge, huge, -huge
			for i = 1, #members do
				local st = members[i]
				-- (a part wholly in shadow is darkened by its copy instead: see deepInShadow)
				if st.isReceiver and not st.dead and (st.ltmLevel or 0) == 0 and not st.deepShade then
					local shape = getShape(st, lod)
					if shape and shape.faces then
						local faces = getWorldFaces(st, shape)
						if #faces > 0 then
							nr += 1
							RECV[nr] = st
							for f = 1, #faces do
								local wf = faces[f]
								minX, maxX = min(minX, wf.minX), max(maxX, wf.maxX)
								minY, maxY = min(minY, wf.minY), max(maxY, wf.maxY)
								minZ, maxZ = min(minZ, wf.minZ), max(maxZ, wf.maxZ)
							end
						end
					end
				end
			end
			if nr > 0 then
				local parts = queryBox(minX - MARGIN, maxX + MARGIN, minY - MARGIN, maxY + MARGIN,
					minZ - CONFIG.MaxShadowLength, maxZ + MARGIN)
				local casters, geoms = {}, {}
				for i = 1, #parts do
					local c = states[parts[i]]
					-- (DynamicShadows: only characters' shadows are stencil, Roblox draws the rest)
					if c and c.isCaster and not c.dead and (c.character or not CONFIG.DynamicShadows) then
						local cshape = getShape(c, lod)
						if cshape then
							local g = getGeom(c, cshape, lod)
							if g.hullCount >= 3 then
								casters[#casters + 1] = c
								geoms[#geoms + 1] = g
							end
						end
					end
				end
				-- face by face, so the shadows landing on one face can be kept from stacking
				local now = clock()
				for k = 1, nr do
					local st = RECV[k]
					local faces = st.wf
					local tucked = st.shadeKind == "box" or (st.wfShape ~= nil and st.wfShape.shell == true)
					for f = 1, #faces do
						local wf = faces[f]
						if wf.s > MIN_LIT and not (tucked and buried(owner, st, f, wf, now)) then
							local from = Out.nPoly + 1
							for i = 1, #casters do
								local c = casters[i]
								if c ~= st and not wrapsAround(c, st) and lightOverlap(geoms[i], wf) then
									castOnFace(geoms[i], wf)
								end
							end
							if DIRECT and Out.nPoly > from then
								unstack(wf, from, st, NEVER_FIRST, lod, nil)
							end
						end
					end
				end
			end
			for k = 1, nr do
				RECV[k] = nil
			end
		end
		Render.commit(rec, Out, "dynamic")
		rec.lightVersion = Light.version
	end

	function safeCall(fn, ...)
		local ok, res = pcall(fn, ...)
		if not ok then
			errorCount += 1
			stats.lastError = tostring(res)
			if errorCount <= 10 then
				warn("[StencilShadows] " .. tostring(res))
			end
			return nil, true
		end
		return res, false
	end
end

----------------------------------------------------------------------------------------------------
-- Lamps (DynamicLights, the 2013 edition). In 2013 PointLights, SpotLights and SurfaceLights shone
-- alongside the stencil shadows. Where a lamp shines strongly, the sun's shadow is taken away
-- (a softer ring around it), except where something stands between the lamp and the surface:
-- there the lamp casts a stencil shadow of its own.
----------------------------------------------------------------------------------------------------
do
	local tracked = {}          -- Light instance -> lamp
	local active = {}           -- lamps that shine now
	local lastRefresh = -1
	local SEGS = 24
	local POOL_OUTER = 0.92     -- of Range: where a lamp's light has faded out
	local queryParams = OverlapParams.new()
	queryParams.FilterType = Enum.RaycastFilterType.Exclude
	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true

	function Lamps.track(light)
		if CONFIG.DynamicLights and not tracked[light] then
			tracked[light] = {inst = light, sig = "", changedAt = -1}
		end
	end

	-- LampBrightness / LampRange / LampColor: the game's lamps turned up, down or recolored by
	-- the script (their own values are kept and put back when it's switched off). A lamp the game
	-- changes itself (a flickering light) keeps getting the settings applied to its new values.
	local own = setmetatable({}, {__mode = "k"})    -- light -> {Brightness, Range, Color}
	local given = setmetatable({}, {__mode = "k"})  -- light -> the values the script gave it
	local styling = false

	local function controlled()
		return CONFIG.LampBrightness ~= 1 or CONFIG.LampRange ~= 1 or CONFIG.LampColor ~= false
	end

	function Lamps.restyle(light, on)
		if not controlled() or styling then
			return
		end
		styling = true
		pcall(function()
			local mine, set = own[light], given[light]
			if not mine then
				mine = {light.Brightness, light.Range, light.Color}
				own[light] = mine
				connect(light.Changed, function()
					if alive and given[light] and not styling then
						Lamps.restyle(light, true)
					end
				end)
			elseif set then
				-- (anything that isn't what the script gave it was set by the game since)
				if light.Brightness ~= set[1] then
					mine[1] = light.Brightness
				end
				if light.Range ~= set[2] then
					mine[2] = light.Range
				end
				if light.Color ~= set[3] then
					mine[3] = light.Color
				end
			end
			if on then
				light.Brightness = mine[1] * CONFIG.LampBrightness
				light.Range = math.clamp(mine[2] * CONFIG.LampRange, 0, CONFIG.MaxLampRange)
				light.Color = typeof(CONFIG.LampColor) == "Color3" and CONFIG.LampColor or mine[3]
				given[light] = {light.Brightness, light.Range, light.Color}
			else
				light.Brightness, light.Range, light.Color = mine[1], mine[2], mine[3]
				given[light] = nil
			end
		end)
		styling = false
	end

	function Lamps.restyleAll(on)
		if not controlled() then
			return
		end
		if on then
			for _, d in ipairs(Workspace:GetDescendants()) do
				if d:IsA("Light") then
					Lamps.restyle(d, true)
				end
			end
		else
			for light in pairs(own) do
				Lamps.restyle(light, false)
			end
		end
	end

	-- How bright a lamp's pool of light is drawn: its own brightness (with LampBrightness 0
	-- Roblox's light is off, but the stencil system still lights things up there)
	local function poolBrightness(light)
		local mine = own[light]
		if not mine then
			return light.Brightness
		end
		local k = CONFIG.LampBrightness
		return mine[1] * (k > 0 and k or 1)
	end

	-- Where a lamp is and how it shines, read from its instance (nil: it doesn't shine).
	local function readLamp(lamp)
		local light = lamp.inst
		local okAll, res = pcall(function()
			if light.Parent == nil or not light:IsDescendantOf(Workspace) then
				return "gone"
			end
			local bright = poolBrightness(light)
			if not light.Enabled or bright < 0.2 or light.Range < 0.5 then
				return nil
			end
			local parent = light.Parent
			local cf, size, part
			if parent:IsA("BasePart") then
				cf, size, part = parent.CFrame, parent.Size, parent
			elseif parent:IsA("Attachment") then
				cf, size = parent.WorldCFrame, Vector3.zero
				part = parent.Parent
			else
				return nil
			end
			local kind = light:IsA("SpotLight") and "spot" or (light:IsA("SurfaceLight") and "surface" or "point")
			local dir, corners = nil, nil
			if kind ~= "point" then
				local normal = Vector3.FromNormalId(light.Face)
				dir = cf:VectorToWorldSpace(normal)
				if kind == "surface" then
					-- the lit face of the part: light leaves all of it
					local half = size * 0.5
					local a = math.abs(normal.X) > 0.5 and V3(0, half.Y, 0) or V3(half.X, 0, 0)
					local b = math.abs(normal.Z) > 0.5 and V3(0, half.Y, 0) or V3(0, 0, half.Z)
					if math.abs(normal.Y) > 0.5 then
						a, b = V3(half.X, 0, 0), V3(0, 0, half.Z)
					end
					local c = normal * half
					corners = {cf * (c + a + b), cf * (c + a - b), cf * (c - a + b), cf * (c - a - b)}
					cf = cf + cf:VectorToWorldSpace(c)
				end
			end
			local spread = kind == "point" and 180 or math.clamp(light.Angle, 1, 180)
			return {
				-- a light with Shadows off lights things up without casting shadows (like in Roblox)
				shadows = Lamps.lightShadows[light] == true or light.Shadows == true,
				kind = kind, pos = cf.Position, dir = dir, corners = corners, part = part,
				cosHalf = math.cos(math.rad(spread) * 0.5), range = light.Range, bright = bright,
				moving = part ~= nil and part:IsA("BasePart") and not part.Anchored,
			}
		end)
		if not okAll then
			return nil
		end
		return res
	end

	-- Rebuild the map shadows a lamp reaches (it was switched, moved, or changed).
	local function touchArea(pos, radius)
		if not pos then
			return
		end
		for _, ch in pairs(chunks) do
			if (ch.center - pos).Magnitude < radius + ch.reach then
				ch.needsScan = true
				for _, st in ipairs(ch.list) do
					st.dirty = true
				end
			end
		end
		refreshSoon = true
	end

	-- Every few frames: which lamps shine, and has any of them changed?
	function Lamps.refresh(now)
		if not CONFIG.DynamicLights or now - lastRefresh < 0.25 then
			return
		end
		lastRefresh = now
		table.clear(active)
		for light, lamp in pairs(tracked) do
			local info = readLamp(lamp)
			if info == "gone" then
				touchArea(lamp.pos, lamp.range or 0)
				tracked[light] = nil
			else
				local sig = ""
				if info then
					local p = info.pos
					sig = string.format("%s%.1f,%.1f,%.1f|%.1f|%.2f|%.3f|%s", info.kind, p.X, p.Y, p.Z, info.range,
						info.bright, info.cosHalf, info.shadows and "s" or "n")
					if info.dir then
						sig ..= string.format("|%.2f,%.2f,%.2f", info.dir.X, info.dir.Y, info.dir.Z)
					end
				end
				if sig ~= lamp.sig and now - lamp.changedAt > (info and info.moving and 0.3 or 0) then
					touchArea(lamp.pos, lamp.range or 0)
					lamp.sig, lamp.changedAt = sig, now
					lamp.casters = nil
					if info then
						for k, v in pairs(info) do
							lamp[k] = v
						end
						touchArea(lamp.pos, lamp.range)
					else
						lamp.pos = nil
					end
					lamp.shines = info ~= nil
					Lamps.version += 1
				end
				if lamp.shines then
					active[#active + 1] = lamp
				end
			end
		end
		Lamps.active = #active > 0
	end

	-- How far a lamp's strong light reaches (`fade`: the softer ring's outer edge instead).
	local function poolRange(lamp, fade)
		local k = math.clamp(lamp.bright, 0.3, 1)
		if fade then
			return lamp.range * POOL_OUTER * math.sqrt(k)
		end
		return lamp.range * CONFIG.LightPoolSize * math.sqrt(k)
	end

	-- A lamp's pool on a face plane, as a CCW polygon in the face's 2D coordinates (count, or 0).
	local PX, PY = {}, {}
	local function poolOn(lamp, o, nrm, u, v, R, outX, outY)
		local rel = lamp.pos - o
		local h = rel:Dot(nrm)
		if h <= 0.02 or h >= R then
			return 0
		end
		local rho = math.sqrt(R * R - h * h)
		local cx, cy = rel:Dot(u), rel:Dot(v)
		local n = 0
		for k = 0, SEGS - 1 do
			local t = 2 * math.pi * k / SEGS
			n += 1
			outX[n] = cx + math.cos(t) * rho
			outY[n] = cy + math.sin(t) * rho
		end
		if lamp.kind == "point" then
			return n
		end
		-- a cone: where its edge rays meet the plane (rays that miss reach out along the plane)
		local dir = lamp.dir
		local e1 = (math.abs(dir.Y) < 0.9 and YAXIS or XAXIS):Cross(dir).Unit
		local e2 = dir:Cross(e1)
		local sinHalf = math.sqrt(math.max(0, 1 - lamp.cosHalf * lamp.cosHalf))
		local origins = lamp.corners or {lamp.pos}
		local m = 0
		local CX, CY = {}, {}
		for _, start in ipairs(origins) do
			local srel = start - o
			local sh = srel:Dot(nrm)
			for k = 0, 11 do
				local t = 2 * math.pi * k / 12
				local ray = dir * lamp.cosHalf + (e1 * math.cos(t) + e2 * math.sin(t)) * sinHalf
				local down = -ray:Dot(nrm)
				local hit
				if down > 0.05 and sh > 0 then
					hit = start + ray * (sh / down)
				else
					local flat = ray - nrm * ray:Dot(nrm)
					if flat.Magnitude < 1e-3 then
						flat = e1 - nrm * e1:Dot(nrm)
					end
					hit = start - nrm * sh + flat.Unit * (R * 2)
				end
				m += 1
				local d = hit - o
				CX[m], CY[m] = d:Dot(u), d:Dot(v)
			end
		end
		if dir:Dot(nrm) > 0.05 then
			return 0 -- shining away from this plane
		end
		-- keep the part of the disc inside the cone's footprint (its convex hull)
		local hull = {}
		local hn = convexHull(CX, CY, m, hull)
		if hn < 3 then
			return 0
		end
		local inX, inY = outX, outY
		for i = 1, hn do
			local a, b = hull[i], hull[i % hn + 1]
			local ax, ay, bx, by = CX[a], CY[a], CX[b], CY[b]
			n = clipLine(inX, inY, n, -(by - ay), bx - ax, (by - ay) * ax - (bx - ax) * ay, PX, PY)
			if n < 3 then
				return 0
			end
			for j = 1, n do
				outX[j], outY[j] = PX[j], PY[j]
			end
		end
		return n
	end

	-- A still part changed (built, moved, removed) near a lamp: what that lamp lights is redone.
	function Lamps.partMoved(pos)
		for _, lamp in ipairs(active) do
			if (lamp.pos - pos).Magnitude < lamp.range + 8 then
				lamp.casters = nil
				local now = clock()
				if now - (lamp.touchedAt or -1) > 0.3 then
					lamp.touchedAt = now
					touchArea(lamp.pos, lamp.range)
				end
			end
		end
	end

	-- The still things a lamp can cast a shadow of (checked again when the lamp changes).
	local NO_CASTERS = {}
	local function castersOf(lamp)
		local list = lamp.casters
		if list then
			return list
		end
		list = {}
		local skip = {Render.layers.main.model, Render.layers.tint.model}
		if lamp.part then
			skip[#skip + 1] = lamp.part
		end
		queryParams.FilterDescendantsInstances = skip
		local ok, parts = pcall(function()
			return Workspace:GetPartBoundsInRadius(lamp.pos, lamp.range, queryParams)
		end)
		if ok then
			for _, p in ipairs(parts) do
				local st = states[p]
				if st and st.isCaster and not st.dead and not st.dynamic and not st.character then
					list[#list + 1] = st
				end
			end
		end
		lamp.casters = list
		return list
	end

	-- A caster's corners in world space (round parts: points around their surface).
	local BALL_DIRS = {}
	for x = -1, 1 do
		for y = -1, 1 do
			for z = -1, 1 do
				if x ~= 0 or y ~= 0 or z ~= 0 then
					BALL_DIRS[#BALL_DIRS + 1] = V3(x, y, z).Unit
				end
			end
		end
	end
	local function worldPoints(st)
		local shape = getShape(st, 1)
		if not shape then
			return nil
		end
		local cf = st.part.CFrame
		local key = shape
		if st.lampPts and st.lampKey == key and st.lampCf == st.cfVersion then
			return st.lampPts
		end
		local pts = {}
		if shape.verts then
			for i, p in ipairs(shape.verts) do
				pts[i] = cf * p
			end
		elseif shape.points then
			for i, p in ipairs(shape.points) do
				pts[i] = cf * p
			end
		elseif shape.ellipsoids then
			for _, e in ipairs(shape.ellipsoids) do
				for _, d in ipairs(BALL_DIRS) do
					pts[#pts + 1] = cf * (e.c + e.e1 * d.X + e.e2 * d.Y + e.e3 * d.Z)
				end
			end
		end
		st.lampPts, st.lampKey, st.lampCf = pts, key, st.cfVersion
		return pts
	end

	-- A caster's shadow from a lamp on a face plane: the outline of its points pushed away from the
	-- lamp onto the plane (only the part between the plane and the lamp's height counts).
	local SX, SY, HULL = {}, {}, {}
	local function lampShadow(lamp, st, o, nrm, u, v, h, outX, outY)
		local pts = worldPoints(st)
		if not pts or #pts == 0 then
			return 0
		end
		local top = h * 0.98
		local m = 0
		local above, inside = 0, 0
		local D = {}
		for i, p in ipairs(pts) do
			local d = (p - o):Dot(nrm)
			D[i] = d
			if d > 0.02 then
				above += 1
			end
		end
		if above == 0 then
			return 0 -- under or on this surface: the surface's own part
		end
		local lp = lamp.pos
		local function put(p, d)
			local q = lp + (p - lp) * (h / (h - d))
			local rel = q - o
			m += 1
			SX[m], SY[m] = rel:Dot(u), rel:Dot(v)
		end
		for i, p in ipairs(pts) do
			local d = D[i]
			if d >= -0.02 and d <= top then
				inside += 1
				put(p, math.max(d, 0))
			end
		end
		-- where the caster crosses the surface or the lamp's height: cut points there
		for i = 1, #pts do
			local di = D[i]
			for j = i + 1, #pts do
				local dj = D[j]
				for _, cut in ipairs({0, top}) do
					if (di - cut) * (dj - cut) < 0 then
						local t = (cut - di) / (dj - di)
						put(pts[i]:Lerp(pts[j], t), cut)
					end
				end
			end
		end
		if m < 3 then
			return 0
		end
		local hn = convexHull(SX, SY, m, HULL)
		for k = 1, hn do
			outX[k], outY[k] = SX[HULL[k]], SY[HULL[k]]
		end
		return hn
	end

	-- P minus a convex Q: appends P's pieces outside Q to `out` as {xs, ys, n}.
	local AX, AY, BX, BY = {}, {}, {}, {}
	local function copyPoly(xs, ys, n)
		local cx, cy = tcreate(n), tcreate(n)
		for i = 1, n do
			cx[i], cy[i] = xs[i], ys[i]
		end
		return {cx, cy, n}
	end

	local function subtract(xs, ys, n, qx, qy, qn, layer, out)
		local first = copyPoly(xs, ys, n)
		local curX, curY = first[1], first[2]
		local cn = n
		for i = 1, qn do
			local j = i % qn + 1
			local ax, ay, bx, by = qx[i], qy[i], qx[j], qy[j]
			local A, B = -(by - ay), bx - ax
			local C = -(A * ax + B * ay)
			local k = clipLine(curX, curY, cn, -A, -B, -C, AX, AY)
			if k >= 3 and math.abs(polyArea(AX, AY, k)) > MIN_AREA then
				local piece = copyPoly(AX, AY, k)
				piece[4] = layer
				out[#out + 1] = piece
			end
			cn = clipLine(curX, curY, cn, A, B, C, BX, BY)
			if cn < 3 then
				return
			end
			local rest = copyPoly(BX, BY, cn)
			curX, curY = rest[1], rest[2]
		end
	end

	-- P inside a convex Q (count, written into outX / outY).
	local function intersect(xs, ys, n, qx, qy, qn, outX, outY)
		local first = copyPoly(xs, ys, n)
		local curX, curY, cn = first[1], first[2], n
		for i = 1, qn do
			local j = i % qn + 1
			local ax, ay, bx, by = qx[i], qy[i], qx[j], qy[j]
			local A, B = -(by - ay), bx - ax
			local C = -(A * ax + B * ay)
			cn = clipLine(curX, curY, cn, A, B, C, AX, AY)
			if cn < 3 then
				return 0
			end
			local rest = copyPoly(AX, AY, cn)
			curX, curY = rest[1], rest[2]
		end
		for i = 1, cn do
			outX[i], outY[i] = curX[i], curY[i]
		end
		return cn
	end

	local function ccw(xs, ys, n)
		if polyArea(xs, ys, n) < 0 then
			reversePoly(xs, ys, n)
		end
	end

	-- Called for every shadow polygon (in a face's 2D coordinates). Returns true when lamps change
	-- it (the pieces are emitted here), false to draw it as it is.
	local OX, OY, IX, IY, QSX, QSY, TX, TY = {}, {}, {}, {}, {}, {}, {}, {}
	function Lamps.carve(wf, xs, ys, n, emit, baseLayer)
		local o, nrm, u, v = wf.o, wf.n, wf.u, wf.v
		local mine = nil
		for _, lamp in ipairs(active) do
			local h = (lamp.pos - o):Dot(nrm)
			if h > 0.02 and h < lamp.range then
				-- does its light reach this polygon at all? (bounding boxes)
				local rel = lamp.pos - o
				local cx, cy = rel:Dot(u), rel:Dot(v)
				local reach = math.sqrt(math.max(0, lamp.range * lamp.range - h * h))
				local x0, x1, y0, y1 = huge, -huge, huge, -huge
				for i = 1, n do
					local x, y = xs[i], ys[i]
					x0, x1 = math.min(x0, x), math.max(x1, x)
					y0, y1 = math.min(y0, y), math.max(y1, y)
				end
				local near = x1 >= cx - reach and x0 <= cx + reach and y1 >= cy - reach and y0 <= cy + reach
				if near then
					mine = mine or {}
					mine[#mine + 1] = lamp
				end
			end
		end
		if not mine then
			return false
		end
		local pieces = {copyPoly(xs, ys, n)}
		pieces[1][4] = baseLayer or false
		for _, lamp in ipairs(mine) do
			local on = poolOn(lamp, o, nrm, u, v, poolRange(lamp, true), OX, OY)
			if on >= 3 then
				ccw(OX, OY, on)
				local inner = poolOn(lamp, o, nrm, u, v, poolRange(lamp, false), IX, IY)
				if inner >= 3 then
					ccw(IX, IY, inner)
				end
				-- the lamp's own shadows here (if its light casts any)
				local h = (lamp.pos - o):Dot(nrm)
				local shadows = {}
				for _, st in ipairs(lamp.shadows and castersOf(lamp) or NO_CASTERS) do
					local k = lampShadow(lamp, st, o, nrm, u, v, h, QSX, QSY)
					if k >= 3 then
						local sp = copyPoly(QSX, QSY, k)
						shadows[#shadows + 1] = sp
						local rec = Lamps.rec
						if rec then
							-- redrawn when that thing moves or goes
							local deps = st.dependents
							if not deps then
								deps = {}
								st.dependents = deps
							end
							if not deps[rec] then
								deps[rec] = true
								rec.receivers = rec.receivers or {}
								rec.receivers[#rec.receivers + 1] = st
							end
						end
					end
				end
				local nextPieces = {}
				for _, pc in ipairs(pieces) do
					local px, py, pn, layer = pc[1], pc[2], pc[3], pc[4]
					-- outside the light: unchanged
					subtract(px, py, pn, OX, OY, on, layer, nextPieces)
					local inn = intersect(px, py, pn, OX, OY, on, TX, TY)
					if inn >= 3 then
						-- in the light's way: things standing in it still cast a full shadow
						for _, sp in ipairs(shadows) do
							local k = intersect(TX, TY, inn, sp[1], sp[2], sp[3], QSX, QSY)
							if k >= 3 and math.abs(polyArea(QSX, QSY, k)) > MIN_AREA then
								local piece = copyPoly(QSX, QSY, k)
								piece[4] = layer
								nextPieces[#nextPieces + 1] = piece
							end
						end
						-- the fading ring: a lighter shadow (not where a lamp shadow already is)
						if CONFIG.LightFade and inner >= 3 then
							local ring = {}
							subtract(TX, TY, inn, IX, IY, inner, "dim", ring)
							for _, sp in ipairs(shadows) do
								local cut = {}
								for _, rp in ipairs(ring) do
									subtract(rp[1], rp[2], rp[3], sp[1], sp[2], sp[3], "dim", cut)
								end
								ring = cut
							end
							for _, rp in ipairs(ring) do
								nextPieces[#nextPieces + 1] = rp
							end
						end
					end
				end
				pieces = nextPieces
			end
		end
		for _, pc in ipairs(pieces) do
			emit(wf, pc[1], pc[2], pc[3], pc[4])
		end
		return true
	end

	-- Is this point lit by a lamp (in its strong light, nothing in the way)?
	function Lamps.lights(pos, skip)
		for _, lamp in ipairs(active) do
			local to = lamp.pos - pos
			local d = to.Magnitude
			if d < poolRange(lamp, false) and d > 1e-3 then
				local inCone = lamp.kind == "point" or (-to / d):Dot(lamp.dir) >= lamp.cosHalf
				if inCone then
					rayParams.FilterDescendantsInstances = {skip, Render.layers.main.model, lamp.part}
					local hit = Workspace:Raycast(pos, to * 0.98, rayParams)
					local st = hit and states[hit.Instance]
					if not (st and st.isCaster and not st.dead) then
						return true
					end
				end
			end
		end
		return false
	end
end

----------------------------------------------------------------------------------------------------
-- Shadows on avatar parts whose surface can't be drawn on exactly (package meshes, R6 packages):
-- when a part is inside a shadow, a slightly larger, invisible copy of it joins the shadow model,
-- so the same Highlight darkens exactly the part's real shape (merged with every other shadow).
----------------------------------------------------------------------------------------------------
do
	local shadeParams = RaycastParams.new()
	shadeParams.FilterType = Enum.RaycastFilterType.Exclude
	shadeParams.IgnoreWater = true
	local PER_FRAME = 6    -- parts of your character re-checked against the sun each frame
	local PER_FRAME_OTHER = 2 -- ...of anyone else's
	local SLAB_IN = 0.01   -- a block copy's sides toward the light stay this far inside the block
	local SNAP = 2 * pi / 16

	-- Does anything that casts a shadow sit between this point and the light?
	local function blocked(origin, len)
		local dir = Light.dir
		for _ = 1, 4 do
			local hit = Workspace:Raycast(origin, dir * len, shadeParams)
			if not hit then
				return false
			end
			local st = states[hit.Instance]
			if st and st.isCaster and not st.dead and (st.ltmLevel or 0) < 2 then
				return true
			end
			-- glass, parts that don't cast, invisible parts: look past them
			local step = hit.Distance + 0.05
			len -= step
			if len <= 0 then
				return false
			end
			origin += dir * step
		end
		return false
	end

	-- In shadow when at least two of three points along the part are.
	local function inShadow(st)
		local part = st.part
		local cf, size = part.CFrame, part.Size
		local len = CONFIG.MaxShadowLength
		local up = cf.UpVector * (size.Y * 0.3)
		local p = cf.Position
		local n = (blocked(p, len) and 1 or 0) + (blocked(p + up, len) and 1 or 0)
		if n == 1 then
			n += blocked(p - up, len) and 1 or 0
		end
		return n >= 2
	end

	-- Wholly in shadow (a head or mesh limb that takes shadows on a shell): every one of seven
	-- points across it is. Then one copy darkens all of it, as cheaply as can be; the shell's
	-- many polygons are only drawn on a part that a shadow's edge really crosses.
	local function deepInShadow(st)
		local part = st.part
		local cf, size = part.CFrame, part.Size
		local len = CONFIG.MaxShadowLength
		local p = cf.Position
		local up = cf.UpVector * (size.Y * 0.3)
		if not (blocked(p, len) and blocked(p + up, len) and blocked(p - up, len)) then
			return false
		end
		local r, l = cf.RightVector * (size.X * 0.4), cf.LookVector * (size.Z * 0.4)
		return blocked(p + r, len) and blocked(p - r, len) and blocked(p + l, len) and blocked(p - l, len)
	end

	-- Where a bone sits under its part ("Head/Jaw/..."), to pair a copy's bones with the real ones.
	local function bonePath(bone, root)
		local path = bone.Name
		local node = bone.Parent
		while node and node ~= root do
			path = node.Name .. "/" .. path
			node = node.Parent
		end
		return path
	end

	local function makeCopy(st)
		local part = st.part
		if part:FindFirstChildOfClass("WrapLayer") then
			return nil -- layered clothing only takes its shape on the body
		end
		local copy = nil
		pcall(function()
			local archivable = part.Archivable
			part.Archivable = true
			copy = part:Clone()
			part.Archivable = archivable
		end)
		if not copy then
			return nil
		end
		-- only the shape is wanted: the mesh, and the bones a skinned mesh (a dynamic head) bends
		-- with; no joints, attachments, face controls, scripts, decals or clothing
		local bones = nil
		for _, child in ipairs(copy:GetDescendants()) do
			if child:IsA("Bone") then
				bones = bones or {}
				bones[bonePath(child, copy)] = child
			elseif not child:IsA("DataModelMesh") then
				pcall(child.Destroy, child)
			end
		end
		if bones then
			-- every frame the copy's bones take the real ones' pose (the face moves, so does its copy)
			local pairsList = {}
			for _, bone in ipairs(part:GetDescendants()) do
				if bone:IsA("Bone") then
					local twin = bones[bonePath(bone, part)]
					if twin and twin.Parent then
						pairsList[#pairsList + 1] = bone
						pairsList[#pairsList + 1] = twin
					end
				end
			end
			st.copyBones = pairsList
		end
		local okSkin, skinned = pcall(function()
			return part:IsA("MeshPart") and part.HasSkinnedMesh
		end)
		st.copySkinned = bones ~= nil or (okSkin and skinned == true)
		st.copyMesh, st.copyScale = nil, nil
		if st.shadeKind == "charmesh" then
			-- an R6 limb dressed in a package mesh: the copy shows that mesh too
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://" .. tostring(st.charMesh)
			mesh.Parent = copy
			st.copyMesh, st.copyScale = mesh, Vector3.one
		else
			-- a hat or hair made of a part and a mesh: that mesh keeps its own size when the part
			-- grows, so it's scaled up itself to darken all of it
			local mesh = copy:FindFirstChildOfClass("SpecialMesh")
			if mesh and mesh.MeshType == Enum.MeshType.FileMesh then
				st.copyMesh, st.copyScale = mesh, mesh.Scale
			end
		end
		copy.Name = "BodyShade"
		Render.styleShade(copy)
		return copy
	end

	-- A plain block's copy is a block of its own, sized afresh every frame (see boxCopy).
	local function makeBoxCopy()
		local p = Instance.new("Part")
		p.Name = "BodyShade"
		Render.styleShade(p)
		return p
	end

	local function boxSpan(h, d, g)
		local hi = d < MIN_LIT and h + g or h - SLAB_IN
		local lo = -d < MIN_LIT and -h - g or -h + SLAB_IN
		return lo, hi
	end

	-- A block's dark side: a block that reaches g out of every side of it facing away from the
	-- light (by the same rule as the old shadow volumes: facing away = dark) and stays just inside
	-- the sides facing the light. Every dark side is darkened evenly, however steeply the light
	-- falls on it. whole: out of every side (the block is in a shadow).
	local function boxCopy(cf, size, whole, g)
		local hx, hy, hz = size.X * 0.5, size.Y * 0.5, size.Z * 0.5
		if whole then
			return cf, V3(size.X + 2 * g, size.Y + 2 * g, size.Z + 2 * g)
		end
		local dl = cf:VectorToObjectSpace(Light.dir)
		local x0, x1 = boxSpan(hx, dl.X, g)
		local y0, y1 = boxSpan(hy, dl.Y, g)
		local z0, z1 = boxSpan(hz, dl.Z, g)
		return cf * CFrame.new((x0 + x1) * 0.5, (y0 + y1) * 0.5, (z0 + z1) * 0.5),
			V3(max(x1 - x0, 0.01), max(y1 - y0, 0.01), max(z1 - z0, 0.01))
	end

	-- The classic head: the old head mesh had 16 flat sides (one facing straight ahead), and its
	-- dark side always ended on an edge between two of them. The light is turned to the nearest
	-- such edge, so the copy's dark side steps round facet by facet like the old one did.
	local function headLightDir(cf)
		local dl = cf:VectorToObjectSpace(Light.dir)
		local h = sqrt(dl.X * dl.X + dl.Z * dl.Z)
		if h < 1e-4 then
			return Light.dir
		end
		local phi = (floor(atan2(dl.X, -dl.Z) / SNAP) + 0.5) * SNAP
		return cf:VectorToWorldSpace(V3(sin(phi) * h, dl.Y, -cos(phi) * h))
	end

	-- A skinned copy finds its bones by name in its own model, so each character's skinned copies
	-- get a model of their own (with the same Highlight trick as the shadow model).
	local function skinModel(info)
		local m = info.skinModel
		if m == nil or m.Parent == nil then
			m = Instance.new("Model")
			m.Name = "SkinnedShade"
			local hum = Instance.new("Humanoid")
			hum.Name = "HighlightHost"
			pcall(function()
				hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
				hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
				hum.RequiresNeck = false
				hum.BreakJointsOnDeath = false
				hum.EvaluateStateMachine = false
			end)
			hum.Parent = m
			m.Parent = Render.layers.main.model
			info.skinModel = m
		end
		return m
	end

	-- A whole character in shade (indoors, under a roof): one Highlight on the real avatar darkens
	-- every bit of it exactly - face, hair, hands, glasses - instead of copies.
	local function setFullShade(info, on)
		local hl = info.fullHighlight
		if on then
			if hl == nil or hl.Parent == nil then
				hl = Instance.new("Highlight")
				hl.Name = "CharacterShade"
				hl.FillColor = CONFIG.ShadowColor
				hl.FillTransparency = CONFIG.ShadowTransparency
				hl.OutlineTransparency = 1
				hl.DepthMode = Enum.HighlightDepthMode.Occluded
				info.fullHighlight = hl
			end
			hl.Adornee = info.model
			hl.Enabled = true
			if hl.Parent ~= Render.layers.main.model then
				hl.Parent = Render.layers.main.model
			end
		elseif hl then
			hl.Enabled = false
			hl.Parent = nil
		end
	end

	local function visibleMember(st)
		return not st.dead and st.isReceiver and (st.ltmLevel or 0) == 0
	end

	-- Every visible part of an avatar gets its dark side from a copy of itself (cheap: one part
	-- each, it just follows the part). A part is either in a shadow (its copy, a little bigger,
	-- darkens all of it) or lit, and then only its side away from the light is dark:
	--   * a plain block (R6 limbs, the default blocky R15 body): a block that reaches out of the
	--     sides facing away from the light only (see boxCopy);
	--   * anything round or meshed (heads, hair, hats, package bodies): a copy pushed away from the
	--     light, so it only pokes out of the real part on that side - what the old shadow volumes
	--     did. (Drawn far enough off the surface to stay visible on phones and while animating.)
	function BodyShade.update(info)
		local main = Render.layers.main.model
		local filter = {info.model, main, Render.layers.tint.model, Workspace.Terrain}
		if MeshProbe.model then
			filter[#filter + 1] = MeshProbe.model
		end
		if Silhouette.holder then
			filter[#filter + 1] = Silhouette.holder
		end
		shadeParams.FilterDescendantsInstances = filter
		local members = info.members
		local n = #members
		if n == 0 then
			return
		end
		-- polygons draw the shadows landing on its blocks and head (when it's near enough for
		-- that); otherwise a part in a shadow is darkened whole by its copy
		local polyRecv = info.polyRecv == true
		-- re-check a few parts against the sun each frame (round robin)
		local cursor = info.shadeCursor or 0
		for _ = 1, min(n, info.isLocal and PER_FRAME or PER_FRAME_OTHER) do
			cursor = cursor % n + 1
			local st = members[cursor]
			if visibleMember(st) and Light.valid then
				-- a lamp shining on it (2013 edition) lights it: no shade, no dark side
				st.lampLit = Lamps.active and Lamps.lights(st.part.Position, st.character) or false
				st.inShade = not st.lampLit and inShadow(st)
				local deep = st.inShade and st.polyReceive == true and st.shadeKind ~= "box" and deepInShadow(st)
				if deep ~= (st.deepShade or false) then
					st.deepShade = deep
					-- (its polygons go, or come back)
					if info.recvRec then
						info.recvRec.lightVersion = -1
					end
				end
			else
				st.inShade = nil
				st.deepShade = nil
			end
		end
		info.shadeCursor = cursor
		-- the whole character in shade? (once on, it waits for two lit parts or a lasting one)
		local lit, known = 0, 0
		for i = 1, n do
			local st = members[i]
			st.shaded = st.shadeKind ~= nil and st.inShade == true
				and not (st.polyReceive and polyRecv and not st.deepShade)
			if st.inShade ~= nil and visibleMember(st) then
				known += 1
				if not st.inShade then
					lit += 1
				end
			end
		end
		local now = clock()
		local full = info.fullShade
		if full then
			if lit == 0 then
				info.litSince = nil
			else
				info.litSince = info.litSince or now
				if lit >= 2 or now - info.litSince > 0.25 then
					full = false
				end
			end
		else
			full = known > 0 and lit == 0 and Light.valid and not holdHidden
		end
		-- (only the nearest few get the Highlight: Roblox draws 31 at most, the game's own included;
		-- the rest are darkened part by part)
		full = full and info.highlightOk == true
		if full ~= (info.fullShade or false) then
			info.fullShade = full
			info.litSince = nil
			setFullShade(info, full)
			-- drawn polygons (shadows on the blocks and head) give way to it, or come back
			if info.casterRec then
				info.casterRec.lightVersion = -1
			end
			if info.recvRec then
				info.recvRec.lightVersion = -1
			end
		end
		local dist = info.dist or 0
		local reach = CONFIG.CharacterShadeOffset + dist * 0.001
		local clothReach = max(reach, CONFIG.LayeredClothingThickness + dist * 0.001)
		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position
		-- every frame: the copies follow their parts
		for i = 1, n do
			local st = members[i]
			local copy = st.shadeCopy
			local kind = st.shadeKind
			local mode = nil
			if not full and kind and visibleMember(st) and Light.valid then
				if st.shaded then
					mode = "whole"
				elseif CONFIG.ShadeBackFaces and not st.lampLit then
					mode = "dark"
				end
			end
			if mode then
				if copy ~= nil and (st.copyKind ~= kind or st.copyVersion ~= st.shapeVersion) then
					-- (its shape turned out different - a box after all, or a mesh - or changed: a
					-- script swapped its mesh)
					if copy then
						pcall(copy.Destroy, copy)
					end
					copy = nil
				end
				if copy == nil then
					if kind == "box" then
						copy = makeBoxCopy()
					else
						copy = makeCopy(st) or false
					end
					st.shadeCopy, st.copyKind, st.copyVersion = copy, kind, st.shapeVersion
				end
				if copy then
					local part = st.part
					local size, cf = part.Size, part.CFrame
					-- (under layered clothing it has to reach out past the clothing)
					local g = st.covered and clothReach or reach
					local scale = 1
					if kind == "box" then
						cf, size = boxCopy(cf, size, mode == "whole", g)
					elseif mode == "whole" then
						if st.copySkinned then
							-- a skinned mesh can't simply be made bigger: it moves toward the camera
							-- instead, so it covers the real one
							if camPos then
								local toCam = camPos - cf.Position
								local d = toCam.Magnitude
								if d > 1e-3 then
									cf += toCam * (g / d)
								end
							end
						else
							local small = max(min(size.X, size.Y, size.Z), 0.2)
							scale = 1 + 2 * g / small
							size += V3(g * 2, g * 2, g * 2)
						end
					else
						local toLight = st.classicHead and headLightDir(cf) or Light.dir
						cf += toLight * -g
					end
					if copy.Size ~= size then
						copy.Size = size
					end
					local mesh = st.copyMesh
					if mesh then
						local want = st.copyScale * scale
						if mesh.Scale ~= want then
							mesh.Scale = want
						end
					end
					local bones = st.copyBones
					if bones then
						for b = 1, #bones - 1, 2 do
							bones[b + 1].Transform = bones[b].Transform
						end
					end
					local home = st.copySkinned and skinModel(info) or main
					if copy.Parent ~= home then
						copy.Parent = home
					end
					Render.bulkMove(copy, cf)
				end
			elseif copy and copy.Parent then
				copy.Parent = nil
			end
		end
		Render.bulkFlush()
	end

	function BodyShade.clear(info)
		for _, st in ipairs(info.members) do
			st.shaded = false
			st.inShade = nil
			st.deepShade = nil
			local copy = st.shadeCopy
			if copy and copy.Parent then
				copy.Parent = nil
			end
		end
		if info.fullShade then
			info.fullShade = false
			setFullShade(info, false)
		end
	end

	-- A character gone for good: its shade model and Highlight go too.
	function BodyShade.forget(info)
		BodyShade.clear(info)
		if info.fullHighlight then
			pcall(info.fullHighlight.Destroy, info.fullHighlight)
			info.fullHighlight = nil
		end
		if info.skinModel then
			pcall(info.skinModel.Destroy, info.skinModel)
			info.skinModel = nil
		end
	end

	function BodyShade.drop(st)
		local copy = st.shadeCopy
		st.shadeCopy, st.copyKind = nil, nil
		st.copyBones = nil
		st.shaded = false
		if copy then
			pcall(copy.Destroy, copy)
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Exact character silhouettes. A black copy of the character is drawn, as seen from the light, in
-- a ViewportFrame on a SurfaceGui lying on the floor under it, stretched along the light so every
-- point lands exactly where its shadow falls: hair spikes, hats, clothing, tools, everything.
-- It's used whenever the character's whole shadow lies on one flat, lit block face (which is most
-- of the time); anywhere else (edges, stairs, inside other shadows) the character casts polygons.
----------------------------------------------------------------------------------------------------
do
	local floorParams = RaycastParams.new()
	floorParams.FilterType = Enum.RaycastFilterType.Exclude
	floorParams.IgnoreWater = true
	local litParams = RaycastParams.new()
	litParams.FilterType = Enum.RaycastFilterType.Exclude
	litParams.IgnoreWater = true
	local THICK = 0.02
	local ROOM = 0.4       -- studs of room around the shadow
	local CORNERS = {}
	for x = -1, 1, 2 do
		for y = -1, 1, 2 do
			for z = -1, 1, 2 do
				CORNERS[#CORNERS + 1] = V3(x, y, z) * 0.5
			end
		end
	end

	local function holderModel()
		local h = Silhouette.holder
		if h == nil or h.Parent == nil then
			h = Instance.new("Model")
			h.Name = NAMES.silhouettes
			Render.keepPlain(h)
			h.Parent = Workspace
			Silhouette.holder = h
		end
		return h
	end

	local function filterList(info)
		local list = {info.model, Render.layers.main.model, Render.layers.tint.model, holderModel()}
		if MeshProbe.model then
			list[#list + 1] = MeshProbe.model
		end
		return list
	end

	local function newView()
		local canvas = Instance.new("Part")
		canvas.Name = "SilhouetteCanvas"
		canvas.Anchored = true
		canvas.CanCollide = false
		canvas.CanQuery = false
		canvas.CanTouch = false
		canvas.CastShadow = false
		canvas.Transparency = 1
		canvas.Size = V3(1, 1, THICK)
		local gui = Instance.new("SurfaceGui")
		gui.Name = NAMES.silhouetteGui
		gui.Face = Enum.NormalId.Front
		gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
		gui.CanvasSize = Vector2.new(256, 256)
		gui.LightInfluence = 0
		gui.AlwaysOnTop = false
		gui.ClipsDescendants = true
		gui.ResetOnSpawn = false
		gui.Adornee = canvas
		local vf = Instance.new("ViewportFrame")
		vf.Size = UDim2.fromScale(1, 1)
		vf.BackgroundTransparency = 1
		vf.ImageColor3 = CONFIG.ShadowColor
		vf.ImageTransparency = CONFIG.RenderStyle == "Direct" and CONFIG.DirectTransparency or CONFIG.ShadowTransparency
		vf.Ambient = Color3.new(0, 0, 0)    -- no light at all inside: the copy draws black
		vf.LightColor = Color3.new(0, 0, 0)
		vf.Parent = gui
		local world = Instance.new("WorldModel")
		world.Parent = vf
		local cam = Instance.new("Camera")
		cam.Parent = vf
		vf.CurrentCamera = cam
		-- in the PlayerGui the copy stays out of the workspace; otherwise it rides on the canvas
		local playerGui = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
		gui.Parent = playerGui or canvas
		return {canvas = canvas, gui = gui, vf = vf, world = world, cam = cam, clones = {}, shown = false}
	end

	local function copyOf(st)
		local part = st.part
		if part:FindFirstChildOfClass("WrapLayer") then
			return nil -- layered clothing only takes its shape on the body
		end
		local copy = nil
		pcall(function()
			local archivable = part.Archivable
			part.Archivable = true
			copy = part:Clone()
			part.Archivable = archivable
		end)
		if not copy then
			return nil
		end
		for _, child in ipairs(copy:GetDescendants()) do
			-- keep what gives it its shape (meshes, and the bones a skinned mesh like a dynamic
			-- head needs) and its see-through cutouts (SurfaceAppearance)
			if not (child:IsA("DataModelMesh") or child:IsA("SurfaceAppearance") or child:IsA("Bone")) then
				pcall(child.Destroy, child)
			end
		end
		if st.charMesh then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.FileMesh
			mesh.MeshId = "rbxassetid://" .. tostring(st.charMesh)
			mesh.Parent = copy
		end
		copy.Anchored = true
		copy.CanCollide = false
		copy.CanQuery = false
		copy.CanTouch = false
		copy.CastShadow = false
		if copy.Material == Enum.Material.Neon then
			copy.Material = Enum.Material.SmoothPlastic -- Neon would glow even in the dark
		end
		return copy
	end

	-- Does anything that casts a shadow sit between this floor point and the light?
	local function shaded(origin)
		local dir = Light.dir
		local len = CONFIG.MaxShadowLength
		for _ = 1, 4 do
			local hit = Workspace:Raycast(origin, dir * len, litParams)
			if not hit then
				return false
			end
			local st = states[hit.Instance]
			if st and st.isCaster and not st.dead and (st.ltmLevel or 0) < 2 then
				return true
			end
			local step = hit.Distance + 0.05
			len -= step
			if len <= 0 then
				return false
			end
			origin += dir * step
		end
		return false
	end

	function Silhouette.hide(info)
		local view = info.sil
		if view and view.shown then
			view.shown = false
			view.gui.Enabled = false
			view.canvas.Parent = nil
			for _, c in pairs(view.clones) do
				if c then
					c.Parent = nil
				end
			end
		end
	end

	function Silhouette.hideAll()
		for _, info in pairs(characters) do
			Silhouette.hide(info)
		end
	end

	function Silhouette.drop(info)
		local view = info.sil
		info.sil = nil
		if view then
			pcall(view.gui.Destroy, view.gui)
			pcall(view.canvas.Destroy, view.canvas)
		end
	end

	function Silhouette.destroyAll()
		for _, info in pairs(characters) do
			Silhouette.drop(info)
		end
		if Silhouette.holder then
			pcall(Silhouette.holder.Destroy, Silhouette.holder)
			Silhouette.holder = nil
		end
	end

	-- Shows the silhouette when it fits. Returns the floor part it's drawn on, or nil.
	function Silhouette.update(info, root)
		if not CONFIG.ExactSilhouettes or not Light.valid or root == nil then
			info.silWhy = "off"
			Silhouette.hide(info)
			return nil
		end
		local filter = filterList(info)
		floorParams.FilterDescendantsInstances = filter
		litParams.FilterDescendantsInstances = filter
		-- 1. the floor under the character: something still and flat
		local hit = Workspace:Raycast(root.Position, V3(0, -60, 0), floorParams)
		local floorPart = hit and hit.Instance
		local fst = floorPart and states[floorPart]
		if not fst or fst.dynamic or not fst.isReceiver then
			info.silWhy = floorPart and ("floor " .. floorPart.Name .. " can't take it") or "no floor below"
			Silhouette.hide(info)
			return nil
		end
		local n = hit.Normal
		local L = Light.L
		local sinE = -L:Dot(n) -- how high the light stands above this floor
		if sinE < 0.15 then
			info.silWhy = "sun too low"
			Silhouette.hide(info)
			return nil
		end
		local flat = L + n * sinE
		local cosE = flat.Magnitude
		local u = cosE > 1e-4 and flat / cosE or (abs(n.Y) < 0.9 and YAXIS or XAXIS):Cross(n).Unit
		local v = n:Cross(u)
		-- 2. where the shadow falls: every visible part's box, pushed along the light onto the floor
		local F = hit.Position
		local umin, umax, vmin, vmax = huge, -huge, huge, -huge
		local spots = info.silSpots or {}
		info.silSpots = spots
		local ns = 0
		for _, st in ipairs(info.members) do
			if st.isCaster and not st.dead and (st.ltmLevel or 0) < 2 then
				local cf, size = st.part.CFrame, st.part.Size
				for k = 1, 8 do
					local P = cf * (CORNERS[k] * size)
					local d = (P - F):Dot(n)
					local S = P + L * (max(d, 0) / sinE)
					local rel = S - F
					local a, b = rel:Dot(u), rel:Dot(v)
					umin, umax = min(umin, a), max(umax, a)
					vmin, vmax = min(vmin, b), max(vmax, b)
				end
				-- where the middle of this part's shadow lands (to see if it falls in the light)
				local P = cf.Position
				ns += 1
				spots[ns] = P + L * (max((P - F):Dot(n), 0) / sinE)
			end
		end
		for i = #spots, ns + 1, -1 do
			spots[i] = nil
		end
		if ns == 0 then
			info.silWhy = "nothing casts"
			Silhouette.hide(info)
			return nil
		end
		umin, umax, vmin, vmax = umin - ROOM, umax + ROOM, vmin - ROOM, vmax + ROOM
		local W = max(vmax - vmin, (umax - umin) * sinE)
		local Lu = W / sinE
		local center = F + u * ((umin + umax) * 0.5) + v * ((vmin + vmax) * 0.5)
		-- 3. the floor has to carry on, flat, under the whole canvas (it may be many parts: tiles,
		-- a baseplate in pieces), or the shadow would hang in the air past an edge. (16 rays: only
		-- redone when the shadow has moved a little, or every few frames)
		local sup = info.silSupport
		local now = clock()
		if not sup or now - sup.t > 0.3 or (sup.center - center).Magnitude > 0.5 or abs(sup.W - W) > 0.15 * W
			or abs(sup.Lu - Lu) > 0.15 * Lu or sup.n:Dot(n) < 0.9999 then
			local ok = true
			for k = 0, 15 do
				local su, sv = (k % 4) / 3 - 0.5, floor(k / 4) / 3 - 0.5
				local c = center + u * (Lu * su) + v * (W * sv)
				local down = Workspace:Raycast(c + n * 0.3, n * -0.6, floorParams)
				local dst = down and states[down.Instance]
				if not down or abs(down.Distance - 0.3) > 0.03 or down.Normal:Dot(n) < 0.999 or not dst
					or dst.dynamic or not dst.isReceiver then
					ok = false
					break
				end
			end
			sup = {center = center, W = W, Lu = Lu, n = n, t = now, ok = ok}
			info.silSupport = sup
		end
		if not sup.ok then
			info.silWhy = "floor not flat all round (edge, step or gap)"
			Silhouette.hide(info)
			return nil
		end
		-- (2013 edition: where a lamp lights the floor, the shadow is taken away there - the
		-- polygons can show that, the silhouette can't)
		if Lamps.active and Lamps.lights(center + n * 0.1, info.model) then
			info.silWhy = "a lamp lights the floor"
			Silhouette.hide(info)
			return nil
		end
		-- 4. and mostly in the light: a silhouette inside another shadow would make it darker
		-- (a few spots are re-checked each frame; it switches over with a margin, not back and forth)
		local lit = info.silLit or {}
		info.silLit = lit
		local cursor = info.silCursor or 0
		for _ = 1, min(ns, 3) do
			cursor = cursor % ns + 1
			lit[cursor] = not shaded(spots[cursor] + n * 0.05)
		end
		info.silCursor = cursor
		local nl = 0
		for i = 1, ns do
			if lit[i] ~= false then
				nl += 1
			end
		end
		local share = nl / ns
		if share < (info.sil and info.sil.shown and 0.6 or 0.8) then
			info.silWhy = "in another shadow"
			Silhouette.hide(info)
			return nil
		end
		-- 4. show it
		local view = info.sil
		if view and view.gui.Parent == nil then
			-- the game cleared its PlayerGui (some do on respawn or in menus): make a new one
			Silhouette.drop(info)
			view = nil
		end
		if not view then
			view = newView()
			info.sil = view
		end
		local clones = view.clones
		for _, st in ipairs(info.members) do
			local c = clones[st]
			if st.isCaster and not st.dead and (st.ltmLevel or 0) < 2 then
				if c ~= nil and st.silVersion ~= st.shapeVersion then
					-- (its shape changed - a script swapped its mesh, say: a fresh copy)
					if c then
						pcall(c.Destroy, c)
					end
					c = nil
				end
				if c == nil then
					c = copyOf(st) or false
					clones[st] = c
					st.silVersion = st.shapeVersion
				end
				if c then
					local part = st.part
					if c.Size ~= part.Size then
						c.Size = part.Size
					end
					c.CFrame = part.CFrame
					if c.Parent ~= view.world then
						c.Parent = view.world
					end
				end
			elseif c then
				c.Parent = nil
			end
		end
		for st, c in pairs(clones) do
			if st.dead then
				if c then
					pcall(c.Destroy, c)
				end
				clones[st] = nil
			end
		end
		-- the camera looks along the light, framing exactly the canvas (tiny angle: nearly parallel)
		local dist = W * 45
		local up = u * sinE + n * cosE
		view.cam.CFrame = CFrame.fromMatrix(center - L * dist, v, -up)
		view.cam.FieldOfView = math.deg(2 * math.atan(W * 0.5 / dist))
		-- the canvas: its front face lies on the floor; across it runs v, along it runs u. Sharp
		-- enough across and along the shadow (a low sun stretches it out: more pixels then)
		local px = math.clamp(math.floor(max(W * 56, Lu * 40) + 0.5), 128, 512)
		if view.gui.CanvasSize.X ~= px then
			view.gui.CanvasSize = Vector2.new(px, px)
		end
		view.canvas.Size = V3(W, Lu, THICK)
		view.canvas.CFrame = CFrame.fromMatrix(center + n * (CONFIG.SurfaceOffset - THICK * 0.5), -v, -u)
		if holdHidden then
			Silhouette.hide(info) -- the start-up pause shows everything at once afterwards
			return nil
		elseif not view.shown then
			view.shown = true
			view.canvas.Parent = holderModel()
			view.gui.Enabled = true
		end
		info.silWhy = "shown"
		-- the polygons leave this floor plane to the silhouette
		local plane = info.silPlaneT or {}
		info.silPlaneT = plane
		plane.n, plane.d = n, F:Dot(n)
		return string.format("%.3f,%.3f,%.3f,%.3f", n.X, n.Y, n.Z, plane.d)
	end
end

----------------------------------------------------------------------------------------------------
-- Part registry
----------------------------------------------------------------------------------------------------
do
	local humanoidModels = setmetatable({}, {__mode = "k"})

	local function characterModelOf(part)
		local inst = part.Parent
		while inst and inst ~= Workspace do
			if inst:IsA("Model") then
				local has = humanoidModels[inst]
				if has == nil then
					has = inst:FindFirstChildOfClass("Humanoid") ~= nil
					humanoidModels[inst] = has
				end
				if has then
					return inst
				end
			end
			inst = inst.Parent
		end
		return nil
	end

	local function isIgnored(part)
		local attr = CONFIG.IgnoreAttribute
		if not attr or attr == "" then
			return false
		end
		local inst = part
		while inst and inst ~= Workspace do
			if inst:GetAttribute(attr) then
				return true
			end
			inst = inst.Parent
		end
		return false
	end

	-- Decides whether a part casts and / or receives shadows.
	local function evaluate(state)
		local part = state.part
		local size = part.Size
		local t = part.Transparency
		if not state.character then
			-- a part a game hides on this screen only (a roof over the player, say) is gone here too
			local okLtm, ltm = pcall(function()
				return part.LocalTransparencyModifier
			end)
			if okLtm and type(ltm) == "number" and ltm > t then
				t = t + (1 - t) * ltm
			end
		end
		-- ForceField parts are see-through effects: Roblox gives them no shadow either
		local visible = t < 0.98 and max(size.X, size.Y, size.Z) >= CONFIG.MinPartSize and not state.ignored
			and part.Material ~= Enum.Material.ForceField
		-- glowing (Neon) parts give off their own light: shadows don't darken them
		local glow = CONFIG.GlowingPartsStayLit and part.Material == Enum.Material.Neon
		state.glow = glow
		state.isReceiver = visible and not glow
		local caster = visible and (state.castShadow or not CONFIG.RespectCastShadow)
		if caster and state.character and not CONFIG.CharacterShadows then
			caster = false
		end
		if caster and state.accessory and not CONFIG.AccessoryShadows then
			caster = false
		end
		-- layered clothing (a 3D jacket, pants, shoes) only takes its shape on the body: its own
		-- mesh would cast a shapeless blob, so the body under it casts the shadow instead
		state.layered = state.accessory == true and part:FindFirstChildOfClass("WrapLayer") ~= nil
		if caster and state.layered then
			caster = false
		end
		state.tint = false
		if caster and t > CONFIG.OpaqueThreshold then
			if CONFIG.TransparentShadows then
				local c = part.Color
				state.tint = Color3.new(c.R * 0.55, c.G * 0.55, c.B * 0.55)
			else
				caster = false
			end
		end
		state.isCaster = caster
	end

	markDirty = function(state)
		state.dirty = true
		local ch = state.chunk
		if ch then
			ch.needsScan = true
			ch.rescan = true
		end
	end

	local function markUrgent(state)
		markDirty(state)
		if not state.urgent then
			state.urgent = true
			qpush(urgentQ, state)
		end
	end

	-- Everything that drew a shadow on this part has to redraw.
	markDependentsDirty = function(state)
		if Lamps.active and not state.character and not state.dynamic then
			Lamps.partMoved(state.part.Position)
		end
		-- faces of parts next to it it was hiding can be seen again
		local hides = state.hides
		if hides then
			state.hides = nil
			for n in pairs(hides) do
				n.hidFaces = nil
				if not n.dead and n.isReceiver and not n.dynamic then
					queueUpstream(n)
				end
			end
		end
		local deps = state.dependents
		if not deps then
			return
		end
		state.dependents = nil
		for rec in pairs(deps) do
			local owner = rec.owner
			if owner and not owner.dead and owner.part then
				markUrgent(owner)
			end
		end
	end

	addToChunk = function(state)
		if state.chunk or state.dynamic or not state.isCaster then
			return
		end
		local pos = state.part.Position
		local size = CONFIG.ChunkSize
		local ix, iy, iz = floor(pos.X / size), floor(pos.Y / size), floor(pos.Z / size)
		local key = cellKey(ix, iy, iz)
		local ch = chunks[key]
		if not ch then
			ch = {key = key, center = V3((ix + 0.5) * size, (iy + 0.5) * size, (iz + 0.5) * size), list = {},
				active = false, lod = 0, needsScan = true, cursor = 1, rescan = false, dist = 0, reach = size * 0.87}
			chunks[key] = ch
			refreshSoon = true
		end
		-- big parts reach far outside their chunk: keep the chunk loaded while any of it is near
		local reach = (pos - ch.center).Magnitude + state.part.Size.Magnitude * 0.5
		if reach > ch.reach then
			ch.reach = reach
		end
		local list = ch.list
		list[#list + 1] = state
		state.chunk = ch
		state.chunkIndex = #list
		if initialScanDone then
			markUrgent(state) -- a part that just appeared or came to rest: shadow right away
		else
			markDirty(state) -- first load goes chunk by chunk, nearest first
		end
	end

	removeFromChunk = function(state)
		local ch = state.chunk
		if not ch then
			return
		end
		local list = ch.list
		local i = state.chunkIndex
		local last = list[#list]
		list[i] = last
		last.chunkIndex = i
		list[#list] = nil
		if i < ch.cursor then
			ch.rescan = true -- an unscanned part moved behind the scan cursor
		end
		state.chunk = nil
		state.chunkIndex = nil
		if state.casterRec and state.casterRec.pool == "static" then
			dropRecord(state.casterRec)
			state.casterRec = nil
		end
		if #list == 0 then
			chunks[ch.key] = nil
		end
	end

	queueUpstream = function(state)
		if not state.upstreamQueued then
			state.upstreamQueued = true
			qpush(upstreamQ, state)
		end
	end

	function register(part)
		if states[part] or not alive then
			return
		end
		if part:IsA("Terrain") or part:IsA("NegateOperation") then
			return
		end
		local parent = part.Parent
		if parent == nil or Render.owns(part) or (parent == MeshProbe.model and parent ~= nil)
			or (Silhouette.holder ~= nil and part:IsDescendantOf(Silhouette.holder)) then
			return
		end
		if not part:IsDescendantOf(Workspace) then
			return
		end
		local camera = Workspace.CurrentCamera
		if camera and part:IsDescendantOf(camera) then
			return
		end
		nextStateId += 1
		local state = {
			part = part,
			id = nextStateId,
			-- Direct style: where shadows overlap, the bigger part's stays whole and the smaller one's
			-- is cut around it (fewer, simpler pieces). Fixed for good, so the order never changes.
			order = -part.Size.Magnitude,
			shapeVersion = 0,
			cfVersion = 0,
			castShadow = part.CastShadow,
			ignored = isIgnored(part),
			lastCF = part.CFrame,
			lastSize = part.Size,
			lastT = part.Transparency,
			lastMove = 0,
			dynamic = false,
			dirty = true,
		}
		local model = characterModelOf(part)
		if model then
			state.character = model
			state.accessory = parent:IsA("Accoutrement")
			state.castShadow = CharShadow.original(part) -- (not what DynamicShadows set)
		end
		evaluate(state)
		states[part] = state
		stats.parts += 1
		if model then
			state.dynamic = true
			state.alwaysDynamic = true
			local info = characters[model]
			if not info then
				info = {model = model, members = {}, isLocal = false, dist = 0, sortDist = 0}
				characters[model] = info
				newCharacter = true -- read what it's wearing right away
			end
			info.members[#info.members + 1] = state
			state.charInfo = info
		else
			state.conn = part.Changed:Connect(function(prop)
				onPartChanged(state, prop)
			end)
			if not part.Anchored then
				physList[#physList + 1] = state
				state.inPhys = true
			end
			addToChunk(state)
			NoQuery.update(state)
			LightGrid.update(state)
			if initialScanDone and state.isReceiver then
				queueUpstream(state)
			end
		end
	end

	function unregister(state)
		NoQuery.remove(state.part)
		LightGrid.remove(state)
		if state.dead then
			return
		end
		state.dead = true
		states[state.part] = nil
		stats.parts -= 1
		if state.conn then
			state.conn:Disconnect()
			state.conn = nil
		end
		if state.casterRec then
			dropRecord(state.casterRec)
			state.casterRec = nil
		end
		if state.recvRec then
			dropRecord(state.recvRec)
			state.recvRec = nil
		end
		removeFromChunk(state)
		dynamicStates[state] = nil
		markDependentsDirty(state)
		BodyShade.drop(state)
		if state.character then
			CharShadow.show(state.part) -- (Roblox's shadow back on, wherever it goes now)
		end
		local info = state.charInfo
		if info then
			local members = info.members
			for i = #members, 1, -1 do
				if members[i] == state then
					table.remove(members, i)
					break
				end
			end
			if #members == 0 then
				dropRecord(info.casterRec)
				info.casterRec = nil
				dropRecord(info.recvRec)
				info.recvRec = nil
				Silhouette.drop(info)
				BodyShade.forget(info)
				characters[info.model] = nil
			end
		end
	end

	local function becomeDynamic(state)
		if state.dynamic then
			return
		end
		state.dynamic = true
		dynamicStates[state] = true
		removeFromChunk(state)
		NoQuery.remove(state.part)
		LightGrid.remove(state)
		markDependentsDirty(state)
	end

	local function becomeStatic(state)
		if not state.dynamic or state.alwaysDynamic then
			return
		end
		state.dynamic = false
		dynamicStates[state] = nil
		if state.casterRec then
			dropRecord(state.casterRec)
			state.casterRec = nil
		end
		if state.recvRec then
			dropRecord(state.recvRec)
			state.recvRec = nil
		end
		state.lastCF = state.part.CFrame
		addToChunk(state)
		NoQuery.update(state)
		LightGrid.update(state)
		if state.isReceiver then
			queueUpstream(state)
		end
	end

	local function onMoved(state, now)
		state.cfVersion += 1
		state.lastMove = now
		if not state.dynamic then
			becomeDynamic(state)
		end
	end

	-- The part's size, shape, mesh, transparency or CastShadow changed.
	onShapeChanged = function(state)
		state.shapeVersion += 1
		state.geom = nil
		evaluate(state)
		if state.charInfo then
			state.charInfo.dirty = true
		end
		if state.dynamic then
			return
		end
		NoQuery.update(state)
		LightGrid.update(state)
		if state.isCaster and not state.chunk then
			addToChunk(state)
		elseif not state.isCaster and state.chunk then
			removeFromChunk(state)
		end
		if state.chunk then
			markUrgent(state)
		end
		markDependentsDirty(state)
		if state.isReceiver then
			queueUpstream(state)
		end
	end

	local MOVE_PROPS = {CFrame = true, Position = true, Orientation = true, Rotation = true}
	local SHAPE_PROPS = {Size = true, Shape = true, MeshId = true, MeshContent = true}
	local LOOK_PROPS = {Transparency = true, CastShadow = true, Color = true, Material = true,
		LocalTransparencyModifier = true, CanQuery = true}

	onPartChanged = function(state, prop)
		if state.dead then
			return
		end
		if MOVE_PROPS[prop] then
			state.chMove = true
		elseif SHAPE_PROPS[prop] then
			state.chShape = true
		elseif LOOK_PROPS[prop] then
			if prop == "Color" and not state.tint then
				return
			end
			state.chLook = true
		elseif prop == "Anchored" then
			state.chAnchor = true
		else
			return
		end
		if not state.changeQueued then
			state.changeQueued = true
			qpush(changeQ, state)
		end
	end

	function processChanges(now)
		while true do
			local st = qpop(changeQ)
			if not st then
				return
			end
			st.changeQueued = false
			if not st.dead then
				if st.chAnchor then
					st.chAnchor = false
					if not st.part.Anchored and not st.inPhys then
						physList[#physList + 1] = st
						st.inPhys = true
					end
				end
				if st.chShape or st.chLook then
					if st.chLook then
						st.castShadow = st.part.CastShadow
					end
					st.chShape, st.chLook = false, false
					onShapeChanged(st)
				end
				if st.chMove then
					st.chMove = false
					local cf = st.part.CFrame
					if not cf:FuzzyEq(st.lastCF, 1e-3) then
						st.lastCF = cf
						onMoved(st, now)
					end
				end
			end
		end
	end

	function processRemovals()
		while true do
			local st = qpop(removeQ)
			if not st then
				return
			end
			st.removeQueued = false
			if not st.dead then
				local part = st.part
				unregister(st)
				if part.Parent and part:IsDescendantOf(Workspace) then
					qpush(addQ, part) -- only moved somewhere else inside the workspace
				end
			end
		end
	end

	function processAdds(deadline, limit)
		local count = 0
		while count < limit do
			local part = qpop(addQ)
			if not part then
				initialScanDone = true
				return
			end
			if not states[part] and part:IsA("BasePart") and part.Parent ~= nil
				and not (next(Render.baked.roots) ~= nil and Render.baked.owns(part)) then
				register(part)
				if CONFIG.AmbientZones then
					Ambient.consider(part)
				end
				local st = states[part]
				if stats.loaded and CONFIG.NewMapBoost and st and not st.character and part.Anchored then
					-- lots of still parts arriving at once after the first load: a new map (the
					-- next round's) is loading in - it loads like the first one did
					local now = clock()
					if now - stats.burstAt > CONFIG.NewMapSeconds then
						stats.burstAt, stats.burst = now, 0
					end
					stats.burst += 1
					if stats.burst >= CONFIG.NewMapParts then
						stats.loaded = false
						stats.loadStart = now
						stats.newMaps += 1
						stats.burst = 0
						stats.counterReset = true -- (the loading counter starts over)
					end
				end
			elseif part:IsA("Light") then
				Lamps.track(part)
				if enabled then
					Lamps.restyle(part, true)
				end
			elseif part:IsA("Model") then
				Render.baked.consider(part)
			end
			count += 1
			if count % 200 == 0 and clock() > deadline then
				return
			end
		end
	end

	-- A Humanoid appeared in / left a model: register its parts again as character / map parts.
	function processCharacterChanges()
		while true do
			local model = qpop(charQ)
			if not model then
				return
			end
			humanoidModels[model] = nil
			if model.Parent then
				for _, d in ipairs(model:GetDescendants()) do
					if d:IsA("BasePart") then
						local st = states[d]
						if st then
							unregister(st)
						end
						qpush(addQ, d)
					end
				end
			end
		end
	end

	-- Avatar outlines that arrived: redraw the parts that were waiting for them.
	function processProbeReady()
		while true do
			local entry = qpop(MeshProbe.ready)
			if not entry then
				return
			end
			local users = entry.users
			entry.users = setmetatable({}, {__mode = "k"})
			for st in pairs(users) do
				if not st.dead then
					onShapeChanged(st)
				end
			end
		end
	end

	function processMeshReady()
		while true do
			local entry = qpop(MeshData.ready)
			if not entry then
				return
			end
			local users = entry.users
			entry.users = nil
			if users then
				for st in pairs(users) do
					if not st.dead then
						onShapeChanged(st)
					end
				end
			end
		end
	end

	local function boxLightBounds(cf, size)
		local a, b, L = Light.a, Light.b, Light.L
		local r, u, l = cf.RightVector * (size.X * 0.5), cf.UpVector * (size.Y * 0.5), cf.LookVector * (size.Z * 0.5)
		local p = cf.Position
		local ca, cb, cl = p:Dot(a), p:Dot(b), p:Dot(L)
		local ea = abs(r:Dot(a)) + abs(u:Dot(a)) + abs(l:Dot(a))
		local eb = abs(r:Dot(b)) + abs(u:Dot(b)) + abs(l:Dot(b))
		local el = abs(r:Dot(L)) + abs(u:Dot(L)) + abs(l:Dot(L))
		return ca - ea, ca + ea, cb - eb, cb + eb, cl - el, cl + el
	end

	-- A new still surface appeared: casters above it have to include it.
	function processUpstream(deadline)
		while clock() < deadline do
			local st = qpop(upstreamQ)
			if not st then
				return
			end
			st.upstreamQueued = false
			if not st.dead and st.isReceiver and not st.dynamic and Light.valid then
				local part = st.part
				local x0, x1, y0, y1, z0, z1 = boxLightBounds(part.CFrame, part.Size)
				local parts = LightGrid.query(x0 - MARGIN, x1 + MARGIN, y0 - MARGIN, y1 + MARGIN,
					z0 - CONFIG.MaxShadowLength - 1, z1 + MARGIN)
				for i = 1, #parts do
					local c = parts[i]
					if c and c ~= st and c.chunk then
						markDirty(c)
					end
				end
			end
		end
	end

	function pollPhysics(now)
		for st in pairs(dynamicStates) do
			if not st.dead then
				local part = st.part
				if not part.Anchored then
					local cf = part.CFrame
					if not cf:FuzzyEq(st.lastCF, 5e-3) then
						st.lastCF = cf
						st.cfVersion += 1
						st.lastMove = now
					end
				end
				if now - st.lastMove > CONFIG.RestTime then
					becomeStatic(st)
				end
			end
		end
		local n = #physList
		if n == 0 then
			return
		end
		local budget = min(CONFIG.PollPerFrame, n)
		local i = physCursor
		local checked = 0
		while checked < budget and n > 0 do
			if i > n then
				i = 1
			end
			local st = physList[i]
			if st.dead or st.part.Anchored then
				physList[i] = physList[n]
				physList[n] = nil
				n -= 1
				st.inPhys = false
			else
				if not st.dynamic then
					local cf = st.part.CFrame
					if not cf:FuzzyEq(st.lastCF, 5e-3) then
						st.lastCF = cf
						onMoved(st, now)
					end
				end
				i += 1
			end
			checked += 1
		end
		physCursor = i
	end

	-- Body parts a layered-clothing accessory covers, by its AccessoryType: their dark side has to
	-- reach out past the clothing. (Sleeves are taken to stop at the elbow, legs to go all the way.)
	local TOP = {"UpperTorso", "LowerTorso", "Torso", "LeftUpperArm", "RightUpperArm"}
	local LEGS = {"LowerTorso", "LeftUpperLeg", "RightUpperLeg", "LeftLowerLeg", "RightLowerLeg", "Left Leg", "Right Leg"}
	local COVERS = {
		TShirt = TOP, Shirt = TOP, Jacket = TOP, Sweater = TOP,
		Pants = LEGS, DressSkirt = LEGS, Shorts = {"LowerTorso", "LeftUpperLeg", "RightUpperLeg"},
		LeftShoe = {"LeftFoot"}, RightShoe = {"RightFoot"},
	}

	-- Which of a player's limbs come from a package, from their avatar (asked once per player, in
	-- the background): the others are the default blocky body. false: couldn't be asked.
	local appearance = {}
	local asking = {}
	local LIMB_TYPES = {Torso = true, LeftArm = true, RightArm = true, LeftLeg = true, RightLeg = true}
	local LIMB_ORDER = {"Torso", "LeftArm", "RightArm", "LeftLeg", "RightLeg"}
	local function packagesOf(model)
		local player = Players:GetPlayerFromCharacter(model)
		if not player then
			return nil
		end
		local id = player.UserId
		local known = appearance[id]
		if known ~= nil then
			return known or nil
		end
		if not asking[id] then
			asking[id] = true
			task.spawn(function()
				local ok, data = pcall(function()
					return Players:GetCharacterAppearanceInfoAsync(id)
				end)
				local set = false
				if ok and type(data) == "table" and type(data.assets) == "table" then
					set = {}
					for _, asset in ipairs(data.assets) do
						local kind = type(asset) == "table" and asset.assetType
						local name = type(kind) == "table" and kind.name
						if LIMB_TYPES[name] then
							set[name] = true
						end
					end
				end
				appearance[id] = set
				newCharacter = true -- (read the bodies again)
			end)
		end
		return nil
	end

	-- What the avatar is wearing: R6 package meshes (CharacterMesh), packages on R15 limbs, and the
	-- body parts under layered clothing. (Not the HumanoidDescription: its body part ids aren't
	-- sent to players' computers, so there they always read 0.)
	local function readBody(model)
		local meshes, covered, sig = nil, nil, ""
		for _, child in ipairs(model:GetChildren()) do
			if child:IsA("CharacterMesh") then
				meshes = meshes or {}
				local name = child.BodyPart.Name
				meshes[name] = child.MeshId
				sig = sig .. name .. tostring(child.MeshId) .. ","
			elseif child:IsA("Accessory") then
				local handle = child:FindFirstChild("Handle")
				if handle and handle:FindFirstChildOfClass("WrapLayer") then
					local ok, kind = pcall(function()
						return child.AccessoryType.Name
					end)
					kind = ok and kind or "Unknown"
					sig = sig .. "w" .. kind .. ","
					local list = COVERS[kind]
					if list then
						covered = covered or {}
						for _, name in ipairs(list) do
							covered[name] = true
						end
					end
				end
			end
		end
		local packages = packagesOf(model)
		if packages then
			sig = sig .. "|p"
			for _, name in ipairs(LIMB_ORDER) do
				if packages[name] then
					sig = sig .. name .. ","
				end
			end
		end
		return meshes, covered, sig, packages
	end

	-- What a player's part gets its shape from besides its size: a MeshPart's mesh, a Part's shape,
	-- its mesh object and that mesh's settings. (A script that makes avatars blocky swaps or edits
	-- these; players' parts aren't watched for changes like the map's, so they're compared here.)
	local function partLook(part)
		local look = part.ClassName
		if part:IsA("MeshPart") then
			-- (both: an executor's script may set either one)
			local content = part.MeshContent
			local okId, id = pcall(function()
				return part.MeshId
			end)
			look = tostring(content and content.Uri) .. "|" .. tostring(okId and id)
		elseif part:IsA("Part") then
			look = part.Shape.Name
		end
		local mesh = part:FindFirstChildWhichIsA("DataModelMesh")
		if mesh then
			look = look .. "|" .. mesh.ClassName .. tostring(mesh.Scale) .. tostring(mesh.Offset)
			if mesh:IsA("SpecialMesh") then
				look = look .. mesh.MeshType.Name .. mesh.MeshId
			end
		end
		return look
	end

	function refreshCharacters()
		for model, info in pairs(characters) do
			info.isLocal = LocalPlayer ~= nil and LocalPlayer.Character == model
			local meshes, covered, sig, packages = readBody(model)
			local bodyChanged = sig ~= info.bodySig
			if bodyChanged then
				info.bodySig, info.charMeshes, info.covered, info.packages = sig, meshes, covered, packages
				info.dirty = true
			end
			for _, st in ipairs(info.members) do
				local part = st.part
				st.covered = covered ~= nil and covered[part.Name] == true
				local size, t = part.Size, part.Transparency
				local okLook, look = pcall(partLook, part)
				if not okLook then
					look = st.lastLook
				end
				if bodyChanged or size ~= st.lastSize or t ~= st.lastT or look ~= st.lastLook then
					st.lastSize, st.lastT, st.lastLook = size, t, look
					st.shapeVersion += 1
					st.geom = nil
					st.castShadow = CharShadow.original(part)
					evaluate(st)
					info.dirty = true
				end
				if info.engineOff and part.CastShadow then
					-- (DynamicShadows: the game switched its Roblox shadow back on)
					CharShadow.hide(part)
					if st.castShadow ~= true then
						st.castShadow = true
						evaluate(st)
						info.dirty = true
					end
				end
			end
		end
	end
end

----------------------------------------------------------------------------------------------------
-- Ambient light, localized: Roblox has one ambient light for the whole game, so a dark room is as
-- bright as the outdoors. While the camera is inside an ambient zone (AmbientZones) - or under a
-- roof (IndoorAmbient) - the ambient light fades over to that place's own, and back outside.
----------------------------------------------------------------------------------------------------
do
	local PROPS = {"Ambient", "OutdoorAmbient", "Brightness", "ExposureCompensation"}
	local zones = setmetatable({}, {__mode = "k"})
	local base = nil      -- the game's own values (kept up to date when the game changes them)
	local given = nil     -- what the script set last (nil: it hasn't touched anything)
	local current = nil
	local target = nil
	local fade = nil      -- {from = values, to = values, at = time}: the fade under way
	local lastCheck = -1
	local roofParams = RaycastParams.new()
	roofParams.FilterType = Enum.RaycastFilterType.Exclude
	local UP = {V3(0, 1, 0), V3(0.42, 0.9, 0), V3(-0.21, 0.9, 0.36), V3(-0.21, 0.9, -0.36)}

	local function read()
		local t = {}
		for _, k in ipairs(PROPS) do
			t[k] = Lighting[k]
		end
		return t
	end

	-- a part that came into the game: an ambient zone? (tagged ones: see Ambient.start)
	function Ambient.consider(part)
		if part:GetAttribute("AmbientZone") == true then
			zones[part] = true
		end
	end

	function Ambient.start()
		if not CONFIG.AmbientZones then
			return
		end
		pcall(function()
			local tags = game:GetService("CollectionService")
			for _, part in ipairs(tags:GetTagged("AmbientZone")) do
				if part:IsA("BasePart") then
					zones[part] = true
				end
			end
			connect(tags:GetInstanceAddedSignal("AmbientZone"), function(part)
				if part:IsA("BasePart") then
					zones[part] = true
				end
			end)
		end)
	end

	-- most of the sky above the camera hidden by something solid: indoors
	local function underRoof(pos)
		local skip = {}
		for _, layer in pairs(Render.layers) do
			skip[#skip + 1] = layer.model
		end
		local char = LocalPlayer and LocalPlayer.Character
		if char then
			skip[#skip + 1] = char
		end
		roofParams.FilterDescendantsInstances = skip
		local hits = 0
		for i = 1, #UP do
			local hit = Workspace:Raycast(pos, UP[i] * CONFIG.IndoorRoofHeight, roofParams)
			if hit and hit.Instance.Transparency < 0.5 then
				hits += 1
			end
		end
		return hits >= 3
	end

	local function zoneAt(pos)
		local best, bestVol = nil, huge
		for part in pairs(zones) do
			if part.Parent == nil then
				zones[part] = nil
			else
				local p, h = part.CFrame:PointToObjectSpace(pos), part.Size * 0.5
				if abs(p.X) <= h.X and abs(p.Y) <= h.Y and abs(p.Z) <= h.Z then
					local vol = h.X * h.Y * h.Z
					if vol < bestVol then
						best, bestVol = part, vol
					end
				end
			end
		end
		return best
	end

	function Ambient.update(now, dt, camPos)
		if not CONFIG.AmbientZones and typeof(CONFIG.IndoorAmbient) ~= "Color3" then
			return
		end
		if given then
			-- a value that isn't what the script set was changed by the game: its own value now
			for _, k in ipairs(PROPS) do
				local v = Lighting[k]
				if v ~= given[k] then
					base[k], current[k], given[k] = v, v, v
				end
			end
		else
			base = read()
		end
		if now - lastCheck > 0.25 then
			lastCheck = now
			target = nil
			local zone = zoneAt(camPos)
			if zone then
				target = {}
				for _, k in ipairs(PROPS) do
					local v = zone:GetAttribute(k)
					target[k] = typeof(v) == typeof(base[k]) and v or base[k]
				end
			elseif typeof(CONFIG.IndoorAmbient) == "Color3" and underRoof(camPos) then
				local out = CONFIG.IndoorOutdoorAmbient
				target = {Ambient = CONFIG.IndoorAmbient,
					OutdoorAmbient = typeof(out) == "Color3" and out or CONFIG.IndoorAmbient,
					Brightness = base.Brightness, ExposureCompensation = base.ExposureCompensation}
			end
		end
		local want = target or base
		if not given and not target then
			return -- nothing to do: the game's own light, untouched
		end
		current = current or read()
		local changed = fade == nil
		for _, name in ipairs(PROPS) do
			changed = changed or fade.to[name] ~= want[name]
		end
		if changed then
			fade = {from = table.clone(current), to = table.clone(want), at = now}
		end
		-- over AmbientFadeTime seconds, easing in and out
		local t = min(1, (now - fade.at) / max(CONFIG.AmbientFadeTime, 0.01))
		t = t * t * (3 - 2 * t)
		local same = true
		for _, name in ipairs(PROPS) do
			local a, b = fade.from[name], fade.to[name]
			local v = b
			if t < 1 and a ~= b then
				v = typeof(a) == "Color3" and a:Lerp(b, t) or a + (b - a) * t
			end
			same = same and v == want[name]
			if v ~= current[name] then
				current[name] = v
				pcall(function()
					Lighting[name] = v
				end)
			end
		end
		given = read()
		if same and not target then
			given, current, fade = nil, nil, nil -- back to the game's own light: hands off again
		end
	end

	function Ambient.restore()
		if given and base then
			for _, k in ipairs(PROPS) do
				pcall(function()
					Lighting[k] = base[k]
				end)
			end
		end
		given, current, target, fade = nil, nil, nil, nil
	end
end

----------------------------------------------------------------------------------------------------
-- Diagnostics (ShowDiagnostics): a small box in the corner saying what the script sees - your
-- avatar, how its dark sides and floor shadow are drawn, errors - to screenshot when something
-- looks wrong.
----------------------------------------------------------------------------------------------------
local Diagnostics = {gui = nil, label = nil, last = 0, lastCount = -100, highlights = 0}
do
	local function countHighlights()
		local n = 0
		local roots = {Workspace}
		local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if pg then
			roots[2] = pg
		end
		for _, root in ipairs(roots) do
			for _, d in ipairs(root:GetDescendants()) do
				if d:IsA("Highlight") then
					n += 1
				end
			end
		end
		return n
	end

	local function makeLabel()
		local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if not pg then
			return nil
		end
		local gui = Instance.new("ScreenGui")
		gui.Name = "StencilShadowsDiagnostics"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 1000
		local label = Instance.new("TextLabel")
		label.Name = "Info"
		label.Size = UDim2.fromOffset(360, 170)
		label.Position = UDim2.fromOffset(8, 64)
		label.BackgroundColor3 = Color3.new(0, 0, 0)
		label.BackgroundTransparency = 0.35
		label.BorderSizePixel = 0
		label.TextColor3 = Color3.new(1, 1, 1)
		label.TextXAlignment = Enum.TextXAlignment.Left
		label.TextYAlignment = Enum.TextYAlignment.Top
		label.Font = Enum.Font.Code
		label.TextSize = 11
		label.TextWrapped = true
		label.Text = ""
		label.Parent = gui
		gui.Parent = pg
		Diagnostics.gui, Diagnostics.label = gui, label
		return label
	end

	local function avatarLines(lines, info)
		local blocks, meshes, covered, copies, layered = 0, 0, 0, 0, 0
		local head = "none found"
		for _, st in ipairs(info.members) do
			if not st.dead then
				if st.shadeKind == "box" then
					blocks += 1
				elseif st.shadeKind then
					meshes += 1
				end
				if st.covered then
					covered += 1
				end
				if st.layered then
					layered += 1
				end
				local copy = st.shadeCopy
				if copy and copy.Parent then
					copies += 1
				end
				if st.part.Name == "Head" and not st.accessory then
					head = st.classicHead and "classic (dark side in facet steps)"
						or (st.polyReceive and st.shadeKind ~= "box" and "mesh (copy, takes shadows on a shell)")
						or (st.shadeKind == "mesh" and "mesh (copy)" or tostring(st.shadeKind))
				end
			end
		end
		lines[#lines + 1] = string.format("you: %d parts - %d blocks, %d round/mesh; layered clothing: %d",
			#info.members, blocks, meshes, layered)
		lines[#lines + 1] = "head: " .. head
		lines[#lines + 1] = string.format("dark sides: %d copies shown%s%s", copies,
			covered > 0 and string.format(" (%d under clothing)", covered) or "",
			info.fullShade and " - fully in shade" or "")
		local why = CONFIG.ExactSilhouettes and info.silWhy or "switched off"
		lines[#lines + 1] = "floor shadow: " .. (why == "shown" and "exact silhouette"
			or ("outline polygons (silhouette: " .. tostring(why or "not checked yet") .. ")"))
	end

	function Diagnostics.update(now)
		if not CONFIG.ShowDiagnostics or now - Diagnostics.last < 0.5 then
			return
		end
		Diagnostics.last = now
		local label = Diagnostics.label
		if label == nil or label.Parent == nil or label.Parent.Parent == nil then
			label = makeLabel()
			if not label then
				return
			end
		end
		if now - Diagnostics.lastCount > 5 then
			Diagnostics.lastCount = now
			local ok, n = pcall(countHighlights)
			Diagnostics.highlights = ok and n or -1
		end
		local lines = {}
		lines[1] = string.format("Stencil shadows %s | %s style | drawn with %s%s", CONFIG.DynamicLights and "2013" or "2008",
			CONFIG.RenderStyle, Render.meshOk and "EditableMesh" or "parts",
			CONFIG.DynamicShadows and " | map: Roblox's shadows" or "")
		if Light.gameOff then
			lines[2] = "sun: off - this game has its shadows switched off (FollowGameShadows)"
		elseif not Light.valid then
			lines[2] = "sun: below the horizon - no shadows"
		else
			local d = Light.dir
			lines[2] = string.format("sun: on, toward (%.2f, %.2f, %.2f)", d.X, d.Y, d.Z)
		end
		local char = LocalPlayer and LocalPlayer.Character
		local info = char and characters[char]
		if info then
			avatarLines(lines, info)
		else
			lines[#lines + 1] = "you: no character found"
		end
		if stats.loaded then
			lines[#lines + 1] = string.format("loading: complete (%s)", wholeMap and "the whole map" or "the area around you")
		else
			local share, done, total = Diagnostics.progress()
			lines[#lines + 1] = string.format("loading: %d%%%s%s", math.floor(share * 100),
				done and string.format(" (%s of %s parts)", Diagnostics.commas(done), Diagnostics.commas(total)) or "",
				wholeMap and ", whole map" or "")
		end
		lines[#lines + 1] = string.format("shadow parts: %d | Highlights in the game: %d (Roblox draws 31)",
			stats.wedges, Diagnostics.highlights)
		lines[#lines + 1] = string.format("errors: %d%s", errorCount,
			stats.lastError and (" - last: " .. string.sub(stats.lastError, 1, 120)) or "")
		label.Text = table.concat(lines, "\n")
	end

	-- A short on-screen notice (once), for things the player should know about. (hint: extra
	-- words for the output window only; news: good news, printed rather than warned; ask: a
	-- function that gets "Yes" or "No" - the notice then has those two buttons)
	local told = {}
	function Diagnostics.notifyOnce(key, text, hint, news, ask)
		if told[key] then
			return
		end
		told[key] = true
		local line = "[StencilShadows] " .. text .. (hint and (" " .. hint) or "")
		if news then
			print(line)
		else
			warn(line)
		end
		local payload = {Title = "Stencil Shadows", Text = text, Duration = ask and 30 or 10}
		if ask then
			local answer = Instance.new("BindableFunction")
			answer.OnInvoke = function(choice)
				ask(choice)
			end
			payload.Button1, payload.Button2, payload.Callback = "Yes", "No", answer
		end
		-- (SetCore can refuse while the game is still starting up: tried again a few times)
		task.spawn(function()
			for _ = 1, 10 do
				local ok = pcall(function()
					game:GetService("StarterGui"):SetCore("SendNotification", payload)
				end)
				if ok or not alive then
					return
				end
				task.wait(1)
			end
		end)
	end

	-- How far loading has got: the share done (0..1), parts done, parts in all. First the map's
	-- parts are read (the first tenth), then their shadows are built (the rest).
	function Diagnostics.progress()
		if not initialScanDone then
			local total = max(addQ.tail, 1)
			local done = math.clamp(addQ.head - 1, 0, total)
			return 0.1 * done / total, nil, nil
		end
		local done, total = 0, 0
		for _, ch in pairs(chunks) do
			if ch.active then
				local lod = ch.lod
				for _, st in ipairs(ch.list) do
					if st.isCaster and not st.dead and not st.dynamic then
						total += 1
						local rec = st.casterRec
						-- (a part that failed for good counts as done, or it would never get there)
						if (st.fails or 0) >= 4 or (rec and not st.dirty and rec.lightVersion == Light.version
							and (rec.lod == lod or rec.lodDep == false)) then
							done += 1
						end
					end
				end
			end
		end
		return 0.1 + 0.9 * (total > 0 and done / total or 1), done, total
	end

	-- 1234567 -> "1,234,567"
	local function commas(n)
		local s = tostring(math.floor(n))
		local sign = ""
		if string.sub(s, 1, 1) == "-" then
			sign, s = "-", string.sub(s, 2)
		end
		local out = ""
		while #s > 3 do
			out = "," .. string.sub(s, -3) .. out
			s = string.sub(s, 1, #s - 3)
		end
		return sign .. s .. out
	end
	Diagnostics.commas = commas

	-- The loading counter: a box like Roblox's own notifications, on the right of the screen (above
	-- the jump button on phones) - "Loading shadows... 63%", how many parts are done, a bar, and a
	-- Hide button - while the map loads. It slides away once everything is built, or when hidden.
	local counter = {gui = nil, last = -1, best = -1, bestAt = 0, dismissed = false}
	local touch = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled
	local SHOWN = touch and UDim2.new(1, -16, 1, -190) or UDim2.new(1, -16, 1, -16)
	local AWAY = touch and UDim2.new(1, 300, 1, -190) or UDim2.new(1, 300, 1, -16)

	local function slide(box, to, done)
		local ok = pcall(function()
			local tween = game:GetService("TweenService"):Create(box,
				TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {Position = to})
			if done then
				tween.Completed:Connect(done)
			end
			tween:Play()
		end)
		if not ok then
			box.Position = to
			if done then
				done()
			end
		end
	end

	local function text(parent, name, y, size, font, color)
		local l = Instance.new("TextLabel")
		l.Name = name
		l.BackgroundTransparency = 1
		l.Position = UDim2.fromOffset(12, y)
		l.Size = UDim2.new(1, -24, 0, size + 4)
		l.Font = font
		l.TextSize = size
		l.TextColor3 = color
		l.TextXAlignment = Enum.TextXAlignment.Left
		l.TextTruncate = Enum.TextTruncate.AtEnd
		l.Text = ""
		l.Parent = parent
		return l
	end

	local function counterBox()
		local gui = counter.gui
		if gui and gui.Parent then
			return counter
		end
		local pg = LocalPlayer and LocalPlayer:FindFirstChildOfClass("PlayerGui")
		if not pg then
			return nil
		end
		if gui then
			pcall(gui.Destroy, gui)
		end
		gui = Instance.new("ScreenGui")
		gui.Name = "StencilShadowsLoading"
		gui.ResetOnSpawn = false
		gui.DisplayOrder = 999
		local box = Instance.new("Frame")
		box.Name = "Counter"
		box.AnchorPoint = Vector2.new(1, 1)
		box.Position = AWAY
		box.Size = UDim2.fromOffset(260, 112)
		box.BackgroundColor3 = Color3.fromRGB(28, 30, 33)
		box.BackgroundTransparency = 0.15
		box.BorderSizePixel = 0
		box.Parent = gui
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 10)
		corner.Parent = box
		local white, grey = Color3.new(1, 1, 1), Color3.fromRGB(190, 192, 196)
		counter.title = text(box, "Title", 9, 15, Enum.Font.GothamBold, white)
		counter.title.Text = "Stencil Shadows"
		counter.line = text(box, "Text", 29, 13, Enum.Font.Gotham, white)
		counter.detail = text(box, "Detail", 46, 11, Enum.Font.Gotham, grey)
		local track = Instance.new("Frame")
		track.Name = "Track"
		track.Position = UDim2.fromOffset(12, 65)
		track.Size = UDim2.new(1, -24, 0, 4)
		track.BackgroundColor3 = Color3.new(1, 1, 1)
		track.BackgroundTransparency = 0.82
		track.BorderSizePixel = 0
		track.Parent = box
		local bar = Instance.new("Frame")
		bar.Name = "Bar"
		bar.Size = UDim2.fromScale(0, 1)
		bar.BackgroundColor3 = Color3.fromRGB(255, 214, 89)
		bar.BorderSizePixel = 0
		bar.Parent = track
		counter.bar = bar
		local hide = Instance.new("TextButton")
		hide.Name = "Hide"
		hide.Position = UDim2.fromOffset(12, 77)
		hide.Size = UDim2.new(1, -24, 0, 26)
		hide.BackgroundColor3 = Color3.fromRGB(64, 67, 72)
		hide.BackgroundTransparency = 0.1
		hide.BorderSizePixel = 0
		hide.AutoButtonColor = true
		hide.Font = Enum.Font.GothamMedium
		hide.TextSize = 13
		hide.TextColor3 = white
		hide.Text = "Hide"
		hide.Parent = box
		local hc = Instance.new("UICorner")
		hc.CornerRadius = UDim.new(0, 6)
		hc.Parent = hide
		hide.Activated:Connect(function()
			-- hidden for the rest of this load (the "Loading complete" notice still comes)
			counter.dismissed = true
			Diagnostics.hideCounter()
		end)
		counter.box = box
		gui.Parent = pg
		counter.gui = gui
		slide(box, SHOWN)
		return counter
	end

	function Diagnostics.showProgress(now)
		if stats.counterReset then
			-- a new map is loading in: the counter starts over
			stats.counterReset = nil
			counter.best, counter.bestAt, counter.dismissed = -1, 0, false
		end
		if counter.dismissed or now - counter.last < 0.4 then
			return
		end
		counter.last = now
		local share, done, total = Diagnostics.progress()
		-- (stuck for a whole minute - something can't be built: the counter stops showing)
		if share > counter.best + 1e-4 then
			counter.best, counter.bestAt = share, now
		elseif now - counter.bestAt > 60 then
			Diagnostics.hideCounter()
			return
		end
		local c = counterBox()
		if not c then
			return
		end
		local pct = math.clamp(math.floor(share * 100), 0, 99)
		c.line.Text = string.format("Loading shadows... %d%%", pct)
		c.detail.Text = done and string.format("%s of %s parts", commas(done), commas(total))
			or "Reading the map"
		c.bar.Size = UDim2.fromScale(math.clamp(share, 0, 1), 1)
	end

	function Diagnostics.hideCounter()
		local gui, box = counter.gui, counter.box
		if gui then
			counter.gui, counter.box = nil, nil
			if box and box.Parent then
				slide(box, AWAY, function()
					pcall(gui.Destroy, gui)
				end)
			else
				pcall(gui.Destroy, gui)
			end
		end
	end

	function Diagnostics.destroy()
		if Diagnostics.gui then
			pcall(Diagnostics.gui.Destroy, Diagnostics.gui)
			Diagnostics.gui, Diagnostics.label = nil, nil
		end
		Diagnostics.hideCounter()
	end
end

----------------------------------------------------------------------------------------------------
-- Scheduling: nearest map chunks first, inside a per-frame time budget
----------------------------------------------------------------------------------------------------
do
	local staticQueue = {}
	local staticHead = 1
	local staticPassDone = true
	local lastRefresh = -1
	local lastTerrainCheck = -100
	local lastCharacterRefresh = 0
	local wholeMapChecked = nil
	local lastShadowCheck = nil
	-- a phone or tablet (touch, no keyboard): less time to spare each frame
	local touchOnly = UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled

	local function lodFor(d, current)
		local h = (current == nil or current == 0) and 0 or 10
		local near = CONFIG.NearDetail + (current == 1 and h or -h)
		local mid = CONFIG.MidDetail + ((current == 1 or current == 2) and h or -h)
		if d < near then
			return 1
		elseif d < mid then
			return 2
		end
		return 3
	end

	local function chunkLess(x, y)
		return x.dist < y.dist
	end

	-- LoadWholeMap: is the map small enough to build all of it and keep it?
	local function checkWholeMap()
		if not CONFIG.LoadWholeMap then
			wholeMap = false
			return
		end
		local n = 0
		for _, ch in pairs(chunks) do
			n += #ch.list
		end
		local limit = Render.meshOk and CONFIG.WholeMapParts or CONFIG.PartsWholeMapParts
		wholeMap = n <= limit
		stats.mapParts = n
		stats.wholeMap = wholeMap
	end

	local function refreshChunks(camPos)
		local R = CONFIG.ShadowDistance
		if not Render.meshOk then
			R = min(R, CONFIG.PartsShadowDistance)
		end
		local whole = wholeMap
		local queue = {}
		for _, ch in pairs(chunks) do
			local d = max(0, (ch.center - camPos).Magnitude - ch.reach)
			ch.dist = d
			if whole or d <= R then
				if not ch.active then
					ch.active = true
					ch.needsScan = true
				end
				local lod = lodFor(d, ch.lod)
				if whole and ch.lod ~= 0 and lod > ch.lod then
					lod = ch.lod -- a kept map only gets finer as you come close, never rebuilt coarser
				end
				if lod ~= ch.lod then
					ch.lod = lod
					ch.needsScan = true
				end
				if ch.needsScan then
					queue[#queue + 1] = ch
				end
			elseif ch.active and d > R + CONFIG.ChunkSize then
				-- far away now: free its shadows
				ch.active = false
				ch.lod = 0
				ch.cursor = 1
				local list = ch.list
				for i = 1, #list do
					local st = list[i]
					if st.casterRec then
						dropRecord(st.casterRec)
						st.casterRec = nil
					end
				end
			end
		end
		tsort(queue, chunkLess)
		staticQueue = queue
		staticHead = 1
	end

	local function staleIn(st, ch)
		if not st.isCaster or st.dead or st.dynamic then
			return false
		end
		if st.retryAt then
			if clock() < st.retryAt then
				return false
			end
			st.retryAt = nil
		end
		local rec = st.casterRec
		if rec and rec.lod ~= ch.lod and rec.lodDep == false then
			-- (blocks on blocks: the same shadows at any detail - nothing to redo walking around)
			rec.lod = ch.lod
		end
		return st.dirty or rec == nil or rec.lightVersion ~= Light.version or rec.lod ~= ch.lod
	end

	local function buildStatic(st, lod)
		stats.lastBuildAt = clock()
		local built, failed = safeCall(buildStaticCaster, st, lod)
		if failed then
			-- (something unusual about this part: try again in a moment, not every frame, and give
			-- up after a few tries so one odd part can't hold up the rest)
			st.fails = (st.fails or 0) + 1
			st.retryAt = clock() + 2 * st.fails
			st.dirty = st.fails < 4
			return true
		end
		st.fails = nil
		return built
	end

	-- Returns true when every queued chunk has been gone through.
	local function processStatic(deadline)
		stats.areasLeft = max(0, #staticQueue - staticHead + 1)
		while clock() < deadline do
			local st = qpop(urgentQ)
			if not st then
				break
			end
			st.urgent = false
			local ch = st.chunk
			if ch and ch.active and staleIn(st, ch) then
				if not buildStatic(st, ch.lod) then
					ch.rescan = true
				end
			end
		end
		while clock() < deadline do
			local ch = staticQueue[staticHead]
			if not ch then
				return true
			end
			if not ch.active or not ch.needsScan then
				staticHead += 1
			else
				local list = ch.list
				local i = ch.cursor
				if i == 1 then
					ch.rescan = false
				end
				while i <= #list do
					local st = list[i]
					i += 1
					if staleIn(st, ch) then
						if not buildStatic(st, ch.lod) then
							ch.rescan = true
						end
						if clock() >= deadline then
							break
						end
					end
				end
				if i > #list then
					ch.cursor = 1
					if not ch.rescan then
						ch.needsScan = false
					end
					staticHead += 1
				else
					ch.cursor = i
					return false
				end
			end
		end
		return staticQueue[staticHead] == nil
	end

	local CHAR_LIST, MOVE_LIST = {}, {}
	local movingGroups = {}            -- assembly root / model -> group of moving parts
	local MAX_RECEIVER_GROUP = 40      -- bigger moving groups only cast (receiving would cost too much)

	local function groupKeyOf(st)
		local part = st.part
		if not part.Anchored then
			local root = part.AssemblyRootPart
			if root then
				return root
			end
		end
		local parent = part.Parent
		if parent and parent ~= Workspace and parent.ClassName == "Model" then
			return parent
		end
		return part
	end

	local function distLess(x, y)
		return x.sortDist < y.sortDist
	end

	local function characterRoot(info)
		local root = info.model.PrimaryPart
		if root then
			return root
		end
		local first = info.members[1]
		return first and first.part
	end

	-- True when any body part moved (or parts were added / removed) since the last check.
	local function characterMoved(info)
		local last = info.lastCFs
		if not last then
			last = {}
			info.lastCFs = last
		end
		local members = info.members
		local moved = info.dirty or info.memberCount ~= #members
		info.dirty = false
		info.memberCount = #members
		for i = 1, #members do
			local st = members[i]
			local part = st.part
			local cf = part.CFrame
			local prev = last[st]
			if not prev or not cf:FuzzyEq(prev, 1e-4) then
				last[st] = cf
				moved = true
			end
			-- zooming in fades your own character out (LocalTransparencyModifier) and hides it in
			-- first person: its shadows go with it
			local ltm = part.LocalTransparencyModifier
			local level = ltm > 0.5 and 2 or (ltm > 0.02 and 1 or 0)
			if level ~= (st.ltmLevel or 0) then
				st.ltmLevel = level
				moved = true
			end
		end
		return moved
	end

	-- Is this character standing still (its root, and its body, haven't moved for a moment)? (The
	-- body too: a physics script can move it on its root joint - tipping it over on a landing,
	-- sinking it into the ground - while the root stays put.)
	local function standingStill(info, now)
		local root = characterRoot(info)
		if not root then
			return false
		end
		local body = info.bodyPart
		if body == nil or body.Parent ~= info.model then
			body = info.model:FindFirstChild("UpperTorso") or info.model:FindFirstChild("Torso")
			body = (body and body:IsA("BasePart")) and body or root
			info.bodyPart = body
		end
		local pos, bpos = root.Position, body.Position
		local last, lastBody, lastAt = info.stillPos, info.stillBody, info.stillAt
		info.stillPos, info.stillBody, info.stillAt = pos, bpos, now
		if not last or not lastBody or not lastAt then
			info.stillSince = nil
			return false
		end
		local dt = now - lastAt
		local speed = dt > 1e-4 and max((pos - last).Magnitude, (bpos - lastBody).Magnitude) / dt or 0
		if speed > 0.6 then
			info.stillSince = nil
			return false
		end
		info.stillSince = info.stillSince or now
		return now - info.stillSince >= 0.35
	end

	local function processDynamic(camPos, now, deadline, loading)
		-- characters: the local player first, then the nearest
		local nc = 0
		for model, info in pairs(characters) do
			local root = characterRoot(info)
			if root and model.Parent then
				local d = (root.Position - camPos).Magnitude
				info.dist = d
				info.sortDist = info.isLocal and -1 or d
				nc += 1
				CHAR_LIST[nc] = info
				info.parked = nil
			elseif not info.parked then
				-- (no root part for now - respawning, or taken out of the world): its shadows
				-- mustn't stay frozen where it last stood
				info.parked = true
				Silhouette.hide(info)
				dropRecord(info.casterRec)
				info.casterRec = nil
				dropRecord(info.recvRec)
				info.recvRec = nil
				BodyShade.clear(info)
			end
		end
		for i = #CHAR_LIST, nc + 1, -1 do
			CHAR_LIST[i] = nil
		end
		if nc > 1 then
			tsort(CHAR_LIST, distLess)
		end
		local casting, receiving, silhouettes, shading = 0, 0, 0, 0
		for i = 1, nc do
			local info = CHAR_LIST[i]
			local lod = info.dist < CONFIG.NearDetail and 1 or 2
			-- (you and the nearest other player are redrawn every frame, so their shadows never
			-- trail behind them; the rest when there's time. While the map's shadows are being
			-- built, only you: other players walking around mustn't hold it up)
			local inBudget = i <= (loading and 1 or 2) or clock() < deadline
			-- a character standing perfectly still keeps its shadows (animated ones always move)
			local moved = characterMoved(info)
			-- its exact silhouette on the floor, when that fits (the polygons then skip that floor).
			-- It's drawn through a GUI, which Roblox updates a little late: only for a player
			-- standing still (a walking one's would trail behind), and not on phones (blocky there)
			local silFloor = nil
			local still = standingStill(info, now)
			-- (a pixelated shadow has no exact silhouette: it's pixels like the rest)
			local silOn = CONFIG.ExactSilhouettes and CONFIG.ShadowShape ~= "Pixelated"
			if silOn and CONFIG.CharacterShadows and silhouettes < CONFIG.MaxSilhouettes
				and info.dist <= CONFIG.ReceiverDistance and (CONFIG.SilhouettesOnPhones or not touchOnly)
				and (still or not CONFIG.SilhouetteOnlyWhenStill) then
				silhouettes += 1
				silFloor = safeCall(Silhouette.update, info, characterRoot(info))
			else
				Silhouette.hide(info)
				info.silWhy = not silOn and "switched off"
					or ((touchOnly and not CONFIG.SilhouettesOnPhones) and "not used on phones")
					or (not still and "moving") or "too many / too far"
			end
			if silFloor ~= info.silFloor then
				info.silFloor = silFloor
				info.silPlane = silFloor and info.silPlaneT or nil
				moved = true
			end
			local casts = CONFIG.CharacterShadows and casting < CONFIG.MaxCharacters and info.dist <= CONFIG.DynamicDistance
			if casts then
				casting += 1
				local rec = info.casterRec
				if inBudget and (moved or info.retry or not rec or rec.lightVersion ~= Light.version or rec.lod ~= lod) then
					safeCall(buildDynamicCaster, info, info.members, lod)
				end
			elseif info.casterRec then
				dropRecord(info.casterRec)
				info.casterRec = nil
			end
			-- (DynamicShadows: Roblox's shadow of it is off while it has a stencil one)
			if CharShadow.active or info.engineOff then
				CharShadow.set(info, casts and Light.valid)
			end
			-- (the shadows landing on players wait until the map's own are built - they cost more
			-- than the rest of a walking player put together; meanwhile a part in a shadow is
			-- darkened whole, as for a player further away)
			local recvOk = not loading and receiving < CONFIG.MaxCharacterReceivers
				and info.dist <= CONFIG.ReceiverDistance
			if recvOk then
				receiving += 1
				local rec = info.recvRec
				if inBudget and (moved or not rec or rec.lightVersion ~= Light.version or now - (rec.builtAt or 0) > 0.2) then
					safeCall(buildReceiverRecord, info, info.members, lod)
					if info.recvRec then
						info.recvRec.builtAt = now
					end
				end
			elseif info.recvRec then
				dropRecord(info.recvRec)
				info.recvRec = nil
			end
			info.polyRecv = recvOk
			-- its dark sides, and darkening where it stands in shadow: copies of its parts (cheap,
			-- so every character that casts a shadow gets them)
			if CONFIG.ShadowsOnAvatars and CONFIG.CharacterShadows and shading < CONFIG.MaxCharacters
				and info.dist <= CONFIG.DynamicDistance then
				shading += 1
				info.highlightOk = shading <= CONFIG.MaxShadeHighlights
				safeCall(BodyShade.update, info)
			else
				BodyShade.clear(info)
			end
		end
		-- moving parts, grouped by assembly: a whole car (or a tweened door model) is one job
		for _, grp in pairs(movingGroups) do
			grp.n, grp.sig, grp.ids = 0, 0, 0
		end
		for st in pairs(dynamicStates) do
			if not st.dead then
				local key = groupKeyOf(st)
				local grp = movingGroups[key]
				if not grp then
					grp = {members = {}, n = 0, sig = 0, ids = 0, builtSig = -1, builtIds = -1, recvSig = -1, recvIds = -1}
					movingGroups[key] = grp
				end
				local n = grp.n + 1
				grp.n = n
				grp.members[n] = st
				grp.sig += st.cfVersion
				grp.ids += st.id
			end
		end
		local ng = 0
		for key, grp in pairs(movingGroups) do
			local members = grp.members
			for i = #members, grp.n + 1, -1 do
				members[i] = nil
			end
			if grp.n == 0 then
				dropRecord(grp.casterRec)
				dropRecord(grp.recvRec)
				movingGroups[key] = nil
			else
				grp.sortDist = (members[1].part.Position - camPos).Magnitude
				ng += 1
				MOVE_LIST[ng] = grp
			end
		end
		for i = #MOVE_LIST, ng + 1, -1 do
			MOVE_LIST[i] = nil
		end
		if ng > 1 then
			tsort(MOVE_LIST, distLess)
		end
		local moving, loose = 0, 0
		for i = 1, ng do
			local grp = MOVE_LIST[i]
			local d = grp.sortDist
			local lod = d < CONFIG.NearDetail and 1 or (d < CONFIG.MidDetail and 2 or 3)
			-- (DynamicShadows: Roblox draws moving things' shadows too)
			if moving < CONFIG.MaxMovingShadows and d <= CONFIG.DynamicDistance and not CONFIG.DynamicShadows then
				moving += 1
				local rec = grp.casterRec
				local changed = grp.sig ~= grp.builtSig or grp.ids ~= grp.builtIds or grp.retry
				-- (the nearest two moving things every frame, so their shadows keep up with them)
				if (changed or not rec or rec.lightVersion ~= Light.version or rec.lod ~= lod)
					and (moving <= 2 or clock() < deadline) then
					safeCall(buildDynamicCaster, grp, grp.members, lod)
					grp.builtSig, grp.builtIds = grp.sig, grp.ids
				end
			elseif grp.casterRec then
				dropRecord(grp.casterRec)
				grp.casterRec = nil
			end
			if loose < CONFIG.MaxLooseReceivers and d <= CONFIG.ReceiverDistance and grp.n <= MAX_RECEIVER_GROUP then
				loose += 1
				local rec = grp.recvRec
				local changed = grp.sig ~= grp.recvSig or grp.ids ~= grp.recvIds
				if (changed or not rec or now - (rec.builtAt or 0) > 0.15) and clock() < deadline then
					safeCall(buildReceiverRecord, grp, grp.members, lod)
					grp.recvSig, grp.recvIds = grp.sig, grp.ids
					if grp.recvRec then
						grp.recvRec.builtAt = now
					end
				end
			elseif grp.recvRec then
				dropRecord(grp.recvRec)
				grp.recvRec = nil
			end
		end
	end

	-- One frame of work. budgetMs / warm are used by the start-up pause, which runs this over and
	-- over with a big budget. Returns true when everything in range has been built.
	-- Your own character once more, just before the frame is drawn: a script that moves your body
	-- while the frame is being drawn (a physics script tipping it over on a landing, dipping or
	-- sinking it into the ground, moving you along a truss) has your shadow follow in that same
	-- frame, not the next. Only when something did move it since the frame's main pass.
	function lateStep()
		if not (alive and enabled and started and Light.valid) or LocalPlayer == nil then
			return
		end
		local model = LocalPlayer.Character
		local info = model and characters[model]
		if not info or info.parked or not info.casterRec or not characterMoved(info) then
			return
		end
		local lod = (info.dist or 0) < CONFIG.NearDetail and 1 or 2
		if info.silFloor then
			local silFloor = safeCall(Silhouette.update, info, characterRoot(info))
			if silFloor ~= info.silFloor then
				info.silFloor = silFloor
				info.silPlane = silFloor and info.silPlaneT or nil
			end
		end
		safeCall(buildDynamicCaster, info, info.members, lod)
		if info.recvRec then
			safeCall(buildReceiverRecord, info, info.members, lod)
			if info.recvRec then
				info.recvRec.builtAt = clock()
			end
		end
		if CONFIG.ShadowsOnAvatars and CONFIG.CharacterShadows then
			safeCall(BodyShade.update, info)
		end
		Render.flush(clock())
	end

	function step(dt, budgetMs, warm)
		frameId += 1
		local now = clock()
		-- until the first load is complete, a bigger budget. After that (walking into new areas of
		-- a big map) the normal small one, so phones don't stutter.
		-- (two minutes - or, while shadows keep getting built, fifteen - at most: something that
		-- can never be built mustn't keep the big budget on)
		local since = now - (stats.loadStart or now)
		local firstLoad = not stats.loaded and (since < 120 or (since < 900 and now - stats.lastBuildAt < 5))
		RaySample.budget = warm and 40 or (firstLoad and 10 or 3)
		local frameBudget = touchOnly and CONFIG.MobileFrameBudget or CONFIG.FrameBudget
		local loadBudget = touchOnly and CONFIG.MobileLoadingBudget or CONFIG.LoadingBudget
		local budget = frameBudget
		if firstLoad then
			-- it grows while the game keeps up (about 48 fps on a computer, 27 on a phone - phones
			-- often run at 30 and used to get only the small budget) up to twice the loading budget,
			-- and shrinks when it doesn't: loading goes as fast as the device allows
			local smooth = stats.loadDt or dt
			smooth += (min(dt, 0.25) - smooth) * 0.25
			stats.loadDt = smooth
			local b = stats.loadBudget or loadBudget
			if smooth < (touchOnly and 1 / 27 or 1 / 48) then
				b = min(b + 0.5, loadBudget * 2)
			elseif smooth > (touchOnly and 1 / 21 or 1 / 36) then
				b = max(b - 1.5, frameBudget)
			end
			stats.loadBudget = b
			budget = max(b, frameBudget)
		end
		budget = budgetMs or budget
		-- a light that moves while the map's shadows are still being rebuilt waits for them (unless
		-- it moved a lot); during the first load, until it's complete
		Light.busy = (firstLoad or not staticPassDone)
			and (firstLoad and CONFIG.LoadingLightAngle or CONFIG.RebuildLightAngle)
		-- Roblox's own shadows stay off (a game script may keep switching them on); with
		-- DynamicShadows they stay on in a game without them once you chose to have shadows anyway
		if started and enabled and CONFIG.DynamicShadows and not CONFIG.FollowGameShadows
			and not Lighting.GlobalShadows and now - (lastShadowCheck or 0) > 1 then
			lastShadowCheck = now
			pcall(function()
				Lighting.GlobalShadows = true
			end)
		elseif started and enabled and CONFIG.DisableRobloxShadows and not CONFIG.DynamicShadows
			and now - (lastShadowCheck or 0) > 1 then
			lastShadowCheck = now
			if Lighting.GlobalShadows then
				-- (the game wants shadows after all: so do we)
				savedGlobalShadows = true
				pcall(function()
					Lighting:SetAttribute(SAVED_SHADOWS_ATTR, true)
					Lighting.GlobalShadows = false
				end)
			end
		end
		if Light.gameOff then
			Diagnostics.notifyOnce("gameoff", "This game doesn't have shadows enabled. This script cannot work "
				.. "without shadows. Enable shadows anyway?", "(Or set FollowGameShadows = false in the script.)",
				false, function(choice)
					if choice == "Yes" and alive then
						-- drawn anyway, from the next frame on
						CONFIG.FollowGameShadows = false
					end
				end)
		end
		if CONFIG.ShowDiagnostics then
			safeCall(Diagnostics.update, now)
		end
		local deadline = now + budget / 1000
		local settled = initialScanDone and not warm

		processRemovals()
		processCharacterChanges()
		processAdds(settled and now + 0.0015 or deadline, settled and 500 or CONFIG.RegisterPerFrame)
		processChanges(now)
		processMeshReady()
		processProbeReady()
		if not enabled then
			Silhouette.hideAll()
			return true
		end

		if now - lastTerrainCheck > 10 then
			lastTerrainCheck = now
			local ok, cells = pcall(function()
				return Workspace.Terrain:CountCells()
			end)
			terrainPresent = ok and cells > 0
		end
		local lightChanged = updateLight()
		if Render.baked.update(now, enabled) then
			rebuildRequested = true
		end
		if rebuildRequested then
			rebuildRequested = false
			Light.version += 1
			lightChanged = true
		end
		if lightChanged then
			-- every map chunk rebuilds, nearest first (old shadows stay up until replaced)
			for _, ch in pairs(chunks) do
				ch.needsScan = true
			end
			lastRefresh = -1
		end
		Render.setVisible(Light.valid)
		if not Light.valid then
			Silhouette.hideAll()
			return true
		end

		local camera = Workspace.CurrentCamera
		local camPos = camera and camera.CFrame.Position or ZERO
		safeCall(Ambient.update, now, dt, camPos)
		Lamps.refresh(now)
		pollPhysics(now)
		if newCharacter or now - lastCharacterRefresh > 0.5 then
			newCharacter = false
			lastCharacterRefresh = now
			refreshCharacters()
		end
		if initialScanDone and (wholeMapChecked == nil or now - wholeMapChecked > 3) then
			-- (again every few seconds: a map that streams in or gets built on can outgrow it)
			local was = wholeMap
			wholeMapChecked = now
			checkWholeMap()
			if was ~= wholeMap then
				refreshSoon = true
			end
		end
		if warm or refreshSoon or now - lastRefresh > 0.25 then
			refreshSoon = false
			lastRefresh = now
			refreshChunks(camPos)
		end
		local gridReady = LightGrid.prepare(deadline)
		-- (while the map's own shadows are first being built - once a load - players come second)
		processDynamic(camPos, now, deadline, firstLoad and stats.mapBuiltFor ~= stats.loadStart)
		Render.updateCores(camPos)
		local staticDone = false
		if initialScanDone and gridReady then
			-- the map always gets its share of the frame, however long the players took (a
			-- detailed avatar walking about on a phone used to stop loading altogether)
			local mapDeadline = max(deadline, clock() + budget * (firstLoad and 0.6 or 0.3) / 1000)
			processUpstream(mapDeadline)
			staticDone = processStatic(mapDeadline)
		end
		staticPassDone = staticDone
		if staticDone then
			stats.mapBuiltFor = stats.loadStart
		end
		Render.flush(now)
		stats.frameMs = (clock() - now) * 1000
		return staticDone and urgentQ.head > urgentQ.tail and upstreamQ.head > upstreamQ.tail
	end
end

----------------------------------------------------------------------------------------------------
-- Toggle, Roblox shadows, API, start-up
----------------------------------------------------------------------------------------------------
-- Lamps' own Roblox shadows (Shadows = true): they'd lie on top of the stencil shadows too.
local robloxShadowsOff = false


local function quietLight(light)
	if not Lamps.watched[light] then
		-- (a game script switching it back on gets switched off again)
		Lamps.watched[light] = true
		pcall(function()
			light:GetPropertyChangedSignal("Shadows"):Connect(function()
				if robloxShadowsOff and alive and light.Shadows then
					Lamps.lightShadows[light] = true
					light.Shadows = false
				end
			end)
		end)
	end
	if robloxShadowsOff then
		local ok, was = pcall(function()
			return light.Shadows
		end)
		if ok and was then
			Lamps.lightShadows[light] = true
			pcall(function()
				light.Shadows = false
			end)
		end
	end
end

local function applyRobloxShadows(customOn)
	if CONFIG.DynamicShadows then
		-- Roblox's shadows stay (switched on if the game has none and you chose to have shadows
		-- anyway); only characters' are switched off, while they have stencil ones
		CharShadow.setActive(customOn)
		pcall(function()
			Lighting.GlobalShadows = savedGlobalShadows or (customOn and not CONFIG.FollowGameShadows)
		end)
		return
	end
	if not CONFIG.DisableRobloxShadows then
		return
	end
	robloxShadowsOff = customOn
	pcall(function()
		Lighting.GlobalShadows = (not customOn) and savedGlobalShadows
	end)
	if customOn then
		for _, d in ipairs(Workspace:GetDescendants()) do
			if d:IsA("Light") then
				quietLight(d)
			end
		end
	else
		for light in pairs(Lamps.lightShadows) do
			pcall(function()
				light.Shadows = true
			end)
		end
		table.clear(Lamps.lightShadows)
	end
end

local function setEnabled(on)
	if on == enabled or not alive then
		return
	end
	enabled = on
	Render.setVisible(on and Light.valid)
	if not on then
		Silhouette.hideAll()
	end
	if started then -- before that, the start-up pause swaps the shadows over when it's done
		applyRobloxShadows(on)
	end
	Lamps.restyleAll(on)
	if not on then
		Ambient.restore()
		Render.baked.hide()
	end
end

local API = {Config = CONFIG}

local function shutdown()
	if not alive then
		return
	end
	alive = false
	for i = 1, #connections do
		pcall(function()
			connections[i]:Disconnect()
		end)
	end
	for _, st in pairs(states) do
		if st.conn then
			pcall(function()
				st.conn:Disconnect()
			end)
		end
	end
	if NAMES.late then
		pcall(function()
			RunService:UnbindFromRenderStep(NAMES.late)
		end)
	end
	pcall(Silhouette.destroyAll)
	pcall(Render.baked.restore) -- (before the live layers go: a bake's pieces may be in them)
	pcall(Render.destroyAll)
	pcall(Diagnostics.destroy)
	pcall(Lamps.restyleAll, false)
	pcall(Ambient.restore)
	pcall(CharShadow.setActive, false)
	if CONFIG.DisableRobloxShadows or CONFIG.DynamicShadows then
		pcall(function()
			Lighting.GlobalShadows = savedGlobalShadows
		end)
		robloxShadowsOff = false
		for light in pairs(Lamps.lightShadows) do
			pcall(function()
				light.Shadows = true
			end)
		end
	end
	pcall(function()
		Lighting:SetAttribute(SAVED_SHADOWS_ATTR, nil)
	end)
	if _G.StencilShadows == API then
		_G.StencilShadows = nil
	end
	if _G.__StencilShadowsCleanup == shutdown then
		_G.__StencilShadowsCleanup = nil
	end
end

function API.SetEnabled(on)
	setEnabled(on and true or false)
end

function API.Toggle()
	setEnabled(not enabled)
end

function API.IsEnabled()
	return enabled
end

function API.Rebuild()
	rebuildRequested = true
end

function API.GetStats()
	return table.clone(stats)
end

-- A copy of the map's still shadows as they are now, as plain parts in a "StencilShadowsBaked"
-- model (with the Humanoid and Highlight the look needs). It goes into ReplicatedStorage (not
-- drawn twice), or `parent`. Saved into the place's Workspace, it's used instead of building
-- them - see UseBakedShadows - and it shows them on its own without this script.
function API.Bake(parent)
	local model = Render.bake()
	if parent ~= false then
		model.Parent = parent or game:GetService("ReplicatedStorage")
	end
	return model
end

-- The map's still shadows as a Wavefront .obj (for the 3D importer, or any 3D program): one
-- object per shadow layer, in pieces of at most 10,000 triangles (the importer's limit is about
-- 20,000 a mesh), both sides of each triangle (ExportBothSides). Copied to the clipboard where
-- that's possible.
-- Returns the text and the number of triangles.
function API.ExportObj()
	local lines, index, count = {}, {}, 0
	local d = Light.dir
	lines[1] = string.format("# Stencil shadows: the still shadows of %s, light direction %.4f %.4f %.4f",
		tostring(game.Name), d.X, d.Y, d.Z)
	local nv = 0
	local function vert(p)
		local key = string.format("%.3f %.3f %.3f", p.X, p.Y, p.Z)
		local i = index[key]
		if not i then
			nv += 1
			i = nv
			index[key] = i
			lines[#lines + 1] = "v " .. key
		end
		return i
	end
	local byLayer = Render.staticTriangles()
	local names = {}
	for name in pairs(byLayer) do
		names[#names + 1] = name
	end
	table.sort(names)
	for _, name in ipairs(names) do
		local tris, part, inPart = byLayer[name], 0, 10000
		for t = 1, #tris - 2, 3 do
			if inPart >= 10000 then
				part += 1
				inPart = 0
				lines[#lines + 1] = string.format("o %s_%d", name, part)
			end
			local a, b, c = vert(tris[t]), vert(tris[t + 1]), vert(tris[t + 2])
			lines[#lines + 1] = string.format("f %d %d %d", a, b, c)
			inPart += 1
			if CONFIG.ExportBothSides then
				lines[#lines + 1] = string.format("f %d %d %d", a, c, b)
				inPart += 1
			end
			count += 1
		end
	end
	local text = table.concat(lines, "\n") .. "\n"
	local copy = setclipboard -- (an executor's; nil in Studio)
	if type(copy) == "function" then
		pcall(copy, text)
	end
	return text, count
end

function API.Destroy()
	shutdown()
end

local function onDescendantAdded(inst)
	if not alive then
		return
	end
	local parent = inst.Parent
	if Render.owns(inst) or (parent ~= nil and parent == MeshProbe.model)
		or (Silhouette.holder ~= nil and inst:IsDescendantOf(Silhouette.holder)) then
		return
	end
	if inst:IsA("Light") then
		quietLight(inst)
		if CONFIG.DynamicLights or CONFIG.LampBrightness ~= 1 or CONFIG.LampRange ~= 1 or CONFIG.LampColor ~= false then
			qpush(addQ, inst) -- (a lamp, or one LampBrightness / LampRange / LampColor apply to)
		end
	elseif inst:IsA("BasePart") then
		qpush(addQ, inst)
	elseif inst:IsA("Humanoid") then
		if parent then
			qpush(charQ, parent)
		end
	elseif inst:IsA("DataModelMesh") then
		local st = parent and states[parent]
		if st then
			onPartChanged(st, "Shape")
		end
	elseif inst:IsA("Model") then
		Render.baked.consider(inst)
	end
end

local function onDescendantRemoving(inst)
	if not alive then
		return
	end
	if inst:IsA("BasePart") then
		local st = states[inst]
		if st and not st.removeQueued then
			st.removeQueued = true
			qpush(removeQ, st)
		end
	elseif inst:IsA("Humanoid") then
		local parent = inst.Parent
		local main = Render.layers.main
		if parent and parent ~= main.model then
			qpush(charQ, parent)
		end
	elseif inst:IsA("DataModelMesh") then
		local st = inst.Parent and states[inst.Parent]
		if st then
			onPartChanged(st, "Shape")
		end
	end
end

-- The start-up pause: nothing is shown until everything near the player has been built. The game
-- simply freezes for a moment while that happens (no loading screen). The freeze is cut into
-- slices of LoadPauseSlice seconds with one frame in between, so Roblox never stops the script for
-- running too long, and it never lasts longer than LoadPauseMax.
local function loadPause()
	pcall(function()
		if not game:IsLoaded() then
			game.Loaded:Wait()
		end
	end)
	-- wait for our character to spawn, so the area around it is what gets built
	local waited = 0
	while alive and LocalPlayer and not LocalPlayer.Character and waited < 10 do
		waited += task.wait(0.1)
	end
	if LocalPlayer and LocalPlayer.Character then
		task.wait(0.2) -- the camera moves to the character
	end
	if not alive or not enabled then
		return
	end
	holdHidden = true
	local t0 = clock()
	local stop = t0 + CONFIG.LoadPauseMax
	while alive and enabled do
		-- a map small enough to build completely gets a longer pause (decided once it's scanned)
		stop = t0 + (wholeMap and max(CONFIG.WholeMapPauseMax, CONFIG.LoadPauseMax) or CONFIG.LoadPauseMax)
		local sliceEnd = min(clock() + CONFIG.LoadPauseSlice, stop)
		local done = false
		repeat
			local ok, res = pcall(step, 1 / 60, max(1, (sliceEnd - clock()) * 1000), true)
			if ok then
				done = res
			else
				errorCount += 1
				warn("[StencilShadows] " .. tostring(res))
				done = true
			end
		until done or clock() >= sliceEnd
		if done or clock() >= stop then
			break
		end
		RunService.Heartbeat:Wait() -- let one frame through, then carry on
	end
	-- avatar outlines load in the background: wait a moment for your own character's (shadows
	-- still hidden), so your shadow is already the right shape when everything appears
	local function ownOutlinesLoading()
		local char = LocalPlayer and LocalPlayer.Character
		local info = char and characters[char]
		if not info then
			return false
		end
		for _, st in ipairs(info.members) do
			local probe = st.probe
			if probe and (probe.status == "queued" or probe.status == "loading") then
				return true
			end
		end
		return false
	end
	local waited = 0
	while alive and enabled and waited < 3 and ownOutlinesLoading() do
		waited += task.wait(0.05)
	end
	if waited > 0 and alive and enabled then
		pcall(step, 1 / 60, 50, true)
	end
	stats.loadPauseMs = (clock() - t0) * 1000
	holdHidden = false
end

local function mainLoop()
	if enabled and CONFIG.LoadPause then
		local ok, err = pcall(loadPause)
		holdHidden = false
		if not ok then
			warn("[StencilShadows] " .. tostring(err))
		end
	end
	started = true
	if alive and enabled then
		-- Roblox's shadows go off at the same moment the stencil shadows appear
		applyRobloxShadows(true)
		Render.setVisible(Light.valid)
	end
	local doneFrames = 0
	stats.loadStart = clock()
	while alive do
		local dt = RunService.Heartbeat:Wait()
		if not alive then
			break
		end
		local ok, res = pcall(step, dt)
		if not ok then
			errorCount += 1
			stats.lastError = tostring(res)
			if errorCount <= 10 then
				warn("[StencilShadows] " .. tostring(res))
			end
		end
		-- the loading counter at the top of the screen, while the shadows load
		if not stats.loaded then
			if enabled and Light.valid and CONFIG.LoadingCounter then
				safeCall(Diagnostics.showProgress, clock())
			else
				Diagnostics.hideCounter()
			end
		end
		-- loading finished: everything there is to build is built (and stays so for half a second,
		-- so a gap between two batches doesn't count). Said once.
		if not stats.loaded and ok and res == true and enabled and Light.valid and initialScanDone
			and addQ.head > addQ.tail then
			doneFrames += 1
			if doneFrames >= 30 then
				stats.loaded = true
				Diagnostics.hideCounter()
				stats.loadSeconds = clock() - stats.loadStart
				if CONFIG.LoadingMessage and stats.newMaps > 0 then
					local secs = math.max(1, math.floor(stats.loadSeconds + 0.5))
					Diagnostics.notifyOnce("loaded" .. stats.newMaps,
						string.format("Loading complete: the new map's shadows are ready (%d s).", secs), nil, true)
				elseif CONFIG.LoadingMessage then
					local secs = math.max(1, math.floor(stats.loadSeconds + 0.5))
					local text = wholeMap
						and string.format("Loading complete: the whole map's shadows are ready (%d s).", secs)
						or string.format("Loading complete: the shadows around you are ready (%d s). This map is "
							.. "too big to load all at once, so farther shadows load as you walk.", secs)
					Diagnostics.notifyOnce("loaded", text, nil, true)
				end
			end
		else
			doneFrames = 0
		end
	end
end

-- PreloadMaps: round-based games keep their maps out of the game (ReplicatedStorage, Lighting)
-- and copy one in each round. Those are read ahead of time, a little every frame once the first
-- load is done: their meshes' data are fetched and their round parts' shapes (the slowest to work
-- out) made and kept, so a map copied in later builds its shadows sooner.
local function startPreload()
	if not CONFIG.PreloadMaps then
		return
	end
	local keep, kept, meshes = {}, 0, 0
	local function preload(part)
		if not part:IsA("BasePart") or part:IsDescendantOf(Workspace) then
			return
		end
		if part:IsA("MeshPart") then
			if MeshData.allowed and meshes < 400 then
				meshes += 1
				MeshData.get(part.MeshContent)
			end
		elseif part:IsA("Part") and kept < 300 then
			local mesh = part:FindFirstChildWhichIsA("DataModelMesh")
			if mesh then
				if MeshData.allowed and meshes < 400 and mesh:IsA("SpecialMesh") and mesh.MeshType == Enum.MeshType.FileMesh then
					meshes += 1
					MeshData.get(mesh.MeshContent)
				end
			elseif part.Shape == Enum.PartType.Ball or part.Shape == Enum.PartType.Cylinder then
				for lod = 1, 2 do
					local shape = part.Shape == Enum.PartType.Ball and Shapes.ball(part.Size, lod)
						or Shapes.cylinderX(part.Size, lod)
					if shape and not keep[shape] then
						keep[shape] = true
						kept += 1
					end
				end
			end
		end
	end
	task.spawn(function()
		-- (after the first load: it mustn't slow that down)
		local t0 = clock()
		while alive and not stats.loaded and clock() - t0 < 60 do
			task.wait(1)
		end
		for _, name in ipairs(CONFIG.PreloadFolders) do
			local ok, folder = pcall(function()
				return game:GetService(name)
			end)
			if alive and ok and folder then
				connect(folder.DescendantAdded, function(d)
					if alive then
						pcall(preload, d)
					end
				end)
				local list = folder:GetDescendants()
				local frameStart = clock()
				for i = 1, #list do
					if not alive then
						return
					end
					pcall(preload, list[i])
					if clock() - frameStart > 0.001 then
						task.wait()
						frameStart = clock()
					end
				end
			end
		end
		stats.preloaded = kept + meshes
	end)
end

-- start
Render.init()
overlapParams.FilterDescendantsInstances = {Render.layers.main.model, Render.layers.tint.model}

do
	local saved = Lighting:GetAttribute(SAVED_SHADOWS_ATTR)
	if type(saved) ~= "boolean" then
		saved = Lighting.GlobalShadows
		pcall(function()
			Lighting:SetAttribute(SAVED_SHADOWS_ATTR, saved)
		end)
	end
	savedGlobalShadows = saved
end

connect(Workspace.DescendantAdded, onDescendantAdded)
Ambient.start()
connect(Workspace.DescendantRemoving, onDescendantRemoving)
connect(UserInputService.InputBegan, function(input, processed)
	if processed or not alive then
		return
	end
	if input.KeyCode == CONFIG.ToggleKey then
		setEnabled(not enabled)
	end
end)
connect(Lighting:GetPropertyChangedSignal("GlobalShadows"), function()
	if alive and CONFIG.DynamicShadows then
		-- (Roblox's shadows are left to the game: its setting, followed as it changes)
		if CONFIG.FollowGameShadows then
			savedGlobalShadows = Lighting.GlobalShadows
			pcall(function()
				Lighting:SetAttribute(SAVED_SHADOWS_ATTR, savedGlobalShadows)
			end)
		end
		return
	end
	-- something else switched Roblox shadows back on: remember that, keep them off while enabled
	if alive and enabled and started and CONFIG.DisableRobloxShadows and Lighting.GlobalShadows then
		savedGlobalShadows = true
		pcall(function()
			Lighting:SetAttribute(SAVED_SHADOWS_ATTR, true)
		end)
		Lighting.GlobalShadows = false
	end
end)
if typeof(script) == "Instance" then
	-- switched off with its script only where that is the game's own copy, which stays put
	-- (PlayerScripts, ReplicatedFirst). An executor's copy - or one in the character or the GUI -
	-- can be thrown away on a respawn or an avatar change while the shadows should go on (a new
	-- copy that starts takes over from this one by itself)
	local owned = false
	pcall(function()
		local lp = Players.LocalPlayer
		local ps = lp and lp:FindFirstChildOfClass("PlayerScripts")
		owned = (ps ~= nil and script:IsDescendantOf(ps))
			or script:IsDescendantOf(game:GetService("ReplicatedFirst"))
	end)
	if owned then
		connect(script.Destroying, shutdown)
	end
end

-- Every descendant goes into the queue as-is; filtering happens in the time-budgeted loader, so
-- starting the script on a huge map doesn't freeze the game.
do
	local all = Workspace:GetDescendants()
	addQ.items, addQ.head, addQ.tail = all, 1, #all
end

Render.setVisible(false) -- shown after the start-up pause, once the light has been read

_G.StencilShadows = API
_G.__StencilShadowsCleanup = shutdown

task.spawn(mainLoop)
-- (the late pass: last of everything that runs before the frame is drawn - see lateStep)
NAMES.late = "StencilShadowsLate" .. tostring(math.random(1, 1000000000))
pcall(function()
	RunService:BindToRenderStep(NAMES.late, Enum.RenderPriority.Last.Value, function()
		safeCall(lateStep)
	end)
end)
startPreload()
