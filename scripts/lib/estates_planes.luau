--!nonstrict
-- Planes (H16b, full list and pictures H17). A plane is bought once, stays unlocked for good at every hangar you own, and can be brought out for free on a
-- hangar's plane spot (h.plane_spot = { x, y, z, h }, h in radians, 0 = north, forward = (-sin h, cos h)).
-- estates.luau owns the prompt, the menus and the money; this file owns the list, the unlocks and the spawning.
-- Spawn recipe as in estates_garage.luau. SET_ENTITY_AS_NO_LONGER_NEEDED takes a pointer to the handle ("buf->"), as used in
-- korpsicle/real-garages-vi (MIT). An entity is never deleted here.
-- Boats (H37) go through the same machine: they are sold at docks only, aircraft everywhere else (P.sells). A dock's water spot is
-- h.boat_spot = { x, y, z, h }, z = the water level.
local P = {}

local HELI_TEST = false -- test build: helicopters for TEST_PRICE, until the helipad is tested
local PLANE_TEST = false -- test build: every aircraft for TEST_PRICE. false = the real prices below
local BOAT_TEST = false -- test build: every boat for TEST_PRICE. false = the real prices below
local TEST_PRICE = 1

-- id = the game's model name (also the key of the stored unlock and the picture's file name). type = what the game must confirm before
-- a purchase. price = the real price . big = needs more room (see BIG). airliner = for sale only with
-- an airport spot of your own.
local PLANES = {
	{ id = "mallard", type = "plane", model = "0xF9C61F0E90752BED", name = "Mallard", price = 120000 },
	{ id = "duster", type = "plane", model = "0xA44599A225B944EE", name = "Duster", price = 150000 },
	{ id = "duster2", type = "plane", model = "0x01707A893E970344", name = "Lapwing 300-H", price = 200000 },
	{ id = "mammatus", type = "plane", model = "0x67A1CBFE0ADDFD54", name = "Mammatus", price = 250000 },
	{ id = "dodo", type = "plane", model = "0xAFBE251620DAF34D", name = "Dodo", price = 400000 },
	{ id = "216cstreamer", type = "plane", model = "0xA10BB1F7EDA7D841", name = "Streamer", price = 900000, big = true },
	{ id = "shamal", type = "plane", model = "0xA12D0ADFB58E0BC1", name = "Shamal", price = 1500000, big = true },
	{ id = "nimbus", type = "plane", model = "0xE083106878133705", name = "Nimbus", price = 2000000, big = true },
	{ id = "jet2", type = "plane", model = "0xC4B9356855245200", name = "Bottcher 015A", price = 5000000, airliner = true },
	{ id = "jet", type = "plane", model = "0x719E595BD68E4625", name = "Bottcher 020", price = 8000000, airliner = true },
	{ id = "seasparrow", type = "heli", model = "0xA71A14DE62ABC578", name = "Sea Sparrow", price = 500000 },
	{ id = "maverick", type = "heli", model = "0x7261F9EAA39B720E", name = "Maverick", price = 750000 },
	{ id = "crake", type = "heli", model = "0x785D0AEFE4DFABBB", name = "Decker Crake", price = 1000000 },
	{ id = "buzzard", type = "heli", model = "0x964E35F77D2E6F77", name = "Buzzard", price = 1200000 },
	{ id = "supervolito", type = "heli", model = "0x1B71D2901009EB57", name = "SuperVolito", price = 1300000 },
	{ id = "swift", type = "heli", model = "0x82DB2B6C2C21A79A", name = "Swift", price = 1500000 },
	{ id = "volatus", type = "heli", model = "0xD1AC77F0E14DBC67", name = "Volatus", price = 1800000 },
	{ id = "cargobob", type = "heli", model = "0x27169B29EB40B641", name = "Cargobob", price = 2500000, big = true },
	{ id = "inflatableflamingo", type = "boat", model = "0x3B2B126772B99471", name = "Inflatable Flamingo", price = 500 },
	{ id = "kayak", type = "boat", model = "0x590417B30B283C70", name = "Crest Kayak", price = 1000 },
	{ id = "seashark", type = "boat", model = "0x22E9AE3CD4DC5EFF", name = "Hydroblast", price = 15000 },
	{ id = "sedna", type = "boat", model = "0x5C11A6E01395A464", name = "Seashark Sedna", price = 20000 },
	{ id = "azure", type = "boat", model = "0x56A1339AB42CC155", name = "Seashark Azure", price = 25000 },
	{ id = "airgator", type = "boat", model = "0x10880FEC5B245C35", name = "Airgator Airboat 09", price = 40000 },
	{ id = "skivvy", type = "boat", model = "0xAF87F68524660D3C", name = "Lure Predator L20S", price = 45000 },
	{ id = "dinghy", type = "boat", model = "0xCA0D7CD291657C2A", name = "Dingus Como", price = 60000 },
	{ id = "bombora", type = "boat", model = "0xC82C4ABAAC7897A2", name = "Bombora S23 CCS", price = 90000 },
	{ id = "nepa", type = "boat", model = "0x32C29D59D28ACF7A", name = "Dingus Nepa", price = 120000 },
	{ id = "seacab", type = "boat", model = "0x00408EADCA42BEF4", name = "Hulls Seacab", price = 150000 },
	{ id = "lurepredator", type = "boat", model = "0x4788466D317AC90C", name = "L35P", price = 180000 },
	{ id = "hemming", type = "boat", model = "0x743D62FABE07D567", name = "Rugger Hemming", price = 200000 },
	{ id = "squalo", type = "boat", model = "0x1894B0C683E7E218", name = "Shitzu Squalo", price = 220000 },
	{ id = "seaenchantress", type = "boat", model = "0x1D607A69053F1E1D", name = "Sea Enchantress", price = 250000 },
	{ id = "rhode", type = "boat", model = "0x9B5FFA9D722EF2D7", name = "Rugger Rhode", price = 250000 },
	{ id = "fortune", type = "boat", model = "0x14B868D41CBF2B96", name = "Rugger Fortune", price = 350000 },
	{ id = "shasa", type = "boat", model = "0x59428F74A4FF74E6", name = "Calder Shasa", price = 400000 },
	{ id = "cretacean", type = "boat", model = "0xEB823EA1DAEE0460", name = "Rugger Cretacean", price = 400000 },
	{ id = "speeder700gt", type = "boat", model = "0xEED924E131E0F119", name = "Speeder 700 GT", price = 450000 },
	{ id = "marquis", type = "boat", model = "0xBACEFD457E065833", name = "Calder Marquis", price = 500000 },
	{ id = "voyager", type = "boat", no_picture = true, model = "0x2D3AD15FD56BCBC0", name = "Voyager", price = 600000 },
	{ id = "torlan", type = "boat", model = "0x132AA45AE110FEDB", name = "Calder Torlan", price = 900000 },
	{ id = "pontoon", type = "boat", model = "0x786497C08FD081F8", name = "Hulls Pontoon", price = 1500000 },
	{ id = "calder", type = "boat", model = "0x7929BE798B1D0469", name = "Calder CB69", price = 2000000 },
	{ id = "yakuruna", type = "boat", model = "0x13BE53D008CE965F", name = "Calder Yakuruna", price = 2500000 },
	{ id = "dibnah", type = "boat", model = "0x253F459366E7DC59", name = "Calder Dibnah", price = 3000000 },
	{ id = "flatdeck", type = "boat", model = "0xC5BD523449A93C6F", name = "Hulls Flatdeck", price = 4000000 },
}
P.list = PLANES

