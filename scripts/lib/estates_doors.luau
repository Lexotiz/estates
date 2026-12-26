--!nonstrict
-- Unlocks the doors around you inside a home you own. No door ids or memory addresses needed.
-- Method (scan nearby objects, ask "are you a door?", clear its lock) learned from AvixWinner's
-- open-all-interiors (GPL-3.0-or-later): github.com/AvixWinner/open-all-interiors
-- DEBUG = true writes setup and test lines to vise.log (your position, map waypoint, every door, ...)
local DEBUG = false
local function note(text) if DEBUG then vise.log(text) end end
local M = {}
local FLAGS = "0x395269F19E3F424E" -- door flags request
local RADIUS, PER_TICK = 8.0, 20
local last_report = ""
local diag_n, diag_seen = 0, {}
local set, cache, born, halted = nil, {}, 0, false
local collect = nil -- set at an airport entry only: told about every door found (H29)
local queue, size, i, wait, clock, reported = false, 0, 0, 0, 0, false
M.opened = {} -- door id -> true, for the log

local function call(name, sig, ...)
	if halted then return false end
	local r = table.pack(pcall(vise.native.call, name, sig, ...))
	if not r[1] then
		-- a native that crashed inside the game: make no more calls until it restarts
		if string.find(tostring(r[2]), "internal", 1, true) then
			halted = true
			vise.log("estates doors: STOPPED, " .. name .. " crashed (" .. tostring(r[2]) .. ")")
		end
		return false
	end
	return true, r[2]
end

local function zero(v) return v == nil or v == 0 or (type(v) == "string" and string.match(v, "^0[xX]0*$") ~= nil) end

-- order matters: asking a non-door for its door crashes the game, so ask "object?" and "door?" first
local function door_of(ent)
	local c = cache[ent]
	if c and collect then collect(ent, c) end
	if c ~= nil then return c or nil end
	cache[ent] = false
	local ok, v = call("ENTITY::IS_ENTITY_AN_OBJECT", "h->b", ent)
	if not ok or v ~= true then return nil end
	ok, v = call("OBJECT::_IS_PROP_A_DOOR", "h->b", ent)
	if not ok or v ~= true then return nil end
	ok, v = call("OBJECT::_GET_DOOR_FROM_ENTITY", "h->u64", ent)
	if ok and not zero(v) then
		cache[ent] = v
		M.known = M.known or {}
		M.known[tostring(v)] = v
		if collect then collect(ent, v) end
		return v
	end
	return nil
end

