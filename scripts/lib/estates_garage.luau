--!nonstrict
-- Parking zones. A car you leave inside the zone of an owned home (h.garage = { zone = { {x,y}, ... }, max = 3 }) is remembered
-- (model, position, heading) and put back after a save/reload. Works for stolen cars too.
-- Mod-spawned cars are fresh and unowned: no damage is carried over. H14: paint, rims and parts are (entry.look, estates_look.luau).
-- Spawn recipe: VISE docs/luau-cookbook.md, "Putting a Vehicle in the World".
-- G5: every stored entry has a uid; for this session the script keeps the HANDLE of the real car behind each entry (the car you
-- parked, or the one it spawned and then found again). A car that still exists is never spawned a second time; handles are
-- invalid after a save load, then the entry is spawned once and its new car is found and kept again.
local M = {}
local SPOT_R, NEAR, FAR = 4.0, 80, 120
local ride, order, t, halted = nil, nil, 0, false
local done = {} -- entry uid -> true once dealt with on this visit
local live = {} -- entry uid -> handle of its car (this session only, never saved)
local gone_at = {} -- entry uid -> when its car was first seen outside the zone
local GONE_SECONDS = 4 -- outside the zone this long, without a save load, before its place is freed
local set = nil -- reusable itemset for vehicle lookups
local okl, Look = pcall(require, "estates_look")
if not okl then
	vise.log("estates look: not loaded (" .. tostring(Look) .. "), cars keep model and place only")
	Look = nil
end
local LOOK_EVERY, LOOK_TRIES, LOOK_ROOM = 0.25, 20, 40000 -- LOOK_ROOM: characters for all looks together, the storage file has a size cap
local jobs = {} -- looks being fitted onto cars this script just spawned: { h, look, model, name, tries, wait }

local function call(name, sig, ...)
	if halted then return false end
	local r = table.pack(pcall(vise.native.call, name, sig, ...))
	if not r[1] then
		if string.find(tostring(r[2]), "internal", 1, true) then
			halted = true
			vise.log("estates garage: STOPPED, " .. name .. " crashed (" .. tostring(r[2]) .. ")")
		end
		return false
	end
	return table.unpack(r, 1, r.n)
end

local function dist(ax, ay, bx, by) local dx, dy = ax - bx, ay - by return math.sqrt(dx * dx + dy * dy) end
local function zero(v) return v == nil or v == 0 or (type(v) == "string" and string.match(v, "^0[xX]0*$") ~= nil) end
local function same_model(a, b)
	if a == b or tostring(a) == tostring(b) then return true end
	local na, nb = tonumber(a), tonumber(b)
	return na ~= nil and na == nb
end

