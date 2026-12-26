--!nonstrict
-- Paint, rims and parts of a parked vehicle: they are all "mod items", so read the list off the vehicle when it is kept and fit
-- the same list onto the new one after a respawn. Used by estates_garage.luau only.
-- Copied and adapted from korpsicle/real-garages-vi (github.com/korpsicle/real-garages-vi), src real_garages_game.luau.
-- Restore order and batch size adapted from joeplenty/menyoo-dx12, MIT (github.com/joeplenty/menyoo-dx12, src/hook.rs). H15.
-- The slot list comes from Kerosene's data (github.com/ACDevkit/Kerosene), also MIT, (c) ACDevkit and the Kerosene contributors.
--[[
real-garages-vi:

MIT License

Copyright (c) 2026 korpsicle

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.

----------------------------------------------------------------
menyoo-dx12:

MIT License

Copyright (c) 2026 joeplenty

Permission is hereby granted, free of charge, to any person obtaining a copy
of this software and associated documentation files (the "Software"), to deal
in the Software without restriction, including without limitation the rights
to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
copies of the Software, and to permit persons to whom the Software is
furnished to do so, subject to the following conditions:

The above copyright notice and this permission notice shall be included in all
copies or substantial portions of the Software.

THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
SOFTWARE.
]]
local M = {}
M.off = false -- true after a fault: no more look calls this session