-- one leaf of a double balcony door is held shut, so the other leaf is the one that opens and the pair does not cancel out
local HOLD = { ["0xD7E0634C4CB9ED3C"] = true } -- West Coast House balcony, leaf at -2808.6 -3324.0
local function unlock(door)
	if HOLD[tostring(door)] then
		call("OBJECT::_SET_DOOR_LOCK_STATE", "u64,i32->", door, 1)
		-- locking alone did not stop it (both leaves swung to 1.00): pin its open ratio to 0 as well
		call("OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", door, 0.0, true, 0)
		if not M.opened["hold" .. tostring(door)] then
			M.opened["hold" .. tostring(door)] = true
			note("estates doors: holding " .. tostring(door) .. " shut")
		end
		return
	end
	local ok, locked = call("OBJECT::_IS_LOCKED_DOOR", "u64->b", door)
	if not ok then return end
	local r2 = "rel2" .. tostring(door)
	if M.opened[r2] == nil or clock - M.opened[r2] > 3 then
		-- some doors are held by an access type / group the game's script set: reset those too,
		-- again every 3 s (the game's own scripts can put the hold back)
		local first = M.opened[r2] == nil
		M.opened[r2] = clock
		call("OBJECT::_RESET_DOOR_ACCESS_TYPE", "u64->", door)
		call("OBJECT::_RESET_DOOR_ACCESS_GROUP", "u64->", door)
		call("OBJECT::_RESET_DOOR_ENTITY_FLAG", "u64->", door)
		call(FLAGS, "u64,b,i32,i32,i32->", door, true, 0x200001, 0, 0)
		call("OBJECT::_SET_DOOR_LOCK_STATE", "u64,i32->", door, 0)
		if first then note("estates doors: access reset on " .. tostring(door)) end
	end
	if locked ~= true then
		-- reports unlocked but may still be held shut by another layer: let every layer's lock bits go, once
		local rk = "rel" .. tostring(door)
		if not M.opened[rk] then
			M.opened[rk] = true
			call(FLAGS, "u64,b,i32,i32,i32->", door, false, 0x200001, 0, 0)
			call(FLAGS, "u64,b,i32,i32,i32->", door, true, 0x200001, 0, 0)
			call("OBJECT::_SET_DOOR_LOCK_STATE", "u64,i32->", door, 0)
			note("estates doors: released layers on " .. tostring(door))
		end
		return
	end
	call(FLAGS, "u64,b,i32,i32,i32->", door, true, 0x200001, 0, 0)
	call("OBJECT::_SET_DOOR_LOCK_STATE", "u64,i32->", door, 0)
	local key = tostring(door)
	if not M.opened[key] then
		M.opened[key] = true
		note("estates doors: unlocked " .. key)
	end
end

-- Map doors (a house's own front door) are not in the item set; the game's shape test finds them.
-- Idea and native numbers from VICEHUSTLING (GPL-3.0): short rays around the player at door height.
local ray_t, ray_turn, ray_log = 0, 0, 0
local function ray(ped, x1, y1, z1, x2, y2, z2)
	local ok, id = call("0x5CE1AA79C886F927", "v3,v3,i32,h,i32->i32", x1, y1, z1, x2, y2, z2, -1, ped, 0)
	if not ok then return nil end
	local hit, at, nrm, ent = buffer.create(16), buffer.create(32), buffer.create(32), buffer.create(32)
	local ok2, status = call("0xAEF704E212175383", "i32,buf,buf,buf,buf,b->i32", id, hit, at, nrm, ent, false)
	if not ok2 or status ~= 2 or buffer.readi32(hit, 0) == 0 then return nil end
	local h = buffer.readstring(ent, 0, 16)
	if not vise.native.handle_valid(h) then return nil end
	return h
end

local function ray_doors(dt, pos)
	ray_t -= dt
	if ray_t > 0 then return end
	ray_t = 0.5
	local okp, ped = call("PLAYER::PLAYER_PED_ID", "->h")
	if not okp or not vise.native.handle_valid(ped) then return end
	ray_turn = (ray_turn + 1) % 6
	local hits = 0
	for j = 0, 15 do
		local a = math.rad(j * 22.5 + ray_turn * 3.75)
		for _, dz in { 0.1, 0.9 } do
		local z = pos.z + dz - 0.4
		local h = ray(ped, pos.x, pos.y, z, pos.x + 10 * math.cos(a), pos.y + 10 * math.sin(a), z)
		if h then
			hits += 1
			local door = door_of(h)
			if not door and diag_n < 60 and not diag_seen[tostring(h)] then
				diag_seen[tostring(h)] = true
				diag_n += 1
				local _, mdl = call("ENTITY::GET_ENTITY_MODEL", "h->u64", h)
				local _, isobj = call("ENTITY::IS_ENTITY_AN_OBJECT", "h->b", h)
				local _, isdoor = call("OBJECT::_IS_PROP_A_DOOR", "h->b", h)
				note(string.format("estates doors: ray hit non-door model=%s object=%s door=%s", tostring(mdl), tostring(isobj), tostring(isdoor)))
			end
			if door then
				local key = "seen" .. tostring(door)
				if not M.opened[key] then
					M.opened[key] = true
					local _, lk = call("OBJECT::_IS_LOCKED_DOOR", "u64->b", door)
					note("estates doors: ray sees door " .. tostring(door) .. " locked=" .. tostring(lk))
				end
				unlock(door)
				M.doors = (M.doors or 0) + 1
			end
		end
		end
	end
	ray_log += 1
	if ray_log == 1 or ray_log % 60 == 0 then
		note(string.format("estates doors: rays %d hit an entity this round", hits))
	end
end

-- Door models by name (VICEHUSTLING list): where the rays see nothing, the game's closest-object
-- lookup for each door model finds the map door. One pass of the list when you arrive somewhere new.
local okm, MODELS = pcall(require, "estates_doormodels")
if not okm then MODELS = nil end
local ms = { i = 1, active = false, ox = nil, oy = nil }
local function model_doors(pos)
	if not MODELS then return end
	if not ms.active then
		if ms.ox and (pos.x - ms.ox) ^ 2 + (pos.y - ms.oy) ^ 2 < 15 ^ 2 then return end
		ms.active, ms.i, ms.ox, ms.oy = true, 1, pos.x, pos.y
	end
	for _ = 1, 150 do
		local m = MODELS[ms.i]
		if not m then
			ms.active = false
			note("estates doors: model pass done")
			return
		end
		ms.i += 1
		local ok, h = call("OBJECT::GET_CLOSEST_OBJECT_OF_TYPE", "v3,f32,u64,b,b,b->h", pos.x, pos.y, pos.z, 10.0, m[1], false, false, false)
		if ok and vise.native.handle_valid(h) then
			local door = door_of(h)
			local key = "m" .. m[2]
			if not M.opened[key] then
				M.opened[key] = true
				note("estates doors: model " .. m[2] .. " found, door=" .. tostring(door))
			end
			if door then unlock(door) end
		end
	end
end

-- Elevator diagnostic (temporary): logs the elevator found at your feet every 5 s, to learn why one does not work.
local lift_t = 0
local lift_tries = {}
local function lift_diag(dt, pos)
	lift_t -= dt
	if lift_t > 0 then return end
	lift_t = 5
	local function N(name, sig, ...)
		local r = table.pack(pcall(vise.native.call, name, sig, ...))
		if r[1] then return r[2] end
		return "ERR " .. tostring(r[2])
	end
	local id = N("MISC::_FIND_ELEVATOR_AT_COORDS", "v3->i32", pos.x, pos.y, pos.z)
	if type(id) ~= "number" or id == 0 then
		note("estates lift: none at " .. tostring(id))
		return
	end
	lift_tries[id] = (lift_tries[id] or 0) + 1
	local k = lift_tries[id]
	if k <= 4 then
		local fl = k - 1
		note("estates lift: try " .. k .. " enable_all=" .. tostring(N("MISC::_ENABLE_ALL_FLOORS_OF_ELEVATOR", "i32->", id))
			.. " interact=" .. tostring(N("MISC::_SET_ELEVATOR_INTERACTABLE_WHILE_DISABLED", "i32,b->", id, true))
			.. " script=" .. tostring(N("MISC::_SET_ELEVATOR_USED_BY_SCRIPT", "i32,b->", id, false))
			.. " summon" .. fl .. "=" .. tostring(N("MISC::_SUMMON_ELEVATOR_TO_FLOOR", "i32,i32,b->", id, fl, true))
			.. " open=" .. tostring(N("MISC::_INSTRUCT_ELEVATOR_TO_OPEN_DOORS", "i32->", id)))
	end
	note(string.format("estates lift: id=%s state=%s floor=%s target=%s broken=%s", tostring(id),
		tostring(N("MISC::_GET_ELEVATOR_STATE", "i32->i32", id)),
		tostring(N("MISC::_GET_CURRENT_FLOOR_OF_ELEVATOR", "i32->i32", id)),
		tostring(N("MISC::_GET_ELEVATOR_TARGET_FLOOR", "i32->i32", id)),
		tostring(N("MISC::_IS_ANY_ELEVATOR_BROKEN", "->b"))))
end

-- Airport entries (H29): opens the doors (barriers, gates) within GATE_RADIUS of an entry and lets them close when you are away.
-- _SET_DOOR_OPEN_RATIO(id, ratio, false, 2) is how the game's own scripts swing a door (VISE's world-doors notes).
local GATE_RADIUS, GATE_LOG, GATE_LEAVE = 20, 12, 60
local gset, gscan, gnext, gclock = nil, nil, 0, 0
local gdoors = {} -- door id as text -> { door, point, at = when to look at it next, opened }
local glogged = {} -- entry -> true: its objects are in the log

local function flat(ax, ay, bx, by) return math.sqrt((ax - bx) ^ 2 + (ay - by) ^ 2) end
local function shut(g, why)
	if not g.opened then return end
	g.opened = false
	local ok = call("OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", g.door, 0.0, false, 2)
	note("estates gate: closed " .. tostring(g.door) .. " (" .. why .. ") ok=" .. tostring(ok))
end

function M.gate_off()
	for _, g in pairs(gdoors) do shut(g, "unload") end
	gdoors, collect, gscan = {}, nil, nil
end

local function gate_scan(point, pos)
	local ok, valid = false, false
	if gset then ok, valid = call("ITEMSETS::IS_ITEMSET_VALID", "u64->b", gset) end
	if not (ok and valid == true) then
		local made, h = call("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
		if not made or zero(h) then return nil end
		gset = h
	end
	call("ITEMSETS::_CLEAR_ITEMSET", "u64->", gset)
	call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", point.x, point.y, pos.z, GATE_RADIUS, gset, 3)
	local got, n = call("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", gset)
	local tell = not glogged[point] and flat(pos.x, pos.y, point.x, point.y) <= GATE_RADIUS -- the log wants you there: the objects are loaded then
	if tell then glogged[point] = true note(string.format("estates gate: entry %.1f %.1f, %s objects within %d m", point.x, point.y, tostring(n), GATE_RADIUS)) end
	return { point = point, i = 0, size = if got and type(n) == "number" then math.min(n, 500) else 0, tell = tell }
end

-- call every tick; point = the entry you are at (nil = none), pos = player position
function M.gate(dt, point, pos)
	gclock += dt
	for key, g in pairs(gdoors) do
		if pos and flat(pos.x, pos.y, g.point.x, g.point.y) > GATE_LEAVE then
			shut(g, "you left")
			gdoors[key] = nil
		end
	end
	if not point or not pos or halted then collect, gscan = nil, nil return end
	collect = function(ent, door)
		local key = tostring(door)
		if gdoors[key] then return end
		local ok, x, y = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ent, true)
		if ok and type(x) == "number" and flat(x, y, point.x, point.y) <= GATE_RADIUS then
			gdoors[key] = { door = door, point = point, at = gclock + 0.5 } -- the unlock gets a moment
		end
	end
	if gscan and gscan.point ~= point then gscan = nil end
	if not gscan and gclock >= gnext then
		gnext = gclock + 3
		gscan = gate_scan(point, pos)
	end
	for _ = 1, if gscan then PER_TICK else 0 do
		if gscan.i >= gscan.size then gscan = nil break end
		local ok, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", gscan.i, gset)
		gscan.i += 1
		local got, ent = false, nil
		if ok and not zero(item) then got, ent = call("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item) end
		if got and vise.native.handle_valid(ent) then
			local door = door_of(ent)
			if gscan.tell then
				local okp, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ent, true)
				if okp and type(x) == "number" and math.min(flat(x, y, point.x, point.y), flat(x, y, pos.x, pos.y)) <= GATE_LOG then
					local _, model = call("ENTITY::GET_ENTITY_MODEL", "h->u64", ent)
					local locked = "-"
					if door then
						local okl, l = call("OBJECT::_IS_LOCKED_DOOR", "u64->b", door)
						locked = if okl then tostring(l) else "?"
					end
					note(string.format("estates gate: object %s at %.1f %.1f %.1f door=%s locked=%s", tostring(model), x, y, z, tostring(door), locked))
				end
			end
			if door then unlock(door) end
		end
	end
	for _, g in pairs(gdoors) do
		if gclock >= g.at then
			g.at = gclock + 3 -- a barrier may close by itself: look again
			local ok, r = call("OBJECT::_GET_DOOR_OPEN_RATIO", "u64->f32", g.door)
			if ok and type(r) == "number" and math.abs(r) < 0.9 then
				local okr = call("OBJECT::_SET_DOOR_OPEN_RATIO", "u64,f32,b,i32->", g.door, 1.0, false, 2)
				if not g.opened then note(string.format("estates gate: opening %s (was at %.2f) ok=%s", tostring(g.door), r, tostring(okr))) end
				g.opened = true
			elseif g.opened and not g.told then
				g.told = true
				note("estates gate: " .. tostring(g.door) .. " is open, ratio " .. tostring(r))
			end
		end
	end
end

-- call every tick while the player is at an owned home; pos = player position
function M.tick(dt, pos)
	if halted then return end
	clock += dt
	if DEBUG then lift_diag(dt, pos) end
	ray_doors(dt, pos)
	model_doors(pos)
	if clock - born > 60 then cache, born = {}, clock end
	if not queue then
		wait -= dt
		if wait > 0 then return end
		wait = 1.0
		local ok, valid = false, false
		if set then ok, valid = call("ITEMSETS::IS_ITEMSET_VALID", "u64->b", set) end
		if not (ok and valid == true) then
			local made, h = call("ITEMSETS::CREATE_ITEMSET", "b->u64", true)
			if not made or zero(h) then return end
			set = h
		end
		call("ITEMSETS::_CLEAR_ITEMSET", "u64->", set)
		call("ENTITY::_GET_ENTITIES_NEAR_POINT", "v3,f32,u64,i32->i32", pos.x, pos.y, pos.z, RADIUS, set, 3)
		local got, n = call("ITEMSETS::GET_ITEMSET_SIZE", "u64->i32", set)
		size = if got and type(n) == "number" then math.min(n, 500) else 0
		i, queue = 0, true
		return
	end
	for _ = 1, PER_TICK do
		if i >= size then break end
		local ok, item = call("ITEMSETS::GET_INDEXED_ITEM_IN_ITEMSET", "i32,u64->u64", i, set)
		i += 1
		if ok and not zero(item) then
			local got, ent = call("MISC::_GET_ENTITY_FROM_ITEM", "u64->h", item)
			if got and vise.native.handle_valid(ent) then
				local door = door_of(ent)
				if door then
					unlock(door)
					M.doors = (M.doors or 0) + 1
				end
			end
		end
	end
	if i >= size then
		queue = false
		local rep = size .. "/" .. (M.doors or 0)
		if rep ~= last_report then
			last_report = rep
			note(string.format("estates doors: scan %d objects, %d doors total, at %.1f %.1f", size, M.doors or 0, pos.x, pos.y))
		end
		if not reported then
			reported = true
			note(string.format("estates doors: first scan ok, %d objects, %d doors", size, M.doors or 0))
		end
	end
end

return M