local KEY = "planes_owned" -- storage: { duster = true, ... }
-- metres between you and the plane spot, at most. You see the plane from 120 m away, just outside the hangar; in the game he
-- covered 16 m between the spawn and seeing it, plus 2 to spare. The hangar point is 145 m away, so you still have to walk out.
local SPAWN_MAX = 138
local GROUND_FAR = 90 -- further away than this the ground at the spot is asked for before the spawn
-- min = metres between you and the spot, at least; clear = no vehicle this close to the spot
local SMALL, BIG = { min = 18, clear = 12 }, { min = 30, clear = 20 }
local HUGE = { min = 60, clear = 40 } -- airliners
local BOAT, LONG_BOAT, BOAT_LENGTH = { min = 12, clear = 8 }, { min = 25, clear = 18 }, 9 -- up to BOAT_LENGTH m long, longer or not measured
local known -- the measured sizes, further down
local function room(p)
	if p.type == "boat" then
		local size = known()[p.id]
		return if size and math.max(size.w, size.l) <= BOAT_LENGTH then BOAT else LONG_BOAT
	end
	return if p.airliner then HUGE elseif p.big then BIG else SMALL
end
-- docks deal in boats, every other place in aircraft
function P.sells(h, p) return (h.icon == "dock") == (p.type == "boat") end
-- the words for the player: title of the messages, noun
function P.title(kind) return if kind == "boat" then "Boats" else "Planes" end
local function noun(kind) return if kind == "boat" then "boat" else "plane" end
-- airports (H29): a home can have an air_spot, open air, for every aircraft; a spot at 0, 0 is not set yet
function P.is_set(s) return s ~= nil and (s.x ~= 0 or s.y ~= 0) end
local STILL_THERE = 60 -- the last plane this close to the spot counts as "out there"
local ORDER_SECONDS, LOAD_SECONDS, FIND_SECONDS = 600, 8, 10

local halted = false
local order = nil -- { plane, spot, stage = "wait" | "load" | "find", age, t }, memory only
local out = nil -- { h, name, model, type }: the last plane brought out, this session only
local step_at = 0
local set = nil -- reusable itemset for vehicle lookups
local marker, marker_at, marker_kind = nil, 0, nil -- blip id for the last plane until you first sit in it (H17b)
local boat_marker_style = nil
local marked_at, marked_style, marker_age, marker_style = nil, nil, 0, nil -- where, in which style and how long ago; the style to use

local function log(s, kind) vise.log((if kind == "boat" then "estates boats: " else "estates planes: ") .. s) end

local function call(name, sig, ...)
	if halted then return false end
	local r = table.pack(pcall(vise.native.call, name, sig, ...))
	if not r[1] then
		if string.find(tostring(r[2]), "internal", 1, true) then
			halted = true
			log("STOPPED, " .. name .. " crashed (" .. tostring(r[2]) .. ")")
		end
		return false
	end
	return table.unpack(r, 1, r.n)
end

local function dist(ax, ay, bx, by) local dx, dy = ax - bx, ay - by return math.sqrt(dx * dx + dy * dy) end
local function zero(v) return v == nil or v == 0 or (type(v) == "string" and string.match(v, "^0[xX]0*$") ~= nil) end
local function same_model(a, b)
	if tostring(a) == tostring(b) then return true end
	local na, nb = tonumber(a), tonumber(b)
	return na ~= nil and na == nb
end

local function alive(h)
	if type(h) ~= "string" or not vise.native.handle_valid(h) then return false end
	local ok, ex = call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
	return ok and ex == true
end