-- model type for the log (IS_THIS_MODEL_A_* checks, hash as fallback)
local TYPES = {
	{ "car", "VEHICLE::IS_THIS_MODEL_A_CAR", "0x53852E42645E00E9" },
	{ "boat", "VEHICLE::IS_THIS_MODEL_A_BOAT", "0xA48BC4EA86630383" },
	{ "heli", "VEHICLE::IS_THIS_MODEL_A_HELI", "0x6241EB3F464A92E9" },
	{ "plane", "VEHICLE::IS_THIS_MODEL_A_PLANE", "0x535078529427C5E3" },
	{ "bike", "VEHICLE::IS_THIS_MODEL_A_BIKE", "0xDEDA33888CCE42E0" },
	{ "quad", "VEHICLE::IS_THIS_MODEL_A_QUADBIKE", "0xEAFCEB0E8164EABF" },
}
local function type_of(model)
	local tt = {}
	for _, n in ipairs(TYPES) do
		local ok, r = call(n[2], "u64->b", model)
		if not ok then ok, r = call(n[3], "u64->b", model) end
		if ok and r == true then tt[#tt + 1] = n[1] end
	end
	return #tt > 0 and table.concat(tt, "+") or "unknown"
end

-- ---- handle helpers --------------------------------------------------------------------------------------------------
local function alive(h)
	if type(h) ~= "string" or not vise.native.handle_valid(h) then return false end
	local ok, ex = call("ENTITY::DOES_ENTITY_EXIST", "h->b", h)
	return ok and ex == true
end

-- model (as text), x, y, z, heading of a live vehicle
local function info(h)
	local okm, mdl = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
	local okc, x, y, z = call("ENTITY::GET_ENTITY_COORDS", "h,b->v3", h, true)
	if not (okm and okc) then return nil end
	local okh, hd = call("ENTITY::GET_ENTITY_HEADING", "h->f32", h)
	return tostring(mdl), x, y, z, okh and hd or 0.0
end

-- make it a mission entity so the game keeps it
local function claim(h) call("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", h, true, true) end

local function claimed_set()
	local s = {}
	for _, h in pairs(live) do s[h] = true end
	return s
end

-- Vehicles within radius of a point, by itemset: the way Rockstar's own script lists them (entity type 2 = vehicles) and the
-- way estates_doors lists objects (type 3). No collision needed, so it works for cars at any distance that are streamed in.
local function vehicles_near(x, y, z, radius)
	local out = {}
	if halted then return out end
	local ok, valid = false, false
	if set then ok, valid = call("ITEMSETS::IS_ITEMSET_VALID", "u64->b", set) end
	if not (ok and valid == true) then
		local made, h = call("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
		if not made or zero(h) then return out end
		set = h
	end
	call("ITEMSETS::_CLEAR_ITEMSET", "u64->", set)
	call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", x, y, z, radius, set, 2)
	local got, n = call("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", set)
	if not (got and type(n) == "number") then return out end
	for i = 0, math.min(n, 60) - 1 do
		local ok2, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, set)
		if ok2 and not zero(item) then
			local g, ent = call("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
			if not (g and vise.native.handle_valid(ent)) then
				g, ent = call("MISC::_GET_VEHICLE_FROM_INDEXED_ITEM", "u64->h", item) -- cells from the disassembly (1 in, 2 out)
			end
			if g and vise.native.handle_valid(ent) then out[#out + 1] = ent end
		end
	end
	return out
end

-- A car of the entry's model already standing on its spot that no other entry keeps? Returns its handle (to adopt) or nil.
local function find_standing(c, claimed, quiet)
	local near = vehicles_near(c.x, c.y, c.z, SPOT_R + 3)
	local nsame, best, bd = 0, nil, nil
	for _, v in ipairs(near) do
		local m, x, y = info(v)
		if m and same_model(m, c.model) then
			nsame += 1
			local dd = dist(x, y, c.x, c.y)
			if dd < SPOT_R and not claimed[v] and (not bd or dd < bd) then best, bd = v, dd end
		end
	end
	if not quiet or best then vise.log(string.format("estates garage: vehicles near spot=%d same-model=%d -> %s", #near, nsame, best and "found" or "none")) end
	return best
end

-- ---- paint and parts (H14) ---------------------------------------------------------------------------------------------
-- The look to store for a car that was just parked, or nil (then the entry works as before H14).
local function look_of(veh, cars, name)
	if not Look then return nil end
	-- parked again while its look is still being fitted: the car is not finished, keep the stored look
	for _, j in ipairs(jobs) do if j.h == veh then return j.look end end
	local ok, look, n = pcall(Look.read, veh)
	if not ok or not look then
		vise.log("estates look: " .. name .. " parts could not be read, nothing stored" .. (ok and "" or (" (" .. tostring(look) .. ")")))
		return nil
	end
	local used = 0
	for _, list in pairs(cars) do
		if type(list) == "table" then
			for _, e in ipairs(list) do used += if type(e.look) == "string" then #e.look else 0 end
		end
	end
	if used + #look > LOOK_ROOM then
		vise.log("estates look: " .. name .. " no room left to store parts")
		return nil
	end
	vise.log("estates look: " .. name .. " " .. n .. " parts stored")
	return look
end

-- fit the looks of freshly spawned cars, one pass on one car per tick
local function look_step(dt)
	for _, j in ipairs(jobs) do j.wait -= dt end
	for i, j in ipairs(jobs) do
		if j.wait <= 0 then
			j.wait = LOOK_EVERY
			local m = if alive(j.h) then info(j.h) else nil
			if not m or not same_model(m, j.model) then
				table.remove(jobs, i)
				vise.log("estates look: " .. j.name .. " car gone, stopped after " .. j.tries .. " tries")
				return
			end
			j.tries += 1
			local ok, took, total, extra = pcall(Look.apply, j.h, j.look)
			if not ok or not took then
				table.remove(jobs, i)
				vise.log("estates look: " .. j.name .. " not fitted" .. (ok and "" or (" (" .. tostring(took) .. ")")))
			elseif (took >= total and (extra == 0 or j.tries >= 3)) or j.tries >= LOOK_TRIES then
				table.remove(jobs, i)
				vise.log(string.format("estates look: %s %d of %d parts on, %d tries", j.name, took, total, j.tries) .. (extra > 0 and (", " .. extra .. " extra") or ""))
			end
			return
		end
	end
end

-- ---- spawning --------------------------------------------------------------------------------------------------------
local function spawn_step(dt)
	local o = order
	o.t += dt
	local c = o.car
	if o.stage == "find" then
		-- the new car: look for it at its spot every 0.5 s for up to 10 s, then keep its handle
		o.poll -= dt
		if o.poll > 0 then return end
		o.poll = 0.5
		local v = find_standing(c, claimed_set(), true)
		if v then
			live[c.uid] = v
			claim(v)
			vise.log("estates garage: car back at " .. o.name .. " (type " .. type_of(c.model) .. "), handle kept")
			if Look and c.look then jobs[#jobs + 1] = { h = v, look = c.look, model = c.model, name = o.name, tries = 0, wait = 0 } end
			call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
			order = nil
		elseif o.t > 10 then
			vise.log("estates garage: the new car at " .. o.name .. " was not found within 10 s, no handle kept")
			call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
			order = nil
		end
		return
	end
	local ok, loaded = call("STREAMING::HAS_MODEL_LOADED", "u64->b", c.model)
	if ok and loaded == true then
		if not o.rechecked then
			-- the model took a while to load: look once more, a car may be standing on the spot by now
			o.rechecked = true
			local v = find_standing(c, claimed_set())
			if v then
				live[c.uid] = v
				claim(v)
				vise.log("estates garage: " .. o.name .. " car already standing (late check), kept, no spawn")
				call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
				order = nil
				return
			end
		end
		local sent, taken = call("VISE::_CREATE_VEHICLE", "u64,v3,f32->i32", c.model, c.x, c.y, c.z + 0.5, c.h)
		if sent and taken == 0 and o.t < 8 then return end -- queue busy
		if sent and taken == 1 then
			o.stage, o.t, o.poll = "find", 0, 1.0
			return
		end
		vise.log("estates garage: the game refused the car at " .. o.name)
	elseif o.t < 8 then
		return
	end
	call("STREAMING::SET_MODEL_AS_NO_LONGER_NEEDED", "u64->", c.model)
	order = nil
end

local function inside_zone(zone, x, y)
	if type(zone) ~= "table" or #zone < 3 then return false end
	local inn, j = false, #zone
	for i = 1, #zone do
		local a, b = zone[i], zone[j]
		if (a[2] > y) ~= (b[2] > y) and x < (b[1] - a[1]) * (y - a[2]) / (b[2] - a[2]) + a[1] then inn = not inn end
		j = i
	end
	return inn
end

-- the owned home whose parking zone holds x,y
local function zone_at(houses, x, y)
	for _, h in ipairs(houses) do
		if h.owned and h.garage and inside_zone(h.garage.zone, x, y) then return h end
	end
	return nil
end

-- Save load / new session / script start: forget which stored cars were dealt with, so every owned home's stored cars are looked
-- at again on the next tick. A car that still exists (tracked handle, or found standing on its spot) is never spawned again.
-- ---- game car spawns -------------------------------------------------------------------------------------------------------
-- H1: the game's own vehicle generators must not put cars into the garage of a home you own. Native (S, handler 0x04A8DE20 and
-- Rockstar's call sites): VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA (v3 corner, v3 corner, bool active, bool), the handler
-- orders the two corners itself (min/max). Box = zone bounding box + 1 m, z = stored cars / house level +-3 m. Applied once per
-- session and home when you are near it (script start, after a save load via M.reset, right after buying), then refreshed every 30 s
-- while you are inside the home's zone (M.tick only runs there).
local GEN_NAME, GEN_HASH, GEN_EVERY, GEN_SHOW = "VEHICLE::SET_ALL_VEHICLE_GENERATORS_ACTIVE_IN_AREA", "0x62AF3F33444ECB04", 30.0, 300.0
local now, gen_at, gen_logged, gen_failed = 0.0, {}, {}, false

local function block_generators(houses, pos, cars)
	if gen_failed then return end
	for _, h in ipairs(houses) do
		local zone = h.owned and h.garage and h.garage.zone
		if type(zone) == "table" and #zone >= 3 and (not gen_at[h.id] or now - gen_at[h.id] >= GEN_EVERY) then
			local x1, y1, x2, y2 = math.huge, math.huge, -math.huge, -math.huge
			for _, p in ipairs(zone) do
				x1, y1, x2, y2 = math.min(x1, p[1]), math.min(y1, p[2]), math.max(x2, p[1]), math.max(y2, p[2])
			end
			if dist(pos.x, pos.y, (x1 + x2) / 2, (y1 + y2) / 2) < GEN_SHOW then
				local z1 = h.area and h.area.z or pos.z
				local z2 = z1
				local list = type(cars) == "table" and cars[h.id]
				if type(list) == "table" then
					for _, c in ipairs(list) do
						if c.z then z1, z2 = math.min(z1, c.z), math.max(z2, c.z) end
					end
				end
				gen_at[h.id] = now
				local ok = call(GEN_NAME, "v3,v3,b,b->", x1 - 1, y1 - 1, z1 - 3, x2 + 1, y2 + 1, z2 + 3, false, true)
				if not ok then ok = call(GEN_HASH, "v3,v3,b,b->", x1 - 1, y1 - 1, z1 - 3, x2 + 1, y2 + 1, z2 + 3, false, true) end
				if not ok then
					gen_failed = true
					vise.log("estates garage: game car spawns could not be blocked at " .. tostring(h.name) .. " (native call failed), not retrying")
					return
				end
				if (gen_logged[h.id] or 0) < 2 then -- twice: the first line can fall victim to the 16-lines-per-tick log limit on a fresh load
					gen_logged[h.id] = (gen_logged[h.id] or 0) + 1
					vise.log(string.format("estates garage: game car spawns blocked at %s (box %.1f %.1f %.1f to %.1f %.1f %.1f)", tostring(h.name), x1 - 1, y1 - 1, z1 - 3, x2 + 1, y2 + 1, z2 + 3))
				end
			end
		end
	end
end

function M.reset(why)
	for k in pairs(gen_at) do gen_at[k] = nil end
	for k in pairs(gen_logged) do gen_logged[k] = nil end
	local n = 0
	for k in pairs(done) do done[k] = nil n += 1 end
	-- H44: handles from before a save load can still answer while the old world is torn down (wrong place). Forget them all; a car that
	-- really still stands there is found again by find_standing.
	for k in pairs(live) do live[k] = nil end
	for k in pairs(gone_at) do gone_at[k] = nil end
	ride = nil
	t = 1 -- run the 0.5 s step on the next tick
	vise.log("estates garage: " .. tostring(why or "reset") .. ", per-visit flags cleared (" .. n .. ")")
end

-- call every tick (not during missions); pos = player position
function M.tick(dt, ped, pos, houses)
	if halted or not ped then return end
	if order then spawn_step(dt) end
	if #jobs > 0 then look_step(dt) end
	now += dt
	t += dt
	if t < 0.5 then return end
	t = 0
	local cars = vise.storage.get("garage3")
	if type(cars) ~= "table" then cars = {} end

	-- every entry gets a uid (entries saved before G5 get theirs here)
	local changed = false
	for _, h in ipairs(houses) do
		local list = cars[h.id]
		if type(list) == "table" then
			for _, e in ipairs(list) do
				if not e.uid then
					cars._n = (cars._n or 0) + 1
					e.uid = cars._n
					changed = true
				end
			end
		end
	end
	if changed then vise.storage.set("garage3", cars) changed = false end

	-- H1: keep the game's own car generators out of owned garages
	if pos and pos.x then block_generators(houses, pos, cars) end

	local _, inside = call("PED::IS_PED_IN_ANY_VEHICLE", "h,b->b", ped, false)
	if inside == true then
		local got, veh = call("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
		if got and vise.native.handle_valid(veh) then
			ride = veh
			-- driving a stored car away frees its place
			local m, x, y = info(veh)
			if m then
				local hm = zone_at(houses, x, y)
				local list = hm and cars[hm.id]
				if list then
					for i = #list, 1, -1 do
						local e = list[i]
						local lh = live[e.uid]
						if lh == veh or (lh == nil and same_model(e.model, m) and dist(e.x, e.y, x, y) < 4) then
							table.remove(list, i)
							live[e.uid] = nil
							vise.storage.set("garage3", cars)
							vise.log("estates garage: " .. hm.name .. " car taken")
						end
					end
				end
			end
		end
		return
	end

	-- just got out: if the car stands in the zone of a home you own, remember it and keep its handle
	if ride then
		local veh = ride
		ride = nil
		if alive(veh) then
			local m, x, y, z, heading = info(veh)
			local okm, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", veh)
			local hm = m and zone_at(houses, x, y)
			if hm and okm then
				local list = cars[hm.id] or {}
				cars[hm.id] = list
				-- same car moved a little: refresh it
				for i = #list, 1, -1 do
					local e = list[i]
					local lh = live[e.uid]
					if lh == veh or (lh == nil and same_model(e.model, m) and dist(e.x, e.y, x, y) < 4) then
						table.remove(list, i)
						live[e.uid] = nil
					end
				end
				if #list >= (hm.garage.max or 3) then
					vise.log("estates garage: " .. hm.name .. " parking is full")
				else
					cars._n = (cars._n or 0) + 1
					local e = { model = model, x = x, y = y, z = z, h = heading, uid = cars._n }
					e.look = look_of(veh, cars, hm.name)
					table.insert(list, e)
					vise.storage.set("garage3", cars)
					live[e.uid] = veh
					done[e.uid] = true
					claim(veh)
					vise.log(string.format("estates garage: kept at %s (%.1f %.1f %.1f), %d car(s), type %s, handle kept", hm.name, x, y, z, #list, type_of(model)))
				end
			end
		end
	end

	local claimed = claimed_set()
	for _, h in ipairs(houses) do
		local list = h.owned and h.garage and cars[h.id]
		if type(list) == "table" then
			for i = #list, 1, -1 do
				local c = list[i]
				local d = dist(pos.x, pos.y, c.x, c.y)
				local lh = live[c.uid]
				local standing = false
				if lh and d <= FAR then
					-- 1. its car still exists: never spawn it again, follow where it is
					local m, x, y, z, heading = nil, nil, nil, nil, nil
					if alive(lh) then m, x, y, z, heading = info(lh) end
					if m and same_model(m, c.model) then
						standing = true
						if inside_zone(h.garage.zone, x, y) then gone_at[c.uid] = nil end
						if not inside_zone(h.garage.zone, x, y) then
							gone_at[c.uid] = gone_at[c.uid] or now
							if now - gone_at[c.uid] < GONE_SECONDS then continue end
							gone_at[c.uid] = nil
							table.remove(list, i)
							live[c.uid] = nil
							vise.storage.set("garage3", cars)
							vise.log("estates garage: " .. h.name .. " car left the zone, place freed")
						elseif dist(c.x, c.y, x, y) > 1.0 or math.abs((heading - c.h + math.pi) % (2 * math.pi) - math.pi) > math.rad(10) then
							c.x, c.y, c.z, c.h = x, y, z, heading
							vise.storage.set("garage3", cars)
						end
					else
						-- handle no longer valid (save load, car deleted): forget it
						live[c.uid] = nil
						claimed[lh] = nil
					end
				end
				if not standing then
					if d > FAR then
						done[c.uid] = nil
					elseif d < NEAR and d > 8 and not done[c.uid] and not order and not live[c.uid] then
						done[c.uid] = true
						local v = find_standing(c, claimed)
						if v then
							live[c.uid] = v
							claimed[v] = true
							claim(v)
							vise.log("estates garage: " .. h.name .. " car already standing, kept, no spawn")
						elseif call("STREAMING::REQUEST_MODEL", "u64->", c.model) then
							vise.log("estates garage: " .. h.name .. " approach, spawning (type " .. type_of(c.model) .. ")")
							order = { car = c, name = h.name, t = 0, stage = "load", poll = 0 }
						end
					end
				end
			end
		end
	end
end

return M