-- every known mod slot (a vehicle's own slot list is read as well)
local SLOTS = {
	0x1324C9DA, 0x3A25339A, 0x03BC4FB4, 0xE6DE018F, 0xCF237743, 0xFB1F80FF, 0x9C0E774C, 0x473253EA, 0xDA2AA669, 0xBA5DEDEE,
	0x8A4A3454, 0x46E7A30F, 0x235E97C9, 0x3BE36A74, 0x21637767, 0x895FE9CB, 0x3850B474, 0x8A9ADBB6, 0x53964537, 0x6D5207FA,
	0x845694EE, 0x2B3E2378, 0xEFF9F698, 0x975AC445, 0x70CC453C, 0x011A656D, 0xF58F0E57, 0x39D5E253, 0xC603838C, 0x8CBB1281,
	0xAFF34718, 0x5B3D6626, 0x3E67C803, 0x22102152, 0xF75A745A, 0x96C92330, 0x2709D15C, 0x45331854, 0x7C20A488, 0x6132676B,
	0x53C722E4, 0x3DB98196, 0x8B99C9BC, 0xE2CC7268, 0x79259AC6, 0x5DABD1FE, 0xD2BA6A19, 0x90C4FF07, 0x113E14BB, 0x17937B6A,
	0x892F1B11, 0x40665BB5, 0xBCBDA116, 0x1E262ED5, 0x07BE9004, 0x9A861297, 0x607F6345, 0xE3BFB1AC, 0x9377C44B, 0x69916BD7,
	0x814A6407, 0xE2F7859B, 0xDDB76582, 0xEC1EC086, 0x13A1A102, 0x7280F71F, 0xFDB508CB, 0x96853611, 0x5A3D8325, 0xE2A9482F,
	0xCA4430C4, 0x6111A819, 0x0EE0D415, 0xAF7C31EC, 0x6B7CD98D, 0xFCC27E2B, 0x45080836, 0x1B060A0C, 0x805D8F10, 0x46268FEE,
	0xD2D6ADDC, 0xCA4AD6F8, 0x22C10B34, 0xFA976E8F, 0x316CE5E1, 0x1A98695D, 0xCBA0B672, 0x578DE5E6, 0x0DE015EA, 0xD73595A6,
	0x2F888063, 0x9DC13F7C, 0x62193769, 0x87367F06, 0x6C5A65DF, 0x0E13A5CB, 0xA8729566, 0x39352203, 0x7FB0F9CC, 0x655AFDAE,
	0x573F2FF0, 0x5D86BFB4, 0xB341236F, 0xAE6293FD, 0x574AC2CD, 0x6AE72F96, 0x9128A436, 0x12E67559, 0x9D8534A4, 0x90F3C780,
	0x24976C6B, 0x129C95B7, 0xF7BA2819, 0xA111027A, 0x19B52CA7, 0xEE4632B2, 0x32E44EFB, 0x2B768E01, 0x97B2584C, 0xD1588A4A,
	0x659DA09B, 0xB55E9119, 0xE7A4B1F5, 0x8D48FD33, 0xA0E3AB7F, 0x8CB81681, 0xEF9F3DC2, 0xBC96A7E5, 0x87C4912B, 0xF6A0EA1C,
	0xEE6777A4, 0x7057084C, 0x661831AD, 0x8D608FF1, 0x1C9DD6FE, 0xD450D996, 0x6A3DB192, 0x3F7F3587, 0xA49E0F7D, 0x80116E55,
	0x2A1B3FE0, 0x232D2B5F, 0x63E56DDF, 0xA657751C, 0x11AF89BA, 0xBF7DCC43, 0xE03DFE17, 0x5A6D7716, 0x1E614435, 0x439FDDAC,
	0x253270AB, 0x4149E54F, 0x1EAD7C99, 0x95786AEB, 0xA3F3538A, 0x75139CD6, 0x1466F110, 0x312AAB15, 0x40C38113, 0x8148C386,
	0xA008B82C, 0x8ECA95B0, 0xA6C3459D, 0x8FA5BFC6, 0x216993EA, 0xF977AF0D, 0x74D5E091, 0x6EFC5677, 0x4C41A65E, 0x172FEB5A,
	0x6E24E5B7, 0xAC89920D, 0xFC3062EC, 0x3C382D35, 0xFB653F49, 0x7E462AEC, 0x3957BE3F, 0x8C570222, 0x290F4879, 0x89FF4ACF,
	0x3DF45510, 0x6BB95519, 0xA622A940, 0x5F2AC772, 0xDCCA0177, 0x6DA00764, 0xEEBEF1A2, 0x18824E6B, 0x3BA81545, 0x3BE4D2CC,
	0xF634926D, 0xC120C701, 0xC6475E18, 0xD71712C2, 0x75939B79, 0x5F826643,
	-- H15: slots from the restore order below that were not in the list
	0xB4E0AA5F, 0x815F9AAD, 0xDB0D6047, 0x4FDCEC19, 0xDD63A61F, 0x37F76518, 0x8AC08784, 0x5DEA4CAC, 0x838441F1, 0xACE68306,
	0x7F520968, 0x05271C29, 0x5FBD8E4D, 0x5247AAE2, 0x166CA9CA,
}

-- H15, the order parts go back on (Menyoo's): everything else first (0), then rims, liveries and stickers (10), then wheel paint
-- (20 to 29: type, specular, colour), then body paint (35), so paint never lands before the parts it belongs to.
local RANK = {}
for _, slot in ipairs({ 0x5FBD8E4D, 0x805D8F10, 0x22C10B34, 0x6AE72F96, 0x5247AAE2, 0xAE6293FD, 0x574AC2CD, 0xB341236F, 0x655AFDAE, 0x166CA9CA }) do RANK[slot] = 10 end
for i, slot in ipairs({ 0xB4E0AA5F, 0x815F9AAD, 0xDB0D6047, 0x4FDCEC19, 0xDD63A61F, 0x37F76518, 0x8AC08784, 0x5DEA4CAC, 0x838441F1, 0x45080836 }) do RANK[slot] = 19 + i end
for _, slot in ipairs({ 0xFDB508CB, 0x96853611, 0x5A3D8325, 0xACE68306, 0x7F520968, 0x05271C29 }) do RANK[slot] = 35 end
local BATCH = 24 -- parts sent per pass, the game's queue is small
local SENDS = 3 -- a part that does not fit is sent this often, then skipped
local WARMUP = 6 -- while no part at all has gone on, the vehicle is still loading: this many passes do not count as sends
local PASSES = 20 -- passes estates_garage.luau makes for one vehicle (LOOK_TRIES there)

-- trackers never go into a look (a stolen car's tracker would come back with every respawn)
local TRACKERS = { [0x8BC8BE8D] = true, [0x3A402C7E] = true, [0xBCD8A25F] = true, [0x6CFDDD3E] = true, [0x2147F71C] = true }

local function fault(what, err)
	if M.off then return end
	M.off = true
	vise.log("estates look: OFF for this session, " .. what .. " failed (" .. tostring(err) .. ")")
end

local function u32(n) return if n < 0 then n + 4294967296 else n end

-- the part in a slot, 0 for none (an empty slot reads as the slot's own hash)
local function part_in(h, slot)
	if M.off then return 0 end
	local ok, item = pcall(vise.native.call, "VEHICLE::_GET_CURRENT_MOD_ITEM_IN_SLOT_ON_VEHICLE", "h,u32->i32", h, slot)
	if not ok then fault("slot read", item) return 0 end
	if type(item) ~= "number" then return 0 end
	item = u32(item)
	return if item == slot then 0 else item
end

-- The list natives write a pointer to a script array in the first cell of the out buffer: u32 count at +0x08, u32 capacity at
-- +0x0C, u32 hashes from +0x28. nil = could not be read (vise.memory.read gives nil for a bad address).
local function read_list(native, h)
	if M.off then return nil end
	local out = buffer.create(64)
	local ok, err = pcall(vise.native.call, native, "h,buf->", h, out)
	if not ok then fault(native, err) return nil end
	local at = buffer.readu32(out, 0) + buffer.readu32(out, 4) * 4294967296
	if at == 0 then return {} end
	local okh, head = pcall(vise.memory.read, at, 0x28)
	if not okh then fault("memory read", head) return nil end
	if not head then return nil end
	local count = buffer.readu32(head, 0x08)
	if count == 0 then return {} end
	if count > 1000 or count > buffer.readu32(head, 0x0C) then return nil end
	local okd, data = pcall(vise.memory.read, at + 0x28, count * 4)
	if not okd then fault("memory read", data) return nil end
	if not data then return nil end
	local list = {}
	for i = 0, count - 1 do
		local x = buffer.readu32(data, i * 4)
		if x ~= 0 then list[#list + 1] = x end
	end
	return list
end

local function parts_on(h) return read_list("VEHICLE::_GET_MOD_ITEMS_ON_VEHICLE", h) end

-- the vehicle's own slots and every known one; nil when its own list cannot be read
local function slots_of(h)
	local own = read_list("VEHICLE::_GET_MOD_SLOTS_FOR_VEHICLE", h)
	if not own then return nil end
	local seen, list = {}, {}
	for _, x in ipairs(own) do if not seen[x] then seen[x] = true list[#list + 1] = x end end
	for _, x in ipairs(SLOTS) do if not seen[x] then seen[x] = true list[#list + 1] = x end end
	return list
end

-- ---- packing: 5 characters per part (base 85, no quote and no backslash), about 1 KB for a fully modded car --------------
local function pack(items)
	local out = table.create(#items)
	for i, x in ipairs(items) do
		local c = {}
		for k = 5, 1, -1 do
			local d = 35 + x % 85
			c[k] = if d >= 92 then d + 1 else d
			x = x // 85
		end
		out[i] = string.char(c[1], c[2], c[3], c[4], c[5])
	end
	return table.concat(out)
end

local function unpack_look(s)
	if type(s) ~= "string" or #s == 0 or #s % 5 ~= 0 then return nil end
	local items = {}
	for i = 1, #s, 5 do
		local x = 0
		for _, d in ipairs({ string.byte(s, i, i + 4) }) do
			if d < 35 or d == 92 or d > 120 then return nil end
			x = x * 85 + (if d > 92 then d - 36 else d - 35)
		end
		if x == 0 or x > 4294967295 then return nil end
		items[#items + 1] = x
	end
	return items
end

local runs = {} -- vehicle handle -> { look, passes, sent = { [part] = times sent }, ready, logged } while its look is being fitted

-- The look of a vehicle as a packed string, and its number of parts. nil when it cannot be read or is empty.
function M.read(h)
	runs[h] = nil
	local list, slots = parts_on(h), slots_of(h)
	if not list or not slots then return nil end
	local items, rank = {}, {} -- rank: part -> rank of the slot it was read from, 0 when only the full list has it
	local function add(x, rk)
		if x == 0 or TRACKERS[x] then return end
		if not rank[x] then items[#items + 1] = x end
		rank[x] = math.max(rank[x] or 0, rk)
	end
	for _, x in ipairs(list) do add(x, 0) end
	for _, slot in ipairs(slots) do add(part_in(h, slot), RANK[slot] or 0) end
	if M.off or #items == 0 then return nil end
	-- the order is part of the look: M.apply fits in stored order
	table.sort(items, function(a, b)
		if rank[a] ~= rank[b] then return rank[a] < rank[b] end
		return a < b
	end)
	return pack(items), #items
end

-- the third cell is a flag the game's scripts pass as false; without it the flag is whatever the cell held
local add_with_flag = true
local function add_part(h, item)
	if M.off then return end
	if add_with_flag then
		local ok, err = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32,b->", h, item, false)
		if ok then return end
		if string.find(tostring(err), "internal", 1, true) then fault("part fit", err) return end
		add_with_flag = false
	end
	local ok, err = pcall(vise.native.call, "VEHICLE::_ADD_MOD_ITEM_TO_VEHICLE", "h,u32->", h, item)
	if not ok then fault("part fit", err) end
end

-- One pass: takes off what the look does not have, sends up to BATCH missing parts in stored order. Returns
-- the parts of the look that are on, the parts in the look, and the parts on that the look does not have. nil = nothing to apply or
-- switched off. Call it again until all are on: a new vehicle is not ready on its first frame.
function M.apply(h, look)
	local items = unpack_look(look)
	if M.off or not items then return nil end
	local run = runs[h]
	if not run or run.look ~= look then
		run = { look = look, passes = 0, sent = {}, ready = false, logged = false }
		runs[h] = run
	end
	run.passes += 1
	if run.passes >= PASSES then runs[h] = nil end -- the last one: a later look on the same handle starts fresh
	local want, have = {}, {}
	for _, x in ipairs(items) do want[x] = true end
	local list, slots = parts_on(h), slots_of(h)
	if M.off then return nil end
	if not list or not slots then return 0, #items, 0 end -- not readable yet: change nothing on this try
	-- a part from outside the vehicle's kit reads as an empty slot but is in the list: do not fit it again on every try
	for _, x in ipairs(list) do have[x] = true end
	for _, slot in ipairs(slots) do
		local cur = part_in(h, slot)
		if cur ~= 0 then
			if want[cur] then have[cur] = true
			elseif not M.off then
				local ok, err = pcall(vise.native.call, "VEHICLE::_REMOVE_MOD_ITEM_FROM_VEHICLE", "h,u32->", h, cur)
				if not ok then fault("part removal", err) end
			end
		end
	end
	if M.off then return nil end
	-- always from the front: a later part goes out only after every missing earlier one was sent, or was given up on
	for x in pairs(run.sent) do if have[x] then run.ready = true break end end
	local counts = if run.ready or run.passes > WARMUP then 1 else 0
	local batch = 0
	for _, x in ipairs(items) do
		if batch >= BATCH then break end
		if not have[x] and (run.sent[x] or 0) < SENDS then
			run.sent[x] = (run.sent[x] or 0) + counts
			batch += 1
			add_part(h, x)
		end
	end
	local on, extra, took = {}, 0, 0
	for _, slot in ipairs(slots) do
		local cur = part_in(h, slot)
		if cur ~= 0 then
			on[cur] = true
			if not want[cur] then extra += 1 end
		end
	end
	for _, x in ipairs(parts_on(h) or {}) do on[x] = true end
	if M.off then return nil end
	local missing = {}
	for _, x in ipairs(items) do
		if on[x] then took += 1 else missing[#missing + 1] = x end
	end
	-- nothing left to send, or the last pass: name the parts that did not go on, once
	if #missing > 0 and not run.logged and (batch == 0 or run.passes >= PASSES) then
		run.logged = true
		local names = {}
		for i = 1, math.min(#missing, 8) do names[i] = string.format("0x%08X", missing[i]) end
		vise.log("estates look: " .. #missing .. " parts did not go on: " .. table.concat(names, " ") .. (#missing > 8 and " ..." or ""))
	end
	if #missing == 0 then runs[h] = nil end
	return took, #items, extra
end

return M
