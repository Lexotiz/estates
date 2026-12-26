--!nonstrict
-- Estates: people leave you alone on your own property (H21).
-- Uses PLAYER::SET_EVERYONE_IGNORE_PLAYER. It goes off at once when you attack, so nobody ignores a beating.
-- Nothing happens on load. Call Calm.tick every tick and Calm.off on unload.

local Calm = {}

local REFRESH = 2 -- seconds: set it again while on, the game may reset it
local LOCK = 60 -- seconds after an attack; you must also have left the property
local REENTRY = 2 -- seconds off after leaving, so walking along the border does not flicker
local GUNS = 4 -- IS_PED_ARMED type: firearms (value known from earlier GTA games)

local now = 0
local on = false
local on_ped = nil -- the ped it was switched on for
local owed = false -- still to be switched off, but there was no usable ped
local broken = false
local refresh_at, reentry_at = 0, 0
local last_ped = nil
local attack_at, attack_left = nil, false -- time of the last attack; left the property since then
local watch_until = 0
local target = buffer.create(16)

local function log(text) vise.log("estates calm: " .. text) end

local function call(name, sig, ...)
	local ok, v = pcall(vise.native.call, name, sig, ...)
	if not ok then error({ native = name, reason = tostring(v) }, 0) end
	return v
end

local function usable(ped)
	if not ped or not vise.native.handle_valid(ped) then return false end
	local ok, there = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", ped)
	return ok and there == true
end

local function set(ped, value) call("PLAYER::SET_EVERYONE_IGNORE_PLAYER", "h,b->", ped, value) end

-- switch off what this file switched on, on that ped or on the one that replaced it; without a ped it is done later
local function release(ped)
	local who = if usable(on_ped) then on_ped elseif usable(ped) then ped else nil
	on = false
	owed = who == nil
	if who then
		on_ped = nil
		set(who, false)
	end
end

local function stop(why, ped)
	if not on then return end
	log("off, " .. why)
	release(ped)
end

local function aimed_at_person(native, pid)
	buffer.fill(target, 0, 0)
	if call(native, "i32,buf->b", pid, target) ~= true then return false end
	local who = buffer.readstring(target, 0, 16)
	return vise.native.handle_valid(who) and call("ENTITY::IS_ENTITY_A_PED", "h->b", who) == true
end

local function attack(ped)
	if call("PED::IS_PED_SHOOTING", "h->b", ped) == true then return "shooting" end
	if call("PED::IS_PED_IN_MELEE_COMBAT", "h->b", ped) == true then return "melee" end
	local pid = call("PLAYER::GET_PLAYER_INDEX", "->i32")
	if aimed_at_person("PLAYER::GET_ENTITY_PLAYER_IS_FREE_AIMING_AT", pid) then return "aiming at someone" end
	-- lock-on; without a gun in hand a target is only someone you look at or talk to
	if call("WEAPON::IS_PED_ARMED", "h,i32->b", ped, GUNS) == true and aimed_at_person("PLAYER::GET_PLAYER_TARGET_ENTITY", pid) then
		return "locked on to someone"
	end
	return nil
end

local function step(ped, at_home, blocked)
	if not (ped and vise.native.handle_valid(ped)) then
		stop("no player", nil)
		return
	end
	if last_ped ~= nil and ped ~= last_ped then stop("new player ped", ped) end
	last_ped = ped
	if owed then
		release(ped)
		if owed then return end -- still no usable ped: switching on now would flip every tick
	end

	if not at_home then
		attack_left = true
		if on then reentry_at = now + REENTRY end
		stop("left the property", ped)
	end
	if blocked then
		stop("mission or cutscene", ped)
		return
	end

	-- attacks count on the property and for a minute after leaving it
	if at_home then watch_until = now + LOCK end
	if now <= watch_until then
		local how = attack(ped)
		if how then
			if on then stop(how, ped)
			elseif not attack_at then log("stays off, " .. how) end
			attack_at, attack_left = now, not at_home
		end
	end
	if attack_at and attack_left and now - attack_at >= LOCK then attack_at = nil end
	if not at_home then return end

	if call("ENTITY::IS_ENTITY_DEAD", "h->b", ped) == true then
		stop("you died", ped)
		return
	end
	if call("PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped) > 0 then
		stop("wanted", ped)
		return
	end
	if attack_at then return end

	if not on then
		if now < reentry_at then return end
		on, on_ped = true, ped -- before the call: if it fails, it is switched off again
		set(ped, true)
		refresh_at = now + REFRESH
		log("on, you are on your property")
	elseif now >= refresh_at then
		refresh_at = now + REFRESH
		set(ped, true)
	end
end

-- a native failed: off once, never again this session
local function give_up(e, ped)
	broken = true
	local what = if type(e) == "table" and e.native then e.native .. ": " .. e.reason else tostring(e)
	if on then pcall(release, ped) end
	-- "owed" survives when there was no ped to switch off: tick still does it
	log("off for this session, " .. what)
end

-- at_home: on owned property that has this feature. blocked: mission or cutscene.
function Calm.tick(dt, ped, at_home, blocked)
	if broken then
		if owed and usable(ped) then pcall(release, ped) end
		return
	end
	now += dt
	local ok, e = pcall(step, ped, at_home == true, blocked == true)
	if not ok then give_up(e, ped) end
end

-- off at once: unload, save load, new player ped, error
function Calm.off(why)
	if not on then return end
	local ok, e = pcall(stop, tostring(why or "asked to"), last_ped)
	if not ok and not broken then give_up(e, nil) end
end

return Calm