-- Vehicles within radius of a point (itemset, entity type 2, as in estates_garage.luau). nil = the game gave no answer.
local function vehicles_near(x, y, z, radius)
	local ok, valid = false, false
	if set then ok, valid = call("ITEMSETS::IS_ITEMSET_VALID", "u64->b", set) end
	if not (ok and valid == true) then
		local made, h = call("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
		if not made or zero(h) then return nil end
		set = h
	end
	if not call("ITEMSETS::_CLEAR_ITEMSET", "u64->", set) then return nil end
	if not call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", x, y, z, radius, set, 2) then return nil end
	local got, n = call("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", set)
	if not (got and type(n) == "number") then return nil end
	local list = {}
	for i = 0, math.min(n, 60) - 1 do
		local ok2, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, set)
		if ok2 and not zero(item) then
			local g, ent = call("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
			if not (g and vise.native.handle_valid(ent)) then
				g, ent = call("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "u64->h", item)
			end
			if g and vise.native.handle_valid(ent) then list[#list + 1] = ent end
		end
	end
	return list
end

-- the vehicle closest to the spot within radius (of this model, if given); second value false = no answer from the game,
-- third = how many vehicles the game returned
local function at_spot(spot, radius, model)
	local near = vehicles_near(spot.x, spot.y, spot.z, radius + 3)
	if not near then return nil, false end
	local best, bd = nil, radius
	for _, v in ipairs(near) do
		local okc, x, y = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", v, true)
		local d = if okc and type(x) == "number" then dist(x, y, spot.x, spot.y) else 0 -- unreadable: counts as in the way
		if d <= bd then
			local fits = true
			if model then
				local okm, m = call("ENTITY::GET_ENTITY_MODEL", "h->u64", v)
				fits = okm and same_model(m, model)
			end
			if fits then best, bd = v, d end
		end
	end
	return best, true, #near
end

-- ---- map marker (H17b, H18) --------------------------------------------------------------------------------------------
-- A marker at the plane's position: the game refuses one on the plane itself (seen in game: "the game made no blip"). It is made again
-- when the plane has moved. Once you have sat in the plane the game shows its own "last vehicle" marker, so ours goes then and does
-- not come back.
local MARKER_MOVED, MARKER_EVERY = 5, 5 -- metres the plane must have moved, and seconds between two markers at least
local okg, GameUI = pcall(require, "game_ui")

local function unmark(why)
	local id = marker
	if not id then return end
	marker = nil
	local ok, r = pcall(GameUI.remove_blip, id)
	log("map marker removed: " .. why .. " (id " .. tostring(id) .. ", ok=" .. tostring(ok and r) .. ")", marker_kind)
end

local function where(h)
	local ok, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
	if ok and type(x) == "number" and type(y) == "number" and type(z) == "number" then return { x = x, y = y, z = z } end
	return nil
end

local function mark(name, pos, style, kind)
	unmark("new one follows")
	local ok, id, why = false, GameUI, nil
	if okg then ok, id, why = pcall(GameUI.blip, { coords = pos, style = style, text = name }) end
	if not (ok and type(id) == "number") then
		log((if style then "marker style refused, trying the default one: " else "no map marker: ") .. tostring(why or id), kind)
		if style then mark(name, pos, nil, kind) end
		return
	end
	marker, marked_at, marked_style, marker_age, marker_kind = id, pos, style, 0, kind
	log(string.format("map marker made for the %s at %.1f, %.1f (id %d%s)", name, pos.x, pos.y, id, if style then "" else ", default style"), kind)
end

-- call every tick, missions included: moves the marker with the plane, takes it away once you sit in the plane or it is gone.
-- style = the map style the hangars use (nil = the game's default), boat_style = the one of the docks
function P.marker(dt, ped, style, boat_style)
	marker_style, boat_marker_style = style, boat_style
	if not marker then return end
	marker_age += dt
	marker_at -= dt
	if marker_at > 0 then return end
	marker_at = 0.25
	if not out or not alive(out.h) then return unmark(noun(marker_kind) .. " gone") end
	local ok, inside = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false)
	if ok and inside == true then
		local got, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
		if got and veh == out.h then return unmark("you are in it") end
	end
	if marker_age < MARKER_EVERY then return end
	local pos = where(out.h)
	if pos and dist(pos.x, pos.y, marked_at.x, marked_at.y) > MARKER_MOVED then mark(out.name, pos, marked_style, out.type) end
end

-- ---- sizes (H20) --------------------------------------------------------------------------------------------------------
-- A plane spot with a limit takes only aircraft that were measured and fit. One model at a time is loaded, measured and released while
-- you are near such a hangar of yours; the results are stored. Airliners are left out: they fit airports only.
-- Near a dock of yours the boats are measured: how far away they must stay depends on their length.
-- MISC::GET_MODEL_DIMENSIONS "u64,buf,buf->" as in korpsicle/real-garages-vi (MIT): lowest and highest corner, x = width, y = length.
local SIZE_KEY, MEASURE_NEAR = "plane_sizes", 60
local sizes = nil -- id -> { w, l, h } in metres
local tried = {} -- id -> true: asked this session, whatever came out
local job = nil -- { p, t }: the model being measured
local job_at = 0

local function sane(v) return type(v) == "number" and v > 0 and v <= 100 end -- false for NaN too
function known()
	if not sizes then
		sizes = {}
		local ok, v = pcall(vise.storage.get, SIZE_KEY)
		if ok and type(v) == "table" then
			for id, x in pairs(v) do
				if type(x) == "table" and sane(x.w) and sane(x.l) and sane(x.h) then sizes[id] = { w = x.w, l = x.l, h = x.h } end
			end
		end
	end
	return sizes
end

-- "yes", "no" (too big) or "unknown" (not measured)
function P.fits(p, spot)
	local limit = spot and spot.limit
	if not limit then return "yes" end
	local s = known()[p.id]
	if not s then return "unknown" end
	return if s.w <= limit.width and s.l <= limit.length and s.h <= limit.height then "yes" else "no"
end

-- which spot of a home takes this aircraft, and does it fit ("yes", "no", "unknown", "unset"): an airport's spot takes all of them,
-- elsewhere it is the hangar's spot, or its second spot outside for the ones that are too big. Airliners fit airports only.
function P.spot_for(p, h)
	if h.boat_spot then return h.boat_spot, if P.is_set(h.boat_spot) then "yes" else "unset" end
	if h.air_spot then return h.air_spot, if P.is_set(h.air_spot) then "yes" else "unset" end
	local spot = h.plane_spot
	if p.airliner then return spot, "no" end
	if spot and spot.too_short and spot.too_short[p.id] then return spot, "short" end -- fits, but can't take off there
	if spot and spot.only and spot.only ~= p.type then return spot, "type" end -- a helipad: helicopters only
	local fit = P.fits(p, spot)
	if fit == "no" and spot.outside then return spot.outside, "yes" end
	return spot, fit
end

local function stop_measuring()
	if not job then return end
	call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", job.p.model)
	job = nil
end

local function read_size(p)
	local lo, hi = buffer.create(32), buffer.create(32)
	if not call("MISC::GET_MODEL_DIMENSIONS", "u64,buf,buf->", p.model, lo, hi) then return nil end
	local function side(at) return buffer.readf32(hi, at) - buffer.readf32(lo, at) end
	local w, l, h = side(0), side(4), side(8)
	if sane(w) and sane(l) and sane(h) then return { w = w, l = l, h = h } end
	return nil
end

-- call every tick; pos = nil during a mission
function P.measure(dt, pos, houses)
	job_at -= dt
	if pos and job_at > 0 then return end
	job_at = 0.5
	local near = nil -- the place you are at: it measures what it sells
	if pos then
		for _, h in ipairs(houses) do
			local s = h.owned and (h.boat_spot or h.plane_spot)
			if s and (s.limit or (h.boat_spot and P.is_set(s))) and dist(pos.x, pos.y, s.x, s.y) <= MEASURE_NEAR then near = h break end
		end
	end
	if not near or halted then return stop_measuring() end
	if order and order.stage ~= "wait" then return end -- one model at a time, the ordered plane first
	if not job then
		for _, p in ipairs(PLANES) do
			if P.sells(near, p) and not p.airliner and not tried[p.id] and not known()[p.id] then
				if call("STREAMING::REQUEST_MODEL", "u64->", p.model) then job = { p = p, t = 0 } else tried[p.id] = true end
				return
			end
		end
		return
	end
	job.t += 0.5
	local p = job.p
	local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", p.model)
	if not (ok and loaded == true) and job.t < 8 then return end
	tried[p.id] = true
	local s = if ok and loaded == true then read_size(p) else nil
	stop_measuring()
	if not s then return log("size of the " .. p.name .. " NOT measured" .. (if ok and loaded == true then "" else ", the model did not load"), p.type) end
	known()[p.id] = s
	local okw, r = pcall(vise.storage.set, SIZE_KEY, known())
	log(string.format("size of the %s: width %.1f, length %.1f, height %.1f m%s", p.name, s.w, s.l, s.h, if okw and r ~= false then "" else " (not stored)"), p.type)
end

function P.unload()
	stop_measuring()
	unmark("script unloaded")
end

-- The game's own vehicles must not appear on a spot with no_game_vehicles = true once you own the place: its vehicle generators are
-- switched off in a box around the spot, near it only, again every 30 s (call as in estates_garage.luau, "game car spawns").
-- One that stands there already stays until you order (own_plane).
local GEN = { "VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA", "0x62AF3F33444ECB04" }
local gen_t, gen_at, gen_told = 0, {}, {}
function P.no_generators(dt, pos, houses)
	gen_t += dt
	for _, h in ipairs(houses) do
		local s = h.owned and h.plane_spot
		if s and s.no_game_vehicles and dist(pos.x, pos.y, s.x, s.y) < 300 and gen_t >= (gen_at[h.id] or 0) then
			gen_at[h.id] = gen_t + 30
			local ok = call(GEN[1], "v3,v3,b,b->", s.x - 15, s.y - 15, s.z - 5, s.x + 15, s.y + 15, s.z + 8, false, true)
			if not ok then ok = call(GEN[2], "v3,v3,b,b->", s.x - 15, s.y - 15, s.z - 5, s.x + 15, s.y + 15, s.z + 8, false, true) end
			if (gen_told[h.id] or 0) < 2 then -- twice: the first line can get lost in VISE's limit of 16 log lines per tick
				gen_told[h.id] = (gen_told[h.id] or 0) + 1
				log("the game's own vehicles at " .. h.name .. " switched off ok=" .. tostring(ok))
			end
		end
	end
end

-- ---- unlocks and purchase --------------------------------------------------------------------------------------------
-- the unlock table, or nil when storage cannot be read (nothing stored yet = empty table)
local function unlocks()
	local ok, v = pcall(vise.storage.get, KEY)
	if not ok then return nil end
	if v == nil then return {} end
	return if type(v) == "table" then v else nil
end

function P.price(p) return if (PLANE_TEST and p.type ~= "boat") or (HELI_TEST and p.type == "heli") or (BOAT_TEST and p.type == "boat") then TEST_PRICE else p.price end
P.homes = {} -- the homes, set by estates.luau
function P.for_sale(p)
	if not p.airliner then return true end
	for _, h in ipairs(P.homes) do
		if h.owned and P.is_set(h.air_spot) then return true end
	end
	return false
end
function P.owned(p)
	local u = unlocks()
	return u ~= nil and u[p.id] == true
end

-- does the game itself say this model is of the listed type? An error is not a yes. (name, then hash, as in estates_garage.luau)
local TYPE_CHECK = {
	plane = { "VEHICLE::IS_THIS_MODEL_A_PLANE", "0x535078529427C5E3" },
	heli = { "VEHICLE::IS_THIS_MODEL_A_HELI", "0x6241EB3F464A92E9" },
	boat = { "VEHICLE::IS_THIS_MODEL_A_BOAT", "0xA48BC4EA86630383" },
}
local function type_confirmed(p)
	local n = TYPE_CHECK[p.type]
	local ok, r = call(n[1], "u64->b", p.model)
	if not ok then ok, r = call(n[2], "u64->b", p.model) end
	log("model check " .. p.name .. " " .. p.model .. " ok=" .. tostring(ok) .. " " .. p.type .. "=" .. tostring(r), p.type)
	return ok and r == true
end

-- pay(price) -> paid, from wallet, from bank (it tells the player why not). refund(wallet, bank) -> all of it given back.
function P.buy(p, pay, refund, say, money)
	if not P.for_sale(p) then return false end
	local u = unlocks()
	if not u then
		log("unlocks not readable, " .. p.name .. " not bought", p.type)
		say(P.title(p.type), "Can't read your " .. noun(p.type) .. "s right now. Nothing was bought.")
		return false
	end
	if u[p.id] == true then say(P.title(p.type), "The " .. p.name .. " is already yours.") return false end
	if not type_confirmed(p) then
		say(P.title(p.type), "The game doesn't know the " .. p.name .. ". Nothing was bought.")
		return false
	end
	local price = P.price(p)
	local paid, wallet, bank = pay(price)
	if not paid then return false end
	log(string.format("paid %s for %s (wallet %d, bank %d)", money(price), p.name, wallet, bank), p.type)
	local new = table.clone(u)
	new[p.id] = true
	local ok, r = pcall(vise.storage.set, KEY, new)
	if ok and r ~= false and P.owned(p) then
		log(p.name .. " unlock stored", p.type)
		say(p.name .. " unlocked", if p.type == "boat" then "Bring it out at any dock with a boat spot." else "Bring it out at any hangar with a plane spot.")
		return true
	end
	-- not stored: make sure it is not half stored either, then give back what was paid
	new[p.id] = nil
	pcall(vise.storage.set, KEY, new)
	local back = refund(wallet, bank)
	log(p.name .. " unlock could NOT be stored (" .. tostring(r) .. "), refund ok=" .. tostring(back), p.type)
	if back then say(P.title(p.type), "Saving the " .. p.name .. " failed. You got your " .. money(price) .. " back.")
	else say(P.title(p.type), "Saving the " .. p.name .. " failed, and so did the refund of " .. money(price) .. ".") end
	return false
end

-- ---- bringing out ----------------------------------------------------------------------------------------------------
local function unload(o) if o.stage ~= "wait" then call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", o.plane.model) end end

-- ends the running order (mission, save load, 10 minutes, ...); returns the plane's name and type when there was one
function P.drop(why)
	local o = order
	if not o then return nil end
	order = nil
	unload(o)
	log(o.plane.name .. " order dropped: " .. why, o.plane.type)
	return o.plane.name, o.plane.type
end

-- save load or new player ped: no order survives. The handle is forgotten when its plane is gone, which it is after a save load;
-- after a mere character switch the plane still exists and still counts as the one that is out.
function P.reset(why)
	P.drop(why)
	if out and not alive(out.h) then
		log(out.name .. " handle forgotten: " .. why, out.type)
		unmark(why)
		out = nil
	end
end

-- Is the last plane in the way of a new one? Returns the reason for the player, or nil.
local function still_out(ped, spot)
	if not out then return nil end
	if not alive(out.h) then unmark(noun(out.type) .. " gone") out = nil return nil end
	local got, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if got and veh == out.h then return "You're sitting in your " .. noun(out.type) .. "." end
	local okc, x, y = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", out.h, true)
	if not okc or type(x) ~= "number" then return "Can't tell where your last " .. noun(out.type) .. " is. Try again." end
	if dist(x, y, spot.x, spot.y) <= (spot.still or STILL_THERE) then return "Your " .. noun(out.type) .. " is already out there." end
	return nil
end

-- order a plane to a hangar's plane spot
function P.bring(p, h, ped, say)
	if not P.owned(p) or not P.sells(h, p) then return end
	local title, thing = P.title(p.type), noun(p.type)
	if not (h.plane_spot or h.air_spot or h.boat_spot) then
		log("no " .. thing .. " spot at " .. tostring(h.name), p.type)
		return say(h.name, if thing == "boat" then "No boat spot at this dock yet." else "No plane spot at this hangar yet.")
	end
	if halted then return say(title, title .. " stopped working this session. Restart the game.") end
	if order and order.stage == "find" then return say(title, "Your " .. order.plane.name .. " is on its way already.") end
	local spot, fit = P.spot_for(p, h)
	if fit == "unset" then return say(title, "There is no " .. thing .. " spot here yet.") end
	if fit ~= "yes" then return say(title, if fit == "no" then "The " .. p.name .. " is too big for this spot." elseif fit == "short" then "The runway here is too short for the " .. p.name .. "." elseif fit == "type" then "Only helicopters can land here." else "The " .. p.name .. " isn't measured yet.") end
	local why = still_out(ped, spot)
	if why then
		log(p.name .. " not ordered: " .. why, p.type)
		return say(title, why)
	end
	P.drop("replaced by a new order")
	order = { plane = p, spot = spot, stage = "wait", age = 0, t = 0 }
	log(string.format("%s ordered to %.1f %.1f %s", p.name, spot.x, spot.y, if spot.z then string.format("%.1f", spot.z) else "(ground)"), p.type)
	if h.air_spot then
		local okw, set_ok, no = pcall(GameUI.map.destination.set_coords, { x = spot.x, y = spot.y, z = spot.z or h.area.z })
		if not (okw and set_ok) then log("waypoint not set: " .. tostring(no or set_ok)) end
		return say(title, string.format("Your %s will be waiting on your plane spot. It's on your map.", p.name))
	end
	say(title, string.format(spot.order_text or ("Your %s is coming to your " .. thing .. " spot."), p.name))
end

-- The game's own plane on a spot with own_plane = true: is this it? Every answer has to be a clear one. Returns its model, or nil and why not.
local function games_own(v, spot)
	local okc, x, y = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", v, true)
	if not okc or type(x) ~= "number" or dist(x, y, spot.x, spot.y) > (spot.own_near or 4) then return nil, "more than " .. (spot.own_near or 4) .. " m from the spot" end
	local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", v)
	if not okm or zero(model) then return nil, "model not readable" end
	local kind = spot.only or "plane"
	local okp, right = call(TYPE_CHECK[kind][1], "u64->b", model)
	if not okp then okp, right = call(TYPE_CHECK[kind][2], "u64->b", model) end
	if not (okp and right == true) then return nil, "not a " .. kind end
	if out and v == out.h then return nil, "your last plane" end
	local okl, last = call("PLAYER::GET_PLAYERS_LAST_VEHICLE", "->h")
	if not okl or last == v then return nil, "the vehicle you used last" end
	local oke, mission = call("ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", v)
	if not (oke and mission == false) then return nil, "a mission entity" end
	local oks, free = call("VEHICLE::IS_VEHICLE_SEAT_FREE", "h,i32->b", v, -1)
	local okn, n = call("VEHICLE::GET_VEHICLE_NUMBER_OF_PASSENGERS", "h->i32", v)
	if not (oks and free == true and okn and n == 0) then return nil, "somebody is in it" end
	return model, string.format("%.1f, %.1f", x, y)
end

-- Removes it. DELETE_ENTITY takes a pointer to the handle and sets it to zero when the entity is gone ("buf->", VISE's mission_flow.luau);
-- after that no native may touch the handle again. DELETE_VEHICLE is known to crash on vehicles of the game, so it is not used.
local function remove_games_own(v, spot)
	local model, info = games_own(v, spot)
	if not model then return log("what stands on the spot stays: " .. info) end
	call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
	local b = buffer.create(16)
	buffer.writestring(b, 0, v, 16)
	local ok = call("ENTITY::DELETE_ENTITY", "buf->", b)
	local gone = ok and buffer.readstring(b, 0, 16) == string.rep("\0", 16)
	log(string.format("the game's own plane, model %s at %s: %s", tostring(model), info, if gone then "removed" else "NOT removed (call ok=" .. tostring(ok) .. ")"))
	if not gone then
		local again = buffer.create(16)
		buffer.writestring(again, 0, v, 16)
		call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", again) -- it stays: back to the game
	end
	return gone
end

-- how the plane ended up on an indoor spot, for the log only
local function log_place(v, name, spot)
	local pos = where(v)
	local okh, hd = call("ENTITY::GET_ENTITY_HEADING", "h->f32", v)
	local oks, room = call("INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", spot.x, spot.y, spot.z)
	local okv, inside = call("INTERIOR::GET_INTERIOR_FROM_ENTITY", "h->i32", v)
	log(string.format("%s stands at %s, heading %s, interior of the spot %s, of the plane %s", name,
		if pos then string.format("%.1f %.1f %.1f (%.1f m above the spot)", pos.x, pos.y, pos.z, pos.z - spot.z) else "?",
		if okh then tostring(hd) else "?", if oks then tostring(room) else "?", if okv then tostring(inside) else "?"))
end

-- The ground at a spot without a height, or nil while the game has none loaded. Looked for downwards from a little above the player, as in
-- korpsicle/real-garages-vi (MIT) and VISE's world_nav.luau: z and normal come back in buffers.
local function ground_at(spot, from)
	call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", spot.x, spot.y, from)
	for _, up in ipairs({ 3, 12, 40 }) do
		local out_z, normal = buffer.create(4), buffer.create(16)
		local ok, hit = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", spot.x, spot.y, from + up, out_z, normal)
		if ok and hit == true then
			local z = buffer.readf32(out_z, 0)
			if z == z and z > -100 and z < 1000 then return z end
		end
	end
	return nil
end

-- ---- docks without a fixed boat spot (H38) -----------------------------------------------------------------------------
-- A boat_spot with zone = metres is only the middle of an area: when the model is loaded the mod looks for free water in it, ring by ring
-- outwards. WATER::GET_WATER_HEIGHT_NO_WAVES (v3, f32* -> bool, VISE's natives notes) is false where solid ground, a pier or a roof lies
-- above the water, so docks and banks fall out by themselves.
local SHALLOW = 1.2 -- m of water a boat needs, where the game tells the bottom
local function water_at(x, y, from)
	local z = buffer.create(16)
	local ok, wet = call("WATER::GET_WATER_HEIGHT_NO_WAVES", "v3,buf->b", x, y, from, z)
	if not (ok and wet == true) then return nil end
	local h = buffer.readf32(z, 0)
	return if h == h and h > -100 and h < 1000 and h < from then h else nil
end
local function wet_around(x, y, from, radius)
	local n = 0
	for k = 0, 7 do
		if water_at(x + math.cos(k * math.pi / 4) * radius, y + math.sin(k * math.pi / 4) * radius, from) then n += 1 end
	end
	return n
end
local function deep_enough(x, y, surface)
	local out_z, normal = buffer.create(4), buffer.create(16)
	local ok, hit = call("MISC::GET_GROUND_Z_AND_NORMAL_FOR_3D_COORD", "v3,buf,buf->b", x, y, surface + 0.5, out_z, normal)
	if not (ok and hit == true) then return true end -- no answer: the water is taken as deep
	local ground = buffer.readf32(out_z, 0)
	return ground ~= ground or surface - ground >= SHALLOW or ground > surface
end
-- one ring; the best place on it, or nil. Best = most open water 25 m around.
local function half_length(p)
	local size = known()[p.id]
	return (if size then math.max(size.w, size.l) / 2 else 30) + 2 -- not measurable: taken as a ship
end
local function kept_out(zone, x, y, room) -- inside the polygon, or closer than room to its edge
	if not zone then return false end
	local inn, j = false, #zone
	for i = 1, #zone do
		local a, b = zone[i], zone[j]
		if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then inn = not inn end
		local ex, ey = b[1] - a[1], b[2] - a[2]
		local t = math.max(0, math.min(1, ((x - a[1]) * ex + (y - a[2]) * ey) / math.max(0.001, ex * ex + ey * ey)))
		if dist(x, y, a[1] + ex * t, a[2] + ey * t) < room then return true end
		j = i
	end
	return inn
end
local function free_water(spot, radius, p, pos)
	local half = half_length(p) -- ships can be far longer than the usual distances
	local from, r = spot.z + 8, room(p)
	local apart, clear = math.max(r.min, half + 4), math.max(r.clear, half + 2)
	local best, most = nil, -1
	for k = 0, 15 do
		local a = k * math.pi / 8
		local x, y = spot.x + math.cos(a) * radius, spot.y + math.sin(a) * radius
		local surface = if dist(x, y, pos.x, pos.y) >= apart and not kept_out(spot.keep_out, x, y, half) then water_at(x, y, from) else nil
		if surface and wet_around(x, y, from, half) == 8 and deep_enough(x, y, surface) then
			local blocker, answered = at_spot({ x = x, y = y, z = surface }, clear)
			local open = wet_around(x, y, from, 25)
			if answered and not blocker and open > most then
				most = open
				best = { x = x, y = y, z = surface, h = math.atan2(-(x - spot.x), y - spot.y), still = 0, order_text = spot.order_text } -- bow away from the dock
			end
		end
	end
	return best, most
end

-- call every tick outside missions; pos = player position
function P.tick(dt, ped, pos, say)
	local o = order
	if not o then return end
	o.age += dt
	o.t += dt
	step_at -= dt
	if step_at > 0 then return end
	step_at = 0.5
	local p, spot = o.plane, o.spot
	if halted then order = nil return end

	if o.stage == "find" then
		-- sent and taken: only look for it, never send again
		local v = at_spot(spot, room(p).clear, p.model)
		if v then
			out = { h = v, name = p.name, model = p.model, type = p.type }
			call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", v, true, true)
			log(p.name .. " found on the " .. noun(p.type) .. " spot, handle kept", p.type)
			mark(p.name, where(v) or { x = spot.x, y = spot.y, z = spot.z }, if p.type == "boat" then boat_marker_style else marker_style, p.type)
			if spot.limit then log_place(v, p.name, spot) end
		elseif o.t > FIND_SECONDS then
			log(p.name .. " was sent but NOT found within " .. FIND_SECONDS .. " s, not sent again", p.type)
		else
			return
		end
		unload(o)
		order = nil
		return
	end

	if o.age > ORDER_SECONDS then
		P.drop("10 minutes are over")
		return say(P.title(p.type), "Your " .. p.name .. " didn't wait. Order it again at the " .. (if p.type == "boat" then "dock." else "hangar."))
	end
	local d = dist(pos.x, pos.y, spot.x, spot.y)
	if (d < room(p).min and not spot.zone) or d > (spot.max or SPAWN_MAX) then
		unload(o)
		o.stage = "wait"
		-- standing at the spot and waiting: say why nothing comes, once per order
		if d < room(p).min then
			o.close = (o.close or 0) + 0.5
			if o.close >= 4 and not o.close_told then
				o.close_told = true
				log(string.format("%s waits, you are %.0f m from the spot, it needs %d m", p.name, d, room(p).min), p.type)
				say(P.title(p.type), string.format("You're too close. Your %s comes when you are %d m away.", p.name, room(p).min))
			end
		end
		return
	end
	if o.stage == "wait" then
		stop_measuring()
		if not call("STREAMING::REQUEST_MODEL", "u64->", p.model) then
			P.drop("the model could not be requested")
			return say(P.title(p.type), "The game couldn't load the " .. p.name .. ".")
		end
		if d > GROUND_FAR and spot.z then call("STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", spot.x, spot.y, spot.z) end
		o.stage, o.t = "load", 0
	end
	local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", p.model)
	if not (ok and loaded == true) then
		if o.t > LOAD_SECONDS then
			P.drop("the model did not load within " .. LOAD_SECONDS .. " s")
			say(P.title(p.type), "The game couldn't load the " .. p.name .. ".")
		end
		return
	end
	o.t = 0

	if spot.zone then
		if not known()[p.id] and not o.sized then -- the model is loaded now: its real size, before a ship lands on the dock
			o.sized = true
			known()[p.id] = read_size(p)
		end
		local zone = math.max(spot.zone, half_length(p) * 3)
		o.ring = if o.ring and o.ring + 6 <= zone then o.ring + 6 else 12 -- one ring per check; after the last one again from the first
		local found, open = free_water(spot, o.ring, p, pos)
		if not found then
			o.dry = (o.dry or 0) + 1
			if o.dry * 6 > zone and not o.dry_told then -- every ring once
				o.dry_told = true
				log(string.format("no free water within %.0f m of the dock, %s waits", zone, p.name), p.type)
				say(P.title(p.type), "No free water around the dock. Your " .. p.name .. " waits for a free place.")
			end
			return
		end
		log(string.format("free water at %.1f %.1f %.2f, %d m from the dock, %d/8 open water around", found.x, found.y, found.z, o.ring, open), p.type)
		o.spot, spot = found, found
		d = dist(pos.x, pos.y, spot.x, spot.y)
	end
	if not spot.z then
		local z = ground_at(spot, pos.z)
		if not z then
			o.groundless = (o.groundless or 0) + 0.5
			if o.groundless >= 3 and not o.ground_told then
				o.ground_told = true
				log(string.format("no ground at the spot yet, %s waits (you are %.0f m away)", p.name, d), p.type)
				say(P.title(p.type), "The ground at the spot isn't loaded yet. Your " .. p.name .. " waits, drive a bit closer.")
			end
			return
		end
		log(string.format("ground at the spot: %.1f", z), p.type)
		spot = table.clone(spot)
		spot.z = z
		o.spot = spot
	end

	local why = still_out(ped, spot) -- the last plane may have moved since the order
	if why then
		P.drop(why)
		return say(P.title(p.type), why)
	end
	local blocker, answered, seen = at_spot(spot, room(p).clear)
	if answered and not o.counted then
		o.counted = true
		log(string.format("spot check: %d vehicle(s) near the spot, you are %.0f m away", seen, d), p.type)
	end
	if not answered then
		P.drop("the " .. noun(p.type) .. " spot could not be checked")
		return say(P.title(p.type), "Can't check the " .. noun(p.type) .. " spot right now. Try again.")
	end
	if blocker and spot.own_plane and not o.cleared then
		o.cleared = true -- one try per order
		if remove_games_own(blocker, spot) then return end -- go on at the next check
	end
	if blocker then
		if not o.told then
			o.told = true
			log(noun(p.type) .. " spot blocked, " .. p.name .. " waits", p.type)
			say(P.title(p.type), "The " .. noun(p.type) .. " spot is blocked.")
		end
		return
	end
	if out then
		local b = buffer.create(16)
		buffer.writestring(b, 0, out.h, 16)
		local okr = call("ENTITY::SET_ENTITY_AS_NO_LONGER_NEEDED", "buf->", b)
		log(out.name .. " released to the game ok=" .. tostring(okr), out.type)
		unmark("released")
		out = nil
	end
	local sent, taken = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", p.model, spot.x, spot.y, spot.z + 0.5, spot.h)
	if sent and taken == 0 then
		if not o.busy then o.busy = true log("spawn queue busy, trying again", p.type) end
		return
	end
	if sent and taken == 1 then
		log(string.format("%s spawn sent (you are %.0f m away)", p.name, d), p.type)
		o.stage, o.t = "find", 0
		return
	end
	P.drop("the game refused the " .. noun(p.type) .. " (" .. tostring(taken) .. ")")
	say(P.title(p.type), "The game refused the " .. p.name .. ".")
end

-- ---- the picture beside the menu (H17) ---------------------------------------------------------------------------------
-- First choice: VISE's own ui_kit_draw with the game's sprites, drawn on the tick. It works while frame generation keeps VISE's
-- overlay off. Without it: vise.ui.draw_image in an overlay HUD callback. Without both: no picture, the menu does not care.
-- Units: the screen is 1080 high and as wide as its shape makes it (1920 at 16:9, 2520 at 21:9). The game's list starts in the middle
-- of the screen and runs to the right, so the picture sits left of the middle.
local PIC_W, PIC_H, PIC_GAP, PIC_Y, CAPTION_H, EDGE = 512, 256, 90, 381, 78, 8
local PIC_TINT = 0.8 -- 1 = as in the file; the clouds are burnt out white in the game
local PIC_DIR = "estates_assets/planes/"
local hud = nil -- { path, name, sub, frames }: what the overlay callback shows; the tick renews it
local pic_told, pic_bad, misses, screen_at = false, {}, 0, 0

local function no_pictures(why)
	if not pic_told then
		pic_told = true
		log("no picture: " .. why .. ". The menu works without it")
	end
end

local okk, Kit = pcall(require, "ui_kit_draw")
if okk then Kit.hooks.game_atlas = function() return nil, "not used by Estates" end else Kit = nil end -- the kit's own font is enough

local function place(width) return width / 2 - PIC_GAP - PIC_W, PIC_Y end

local function draw_kit(dt, p, sub)
	screen_at -= dt
	if screen_at <= 0 then
		screen_at = 2
		local bw, bh = buffer.create(8), buffer.create(8)
		if call("0xB7AE79EB148BBA50", "buf,buf->", bw, bh) then -- GRAPHICS::GET_ACTUAL_SCREEN_RESOLUTION
			local w, h = buffer.readi32(bw, 0), buffer.readi32(bh, 0)
			if w >= 320 and h >= 200 and w <= 16384 and h <= 16384 then Kit.set_screen(w, h) end
		end
	end
	Kit.begin_frame(dt)
	if Kit.backend() ~= "game" then return false end
	local pic = Kit.picture(PIC_DIR .. p.id .. ".png", "estates_plane_" .. p.id)
	if pic then
		local x, y = place(Kit.width())
		Kit.rect(x - EDGE, y - EDGE, PIC_W + EDGE * 2, PIC_H + CAPTION_H + EDGE, { 12, 12, 16, 0.75 })
		Kit.image(pic, x, y, PIC_W, PIC_H, { 255 * PIC_TINT, 255 * PIC_TINT, 255 * PIC_TINT, 1 })
		Kit.text(p.name, x + 14, y + PIC_H + 8, { size = 32, face = "bold" })
		Kit.text(sub, x + 14, y + PIC_H + 44, { size = 24 })
	else
		no_pictures(p.id .. ".png could not be loaded")
	end
	Kit.end_frame()
	return true
end

-- the overlay's turn (render thread): no natives in here
local function draw_hud()
	local o = hud
	if not o then return end
	o.frames += 1
	if o.frames > 60 or pic_bad[o.path] then return end -- the tick stopped renewing it (pause, reload)
	local ui = vise.ui
	if type(ui.draw_image) ~= "function" then return no_pictures("this VISE has no draw_image") end
	local sw, sh = ui.viewport_size()
	if sw <= 0 or sh <= 0 then return end
	local k = sh / 1080
	local x, y = place(sw / k)
	ui.draw_rect((x - EDGE) * k, (y - EDGE) * k, (PIC_W + EDGE * 2) * k, (PIC_H + CAPTION_H + EDGE) * k, 0.05, 0.05, 0.06, 0.75, 0)
	if not ui.draw_image(PIC_DIR .. o.path, x * k, y * k, PIC_W * k, PIC_H * k, PIC_TINT, PIC_TINT, PIC_TINT, 1) then
		misses += 1 -- a missing file never loads; a few misses can also mean that the overlay is not ready yet
		if misses < 30 then return end
		misses, pic_bad[o.path] = 0, true
		return no_pictures(o.path .. " could not be drawn")
	end
	ui.draw_text_px((x + 14) * k, (y + PIC_H + 8) * k, o.name, 30 * k, 1, 1, 1, 1, 2, 0)
	ui.draw_text_px((x + 14) * k, (y + PIC_H + 44) * k, o.sub, 23 * k, 1, 1, 1, 1, 0, 0)
end
if vise.ui and vise.ui.on_hud then
	pcall(vise.ui.on_hud, function()
		local ok, e = pcall(draw_hud)
		if not ok then
			hud = nil
			no_pictures("drawing failed: " .. tostring(e))
		end
	end)
end

-- call every tick; p = the aircraft of the highlighted row, nil = show nothing
function P.picture(dt, p, money)
	if not p or p.no_picture then hud = nil return end
	local sub = if P.owned(p) then "yours" elseif not P.for_sale(p) then "needs a bigger spot" else money(P.price(p))
	if Kit then
		local ok, drawn = pcall(draw_kit, dt, p, sub)
		if ok and drawn then hud = nil return end
		if not ok then
			Kit = nil
			log("sprite drawing failed, trying the overlay: " .. tostring(drawn))
		end
	end
	if not (vise.ui and vise.ui.available and vise.ui.available()) then
		hud = nil
		return no_pictures("no game sprites and no overlay")
	end
	hud = { path = p.id .. ".png", name = p.name, sub = sub, frames = 0 }
end

return P
