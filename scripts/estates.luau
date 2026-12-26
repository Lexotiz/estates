--!nonstrict
-- Estates 1.0.0 for VISE: houses you buy at the front door and walk into, paid with real story cash.
-- Menu: VISE Menu > Extensions & Custom Menus > Estates.
-- Money: VISE::_ADD_CASH (negative takes money). Wallet first, the rest from the bank.

-- DEBUG = true writes setup and test lines to vise.log (your position, map waypoint, every door, ...)
local DEBUG = false
local function note(text) if DEBUG then vise.log(text) end end
local MenuBridge = require("menu_bridge")
local GameUI = require("game_ui")
local Doors = require("estates_doors")
local Garage = require("estates_garage")
local Planes = require("estates_planes")
local Calm = require("estates_calm")
local GARAGE_ON = true -- 0.13.81: parking spots (h.garage lists), cars kept across save/reload; inert until a house has spots

local WALLET = 0x96F2DE61 -- PATHSET_PLAYER_CURRENCY
local BANK = 0x545AA73A -- PATHSET_PLAYER_CURRENCY_BANK
local NEAR = 2.0
local USE_KEY = "PAGEUP"

-- VCIA airport: where your plane waits, one spot for every aircraft (H29). x = 0 and y = 0 means "not set": nothing can be brought out there yet.
-- h = where the nose points, in radians (0 north, -1.5708 east, 3.1416 south, 1.5708 west). z is optional, without it the game is asked for the ground.
local VCIA_SPOT = { x = -2007.8, y = -349.5, z = 3.1, h = -1.5708 }

-- Abandoned Cabin Dock (H37, H38): the middle of the dock and zone = metres around it; the mod finds free water there by itself (the dock
-- is small, a general zone). Without zone it would be the exact spot, z = the water level, h in radians as above. 0, 0 = not set yet
-- keep_out = the dock's parking zone: boats you order never appear in it
local VC_BOAT_SPOT = { x = -820.0, y = -1822.0, z = 0, h = 0, zone = 100, still = 0, order_text = "Your %s is coming to the water at the dock.", keep_out = { { -835.8, -1800.6 }, { -821.5, -1786.8 }, { -797.7, -1850.1 }, { -823.5, -1852.0 } } }
local GELL_BOAT_SPOT = { x = -6638.0, y = 3058.0, z = 0, h = 0, zone = 100, still = 0, order_text = "Your %s is coming to the water at the dock.", keep_out = { { -6642.9, 3040.1 }, { -6617.7, 3062.4 }, { -6632.0, 3078.1 }, { -6661.4, 3050.0 } } }
local CABIN_BOAT_SPOT = { x = -4535.3, y = -2379.5, z = 2.3, h = 0, zone = 60, still = 0, order_text = "Your %s is coming to the water at the dock." }

-- state ---------------------------------------------------------------------------------------------------------------

local houses = vise.storage.get("houses")
if type(houses) ~= "table" then houses = {} end
-- 1.0.0 release defaults: older builds forced these two for testing and stored the toggles, so reset them once (free mode off, chapter lock on)
if vise.storage.get("release_defaults_100") ~= true then
	pcall(vise.storage.set, "free_mode", false)
	pcall(vise.storage.set, "chapter_lock", true)
	pcall(vise.storage.set, "release_defaults_100", true)
end
local sale_markers = vise.storage.get("sale_markers") ~= false
local chapter_lock = vise.storage.get("chapter_lock") ~= false
local LOCK_CAP = 100000
local GARAGE_TEST = false -- test build: every place with a garage for $1. false = the real prices

-- the preset catalogue: 3 per region + marina + hangar. Doors are scouted in setup mode.
local RUNWAY_LIMIT = { width = 16, length = 13, height = 5 }
-- the whole airport, 11 corners set on the map (H27): NPCs ignore the owner of the VCIA Hangar in here
local VCIA_AIRPORT = { { -1934.3, -530.1 }, { -1942.8, -153.7 }, { -3063.6, 130.6 }, { -3655.8, 17.6 }, { -3624.2, -90.9 }, { -3684.1, -566.4 }, { -3293.0, -1102.6 }, { -2674.5, -1457.6 }, { -1880.0, -1576.4 }, { -1621.8, -1278.4 }, { -1711.8, -943.7 } }
-- airport entries: the owner can open the plane menu here, on foot or from the driver's seat (flat distance)
local VCIA_ENTRIES = { { x = -1934.3, y = -530.1 }, { x = -3624.2, y = -90.9 }, { x = -3293.0, y = -1102.6 }, { x = -2674.5, y = -1457.6 }, { x = -1880.0, y = -1576.4 }, { x = -1926.8, y = -358.1 } }
local CATALOG = {
	{ id = "vc_low", area = { x = -1870.5, y = -2065.5, z = 5.8 }, bed = { x = -1864.0, y = -2069.0, z = 5.8 }, fridge = { x = -1872.8, y = -2061.3, z = 5.8 }, zone = { { -1868.5, -2080.9 }, { -1883.8, -2071.0 }, { -1868.7, -2049.3 }, { -1857.1, -2061.5 } }, garage = { max = 3, zone = { { -1862.0, -2083.1 }, { -1867.6, -2079.1 }, { -1856.2, -2061.9 }, { -1851.1, -2065.4 } } }, walkin = true, name = "Southside Flat", region = "Vice City", tier = "Low", price = 25000, perks = "Stash" },
	{ id = "vc_mid", parked = true, area = { x = -1323.0, y = 637.0, z = 10.0 }, walkin = true, name = "Venture Apts, Rockridge", region = "Vice City", tier = "Mid", price = 150000, perks = "Stash, 4-car garage" },
	{ id = "vc_high", parked = true, area = { x = -4.0, y = -959.0, z = 10.0 }, walkin = true, name = "Pegassi Residences, Tequesta Retreat", region = "Vice City", tier = "High", price = 5000000, perks = "Stash, 10-car garage, gym, dock" },
	{ id = "vb_low", parked = true, area = { x = 1890.0, y = 1933.0, z = 10.0 }, walkin = true, name = "Washington Beach Flat", region = "Vice Beach", tier = "Low", price = 60000, perks = "Stash" },
	{ id = "vb_mid", parked = true, area = { x = 1636.5, y = 2527.8, z = 10.8 }, walkin = true, name = "Washington Beach Apartment", region = "Vice Beach", tier = "Mid", price = 250000, perks = "Stash, 4-car garage" },
	{ id = "vb_high", parked = true, area = { x = 1320.0, y = 283.0, z = 10.0 }, walkin = true, name = "Ocean Beach Condo", region = "Vice Beach", tier = "High", price = 3000000, perks = "Stash, 10-car garage, gym, dock" },
	{ id = "keys_low", parked = true, area = { x = -2371.8, y = -6129.9, z = 10.0 }, name = "Key Lento Shack", region = "Keys", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "keys_mid", parked = true, area = { x = -6325.3, y = -1834.6, z = 10.0 }, name = "Bobcat Key House", region = "Keys", tier = "Mid", price = 200000, perks = "Stash, 4-car garage, dock" },
	{ id = "keys_high", area = { x = -6743.9, y = 24.2, z = 10.8 }, bed = { x = -6743.0, y = 21.7, z = 10.8 }, bed2 = { x = -6749.5, y = 23.5, z = 10.8 }, fridge = { x = -6739.9, y = 32.0, z = 10.8 }, garage = { max = 1, zone = { { -6744.4, 33.0 }, { -6743.1, 36.1 }, { -6763.5, 42.8 }, { -6764.6, 38.1 } } }, walkin = true, name = "Capri House", region = "Keys", tier = "High", price = 2500000, perks = "Stash, garage" },
	{ id = "west_low", parked = true, area = { x = -5646.7, y = 2575.1, z = 10.0 }, name = "Gellhorn Trailer", region = "Gellhorn", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "west_mid", parked = true, area = { x = -6329.9, y = 4107.5, z = 10.0 }, name = "Port Gellhorn House", region = "Gellhorn", tier = "Mid", price = 175000, perks = "Stash, 4-car garage" },
	{ id = "west_high", parked = true, area = { x = -8946.3, y = 2935.4, z = 10.0 }, name = "Sandbars Villa", region = "Gellhorn", tier = "High", price = 1500000, perks = "Stash, 10-car garage, gym, dock" },
	{ id = "north_low", parked = true, area = { x = -460.0, y = 4206.0, z = 10.0 }, walkin = true, name = "Waning Sands Flat", region = "North", tier = "Low", price = 45000, perks = "Stash" },
	{ id = "north_mid", parked = true, area = { x = -501.0, y = 4260.0, z = 10.0 }, walkin = true, name = "Waning Sands Apartment", region = "North", tier = "Mid", price = 300000, perks = "Stash, 4-car garage" },
	{ id = "north_high", parked = true, area = { x = -937.6, y = 7008.5, z = 10.0 }, name = "Millport Harbor Estate", region = "North", tier = "High", price = 1000000, perks = "Stash, 10-car garage, gym, dock" },
	{ id = "m_sunlite", area = { x = 1914.7, y = 415.46, z = 7.72 }, seats_off = { { x = 1917.3, y = 416.7, z = 7.1, label = "Sit" } }, bed = { x = 1917.6, y = 420.1, z = 7.1 }, shower = { x = 1918.3, y = 423.2, z = 7.1 }, walkin = true, name = "Sunlite Motel", region = "Vice Beach", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_sunrise", parked = true, area = { x = -947.42, y = -930.32, z = 3.2 }, walkin = true, name = "Sunrise Motel", region = "Vice City", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_velvet", area = { x = -1139.6, y = -971.8, z = 2.4 }, seats = { { x = -1135.4, y = -962.5, z = 5.3, label = "Dance" } }, bed = { x = -1136.7, y = -967.3, z = 5.3 }, walkin = true, name = "Velvet Palm Motel", region = "Vice City", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_manatee", parked = true, area = { x = -3018.1, y = -4118.74, z = 2.9 }, walkin = true, name = "Manatee Motel", region = "Keys", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_plaza", parked = true, area = { x = -5151.67, y = -3125.22, z = 3.9 }, walkin = true, name = "Plaza Island Motel", region = "Keys", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_bigday", area = { x = -2787.2, y = 4519.99, z = 24.24 }, bed = { x = -2784.5, y = 4521.4, z = 23.9 }, shower = { x = -2780.5, y = 4520.4, z = 23.8 }, garage = { max = 6, zone = { { -2781.4, 4551.9 }, { -2787.8, 4553.5 }, { -2796.8, 4523.3 }, { -2810.8, 4524.0 }, { -2812.1, 4518.7 }, { -2792.3, 4512.5 } } }, walkin = true, name = "Big Day Motel", region = "North", tier = "Low", price = 30000, perks = "Stash, parking lot" },
	{ id = "m_starlet", parked = true, area = { x = -5338.86, y = 3504.67, z = 67.0 }, walkin = true, name = "Starlet Motel", region = "Gellhorn", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "m_grayson", parked = true, area = { x = -4238.5, y = 7337.77, z = 51.92 }, walkin = true, name = "Grayson Motel", region = "North", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "t_cuba", parked = true, area = { x = -1164.8, y = -204.41, z = 5.08 }, walkin = true, name = "Little Cuba Trap House", region = "Vice City", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "t_south", parked = true, area = { x = -1453.07, y = -1291.68, z = 2.62 }, walkin = true, name = "Southside Trap House", region = "Vice City", tier = "Low", price = 25000, perks = "Stash" },
	{ id = "a_nauticus", parked = true, area = { x = -483.6, y = 429.2, z = 4.5 }, walkin = true, name = "Nauticus Condos", region = "Vice City", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "a_meridian", parked = true, area = { x = -572.6, y = 30.5, z = 4.3 }, walkin = true, name = "Meridian Apts", region = "Vice City", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "a_paloma", parked = true, area = { x = -853.8, y = -802.9, z = 4.5 }, walkin = true, name = "Neo Paloma Apts", region = "Vice City", tier = "Low", price = 35000, perks = "Stash" },
	{ id = "a_vice7", parked = true, area = { x = -1059.7, y = -1049.3, z = 2.7 }, walkin = true, name = "Vice Seven Condos", region = "Vice City", tier = "Low", price = 35000, perks = "Stash" },
	{ id = "a_peacock", parked = true, area = { x = -1127.5, y = -2036.0, z = 7.0 }, walkin = true, name = "Peacock Bay Condos", region = "Vice City", tier = "Low", price = 45000, perks = "Stash" },
	{ id = "a_eternity", parked = true, area = { x = -1179.2, y = -1438.0, z = 3.5 }, walkin = true, name = "Eternity Apts", region = "Vice City", tier = "Low", price = 35000, perks = "Stash" },
	{ id = "a_juliet", parked = true, area = { x = -1436.5, y = -1201.2, z = 5.3 }, walkin = true, name = "Juliet Terrace Apts", region = "Vice City", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "a_shiloh", parked = true, area = { x = 1780.2, y = 214.9, z = 5.4 }, walkin = true, name = "Shiloh Apts", region = "Vice Beach", tier = "Low", price = 45000, perks = "Stash" },
	{ id = "a_harper", parked = true, area = { x = 1691.9, y = 976.5, z = 4.7 }, walkin = true, name = "Harper Apts", region = "Vice Beach", tier = "Low", price = 45000, perks = "Stash" },
	{ id = "a_oceanbay", parked = true, area = { x = 2037.6, y = 963.6, z = 4.3 }, walkin = true, name = "Ocean Bay Apts", region = "Vice Beach", tier = "Low", price = 50000, perks = "Stash" },
	{ id = "pent_oceanbay", area = { x = 2071.5, y = 966.3, z = 55.7 }, shower = { x = 2060.1, y = 968.0, z = 55.7 }, shower_label = "Freshen up", grills = { { x = 2025.1, y = 966.3, z = 55.7, label = "Grill" }, { x = 2033.8, y = 985.6, z = 55.8, label = "Grill" } }, fridge = { x = 2086.0, y = 976.0, z = 56.4 }, seats = { { x = 2092.1, y = 979.6, z = 56.6, label = "Sunbathe" } }, walkin = true, keep_npcs = true, name = "Ocean Bay Rooftop Penthouse", region = "Vice Beach", tier = "High", price = 3000000, perks = "Stash, Rooftop bar, Pool" },
	{ id = "h_keys_new", area = { x = -4766.2, y = -3131.9, z = 6.9 }, bed = { x = -4758.1, y = -3140.0, z = 6.9 }, bed2 = { x = -4761.8, y = -3139.5, z = 6.9 }, fridge = { x = -4756.7, y = -3134.4, z = 6.9 }, shower = { x = -4752.7, y = -3137.3, z = 6.9 }, garage = { max = 3, zone = { { -4768.8, -3116.6 }, { -4746.0, -3130.1 }, { -4751.2, -3141.4 }, { -4780.6, -3132.9 } } }, walkin = true, name = "Keys House", region = "Keys", tier = "Mid", price = 150000, perks = "Stash, garage" },
	{ id = "g_trailer", parked = true, area = { x = -6384.0, y = 3254.4, z = 5.9 }, walkin = true, name = "Gellhorn Trailer", region = "Gellhorn", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "g_house1", area = { x = -6482.2, y = 3760.6, z = 11.2 }, bed = { x = -6484.9, y = 3754.4, z = 11.3 }, fridge = { x = -6485.4, y = 3761.7, z = 11.2 }, shower = { x = -6485.9, y = 3758.8, z = 11.2 }, zone = { { -6490.2, 3750.9 }, { -6493.6, 3767.6 }, { -6480.4, 3768.6 }, { -6477.8, 3753.4 } }, garage = { max = 4, zone = { { -6490.4, 3737.2 }, { -6490.2, 3750.9 }, { -6477.8, 3753.4 }, { -6469.3, 3746.9 } } }, walkin = true, name = "Gellhorn House", region = "Gellhorn", tier = "Mid", price = 120000, perks = "Stash, parking" },
	{ id = "g_mckittrick", parked = true, area = { x = -3995.0, y = 4006.2, z = 47.9 }, walkin = true, name = "McKittrick Farm", region = "Gellhorn", tier = "Mid", price = 80000, perks = "Stash" },
	{ id = "g_walker", parked = true, area = { x = -4711.4, y = 4141.4, z = 43.2 }, walkin = true, name = "Walker Farm", region = "Gellhorn", tier = "Mid", price = 80000, perks = "Stash" },
	{ id = "g_tucker", parked = true, area = { x = -3756.3, y = 2947.2, z = 30.2 }, walkin = true, name = "Tucker's Citrus Farm", region = "Gellhorn", tier = "Mid", price = 90000, perks = "Stash" },
	{ id = "g_rodgers", parked = true, area = { x = -5960.0, y = 4544.0, z = 10.6 }, walkin = true, name = "Rodgers Ranch", region = "Gellhorn", tier = "Mid", price = 100000, perks = "Stash" },
	{ id = "t_midtown", parked = true, area = { x = -980.8, y = 1487.21, z = 6.54 }, walkin = true, name = "Midtown Trap House", region = "Vice City", tier = "Low", price = 30000, perks = "Stash" },
	{ id = "t_air", parked = true, area = { x = -1643.93, y = -580.18, z = 5.16 }, walkin = true, name = "Airport Trap House", region = "Vice City", tier = "Low", price = 35000, perks = "Stash" },
	{ id = "t_down", parked = true, area = { x = -1297.75, y = -769.05, z = 2.63 }, walkin = true, name = "Downtown South Trap House", region = "Vice City", tier = "Low", price = 40000, perks = "Stash" },
	{ id = "t_beach", area = { x = 1805.97, y = 24.03, z = 5.06 }, bed = { x = 1806.6, y = 20.1, z = 6.0 }, fridge = { x = 1807.7, y = 22.9, z = 6.0 }, walkin = true, name = "South Beach Trap House", region = "Vice Beach", tier = "Low", price = 60000, perks = "Stash" },
	{ id = "t_beach2", area = { x = 1813.0, y = 39.8, z = 3.0 }, bed = { x = 1814.0, y = 42.1, z = 3.0 }, fridge = { x = 1812.9, y = 39.4, z = 3.0 }, shower = { x = 1817.1, y = 41.7, z = 3.0 }, walkin = true, name = "South Beach House", region = "Vice Beach", tier = "Low", price = 65000, perks = "Stash" },
	{ id = "h_ss", parked = true, area = { x = -1356.46, y = -726.73, z = 4.48 }, walkin = true, name = "Southside House", region = "Vice City", tier = "Mid", price = 120000, perks = "Stash" },
	{ id = "h_kl", no_sweep = true, area = { x = -2214.5, y = -5454.2, z = 3.6 }, fridge = { x = -2210.4, y = -5452.9, z = 3.6 }, bed = { x = -2200.1, y = -5453.8, z = 3.6 }, shower = { x = -2206.5, y = -5457.3, z = 3.6 }, sit = { x = -2211.6, y = -5447.8, z = 3.6 }, garage = { max = 3, zone = { { -2214.7, -5442.3 }, { -2220.5, -5451.1 }, { -2224.8, -5448.6 }, { -2219.7, -5438.3 } } }, walkin = true, name = "Key Lento House", region = "Keys", tier = "Mid", price = 120000, perks = "Stash" },
	{ id = "h_tw2", area = { x = -2799.8, y = -3328.7, z = 4.6 }, fridge = { x = -2808.0, y = -3321.6, z = 4.6 }, bed = { x = -2799.1, y = -3324.8, z = 4.6 }, zone = { { -2834.9, -3332.2 }, { -2832.9, -3314.9 }, { -2790.5, -3318.9 }, { -2790.9, -3336.1 } }, garage = { max = 3, zone = { { -2823.0, -3333.6 }, { -2823.0, -3328.6 }, { -2789.3, -3330.0 }, { -2789.4, -3335.8 } } }, walkin = true, name = "West Coast House", region = "Keys", tier = "Mid", price = 140000, perks = "Stash, garage" },
	{ id = "h_tw5", no_sweep = true, area = { x = -1419.2, y = 2989.1, z = 14.8 }, bed = { x = -1423.8, y = 2991.1, z = 14.8 }, bed2 = { x = -1407.6, y = 2998.0, z = 14.8 }, fridge = { x = -1412.5, y = 2995.1, z = 14.8 }, shower = { x = -1405.9, y = 2993.9, z = 14.8 }, walkin = true, name = "Northern House", region = "North", tier = "Mid", price = 100000, perks = "Stash" },
	{ id = "h_priv", parked = true, area = { x = -773.9, y = 1138.6, z = 3.1 }, walkin = true, name = "Private Residence", region = "Vice City", tier = "Mid", price = 180000, perks = "Stash" },
	{ id = "h_ardler", parked = true, area = { x = 1438.6, y = 2111.1, z = 5.0 }, walkin = true, name = "Ardler House", region = "Vice Beach", tier = "Mid", price = 160000, perks = "Stash" },
	{ id = "h_calder", parked = true, area = { x = 1840.19, y = 347.09, z = 3.9 }, walkin = true, name = "Calder House", region = "Vice Beach", tier = "Mid", price = 160000, perks = "Stash" },
	{ id = "h_king", parked = true, area = { x = 79.04, y = -3049.01, z = 2.4 }, walkin = true, name = "Kingfishers Stilt House", region = "Keys", tier = "Mid", price = 200000, perks = "Stash" },
	{ id = "h_cabin", parked = true, area = { x = -4536.23, y = -2379.9, z = 2.92 }, walkin = true, name = "Abandoned Cabin", region = "Keys", tier = "Low", price = 60000, perks = "Stash" },
	{ id = "h_lake", area = { x = -2019.21, y = 7045.94, z = 41.8 }, bed = { x = -2021.4, y = 7042.2, z = 41.2 }, bed2 = { x = -2013.4, y = 7040.3, z = 44.0 }, bed3 = { x = -2019.7, y = 7044.3, z = 44.0 }, fridge = { x = -2009.1, y = 7040.2, z = 41.2 }, shower = { x = -2017.2, y = 7040.0, z = 41.2 }, garage = { max = 2, zone = { { -2043.7, 7040.9 }, { -2041.7, 7052.7 }, { -2033.7, 7051.6 }, { -2036.8, 7039.6 } } }, walkin = true, name = "Lake View Cabin", region = "North", tier = "Mid", price = 150000, perks = "Stash, 3 bedrooms, parking" },
	{ id = "h_wine", parked = true, area = { x = -3866.96, y = 5318.86, z = 56.51 }, walkin = true, name = "Hillside Winery House", region = "Gellhorn", tier = "High", price = 500000, perks = "Stash" },
	{ id = "h_raul", no_sweep = true, area = { x = -785.47, y = -1984.69, z = 1.31 }, sit = { x = -795.4, y = -1993.9, z = 5.0 }, sit_label = "Sunbathe", tub_off = { x = -791.4, y = -1990.5, z = 5.1 }, sit2 = { x = -784.0, y = -1975.7, z = 2.2 }, sit3 = { x = -797.1, y = -1999.9, z = 2.0 }, seats = { { x = -795.0, y = -1995.5, z = 2.2, label = "Sit" } }, bed = { x = -793.2, y = -1990.9, z = 2.2 }, fridge = { x = -787.8, y = -1985.6, z = 5.1 }, shower = { x = -789.8, y = -1993.2, z = 2.2 }, garage = { max = 3, zone = { { -782.3, -1962.1 }, { -771.3, -1943.1 }, { -755.3, -1952.4 }, { -791.2, -2024.7 } } }, walkin = true, name = "Raul's Houseboat", region = "Vice City", tier = "Mid", price = 200000, perks = "Stash, boat dock" },
	{ id = "gell_dock", icon = "dock", area = { x = -6630.9, y = 3016.6, z = 4.2 }, boat_spot = GELL_BOAT_SPOT, garage = { max = 4, zone = { { -6642.9, 3040.1 }, { -6617.7, 3062.4 }, { -6632.0, 3078.1 }, { -6661.4, 3050.0 } } }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Gellhorn Boat Dock", region = "Gellhorn", tier = "Special", price = 150000, perks = "Boat slips" },
	-- boat shop (H37), no garage
	{ id = "vc_dock", icon = "dock", area = { x = -840.6, y = -1790.6, z = 2.4 }, boat_spot = VC_BOAT_SPOT, garage = { max = 4, zone = VC_BOAT_SPOT.keep_out }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Vice City Boat Dock", region = "Vice City", tier = "Special", price = 250000, perks = "Boat shop, boat slips" },
	{ id = "cabin_dock", icon = "dock", area = { x = -4535.4, y = -2382.3, z = 2.3 }, boat_spot = CABIN_BOAT_SPOT, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Abandoned Cabin Dock", region = "Keys", tier = "Special", price = 200000, perks = "Boat shop" },
	-- plane shop (H16b), no garage. plane_spot.h is in radians, 0 = north: -2.3562 = south east
	{ id = "keys_hangar", icon = "hangar", area = { x = -5891.6, y = -2459.8, z = 2.6 }, plane_spot = { x = -5929.0, y = -2319.2, z = 2.5, h = -2.3562, order_text = "Your %s is coming to the apron, north of the hangar." }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Keys Hangar", region = "Keys", tier = "Special", price = 300000, perks = "Plane shop" },
	-- runway hangar (H20): no garage. The game parks a plane of its own on the spot. room_zone = the inside plus 1 m, home even if the game
	-- knows no interior there. plane_spot: outside = second spot for what does not fit (H24), limit = biggest aircraft that fits, in metres (estimate, to be tuned from the log's sizes)
	{ id = "junk_hangar", icon = "hangar", area = { x = -2748.4, y = -4262.1, z = 2.2 }, plane_spot = { x = -2779.9, y = -4241.7, z = 2.3, h = 3.1416 }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Junkyard Hangar", region = "Keys", tier = "Special", price = 200000, perks = "Plane shop" },
	{ id = "hill_hangar", icon = "hangar", area = { x = -4321.3, y = 5576.2, z = 109.1 }, plane_spot = { x = -4371.0, y = 5550.9, z = 109.0, h = -1.5708 }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Hilltop Hangar", region = "Gellhorn", tier = "Special", price = 200000, perks = "Plane shop" },
	{ id = "north_strip", icon = "hangar", area = { x = -3571.1, y = 7870.5, z = 96.6 }, plane_spot = { x = -3586.9, y = 7899.2, z = 95.9, h = 2.7925, too_short = { nimbus = true } }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Northern Airstrip", region = "North", tier = "Special", price = 150000, perks = "Plane shop" }, -- h = 200 degrees on the compass
	{ id = "wb_helipad", icon = "helipad", area = { x = 1611.5, y = 2529.0, z = 205.6 }, plane_spot = { x = 1621.6, y = 2511.9, z = 205.6, h = 0, only = "heli", limit = { width = 16, length = 17, height = 6 }, own_plane = true, own_near = 8, no_game_vehicles = true, order_text = "Your %s is coming to the helipad." }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "Washington Beach Helipad", region = "Vice Beach", tier = "Special", price = 500000, perks = "Helicopter spot" },
	{ id = "runway_hangar", icon = "hangar", area = { x = -1612.9, y = 3299.2, z = 28.6 }, fridge = { x = -1622.2, y = 3287.8, z = 28.6 }, bed = { x = -1627.3, y = 3288.4, z = 31.2 }, room_zone = { { -1631.2, 3304.5 }, { -1612.0, 3304.5 }, { -1612.0, 3286.6 }, { -1631.2, 3286.6 } }, plane_spot = { x = -1621.4, y = 3299.7, z = 28.6, h = 0, max = 45, own_plane = true, limit = RUNWAY_LIMIT, order_text = "Step outside. Your %s will be waiting in the hangar.", outside = { x = -1605.1, y = 3316.0, z = 28.6, h = -1.5708, still = 15, order_text = "Go about 35 m away. Your %s will be waiting outside the hangar." } }, walkin = true, no_sweep = true, name = "Runway Hangar", region = "North", tier = "Special", price = 250000, perks = "Couch, fridge and a small plane spot" },
	{ id = "marina", parked = true, icon = "dock", area = { x = -937.6, y = 7008.5, z = 10.0 }, name = "Millport Marina", region = "North", tier = "Special", price = 400000, perks = "Boat slips" },
	-- the game itself keeps McKittrick's plane here and Kyle's side missions use the place: no garage, no spawning, nobody cleared
	{ id = "mck_hangar", parked = true, icon = "hangar", area = { x = -4041.7, y = 4066.7, z = 38.3 }, walkin = true, keep_npcs = true, no_sweep = true, hands_off = true, name = "McKittrick Hangar", region = "Gellhorn", tier = "Special", price = 250000, perks = "Plane included. Buy after Kyle's missions" },
	{ id = "hangar", calm = true, calm_zone = VCIA_AIRPORT, plane_points = VCIA_ENTRIES, air_spot = VCIA_SPOT, icon = "hangar", area = { x = -2453.1, y = -738.3, z = 10.0 }, zone = { { -2513.1, -798.3 }, { -2393.1, -798.3 }, { -2393.1, -678.3 }, { -2513.1, -678.3 } }, walkin = true, keep_npcs = true, no_sweep = true, name = "VCIA Hangar", region = "Vice City", tier = "Special", price = 2000000, perks = "Nobody bothers you here" }, -- zone = 60 m each way, estimate; calm = NPCs ignore the owner (H21)
}
do
	local have = {}
	for _, h in ipairs(houses) do if h.id then have[h.id] = h end end
	-- parked entries (parked = true in CATALOG) are not used: no marker, not listed. Remove the flag to bring one back.
	for k = #houses, 1, -1 do
		for _, c in ipairs(CATALOG) do
			if c.parked and houses[k] and houses[k].id == c.id then table.remove(houses, k) break end
		end
	end
	for _, c in ipairs(CATALOG) do
		if not c.parked then
			local h = have[c.id]
			if not h then
				h = { id = c.id, owned = false }
				table.insert(houses, h)
			end
			-- the catalogue owns name, price and perks; scouted spots and ownership stay
			h.name, h.price, h.region, h.tier, h.perks, h.preset = c.name, c.price, c.region, c.tier, c.perks, true
			h.area = h.spot or c.area -- a spot moved in Setup mode wins over the map's
			h.walkin = c.walkin
			h.bed = c.bed
			h.bed2 = c.bed2 -- optional second and third bed: same Sleep prompt and flow
			h.bed3 = c.bed3
			h.doors = c.doors
			h.fridge = c.fridge
			h.shower = c.shower
			h.shower_label = c.shower_label
			h.sit = c.sit
			h.sit_label = c.sit_label
			h.tub = c.tub
			h.sit2 = c.sit2
			h.sit3 = c.sit3
			h.seats = c.seats
			h.grills = c.grills
			h.icon = c.icon
			h.keep_npcs = c.keep_npcs
			h.no_sweep = c.no_sweep
			h.calm_zone = c.calm_zone -- where, if not on the property itself
			h.calm = c.calm -- true: people ignore you on this property (H21)
			h.hands_off = c.hands_off -- owned, but the mod leaves its doors and the wanted level alone
			h.zone = c.zone
			-- 0.13.117: no pinned zone -> auto zone: a square around the house, half-side = farthest built spot + 15 m (20 to 45 m)
			if not h.zone and h.area then
				local far = 0
				local function reach(sp) if sp and sp.x then far = math.max(far, math.sqrt((sp.x - h.area.x) ^ 2 + (sp.y - h.area.y) ^ 2)) end end
				reach(h.bed) reach(h.bed2) reach(h.bed3) reach(h.fridge) reach(h.shower) reach(h.sit) reach(h.sit2) reach(h.sit3) reach(h.tub)
				if h.seats then for _, sp in ipairs(h.seats) do reach(sp) end end
				local r = math.max(20, math.min(45, far + 15))
				local ax, ay = h.area.x, h.area.y
				h.zone = { { ax - r, ay - r }, { ax + r, ay - r }, { ax + r, ay + r }, { ax - r, ay + r } }
			end
			h.garage = c.garage
			if GARAGE_TEST and c.garage and not c.parked then h.price = 1 end
			h.plane_spot = c.plane_spot
			h.boat_spot = c.boat_spot
			h.room_zone = c.room_zone
			h.plane_points = c.plane_points
			h.air_spot = c.air_spot
			if c.walkin then h.door = nil end -- a real building: no scouted door needed
		end
	end
end
Planes.homes = houses -- airliners are for sale only with an airport spot of your own
local tier_rooms = vise.storage.get("tier_rooms")
if type(tier_rooms) ~= "table" then tier_rooms = {} end
-- 0.5.0 put the shop in as the Low room by mistake: start clean once
if vise.storage.get("tier_rooms_v") ~= 2 then
	tier_rooms = {}
	vise.storage.set("tier_rooms", tier_rooms)
	vise.storage.set("tier_rooms_v", 2)
end
-- a house without its own inside uses its tier's room
local function room_of(h)
	if h.inside then return h.inside, h.exit end
	local t = h.tier and tier_rooms[h.tier]
	if t then return t.inside, t.exit end
	return nil, nil
end
local function locked(h) return chapter_lock and h.price > LOCK_CAP and not h.owned end
-- for sale only where there is something to get: a real enterable building (or one already owned)
local function available(h) return h.owned or (h.preset == true and h.walkin == true) end
local in_mission, mission_at, mission_broken = false, 0, false
local DOOR_FLAGS = "0x395269F19E3F424E" -- OBJECT::_REQUEST_DOOR_FLAGS (the name does not resolve)
local doors_at, doors_logged = 0, {}
local sel = if #houses > 0 then 1 else 0

local showering = nil
local pending = {} -- actions from the menu, run on the tick (natives only there)
local near = nil -- { i, at = "door" | "inside" }
local prompt = nil -- the world prompt shown at `near`
local prompt_key = ""
local blips = {}
local blips_dirty = true
local tp = nil -- a running teleport
local inside_of = nil -- the house whose inside the player is in (entered with Enter)
local LEAVE_RADIUS = 25.0
local WALKIN_RADIUS = 30.0 -- a real enterable building: the buy prompt shows anywhere this close to it -- walking this far from the inside spot puts you back at your front door
local SAFEHOUSE = vise.joaat("BLIP_STYLE_SAFEHOUSE")
local check_at, info_at = 0, 0
local in_cutscene = false
local pos_at, last_pos = 0, nil
local way_at, last_way = 0, nil
local clear_n = 0
local home_at, home_now = 0, nil
local ListMenu = require("list_menu_helpers")
local BodyProp = require("body_prop")
-- prop names read from ViceMenu's list (estates-staged/gta6-prop-names-from-vicemenu.txt); the first one the game knows is used
local FOODS = {
	-- fridge rows: icon token (proven in game) + words, item/key/content u64 (+0x18 as hi/lo) for the native item interaction
	{ name = "Protein Shake", icon = "~BLIP_STYLE_PSI_HEALTH~ ~BLIP_STYLE_PSI_STAMINA~", item = 0x559C7B9F, key = 0x01249B1A, hi = 0x2B38A951, lo = 0x6FC946FF },
	{ name = "Energy Drink", icon = "~BLIP_STYLE_PSI_STAMINA~ ~BLIP_STYLE_PSI_SPECIAL_ABILITY~", item = 0x3F9C09B6, key = 0x034DE11B, hi = 0, lo = 0 },
	{ name = "Sprunk", icon = "~BLIP_STYLE_PSI_STAMINA~ ~BLIP_STYLE_PSI_SPECIAL_ABILITY~", item = 0x3F9C09B6, key = 0x034DE11B, hi = 0x4E07B2B0, lo = 0x51C6450B },
	{ name = "eCola", icon = "~BLIP_STYLE_PSI_STAMINA~ ~BLIP_STYLE_PSI_SPECIAL_ABILITY~", item = 0x74D97430, key = 0x034DE11B, hi = 0x84A9F8E7, lo = 0x0E6A9462 },
	{ name = "Sandwich", icon = "~BLIP_STYLE_PSI_HEALTH~", item = 0, key = 0x00BE0157, hi = 0, lo = 0 },
	{ name = "Apple", icon = "~BLIP_STYLE_PSI_HEALTH~", item = 0, key = 0x01A6296C, hi = 0, lo = 0 },
	{ name = "Protein Bar", icon = "~BLIP_STYLE_PSI_HEALTH~ ~BLIP_STYLE_PSI_STAMINA~", item = 0, key = 0x046B9100, hi = 0, lo = 0 },
}
local held = nil -- { bp, t }: the food in hand for a few seconds after eating
local HELD_SECONDS = 1e9 -- in hand until drunk or put away
local function hold_food(f)
	-- the can goes where the right-hand bone is right now (read from the game, in the ped's own frame)
	local rhand, palm, hs, hf, hh = 117, 130, 0.35, 0.09, -0.04
	local okp0, p0 = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
	if okp0 and p0 then
		local okw, wx, wy, wz = pcall(vise.native.call, "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p0, palm)
		if okw and type(wx) == "number" then
			local okq, qx, qy, qz = pcall(vise.native.call, "ENTITY::GET_OFFSET_FROM_ENTITY_GIVEN_WORLD_COORDS", "h,v3->v3", p0, wx, wy, wz)
			note(string.format("estates hand: palm bone %d world %.2f %.2f %.2f -> ped frame ok=%s %s %s %s", palm, wx, wy, wz, tostring(okq), tostring(qx), tostring(qy), tostring(qz)))
			if okq and type(qx) == "number" and math.abs(qx) < 1.2 and math.abs(qy) < 1.2 and math.abs(qz) < 1.5 then
				hs, hf, hh = qx, qy, qz
			end
		end
	end
	note(string.format("estates hand: place side=%.2f fwd=%.2f up=%.2f", hs, hf, hh))
	if held then pcall(function() held.bp:remove("new food") end) held = nil end
	local ok, bp = pcall(BodyProp.new, {
		models = f.models,
		side = hs, forward = hf, height = hh, pitch = 0, bone = rhand,
		looks = 1, place_key = "estates_hand5:" .. f.models[1],
		log = function(m) note("estates hand: " .. m) end,
	})
	if ok and bp then held = { bp = bp, t = HELD_SECONDS } else vise.log("estates hand: BodyProp.new failed " .. tostring(bp)) end
end
local say -- defined below; eat() needs it
local fridge_open = nil
local function dump_bones(ped)
	local okp, px, py, pz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
	local okh, hd = pcall(vise.native.call, "ENTITY::GET_ENTITY_HEADING", "h->f32", ped)
	if not okp or type(px) ~= "number" then note("estates bones: no coords") return end
	local parts = {}
	for i = 0, 399 do
		local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", ped, i)
		if ok and type(x) == "number" and not (x == 0 and y == 0 and z == 0) then
			parts[#parts + 1] = string.format("%d:%d,%d,%d", i, math.floor((x - px) * 100 + 0.5), math.floor((y - py) * 100 + 0.5), math.floor((z - pz) * 100 + 0.5))
		end
	end
	local str = string.format("heading=%.1f n=%d ", tonumber(hd) or -1, #parts) .. table.concat(parts, ";")
	vise.storage.set("estates_bones", str)
	-- named bones by the RAGE skeleton tag: right hand 0xDEAD, left hand 0x49D9, right forearm 0x6E5C, left forearm 0xEEEB, spine3 0x60F2
	local th = math.rad(tonumber(hd) or 0)
	for _, t in ipairs({ { "R_hand", 0xDEAD }, { "L_hand", 0x49D9 }, { "R_forearm", 0x6E5C }, { "L_forearm", 0xEEEB }, { "spine3", 0x60F2 } }) do
		local okb, bi = pcall(vise.native.call, "PED::GET_PED_BONE_INDEX", "h,i32->i32", ped, t[2])
		local line = "estates bones: tag " .. t[1] .. " index=" .. tostring(bi) .. "(" .. tostring(okb) .. ")"
		if okb and type(bi) == "number" and bi >= 0 then
			local okw, wx, wy, wz = pcall(vise.native.call, "ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", ped, bi)
			if okw and type(wx) == "number" then
				local dx, dy, dz = wx - px, wy - py, wz - pz
				line = line .. string.format(" right=%.2f fwd=%.2f up=%.2f", math.cos(th) * dx + math.sin(th) * dy, -math.sin(th) * dx + math.cos(th) * dy, dz)
			end
		end
		note(line)
	end
	note("estates bones: stored " .. #parts .. " bones, heading " .. tostring(hd))
end
local held_prompts = {}
local function clear_held_prompts()
	for _, hp in ipairs(held_prompts) do pcall(function() hp:remove() end) end
	held_prompts = {}
end
local function drink(ped, f)
	local okm, maxhp = pcall(vise.native.call, "ENTITY::GET_ENTITY_MAX_HEALTH", "h,b->i32", ped, false)
	local okh, hp = pcall(vise.native.call, "ENTITY::GET_ENTITY_HEALTH", "h->i32", ped)
	if okm and okh and type(maxhp) == "number" and type(hp) == "number" and maxhp > 0 then
		local new = math.min(maxhp, hp + math.floor(maxhp * f.heal))
		pcall(vise.native.call, "ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", ped, new, "0x0000000000000000", "0x0000000000000000", false, false)
	elseif okm and type(maxhp) == "number" and maxhp > 0 then
		pcall(vise.native.call, "ENTITY::SET_ENTITY_HEALTH", "h,i32,u64,u64,b,b->", ped, maxhp, "0x0000000000000000", "0x0000000000000000", false, false)
	end
	-- energy (the lightning bar): add a share of max stamina
	if f.energy then
		local okx, maxst = pcall(vise.native.call, "PED::_GET_PED_MAX_STAMINA", "h->f32", ped)
		local okc = false
		if okx and type(maxst) == "number" and maxst > 0 then
			okc = pcall(vise.native.call, "PED::CHANGE_PED_STAMINA", "h,f32->b", ped, maxst * f.energy)
		end
		note("estates fridge: energy max=" .. tostring(maxst) .. " change ok=" .. tostring(okc))
	end
	say("Fridge", f.name .. ". Tasty.")
end
local BOOST_SECONDS = 120
local boosts = {} -- kind -> seconds left
local BOOST_NATIVE = { stamina = "PLAYER::_SET_PLAYER_STAMINA_BOOST_ACTIVE", focus = "PLAYER::_SET_PLAYER_SPECIAL_ABILITY_BOOST_ACTIVE", health = "PLAYER::_SET_PLAYER_HEALTH_BOOST_ACTIVE" }
-- Fridge item: the proven sequence. LOAD_PED_ITEM_INTERACTION -> 0x60 struct -> _START_ITEM_INTERACTION. Content u64 at +0x18 (lo) / +0x1C (hi).
local fridge_check = nil
local function give_item(row)
	local okf, errf = pcall(function()
		local ok0, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
		if not (ok0 and ped) then
			note("estates fridge item: " .. row.name .. " error=no player ped")
			return
		end
		local ok, id = pcall(vise.native.call, "0x5D521227FB0FD2B6", "h,u32,u32,i32->i32", ped, row.item, row.key, 1)
		if not ok then
			ok, id = pcall(vise.native.call, "PED::_LOAD_PED_ITEM_INTERACTION", "h,u32,u32,i32->i32", ped, row.item, row.key, 1)
		end
		local r = nil
		if ok and type(id) == "number" and id >= 0 then
			local b = buffer.create(0x60)
			buffer.writeu32(b, 0x00, row.item)
			buffer.writeu32(b, 0x04, row.key)
			buffer.writei32(b, 0x08, id)
			buffer.writei32(b, 0x0C, 0)
			buffer.writeu32(b, 0x10, 0x7E665C89)
			buffer.writei32(b, 0x14, -1)
			buffer.writeu32(b, 0x18, row.lo)
			buffer.writeu32(b, 0x1C, row.hi)
			buffer.writef32(b, 0x2C, -1.0)
			buffer.writei32(b, 0x34, 1)
			local flags = { [0x38] = 1, [0x3B] = 1, [0x3C] = 1, [0x3F] = 1, [0x40] = 1, [0x42] = 1 }
			for o, v in pairs(flags) do buffer.writeu8(b, o, v) end
			local ok2
			ok2, r = pcall(vise.native.call, "0xABA16E88DDC31078", "h,buf->b", ped, b)
			if not ok2 then
				ok2, r = pcall(vise.native.call, "TASK::_START_ITEM_INTERACTION", "h,buf->b", ped, b)
			end
			if not ok2 then r = "error" end
		end
		note("estates fridge item: " .. row.name .. " item=" .. string.format("%08X", row.item) .. " key=" .. string.format("%08X", row.key) .. " v18=" .. string.format("%08X%08X", row.hi, row.lo) .. " id=" .. tostring(id) .. " r=" .. tostring(r))
		fridge_check = { t = 0, name = row.name }
	end)
	if not okf then note("estates fridge item: " .. tostring(row.name) .. " error " .. tostring(errf)) end
end
local function eat(ped, f, spot)
	-- the fridge gives a real native item (no boost, no text); BOOST_NATIVE / boosts stay for the shower
	give_item(f)
end
local sleeping = nil
local FADE_ID = vise.joaat("estates_sleep")
local clock = 0

-- VISE storage takes a limited number of values per key. The catalogue fills in its own data at every start, so of its homes only what
-- it does not know is stored: ownership and scouted spots (id, name and price stay as well). H28
local FROM_CATALOG = { preset = true }
for _, c in ipairs(CATALOG) do for k in pairs(c) do FROM_CATALOG[k] = true end end
for _, k in ipairs({ "id", "name", "price", "owned", "spot", "door", "inside", "exit" }) do FROM_CATALOG[k] = nil end
local function save()
	local list = {}
	for i, h in ipairs(houses) do
		local slim = {}
		for k, v in pairs(h) do if not (h.preset and FROM_CATALOG[k]) then slim[k] = v end end
		list[i] = slim
	end
	local ok, r = pcall(vise.storage.set, "houses", list)
	if ok and r ~= false then return true end
	vise.log("estates: homes NOT stored: " .. tostring(r))
	return false
end

local function money(n)
	local s = tostring(math.floor(n)):reverse():gsub("(%d%d%d)", "%1,"):reverse()
	s = s:gsub("^,", "")
	return "$" .. s
end

say = function(title, body)
	local okt, idt = pcall(GameUI.notice, "toast", title, body, { seconds = 2.5 })
	note("estates say: toast ok=" .. tostring(okt) .. " id=" .. tostring(idt))
	local ok = okt and idt ~= nil
	if not ok then ok = pcall(GameUI.hint, title, body, 2.5) end
	if not ok then note("estates: " .. title .. ": " .. body) end
end

-- natives (tick only) -------------------------------------------------------------------------------------------------

-- targeted ped sweep: CLEAR_AREA_OF_PEDS skips some residents (the man on the Southside Flat sofa). Looks 2..10 m around you
-- with PED::GET_CLOSEST_PED (the player is never in range), and deletes ONE ped per sweep that is in your room and is not a
-- mission entity or group member. Houses with no_sweep (Andy's, Mandy's) are never swept.
-- { dx, dy, radius }: centre on you first (anyone beside you), then a ring at 3 m and at 6 m, so nobody within about 10 m is missed
local SWEEP_RING = { { 0, 0, 2.5 },
	{ 3, 0, 3.0 }, { 2.1, 2.1, 3.0 }, { 0, 3, 3.0 }, { -2.1, 2.1, 3.0 }, { -3, 0, 3.0 }, { -2.1, -2.1, 3.0 }, { 0, -3, 3.0 }, { 2.1, -2.1, 3.0 },
	{ 6, 0, 4.0 }, { 4.2, 4.2, 4.0 }, { 0, 6, 4.0 }, { -4.2, 4.2, 4.0 }, { -6, 0, 4.0 }, { -4.2, -4.2, 4.0 }, { 0, -6, 4.0 }, { 4.2, -4.2, 4.0 },
	{ 12, 0, 6.0 }, { 8.5, 8.5, 6.0 }, { 0, 12, 6.0 }, { -8.5, 8.5, 6.0 }, { -12, 0, 6.0 }, { -8.5, -8.5, 6.0 }, { 0, -12, 6.0 }, { 8.5, -8.5, 6.0 },
	{ 18, 0, 6.0 }, { 12.7, 12.7, 6.0 }, { 0, 18, 6.0 }, { -12.7, 12.7, 6.0 }, { -18, 0, 6.0 }, { -12.7, -12.7, 6.0 }, { 0, -18, 6.0 }, { 12.7, -12.7, 6.0 } }
local sweep_quiet_at = 0
-- a home's property: 4 pinned corners when it has a zone, otherwise 30 m around its centre
local function in_property(area, zone, x, y)
	if zone then
		local inside, j = false, #zone
		for i = 1, #zone do
			local xi, yi, xj, yj = zone[i][1], zone[i][2], zone[j][1], zone[j][2]
			if (yi > y) ~= (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi then inside = not inside end
			j = i
		end
		return inside
	end
	return area ~= nil and (x - area.x) ^ 2 + (y - area.y) ^ 2 < 30 * 30
end
local sweep_seen = {}
local function sweep_peds(ped, p, room, area, zone)
	local swept, done = 0, {} -- N1: every eligible ped per pass (cap 6), not just the first one
	for _, d in ipairs(SWEEP_RING) do
		local buf = buffer.create(16)
		local ok, found = pcall(vise.native.call, "PED::GET_CLOSEST_PED", "v3,f32,b,b,buf,b,b,b,b->b", p.x + d[1], p.y + d[2], p.z, d[3], true, true, buf, false, false, false, false)
		if ok and found == true then
			local cand = buffer.readstring(buf, 0, 16)
			if vise.native.handle_valid(cand) and cand ~= ped and not done[cand] then
				local okc, cx, cy, cz = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", cand, true)
				local okr, croom = false, nil
				if okc and type(cx) == "number" then okr, croom = pcall(vise.native.call, "INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", cx, cy, cz) end
				local okm, mission = pcall(vise.native.call, "ENTITY::IS_ENTITY_A_MISSION_ENTITY", "h->b", cand)
				local okg, grp = pcall(vise.native.call, "PED::IS_PED_IN_GROUP", "h,b->b", cand, false)
				local okd, model = pcall(vise.native.call, "ENTITY::GET_ENTITY_MODEL", "h->u64", cand)
				local key = tostring(model)
				local verdict = "delete"
				local yard = false
				if not (okr and croom == room) then
					-- outside the room: only people standing in the home's own yard (within 30 m of its centre) go, never mission/group peds
					local near_home = okc and type(cx) == "number" and in_property(area, zone, cx, cy)
					if near_home and okm and mission == false and okg and grp == false then yard = true
					else verdict = "skip (other room)" end
				end
				if verdict ~= "delete" then
				elseif yard then verdict = "delete"
				elseif not okm or mission == true then verdict = "skip (mission entity/unknown)"
				elseif not okg or grp == true then verdict = "skip (group/unknown)" end
				if sweep_seen[key .. verdict] == nil then
					sweep_seen[key .. verdict] = true
					note("estates sweep: ped model " .. key .. " room " .. tostring(croom) .. " mission=" .. tostring(mission) .. " group=" .. tostring(grp) .. " -> " .. verdict)
				end
				if verdict == "delete" then
					pcall(vise.native.call, "ENTITY::SET_ENTITY_AS_MISSION_ENTITY", "h,b,b->", cand, true, true)
					local b = buffer.create(16)
					buffer.writestring(b, 0, cand, 16)
					local okx = pcall(vise.native.call, "PED::DELETE_PED", "buf->", b)
					note("estates sweep: deleted ped model " .. key .. " ok=" .. tostring(okx))
					done[cand] = true
					swept += 1
					if swept >= 6 then return end
				end
			end
		end
	end
end

local function me()
	local ok, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
	if ok and vise.native.handle_valid(ped) then return ped end
	return nil
end

local function here(ped)
	local ok, x, y, z = pcall(vise.native.call, "ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
	if not ok then return nil end
	local okh, h = pcall(vise.native.call, "ENTITY::GET_ENTITY_HEADING", "h->f32", ped)
	return { x = x, y = y, z = z, h = if okh then h else 0.0 }
end

local function dist(a, b)
	local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
	return math.sqrt(dx * dx + dy * dy + dz * dz)
end

local function cash(pathset)
	local ok, v = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", pathset, 0)
	if ok and type(v) == "number" and v >= 0 then return v end
	return nil
end

local function take(pathset, amount)
	local ok, v = pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", pathset, -amount)
	return ok and type(v) == "number" and v >= 0
end

-- Pays `price`: wallet first, the rest from the bank. Returns true when paid, plus what came from the wallet and from the bank.
local function pay(price)
	local w, b = cash(WALLET), cash(BANK)
	if w == nil or b == nil then
		say("Estates", "Can't read your money right now. Try again in a moment.")
		return false
	end
	if w + b < price then
		say("Not enough money", money(w + b) .. " of " .. money(price))
		return false
	end
	local from_wallet = math.min(w, price)
	local from_bank = price - from_wallet
	if from_wallet > 0 and not take(WALLET, from_wallet) then
		say("Estates", "The payment failed. Nothing was bought.")
		return false
	end
	if from_bank > 0 and not take(BANK, from_bank) then
		-- give the wallet part back so nothing is lost
		if from_wallet > 0 then pcall(vise.native.call, "VISE::_ADD_CASH", "u32,i64->i64", WALLET, from_wallet) end
		say("Estates", "The bank payment failed. Nothing was bought.")
		return false
	end
	return true, from_wallet, from_bank
end

-- gives a payment back to where it came from; true when all of it went back
local function refund(wallet, bank)
	local ok = true
	if wallet > 0 then ok = take(WALLET, -wallet) and ok end
	if bank > 0 then ok = take(BANK, -bank) and ok end
	return ok
end

local function in_vehicle(ped)
	local ok, v = pcall(vise.native.call, "PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false)
	return ok and v == true
end

local function start_teleport(to)
	if tp then return end
	tp = { to = to, t = 0 }
end

-- one step of a teleport per tick: freeze, place, wait for the floor (5 s at most), place again, let go
local function teleport_step(ped, dt)
	local to = tp.to
	if tp.t == 0 then
		pcall(vise.native.call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, true)
		pcall(vise.native.call, "STREAMING::REQUEST_COLLISION_AT_COORD", "v3->", to.x, to.y, to.z)
		pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ped, to.x, to.y, to.z, false, false, false, 0.0)
	end
	tp.t += dt
	local ok, loaded = pcall(vise.native.call, "ENTITY::HAS_COLLISION_LOADED_AROUND_ENTITY", "h->b", ped)
	if (ok and loaded == true and tp.t > 0.2) or tp.t > 5.0 then
		pcall(vise.native.call, "ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b,f32->", ped, to.x, to.y, to.z, false, false, false, 0.0)
		pcall(vise.native.call, "ENTITY::SET_ENTITY_HEADING", "h,f32->", ped, to.h or 0.0)
		pcall(vise.native.call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, false)
		tp = nil
	end
end

-- map markers -----------------------------------------------------------------------------------------------------------

local ICON = "estates_assets/estate_icon.png"
local map_style = nil -- our "for sale" pin style (nil: stock pin)
local map_style_tried = false
local icon_styles = {}
-- 0.13.137: non-home places found earlier: map marker only (own icon + label), no buying, no prompts
local PINS = {
	{ name = "Walker Farm Business", icon = "business", x = -4711.4, y = 4141.4, z = 43.2 },
	{ name = "McKittrick Hangar", icon = "hangar", x = -4041.7, y = 4066.7, z = 38.3 }, -- marker only, not for sale
}
local function make_map_style()
	map_style_tried = true
	local okr, row = pcall(GameUI.map.row, "estates", { label = "Estates", image = ICON })
	local oks, spr = pcall(GameUI.map.sprite, "estates_pin", { image = ICON, shape = "rounded", fit = "cover" })
	if oks and spr then
		local ok, st = pcall(GameUI.map.style, "estates_sale", { sprite = spr, category = if okr and row then row else nil })
		if ok and st then map_style = st end
	end
	-- 0.13.136: own map icons for non-home places (hangar, dock, business)
	for name, file in pairs({ hangar = "estates_assets/hangar_icon.png", dock = "estates_assets/dock_icon.png", business = "estates_assets/business_icon.png", helipad = "estates_assets/helipad_icon.png" }) do
		local oki, sp = pcall(GameUI.map.sprite, "estates_pin_" .. name, { image = file, shape = "rounded", fit = "cover" })
		if oki and sp then
			local okt, stl = pcall(GameUI.map.style, "estates_" .. name, { sprite = sp, category = if okr and row then row else nil })
			if okt and stl then icon_styles[name] = stl end
		end
		note("estates map: icon " .. name .. " sprite=" .. tostring(oki and sp) .. " style=" .. tostring(icon_styles[name]))
	end
	note(string.format("estates map: row=%s sprite=%s style=%s", tostring(okr and row), tostring(oks and spr), tostring(map_style)))
end

local function refresh_blips()
	if not map_style_tried then make_map_style() end
	for _, id in pairs(blips) do pcall(GameUI.remove_blip, id) end
	blips = {}
	for i, h in ipairs(houses) do
		local spot = if h.walkin then h.area else (h.door or h.area)
		if spot and (h.owned or (sale_markers and h.preset)) then
			local label = if h.owned then h.name
				elseif not available(h) then (h.name .. " - coming later")
				elseif locked(h) then (h.name .. " - locked")
				else (h.name .. " - for sale")
			local ok, id = pcall(GameUI.blip, { coords = { x = spot.x, y = spot.y, z = spot.z }, style = if h.icon and icon_styles[h.icon] then icon_styles[h.icon] elseif h.owned then SAFEHOUSE else map_style, text = label })
			if ok and id then blips[i] = id end
			note(string.format("estates blip: %s owned=%s ok=%s id=%s", h.id, tostring(h.owned), tostring(ok), tostring(id)))
		end
	end
	-- the plane spot of an owned airport
	for _, h in ipairs(houses) do
		local s = h.air_spot
		if h.owned and Planes.is_set(s) then
			local ok, id = pcall(GameUI.blip, { coords = { x = s.x, y = s.y, z = s.z or h.area.z }, style = icon_styles.hangar or SAFEHOUSE, text = "Your planes" })
			if ok and id then blips["spot " .. h.id] = id end
			note("estates blip: plane spot of " .. h.id .. " ok=" .. tostring(ok) .. " id=" .. tostring(id))
		end
	end
	for k, pn in ipairs(PINS) do
		if icon_styles[pn.icon] then
			local okp, idp = pcall(GameUI.blip, { coords = { x = pn.x, y = pn.y, z = pn.z }, style = icon_styles[pn.icon], text = pn.name })
			if okp and idp then blips["pin" .. k] = idp end
			note("estates blip: pin " .. pn.name .. " ok=" .. tostring(okp) .. " id=" .. tostring(idp))
		end
	end
	blips_dirty = false
end

-- G3: loading a save wipes the map, so our blips vanish while the script keeps running. The VISE docs have no save-load event,
-- so look at the symptom: every 2 s (and at once when the player ped changes) read one of our blips with MAP::GET_BLIP_COORDS
-- (finds a blip by id under any script; 0,0,0 for an id the game does not have, other coords if the id was reused). If it is
-- not at its spot, blips_dirty makes refresh_blips remove our old ids and create them all again. Max one re-create per 5 s, and
-- after 5 fruitless tries in a row it stops until the player ped changes.
local blip_probe_at, blip_probe_ped, blip_probe_fails, blip_refresh_at = 0, nil, 0, -100

local function blip_probe_target()
	for i, h in ipairs(houses) do
		local id = blips[i]
		if id then return id, (h.walkin and h.area or h.door or h.area), h.id end
	end
	for k, pn in ipairs(PINS) do
		local id = blips["pin" .. k]
		if id then return id, pn, "pin " .. pn.name end
	end
	return nil
end

local function blip_probe(ped)
	if ped ~= blip_probe_ped then
		blip_probe_ped = ped
		blip_probe_fails = 0
		blip_probe_at = 0 -- new player ped (save load, new session): look now
		if GARAGE_ON then pcall(Garage.reset, "player ped changed") end -- G4: stored cars may respawn again right away
		pcall(Planes.reset, "player ped changed")
	end
	if clock < blip_probe_at or blips_dirty then return end
	blip_probe_at = clock + 2
	local id, spot, what = blip_probe_target()
	if not id or not spot then return end
	local ok, x, y = pcall(vise.native.call, "MAP::GET_BLIP_COORDS", "i32->v3", id)
	if not ok or type(x) ~= "number" or type(y) ~= "number" then return end
	if math.abs(x - spot.x) < 2 and math.abs(y - spot.y) < 2 then
		blip_probe_fails = 0
		return
	end
	if clock - blip_refresh_at < 5 then return end
	if blip_probe_fails >= 5 then
		if blip_probe_fails == 5 then
			blip_probe_fails = 6
			vise.log("estates blip: probe still fails after 5 re-creates, giving up until the player ped changes")
		end
		return
	end
	blip_probe_fails += 1
	blip_refresh_at = clock
	if GARAGE_ON then pcall(Garage.reset, "map lost") end -- G4
	pcall(Planes.reset, "map lost")
	vise.log(string.format("estates blip: map lost %s (id %s reads %.1f %.1f), re-creating all blips (try %d)", what, tostring(id), x, y, blip_probe_fails))
	blips_dirty = true
end

-- buying, entering, leaving -------------------------------------------------------------------------------------------

local function menu_open()
	local ok, open = pcall(GameUI.is_menu_open)
	return ok and open == true
end

-- "No" is highlighted; only picking "Yes" queues the payment (done on the tick)
local function confirm_door(i)
	local h = houses[i]
	if not h or menu_open() then return end
	local ok, shown, why = pcall(GameUI.menu, { "No", "Yes, buy " .. h.name .. " for " .. money(h.price) }, { highlight = 1, on_select = function(row)
		if row == 2 then pending.phone_buy = i end
	end })
	if not ok or shown ~= true then
		vise.log("estates: confirm menu failed: " .. tostring(if ok then why else shown))
		say("Estates", "Couldn't ask you to confirm. Nothing was bought.")
	end
end

-- Runway Hangar (H20): one log line per visit, 5 s after you walk in as the owner: wanted level and unlocked doors (does the alarm go off?)
local visit = { at = nil, done = false, doors = 0, seen = 0, wanted = nil }
local function runway_visit(dt, ped, p)
	local n = 0
	for key in pairs(Doors.opened) do if string.find(key, "^%d") then n += 1 end end -- plain ids = doors that were locked
	local new = n - visit.seen
	visit.seen = n
	for _, h in ipairs(houses) do
		if h.id == "runway_hangar" then
			local far = (p.x - h.area.x) ^ 2 + (p.y - h.area.y) ^ 2
			if not h.owned or far > 45 * 45 then visit.at, visit.done = nil, false return end
			visit.doors += new
			if visit.done or not (visit.at or in_property(nil, h.room_zone, p.x, p.y)) then return end
			local function wanted()
				local ok, w = pcall(vise.native.call, "PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
				return if ok then tostring(w) else "?"
			end
			if not visit.at then visit.at, visit.wanted = 0, wanted() end
			visit.at += dt
			if visit.at < 5 then return end
			visit.done = true
			local ok, room = pcall(vise.native.call, "INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", p.x, p.y, p.z)
			note(string.format("estates runway: visit, wanted level %s when you came in, %s after 5 s, locked doors opened here this session: %d, interior %s",
				visit.wanted, wanted(), visit.doors, if ok then tostring(room) else "?"))
			return
		end
	end
end

-- the plane menus of a hangar you own, and the boat menus of a dock: "Spawn vehicle" (bring out), or the shop by kind with only what you don't own, there "No / Yes".
-- Picks are handled on the tick; the next menu opens through
-- phone_view, a moment after the last one closed (PLANE_WAIT seconds).
local PLANE_WAIT, PLANES_PER_PAGE = 0.4, 8
local PLANE_LISTS = { { type = "mine", name = "Spawn vehicle" }, { type = "plane", name = "Buy planes" }, { type = "heli", name = "Buy helicopters" } }
local BOAT_LISTS = { PLANE_LISTS[1], { type = "boat", name = "Buy boats" } } -- a dock's
local function deals_in_boats(i) return houses[i].icon == "dock" end
local function plane_log(i, text) vise.log((if deals_in_boats(i) then "estates boats: " else "estates planes: ") .. text) end
local plane_page = {} -- list type -> page last shown, kept when going back
local plane_rows = nil -- while a plane menu is open: row -> aircraft (its picture is shown)
local function plane_menu(i, rows, highlight, at, on_select, on_cancel)
	if menu_open() then return end
	local ok, shown, why = pcall(GameUI.menu, rows, { highlight = highlight, on_select = function(row)
		plane_rows = nil
		on_select(row)
	end, on_cancel = function()
		plane_rows = nil
		if on_cancel then on_cancel() end
	end })
	plane_log(i, "menu (" .. #rows .. " rows) ok=" .. tostring(ok) .. " shown=" .. tostring(shown) .. " " .. tostring(why))
	plane_rows = if ok and shown == true then at else nil
end
local function plane_next(kind, i, t, p) pending.plane_view = { kind = kind, i = i, t = t, p = p, wait = PLANE_WAIT } end

-- the aircraft (at a dock: the boats) of one list, in list order; second value = how many of them can be picked
local function planes_in(i, t)
	local all, open = {}, 0
	for _, q in ipairs(Planes.list) do
		local mine = Planes.sells(houses[i], q) and Planes.owned(q)
		if (t == "mine" and mine) or (q.type == t and not mine) then
			table.insert(all, q)
			if mine or Planes.for_sale(q) then open += 1 end
		end
	end
	return all, open
end

-- t = the list to highlight (coming back from it), nil = "Spawn vehicle" if there are any, otherwise the shop
local function open_planes(i, t)
	if not t then t = if #planes_in(i, "mine") > 0 then "mine" elseif deals_in_boats(i) then "boat" else "plane" end
	local lists = if deals_in_boats(i) then BOAT_LISTS else PLANE_LISTS
	local rows, highlight = {}, 1
	for k, list in ipairs(lists) do
		rows[k] = list.name
		if list.type == t then highlight = k end
	end
	table.insert(rows, "Back")
	plane_menu(i, rows, highlight, {}, function(row)
		if lists[row] then plane_next("plane_list", i, lists[row].type) end
	end)
end

-- p = the aircraft to highlight (coming back from its "No"), nil = the first row
local function open_plane_list(i, t, p)
	local all, open = planes_in(i, t)
	local pages = math.max(1, math.ceil(#all / PLANES_PER_PAGE))
	local pg = math.clamp(plane_page[t] or 1, 1, pages) -- a list gets shorter with every purchase
	plane_page[t] = pg
	local rows, at, turn, highlight = {}, {}, {}, 1
	if open == 0 then table.insert(rows, { text = if t == "mine" then "You don't own any yet" else "You own them all", enabled = false }) end
	for n = (pg - 1) * PLANES_PER_PAGE + 1, math.min(#all, pg * PLANES_PER_PAGE) do
		local q = all[n]
		if t == "mine" then
			local _, fit = Planes.spot_for(q, houses[i])
			table.insert(rows, if fit == "yes" then "Bring out " .. q.name
				else { text = q.name .. (if fit == "no" then " - needs a bigger spot" elseif fit == "short" then " - runway too short" elseif fit == "type" then " - helicopters only here" elseif fit == "unset" then " - no spot here yet" else " - still measuring"), enabled = false })
		elseif Planes.for_sale(q) then table.insert(rows, "Buy " .. q.name .. " - " .. money(Planes.price(q)))
		else table.insert(rows, { text = q.name .. " - needs a bigger spot", enabled = false }) end
		at[#rows] = q
		if q == p then highlight = #rows end
	end
	if pg > 1 then table.insert(rows, "Previous page") turn[#rows] = -1 end
	if pg < pages then table.insert(rows, "Next page") turn[#rows] = 1 end
	table.insert(rows, "Back")
	plane_menu(i, rows, highlight, at, function(row)
		local q = at[row]
		if turn[row] then
			plane_page[t] = pg + turn[row]
			plane_next("plane_list", i, t)
		elseif not q then plane_next("planes", i, t)
		else
			plane_log(i, "picked " .. q.name)
			if t == "mine" then pending.bring_plane = { i = i, p = q }
			elseif Planes.for_sale(q) then plane_next("plane", i, t, q) end
		end
	end, function() plane_next("planes", i, t) end)
end

-- "No" is highlighted; only picking "Yes" queues the payment (done on the tick)
local function confirm_plane(i, t, p)
	local function back() plane_next("plane_list", i, t, p) end
	plane_menu(i, { "No", "Yes, buy " .. p.name .. " for " .. money(Planes.price(p)) }, 1, { p, p }, function(row)
		if row == 2 then pending.buy_plane = { i = i, p = p } else back() end
	end, back)
end

local function use(ped)
	if not near or tp then return end
	local h = houses[near.i]
	if not h then return end
	if in_vehicle(ped) and not near.car then return say(h.name, "Get out of the vehicle first.") end
	if near.at == "inside" then inside_of = nil return start_teleport(h.door) end
	if near.at == "bed" then pending.sleep = true return end
	if near.at == "planes" then plane_page = {} return open_planes(near.i) end
	if near.at == "sit" then
		-- sofa: ask the game for the nearest sit scenario at the spot (does this sofa have one?)
		local okb, errb = pcall(vise.native.call, "TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", ped, h.sit.x, h.sit.y, h.sit.z, 3.0, 600000, false, false, false, false)
		note("estates sit: WARP scenario call ok=" .. tostring(okb) .. " " .. tostring(errb))
		return
	end
	if near.at == "seat" then
		local sp = near.s
		local oks, errs = pcall(vise.native.call, "TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", ped, sp.x, sp.y, sp.z, 3.0, 600000, false, false, false, false)
		note("estates seat: WARP scenario call ok=" .. tostring(oks) .. " " .. tostring(errs))
		return
	end
	if near.at == "sit3" then
		local ok3, err3 = pcall(vise.native.call, "TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", ped, h.sit3.x, h.sit3.y, h.sit3.z, 3.0, 600000, false, false, false, false)
		note("estates sit3: WARP scenario call ok=" .. tostring(ok3) .. " " .. tostring(err3))
		return
	end
	if near.at == "sit2" then
		local ok2, err2 = pcall(vise.native.call, "TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", ped, h.sit2.x, h.sit2.y, h.sit2.z, 3.0, 600000, false, false, false, false)
		note("estates sit2: WARP scenario call ok=" .. tostring(ok2) .. " " .. tostring(err2))
		return
	end
	if near.at == "tub" then
		-- hot tub: ask the game for the scenario right at the tub (small radius so the lounger above is not picked)
		local okt, errt = pcall(vise.native.call, "TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD_WARP", "h,v3,f32,i32,b,b,b,b->", ped, h.tub.x, h.tub.y, h.tub.z, 1.2, 600000, false, false, false, false)
		note("estates tub: WARP scenario call ok=" .. tostring(okt) .. " " .. tostring(errt))
		return
	end
	if near.at == "shower" then
		-- shower: washes the character and gives a Focus boost (same boost as the fridge)
		pcall(vise.native.call, "PED::CLEAR_PED_BLOOD_DAMAGE", "h->", ped)
		pcall(vise.native.call, "PED::CLEAR_PED_WETNESS", "h->", ped)
		pcall(vise.native.call, "PED::CLEAR_PED_ENV_DIRT", "h->", ped)
		local okb, rb = pcall(vise.native.call, BOOST_NATIVE.focus, "h,b,b->", ped, true, true)
		if okb then boosts.focus = BOOST_SECONDS end
		note("estates shower: washed, focus boost ok=" .. tostring(okb) .. " r=" .. tostring(rb))
		say("Shower", "Clean. Focus boosted.")
		return
	end
	if near.at == "fridge" then
		-- the game's own fridge list
		-- GameUI.menu (like the buy menu): the pick comes back through on_select, eaten on the next tick
		local rows = {}
		for k, f in ipairs(FOODS) do rows[k] = f.icon .. " " .. f.name end
		local idx = near.i
		local okm, shown, why = pcall(GameUI.menu, rows, { highlight = 1, on_select = function(r, label) pending.eat = { i = idx, row = r, label = label } end })
		note("estates fridge: menu ok=" .. tostring(okm) .. " shown=" .. tostring(shown) .. " " .. tostring(why))
		return
	end
	if not h.owned then
		if locked(h) then return say(h.name, "Locked until later chapters (" .. money(h.price) .. "). Turn off the chapter lock in the menu when you get there.") end
		confirm_door(near.i)
		return
	end
	if h.walkin then return say(h.name, "It's yours: walk in through the front door.") end
	local room = room_of(h)
	if not room then return say(h.name, "Entering this one is not built yet.") end
	inside_of = near.i
	h.seen_room = nil
	start_teleport(room)
end

-- what a home really has, from its built spots (shown in the buy prompt)
local function features(h)
	local f = {}
	if h.bed then table.insert(f, "Bed") end
	if h.fridge then table.insert(f, "Kitchen") end
	if h.shower then table.insert(f, "Shower") end
	if h.sit or h.sit2 or h.sit3 or h.seats then table.insert(f, "Seating") end
	if #f == 0 then return "" end
	return " (" .. table.concat(f, ", ") .. ")"
end

local function prompt_text(h, at, sp)
	if at == "inside" then return "Leave " .. h.name end
	if at == "bed" then return "Sleep" end
	if at == "planes" then return if h.boat_spot then "Boats" else "Planes" end
	if at == "fridge" then return (sp and sp.label) or "Grab a snack" end
	if at == "shower" then return h.shower_label or "Take a shower" end
	if at == "sit" then return h.sit_label or "Sit" end
	if at == "tub" then return "Get in the tub" end
	if at == "sit2" then return "Sit" end
	if at == "sit3" then return "Sunbathe" end
	if at == "seat" then return (sp and sp.label) or "Sit" end
	if h.owned and h.walkin then return h.name .. " - yours" end
	if h.owned then return "Enter " .. h.name end
	if locked(h) then return h.name .. " - locked (" .. money(h.price) .. ")" end
	return "Buy " .. h.name .. " for " .. money(h.price) .. features(h)
end

-- airport entries (H29): the plane menu within 25 m of one, on foot or as the driver of a vehicle that is (almost) standing still
local POINT_RADIUS, SLOW = 25, 5 -- m, m/s
local function driven_by(ped) -- the vehicle you sit in at the wheel, or nil
	if not in_vehicle(ped) then return nil end
	local ok, veh = pcall(vise.native.call, "PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
	if not (ok and vise.native.handle_valid(veh)) then return nil end
	local okd, driver = pcall(vise.native.call, "VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", veh, -1)
	return if okd and driver == ped then veh else nil
end
local function driving_slowly(ped)
	local veh = driven_by(ped)
	if not veh then return false end
	local oks, speed = pcall(vise.native.call, "ENTITY::GET_ENTITY_SPEED", "h->f32", veh)
	return oks and type(speed) == "number" and speed < SLOW
end
-- the closest entry of an owned airport within 60 m, and how far it is
local function entry_near(p)
	local best, bd = nil, 60
	for _, h in ipairs(houses) do
		for _, s in ipairs(if h.owned and h.plane_points then h.plane_points else {}) do
			local d = math.sqrt((p.x - s.x) ^ 2 + (p.y - s.y) ^ 2)
			if d < bd then best, bd = s, d end
		end
	end
	return best, bd
end
-- The entries have tyre spikes: the tyres of the vehicle you drive there can't burst. veh = nil or another vehicle: the last one is
-- normal again. A vehicle whose tyres could not burst before is left alone.
local safe = nil -- { veh, ours }
local function safe_tyres(veh)
	if safe and safe.veh == veh then return end
	if safe then
		local old = safe
		safe = nil
		if old.ours and vise.native.handle_valid(old.veh) then
			local okx, there = pcall(vise.native.call, "ENTITY::DOES_ENTITY_EXIST", "h->b", old.veh)
			if okx and there == true then
				local ok = pcall(vise.native.call, "VEHICLE::SET_VEHICLE_TYRES_CAN_BURST", "h,b->", old.veh, true)
				note("estates tyres: normal again ok=" .. tostring(ok))
			end
		end
	end
	if not veh then return end
	local okb, can = pcall(vise.native.call, "VEHICLE::GET_VEHICLE_TYRES_CAN_BURST", "h->b", veh)
	if not okb then okb, can = pcall(vise.native.call, "0x04A118052839F2CC", "h->b", veh) end
	if okb and can == false then
		safe = { veh = veh, ours = false }
		note("estates tyres: this vehicle's tyres can't burst anyway")
		return
	end
	local ok = pcall(vise.native.call, "VEHICLE::SET_VEHICLE_TYRES_CAN_BURST", "h,b->", veh, false)
	safe = { veh = veh, ours = ok }
	note("estates tyres: safe at the airport entry ok=" .. tostring(ok) .. " could burst before=" .. (if okb then tostring(can) else "?"))
end
local function at_plane_point(ped, p, car)
	for i, h in ipairs(houses) do
		if h.owned and h.plane_points then
			for n, s in ipairs(h.plane_points) do
				if (p.x - s.x) ^ 2 + (p.y - s.y) ^ 2 < POINT_RADIUS * POINT_RADIUS and (not car or driving_slowly(ped)) then
					return { i = i, at = "planes", n = n, car = car or nil }
				end
			end
		end
	end
	return nil
end

local function update_prompt()
	local key = ""
	if near then local hh = houses[near.i]; key = near.i .. near.at .. tostring(hh.owned) .. hh.price .. hh.name .. tostring(chapter_lock) .. tostring(near.n) .. tostring(near.car) end
	if key == prompt_key then return end
	prompt_key = key
	if prompt then pcall(function() prompt:remove() end) prompt = nil end
	if not near then return end
	local h = houses[near.i]
	local text = prompt_text(h, near.at, near.s)
	local ok, p
	-- in a vehicle the game's prompt button is the exit button: a hint and PAGE UP instead
	if near.car then return pcall(GameUI.hint, text, "Press PAGE UP", 8) end
	if near.n or (h.walkin and near.at == "door") then
		local ped = me()
		ok, p = pcall(GameUI.prompt_on, ped, text, nil, function() pending.use = true end)
	else
		local spot = if near.at == "inside" then (room_of(h)) elseif near.at == "bed" then (near.s or h.bed) elseif near.at == "fridge" then (near.s or h.fridge) elseif near.at == "shower" then h.shower elseif near.at == "sit" then h.sit elseif near.at == "tub" then h.tub elseif near.at == "sit2" then h.sit2 elseif near.at == "sit3" then h.sit3 elseif near.at == "seat" then near.s elseif near.at == "planes" then h.area else h.door
		ok, p = pcall(GameUI.prompt_at, spot.x, spot.y, spot.z, text, function()
			pending.use = true
		end)
	end
	if ok and p then
		prompt = p
	else
		say(h.name, text .. " - press PAGE UP")
	end
end

-- menu ------------------------------------------------------------------------------------------------------------------

local bridge = MenuBridge.new()
local page = bridge:add_menu("estates", "Estates", "Buy houses at their front door and walk in.")

local function sel_label()
	local h = houses[sel]
	if not h then return "Selected: none" end
	local state = if h.owned then "yours" elseif not available(h) then "coming later" elseif locked(h) then "locked" else "for sale"
	local tag = if h.region then (h.region .. " " .. h.tier .. ": ") else ""
	return string.format("%s%s - %s - %s", tag, h.name, money(h.price), state)
end

local function refresh_labels()
	page:set_label("sel", sel_label())
end

page:add_action("info", "Wallet: ... | Bank: ...", "Your money right now.", function() end)
page:add_action("prev", "< Previous house", nil, function()
	if #houses > 0 then sel = if sel <= 1 then #houses else sel - 1 end
	refresh_labels()
end)
page:add_action("next", "Next house >", nil, function()
	if #houses > 0 then sel = if sel >= #houses then 1 else sel + 1 end
	refresh_labels()
end)
page:add_action("sel", sel_label(), "The house the buttons below change.", function() end)
page:add_toggle("lock", "Chapter lock: max $100k", "On: houses over $100k stay locked. Turn off after chapter 3.", chapter_lock, function(on)
	chapter_lock = on
	vise.storage.set("chapter_lock", on)
	blips_dirty = true
	refresh_labels()
end)
page:add_toggle("markers", "Houses for sale on the map", nil, sale_markers, function(on)
	sale_markers = on
	vise.storage.set("sale_markers", on)
	blips_dirty = true
end)

bridge:sync(true)

-- phone app: regions > houses > buy / waypoint ------------------------------------------------------------------------
local REGIONS = { "Vice City", "Vice Beach", "Keys", "Gellhorn", "North" }
local phone_id = nil
local phone_view = nil -- what the tick should open next: { kind = "start" | "regions" | "region" | "house", ... }

local region_page = 1
local PAGE_SIZE = 8

-- the app's two branches: places with one of these icons, all others by region. PADS stands in for a region name in the list views.
local PADS = "Hangars and pads"
local DOCKS = "Docks"
local ICON_LIST = { hangar = PADS, helipad = PADS, dock = DOCKS }
local function is_branch(region) return region == PADS or region == DOCKS end
local function in_list(h, region)
	if ICON_LIST[h.icon] then return region == ICON_LIST[h.icon] end
	return h.region == region
end
-- the houses indices of one list; the pads in catalogue order
local function places_in(region)
	local all, order = {}, {}
	for i, h in ipairs(houses) do
		if in_list(h, region) then table.insert(all, i) end
	end
	if is_branch(region) then
		for k, c in ipairs(CATALOG) do order[c.id] = k end
		table.sort(all, function(a, b)
			local ka, kb = order[houses[a].id] or math.huge, order[houses[b].id] or math.huge
			if ka == kb then return a < b end
			return ka < kb
		end)
	end
	return all
end

-- at = what was chosen last (coming back): the row to highlight
local function open_start(at)
	GameUI.menu({ "Houses", PADS, DOCKS, "Close" }, { highlight = if at == PADS then 2 elseif at == DOCKS then 3 else 1, on_select = function(row)
		if row == 1 then phone_view = { kind = "regions" }
		elseif row == 2 or row == 3 then region_page = 1; phone_view = { kind = "region", region = if row == 2 then PADS else DOCKS } end
	end })
end

local function open_regions(at)
	local rows, highlight = {}, 1
	for _, r in ipairs(REGIONS) do
		if #places_in(r) > 0 then table.insert(rows, r) end
		if r == at then highlight = math.max(1, #rows) end
	end
	local shown = table.clone(rows)
	table.insert(rows, "Back")
	GameUI.menu(rows, { highlight = highlight, on_select = function(i)
		if shown[i] then region_page = 1; phone_view = { kind = "region", region = shown[i] }
		else phone_view = { kind = "start" } end
	end, on_cancel = function() phone_view = { kind = "start" } end })
end

local function open_region(region, at)
	local all = places_in(region)
	local back = { kind = if is_branch(region) then "start" else "regions", at = region }
	local pages = math.max(1, math.ceil(#all / PAGE_SIZE))
	if region_page > pages then region_page = pages end
	if region_page < 1 then region_page = 1 end
	local list, rows, actions, highlight = {}, {}, {}, 1
	for n = (region_page - 1) * PAGE_SIZE + 1, math.min(#all, region_page * PAGE_SIZE) do
		local i = all[n]
		local h = houses[i]
		local state = if h.owned then "yours" elseif not available(h) then "coming later" elseif locked(h) then "locked" else money(h.price)
		table.insert(rows, h.name .. " - " .. state)
		table.insert(actions, { "house", i })
		if i == at then highlight = #rows end
	end
	if region_page > 1 then
		table.insert(rows, "Previous page")
		table.insert(actions, { "prev" })
	end
	if region_page < pages then
		table.insert(rows, "Next page (" .. region_page .. "/" .. pages .. ")")
		table.insert(actions, { "next" })
	end
	table.insert(rows, "Back")
	table.insert(actions, { "back" })
	local ok, err = GameUI.menu(rows, { highlight = highlight, on_select = function(i)
		local a = actions[i]
		if a == nil or a[1] == "back" then phone_view = back
		elseif a[1] == "house" then phone_view = { kind = "house", i = a[2], region = region }
		elseif a[1] == "next" then region_page += 1; phone_view = { kind = "region", region = region }
		elseif a[1] == "prev" then region_page -= 1; phone_view = { kind = "region", region = region } end
	end, on_cancel = function() phone_view = back end })
	if not ok then vise.log("estates phone: region menu failed: " .. tostring(err)) end
end

local function open_confirm(i, region)
	local h = houses[i]
	if not h then return end
	GameUI.menu({ "No", "Yes, buy " .. h.name .. " for " .. money(h.price) }, { highlight = 1, on_select = function(row)
		if row == 2 then pending.phone_buy = i else phone_view = { kind = "house", i = i, region = region } end
	end, on_cancel = function() phone_view = { kind = "house", i = i, region = region } end })
end

local function open_house(i, region)
	local h = houses[i]
	if not h then return end
	local can_buy = not h.owned and available(h) and not locked(h)
	local buy = if h.owned then "Owned" elseif not available(h) then "Not available yet" elseif locked(h) then ("Locked until later chapters (" .. money(h.price) .. ")") else ("Buy for " .. money(h.price))
	GameUI.menu({
		{ text = buy, enabled = can_buy },
		"Set waypoint",
		"Back",
	}, { on_select = function(row)
		if row == 1 and can_buy then phone_view = { kind = "confirm", i = i, region = region }
		elseif row == 2 then pending.waypoint = i
		elseif row == 3 then phone_view = { kind = "region", region = region, at = i } end
	end, on_cancel = function() phone_view = { kind = "region", region = region, at = i } end })
end

-- the tick --------------------------------------------------------------------------------------------------------------

local sync_acc = 0

-- H21: are you on the property of an owned home with calm = true?
local function on_calm_property(ped)
	local p = nil
	for _, h in ipairs(houses) do
		if h.calm == true and h.owned then
			p = p or here(ped)
			if p and in_property(h.area, h.calm_zone or h.zone, p.x, p.y) then return true end
		end
	end
	return false
end

vise.on_tick(function(dt)
	dt = if dt > 0 and dt < 0.5 then dt else 1 / 60
	clock += dt
	bridge:poll()
	sync_acc += dt
	if bridge:is_dirty() and sync_acc >= 0.25 then
		sync_acc = 0
		bridge:sync(false)
	end
	pcall(GameUI.update)
	if not vise.native.available() then return end

	local ped = me()
	local okh, calm_home = pcall(on_calm_property, ped)
	Calm.tick(dt, ped, okh and calm_home, in_mission or mission_broken == true or in_cutscene)
	if not ped then return end

	if tp then
		teleport_step(ped, dt)
		return
	end

	if blips_dirty then refresh_blips() end
	blip_probe(ped)

	-- missions: no prompts, buying or sleeping while one runs
	mission_at -= dt
	if mission_at <= 0 or pending.use or pending.phone_buy or pending.sleep or pending.buy_plane or pending.bring_plane or vise.input.just_pressed(USE_KEY) then
		mission_at = 0.5
		local ok, v = pcall(vise.native.call, "VISE::_IS_MISSION_ACTIVE", "->b")
		if not ok and mission_broken ~= true then
			mission_broken = true
			vise.log("estates: mission check failed: " .. tostring(v))
		end
		local now = ok and v == true
		if now ~= in_mission then
			in_mission = now
			check_at = 0
			note("estates: mission active = " .. tostring(now))
		end
	end
	if in_mission and (pending.use or pending.phone_buy or pending.sleep or pending.plane_view or pending.buy_plane or pending.bring_plane) then
		pending.use, pending.phone_buy, pending.sleep = nil, nil, nil
		pending.plane_view, pending.buy_plane, pending.bring_plane = nil, nil, nil
		say("Estates", "Not during a mission.")
	end

	-- garage: the car you park at an owned home is kept there (one per home)
	if not in_mission then
		local gp = here(ped)
		if gp and GARAGE_ON then pcall(Garage.tick, dt, ped, gp, houses) end
	end

	-- a plane on its way to a plane spot
	pcall(Planes.marker, dt, ped, icon_styles.hangar, icon_styles.dock)
	if in_mission then
		if phone_view and string.find(phone_view.kind, "^plane") then phone_view = nil end
		local name, kind = Planes.drop("mission started")
		if name then say(Planes.title(kind), "Your " .. name .. " was called off for the mission.") end
		pcall(Planes.measure, dt, nil, houses)
	else
		local pp = here(ped)
		if pp then
			local ok, e = pcall(Planes.tick, dt, ped, pp, say)
			if not ok then
				vise.log("estates planes: tick failed: " .. tostring(e))
				pcall(Planes.drop, "error")
			end
			pcall(runway_visit, dt, ped, pp)
			pcall(Planes.no_generators, dt, pp, houses)
		end
		pcall(Planes.measure, dt, pp, houses)
	end

	-- the picture of the aircraft whose row is highlighted (ListMenu is the module GameUI.menu itself uses: require keeps one per script)
	if plane_rows and not menu_open() then plane_rows = nil end
	pcall(Planes.picture, dt, if plane_rows and not in_mission and not in_cutscene then plane_rows[ListMenu.highlighted()] else nil, money)

	-- and any other locked door within a few metres while you are at a home you own
	local p_now = here(ped)
	local entry, car = nil, nil -- the airport entry you are at, and the vehicle you drive there (H29)
	if p_now and not in_mission then
		local away = nil
		entry, away = entry_near(p_now)
		if entry then car = driven_by(ped) end
		if entry and not car and away > 40 then entry = nil end
	end
	pcall(Doors.gate, dt, entry, p_now)
	pcall(safe_tyres, car)
	if not in_mission then
		local p = p_now
		if p then
			local at_home = false
			for _, hh in ipairs(houses) do
				if hh.owned and hh.area and not hh.hands_off then
					local dx, dy = p.x - hh.area.x, p.y - hh.area.y
					if dx * dx + dy * dy < 45 * 45 then at_home = true break end
				end
			end
			if at_home or entry then Doors.tick(dt, p) end
		end
	end

	-- your own doors: unlocked while you are near a home you own (checked every 3 s).
	-- Mask 0x200001 clears both lock bits.
	doors_at -= dt
	if doors_at <= 0 then
		doors_at = 3
		local p = here(ped)
		if p and not in_mission then
			for _, hh in ipairs(houses) do
				if hh.owned and hh.doors and hh.area then
					local dx, dy = p.x - hh.area.x, p.y - hh.area.y
					if dx * dx + dy * dy < 80 * 80 then
						for _, id in ipairs(hh.doors) do
							local ok, e = pcall(vise.native.call, DOOR_FLAGS, "u64,b,i32,i32,i32->", id, true, 0x200001, 0, 0)
							if not doors_logged[id] then
								doors_logged[id] = true
								note("estates door: unlock " .. id .. " ok=" .. tostring(ok) .. " " .. tostring(e))
							end
						end
					end
				end
			end
		end
	end
	if phone_id == nil then
		local ok, id = pcall(GameUI.phone.app, { id = "estates", label = "Estates", icon_path = ICON, on_open = function()
			phone_view = { kind = "start" }
		end })
		phone_id = if ok and id then id else false
		note("estates phone app: " .. tostring(ok and id))
	end
	if phone_view and phone_view.wait == nil then
		phone_view.wait = if phone_view.kind == "start" or phone_view.kind == "regions" then 0.6 else 1.5
		if phone_view.kind == "start" and not vise.storage.get("phone_tip_seen") then
			vise.storage.set("phone_tip_seen", true)
			say("Estates", "Close the phone: the list opens on screen.")
		end
	end
	if phone_view then
		-- the list menu draws behind the phone, so wait until the phone is put away
		local okp, open = pcall(vise.gameui.phone.is_open)
		if okp and open == true then phone_view.wait = 0.6 else phone_view.wait -= dt end
	end
	if phone_view and phone_view.wait <= 0 then
		local v = phone_view
		phone_view = nil
		note("estates phone: open " .. tostring(v.kind))
		if v.kind == "start" then open_start(v.at)
		elseif v.kind == "regions" then open_regions(v.at)
		elseif v.kind == "region" then open_region(v.region, v.at)
		elseif v.kind == "house" then open_house(v.i, v.region)
		elseif v.kind == "confirm" then open_confirm(v.i, v.region)
		elseif v.kind == "planes" then open_planes(v.i, v.t)
		elseif v.kind == "plane_list" then open_plane_list(v.i, v.t, v.p)
		elseif v.kind == "plane" then confirm_plane(v.i, v.t, v.p) end
	end
	if pending.phone_buy then
		local hb = houses[pending.phone_buy]
		pending.phone_buy = nil
		if hb and not hb.owned and available(hb) and not locked(hb) then
			local paid, wallet, bank = pay(hb.price)
			if paid then
				hb.owned = true
				if save() then
					say("Bought " .. hb.name, "Paid " .. money(hb.price) .. ".")
				else
					hb.owned = false
					local back = refund(wallet, bank)
					vise.log("estates: " .. hb.name .. " not bought, refund ok=" .. tostring(back))
					say("Estates", "Saving failed. " .. hb.name .. " was not bought" .. (if back then ", you got your money back." else "."))
				end
				blips_dirty = true
				prompt_key = "x" -- forces the old prompt off
			end
		end
	end
	if pending.plane_view then
		phone_view, pending.plane_view = pending.plane_view, nil
	end
	if pending.buy_plane then
		local b = pending.buy_plane
		pending.buy_plane = nil
		if houses[b.i].owned then Planes.buy(b.p, pay, refund, say, money) end
	end
	if pending.bring_plane then
		local b = pending.bring_plane
		pending.bring_plane = nil
		if houses[b.i].owned then Planes.bring(b.p, houses[b.i], ped, say) end
	end
	if pending.shower then
		pending.shower = nil
		local p0 = here(ped)
		local home = false
		if p0 then
			for _, hh in ipairs(houses) do
				if hh.owned and hh.area and dist(p0, hh.area) < 45 then home = true break end
			end
		end
		if not home then say("Home", "You can only shower at a home you own.")
		elseif not in_mission and not showering then showering = { t = 0, step = 0 } end
	end
	if showering then
		showering.t += dt
		local t = showering.t
		if showering.step == 0 then
			showering.step = 1
			pcall(vise.native.call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, true)
			pcall(vise.native.call, "CAMERA::_INITIATE_SCREEN_FADE_OUT", "u32,i32,i32,i32,i32,b,i32,i32->", FADE_ID, 800, 0, 0, 0, false, 0, 0)
		elseif showering.step == 1 and t > 1.2 then
			showering.step = 2
			pcall(vise.native.call, "PED::CLEAR_PED_BLOOD_DAMAGE", "h->", ped)
			pcall(vise.native.call, "PED::CLEAR_PED_ENV_DIRT", "h->", ped)
			pcall(vise.native.call, "PED::CLEAR_PED_WETNESS", "h->", ped)
		elseif showering.step == 2 and t > 3.0 then
			showering.step = 3
			pcall(vise.native.call, "CAMERA::_REVOKE_SCREEN_FADE_OUT", "u32,i32,i32->", FADE_ID, 800, 0)
			pcall(vise.native.call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, false)
			say("Home", "Fresh and clean.")
		elseif showering.step == 3 and t > 4.5 then
			local okf, black = pcall(vise.native.call, "CAMERA::IS_SCREEN_FADED_OUT", "->b")
			if okf and black == true then pcall(vise.native.call, "CAMERA::_REVOKE_SCREEN_FADE_OUT", "u32,i32,i32->", FADE_ID, 0, 0) end
			showering = nil
		end
	end
	if pending.waypoint then
		local hw = houses[pending.waypoint]
		pending.waypoint = nil
		local spot = if hw then (if hw.walkin then hw.area else (hw.door or hw.area)) else nil
		if spot then
			pcall(GameUI.map.destination.set_coords, { x = spot.x, y = spot.y, z = spot.z or 10.0 })
			say(hw.name, "Waypoint set.")
		end
	end

	-- at home: inside an owned walk-in house's interior. Clear strangers once per visit.
	home_at = (home_at or 0) - dt
	if home_at <= 0 then
		home_at = 1
		local p = here(ped)
		local at_home = nil
		local at_room = nil
		if p then
			for i, hh in ipairs(houses) do
				if hh.walkin and hh.owned and hh.area then
					local dx, dy = p.x - hh.area.x, p.y - hh.area.y
					if dx * dx + dy * dy < WALKIN_RADIUS * WALKIN_RADIUS then
						local ok, room = pcall(vise.native.call, "INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", p.x, p.y, p.z)
						if ok and room and room ~= 0 then at_home = i at_room = room
						elseif hh.room_zone and in_property(nil, hh.room_zone, p.x, p.y) then at_home = i at_room = nil end
					end
				end
			end
		end
		if at_home and at_home ~= home_now and houses[at_home].keep_npcs then
			note("estates: home " .. houses[at_home].name .. ", crowd kept")
		elseif at_home and at_home ~= home_now then
			pcall(vise.native.call, "MISC::CLEAR_AREA_OF_PEDS", "v3,f32,b,b,i32->", p.x, p.y, p.z, 15.0, true, true, 0)
			note("estates: home " .. houses[at_home].name .. ", cleared strangers")
			if not houses[at_home].no_sweep then pcall(sweep_peds, ped, p, at_room, houses[at_home].area, houses[at_home].zone) end
		end
		-- keep strangers out while you stay: clear again every 3 s (not at homes with keep_npcs)
		clear_n = (clear_n or 0) + 1
		if at_home and at_home == home_now and not houses[at_home].keep_npcs and clear_n % 3 == 0 then
			pcall(vise.native.call, "MISC::CLEAR_AREA_OF_PEDS", "v3,f32,b,b,i32->", p.x, p.y, p.z, 15.0, true, true, 0)
			if not houses[at_home].no_sweep then pcall(sweep_peds, ped, p, at_room, houses[at_home].area, houses[at_home].zone) end
		end
		-- 0.13.73: outside, on the property (driveway, yard): clear and sweep around you too, every 3 s
		if not at_home and p then
			for i, hh in ipairs(houses) do
				if hh.walkin and hh.owned and hh.area and not hh.keep_npcs and not hh.no_sweep then
					if in_property(hh.area, hh.zone, p.x, p.y) and clear_n % 3 == 0 then
						pcall(vise.native.call, "MISC::CLEAR_AREA_OF_PEDS", "v3,f32,b,b,i32->", p.x, p.y, p.z, 25.0, true, true, 0)
						pcall(sweep_peds, ped, p, nil, hh.area, hh.zone)
						break
					end
				end
			end
		end
		home_now = at_home
	end
	if pending.eat then
		local pe = pending.eat
		pending.eat = nil
		local hh = houses[pe.i]
		local f = FOODS[pe.row]
		-- the label is the truth: match the pick by its text
		for _, ff in ipairs(FOODS) do if (ff.icon .. " " .. ff.name) == pe.label then f = ff end end
		note("estates fridge: picked row " .. tostring(pe.row) .. " label " .. tostring(pe.label) .. " -> " .. tostring(f and f.name))
		if hh and f and hh.fridge then eat(ped, f, hh.fridge) end
	end
	if pending.sleep then
		pending.sleep = nil
		if not home_now then
			say("Home", "Only inside a home you own.")
		elseif not sleeping then
			-- ask when to wake up (W/S, F), then sleep until then
			local rows = { "Wake at 06:00", "Wake at 07:00", "Wake at 08:00", "Wake at 09:00", "Wake at 10:00", "Wake at 12:00", "Wake at 16:00", "Wake at 20:00" }
			local hours = { 6, 7, 8, 9, 10, 12, 16, 20 }
			local okm, shown, why = pcall(GameUI.menu, rows, { highlight = 3, on_select = function(r) pending.sleep_at = hours[r] end })
			note("estates sleep: wake menu ok=" .. tostring(okm) .. " shown=" .. tostring(shown) .. " " .. tostring(why))
		end
	end
	if pending.sleep_at then
		local wake = pending.sleep_at
		pending.sleep_at = nil
		if home_now and not sleeping then
			sleeping = { t = 0, step = 0, wake = wake }
			note("estates sleep: wake at " .. tostring(wake))
		end
	end
	if sleeping then
		sleeping.t += dt
		local t = sleeping.t
		if sleeping.step == 0 then
			sleeping.step = 1
			pcall(vise.native.call, "CAMERA::_INITIATE_SCREEN_FADE_OUT", "u32,i32,i32,i32,i32,b,i32,i32->", FADE_ID, 1000, 0, 0, 0, false, 0, 0)
		elseif sleeping.step == 1 and t > 1.5 then
			sleeping.step = 2
			-- sleep until the chosen hour (the date rolls over like normal time)
			local addh, addm = 8, 0
			local okh, ch = pcall(vise.native.call, "CLOCK::GET_CLOCK_HOURS", "->i32")
			local okn, cm = pcall(vise.native.call, "CLOCK::GET_CLOCK_MINUTES", "->i32")
			if sleeping.wake and okh and okn and type(ch) == "number" and type(cm) == "number" then
				local delta = (sleeping.wake * 60 - (ch * 60 + cm)) % 1440
				if delta == 0 then delta = 1440 end
				addh, addm = delta // 60, delta % 60
				note(string.format("estates sleep: now %02d:%02d, wake %02d:00, adding %dh %dm", ch, cm, sleeping.wake, addh, addm))
			else
				note("estates sleep: clock unreadable, adding 8h")
			end
			pcall(vise.native.call, "CLOCK::ADD_TO_CLOCK_TIME", "i32,i32,i32->", addh, addm, 0)
			local ok, err = pcall(vise.native.call, "MISC::_REQUEST_AUTO_SAVE", "->")
			note("estates: slept, save requested ok=" .. tostring(ok) .. " " .. tostring(err))
		elseif sleeping.step == 2 and t > 3.0 then
			sleeping.step = 3
			pcall(vise.native.call, "CAMERA::_REVOKE_SCREEN_FADE_OUT", "u32,i32,i32->", FADE_ID, 1000, 0)
			pcall(vise.native.call, "ENTITY::FREEZE_ENTITY_POSITION", "h,b->", ped, false)
			say("Home", if sleeping and sleeping.wake then string.format("Woke up at %02d:00. Game saved.", sleeping.wake) else "Slept 8 hours. Game saved.")
		elseif sleeping.step == 3 and t > 5.0 then
			-- failsafe: never leave the screen black
			local okf, black = pcall(vise.native.call, "CAMERA::IS_SCREEN_FADED_OUT", "->b")
			if okf and black == true then
				pcall(vise.native.call, "CAMERA::_REVOKE_SCREEN_FADE_OUT", "u32,i32,i32->", FADE_ID, 0, 0)
				note("estates: fade failsafe used")
			end
			-- B1g: the screen is faded in: morning coffee in hand (proven give_item sequence), drink it with Q
			local okc, errc = pcall(function()
				give_item({ name = "morning coffee", item = 0, key = 0x17D8FF9B, hi = 0, lo = 0 })
			end)
			note("estates sleep: morning coffee given ok=" .. tostring(okc) .. (okc and "" or (" err=" .. tostring(errc))))
			say("Home", "Morning coffee: press Q to drink")
			sleeping = nil
		end
	end

	if pending.drink or pending.putaway then
		local d = pending.drink
		pending.drink, pending.putaway = nil, nil
		if held and held.f then
			clear_held_prompts()
			note("estates hand: " .. (d and "drink" or "put away"))
			if d then drink(ped, held.f) end
			held.f = nil
			held.t = 1.2
		end
	end

	if held and held.f then
		held.age = (held.age or 0) + dt
		if held.age > 0.5 and vise.input.just_pressed("R") then pending.putaway = true end
		-- 0.13.44: the game's own item start, argument layout read from the game code (zeroed struct pointer = defaults)
		if held.f and held.f.item and not held.native_tried and held.age > 1.5 then
			held.native_tried = true
			held.t = 0 -- our prop goes away (update(want=false)); it is not re-created
			pcall(clear_held_prompts)
			local okl, rl = pcall(vise.native.call, "PED::_LOAD_PED_ITEM_INTERACTION", "h,i32,u32,i32->i32", ped, 0, held.f.item, 0)
			note("estates native: LOAD_PED_ITEM_INTERACTION(ped,0,item,0) ok=" .. tostring(okl) .. " r=" .. tostring(rl))
			local zero = buffer.create(16)
			local okn, rn = pcall(vise.native.call, "TASK::START_TASK_ITEM_INTERACTION", "h,i32,buf,i32,i32,i32->", ped, held.f.item, zero, 0, 0, 0)
			note("estates native: START_TASK_ITEM_INTERACTION item=" .. string.format("%x", held.f.item) .. " ok=" .. tostring(okn) .. " r=" .. tostring(rn))
			held.native_age = 0
		end
		if held.native_age then
			held.native_age += dt
			if held.native_age > 1.0 and not held.native_read then
				held.native_read = true
				local o1, c1 = pcall(vise.native.call, "TASK::IS_PED_RUNNING_TASK_ITEM_INTERACTION", "h->b", ped)
				local o2, c2 = pcall(vise.native.call, "ENTITY::_GET_IS_CARRYING_SOMETHING", "h->b", ped)
				note("estates native: after start running=" .. tostring(c1) .. "(" .. tostring(o1) .. ") carrying=" .. tostring(c2) .. "(" .. tostring(o2) .. ")")
			end
		end
		if not held.dumped and held.age > 2.0 then
			held.dumped = true
			pcall(dump_bones, ped)
		end
	end

	if held then
		held.t -= dt
		local okh, errh = pcall(function() held.bp:update(dt, held.t > 0) end)
		if not okh then vise.log("estates hand: update failed " .. tostring(errh)) held = nil
		elseif held.t <= -1.0 then pcall(function() held.bp:remove("done") end) held = nil end
	end

	if fridge_check then
		fridge_check.t += dt
		if fridge_check.t > 1.0 then
			local nm = fridge_check.name
			fridge_check = nil
			local okp, fped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
			if okp and fped then
				local o1, c1 = pcall(vise.native.call, "TASK::IS_PED_RUNNING_TASK_ITEM_INTERACTION", "h->b", fped)
				local o2, c2 = pcall(vise.native.call, "ENTITY::_GET_IS_CARRYING_SOMETHING", "h->b", fped)
				note("estates fridge item: after " .. nm .. " running=" .. tostring(c1) .. "(" .. tostring(o1) .. ") carrying=" .. tostring(c2) .. "(" .. tostring(o2) .. ")")
			end
		end
	end
	if fridge_open then
		local ev, row = ListMenu.update()
		if ev then note("estates fridge: list event " .. tostring(ev) .. " row " .. tostring(row)) end
		if ev == "picked" then
			local hh = houses[fridge_open.i]
			if hh and hh.fridge and FOODS[row] then eat(ped, FOODS[row], hh.fridge) end
			fridge_open = nil
		elseif ev == "back" or not ListMenu.is_open() then
			fridge_open = nil
		end
	end

	-- your map waypoint in the log whenever it moves, so areas can be marked on the map (H25)
	way_at = (way_at or 0) - dt
	if DEBUG and way_at <= 0 then
		way_at = 0.5
		local okw, w = pcall(GameUI.map.destination.get)
		if okw and w and (not last_way or (w.x - last_way.x) ^ 2 + (w.y - last_way.y) ^ 2 > 25) then
			last_way = { x = w.x, y = w.y }
			note(string.format("estates waypoint %.1f %.1f", w.x, w.y))
		end
	end

	-- position in the log every 3 s (when it changed), so presets can be fixed from outside the game
	pos_at = (pos_at or 0) - dt
	if DEBUG and pos_at <= 0 then
		pos_at = 3
		local p = here(ped)
		if p and (not last_pos or dist(p, last_pos) > 1.0) then
			last_pos = p
			note(string.format("estates pos %.1f %.1f %.1f", p.x, p.y, p.z))
		end
	end

	-- the money line, every 2 s
	info_at -= dt
	if info_at <= 0 then
		info_at = 2
		local w, b = cash(WALLET), cash(BANK)
		page:set_label("info", string.format("Wallet: %s | Bank: %s", if w then money(w) else "?", if b then money(b) else "?"))
	end

	-- where the player stands, 4 times a second
	check_at -= dt
	if check_at <= 0 then
		check_at = 0.25
		near = nil
		local at = here(ped)
		local okc, cut = pcall(vise.native.call, "ANIMSCENE::_IS_CUTSCENE_PLAYING", "->b")
		if okc and cut == true then at = nil end -- no prompts during cutscenes
		in_cutscene = okc and cut == true
		local anywhere = if at and not in_mission then at else nil -- also in a vehicle
		if at and in_vehicle(ped) then at = nil end -- no prompt in a vehicle: its button is the exit button
		if in_mission then at = nil end
		if at then
			for i, house in ipairs(houses) do
				if house.walkin and house.owned and house.bed and dist(at, house.bed) < 1.5 then
					near = { i = i, at = "bed" } break
				elseif house.walkin and house.owned and house.bed2 and dist(at, house.bed2) < 1.5 then
					near = { i = i, at = "bed", s = house.bed2 } break
				elseif house.walkin and house.owned and house.bed3 and dist(at, house.bed3) < 1.5 then
					near = { i = i, at = "bed", s = house.bed3 } break
				elseif house.walkin and house.owned and house.grills and (function() for _, sp in ipairs(house.grills) do if dist(at, sp) < 1.5 then near = { i = i, at = "fridge", s = sp } return true end end return false end)() then
					break
				elseif house.walkin and house.owned and house.fridge and dist(at, house.fridge) < 1.5 then
					near = { i = i, at = "fridge" } break
				elseif house.walkin and house.owned and house.shower and dist(at, house.shower) < 1.5 then
					near = { i = i, at = "shower" } break
				elseif house.walkin and house.owned and house.sit and dist(at, house.sit) < 1.2 then
					near = { i = i, at = "sit" } break
				elseif house.walkin and house.owned and house.seats and (function() for _, sp in ipairs(house.seats) do if dist(at, sp) < 1.2 then near = { i = i, at = "seat", s = sp } return true end end return false end)() then
					break
				elseif house.walkin and house.owned and house.sit3 and dist(at, house.sit3) < 1.2 then
					near = { i = i, at = "sit3" } break
				elseif house.walkin and house.owned and house.sit2 and dist(at, house.sit2) < 1.2 then
					near = { i = i, at = "sit2" } break
				elseif house.walkin and house.owned and house.tub and dist(at, house.tub) < 1.5 then
					near = { i = i, at = "tub" } break
				elseif house.walkin and house.owned and (house.icon == "hangar" or house.icon == "helipad" or house.boat_spot) and house.area and dist(at, house.area) < 1.5 then
					near = { i = i, at = "planes" } break
				elseif house.walkin and house.owned then
					-- yours: nothing to press, so no prompt
				elseif house.walkin and house.area and available(house) then
					local dx, dy = at.x - house.area.x, at.y - house.area.y
					if dx * dx + dy * dy < WALKIN_RADIUS * WALKIN_RADIUS then near = { i = i, at = "door" } break end
				elseif house.door and available(house) and dist(at, house.door) < NEAR then near = { i = i, at = "door" } break end
				local rin = if inside_of == i then (room_of(house)) else nil
				if rin and dist(at, rin) < NEAR then near = { i = i, at = "inside" } break end
			end
		end
		if anywhere and not near then near = at_plane_point(ped, anywhere, at == nil) end
		update_prompt()
		-- left the inside by walking out (another door, the street): back to your own front door
		local home = if inside_of then houses[inside_of] else nil
		local outside = false
		local h_in, h_exit = nil, nil
		if home then h_in, h_exit = room_of(home) end
		if home and h_in and at then
			local ok, room = pcall(vise.native.call, "INTERIOR::GET_INTERIOR_AT_COORDS", "v3->i32", at.x, at.y, at.z)
			local in_room = ok and room ~= nil and room ~= 0
			if in_room then home.seen_room = true end
			-- a real interior: leaving it counts; no interior there: walking LEAVE_RADIUS away counts
			local at_exit = h_exit ~= nil and dist(at, h_exit) < 0.7
			if h_exit ~= nil then
				outside = at_exit or dist(at, h_in) > LEAVE_RADIUS -- a marked exit: only that door (or walking far) counts
			else
				outside = (home.seen_room and not in_room) or dist(at, h_in) > LEAVE_RADIUS
			end
		end
		if outside then
			inside_of = nil
			start_teleport(home.door)
		elseif not home then
			inside_of = nil
		end
	end

	if pending.use or (near and not in_mission and vise.input.just_pressed(USE_KEY)) then
		pending.use = nil
		use(ped)
	end
end)

vise.on_unload(function()
	Calm.off("unload")
	pcall(ListMenu.close)
	pcall(Planes.unload)
	pcall(Doors.gate_off)
	pcall(safe_tyres, nil)
	clear_held_prompts()
	if held then pcall(function() held.bp:remove("unload") end) end
	if sleeping then pcall(vise.native.call, "CAMERA::_REVOKE_SCREEN_FADE_OUT", "u32,i32,i32->", FADE_ID, 0, 0) end
	if phone_id then pcall(GameUI.phone.remove, "app", phone_id) end
	if prompt then pcall(function() prompt:remove() end) end
	for _, id in pairs(blips) do pcall(GameUI.remove_blip, id) end
end)

vise.on_tick(function(dt)
	for kind, left in pairs(boosts) do
		left -= dt
		if left <= 0 then
			boosts[kind] = nil
			local okp, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
			if okp and ped then
				local ok, r = pcall(vise.native.call, BOOST_NATIVE[kind], "h,b,b->", ped, false, true)
				note("estates boost: " .. kind .. " off ok=" .. tostring(ok))
			end
		else
			boosts[kind] = left
		end
	end
end)
-- 0.13.53: inside an owned home the police lose you: wanted level is cleared (checked once a second)
do
	local t, last_w = 0, nil
	local clr_n, clr_logged
	vise.on_tick(function(dt)
		t += dt
		if t < 1 then return end
		t = 0
		local wh = inside_of or home_now
		if not wh or (houses[wh] and houses[wh].hands_off) then last_w = nil return end
		local okp, ped = pcall(vise.native.call, "PLAYER::PLAYER_PED_ID", "->h")
		if not (okp and ped) then return end
		local ok, w = pcall(vise.native.call, "PLAYER::GET_PLAYER_WANTED_LEVEL", "h->i32", ped)
		local okq, pid = pcall(vise.native.call, "PLAYER::PLAYER_ID", "->h")
		if w ~= last_w then
			last_w = w
			note("estates wanted: read ok=" .. tostring(ok) .. " level=" .. tostring(w))
		end
		-- 0.13.57: reads say 0 while stars show, so also fire every clear variant once every 2 s while home
		clr_n = (clr_n or 0) + 1
		if clr_n % 2 == 0 then
			local a = pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", ped)
			local b = okq and pid and pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", pid)
			local c = pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "i32->", 0)
			local d = pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "->")
			if not clr_logged then clr_logged = true note("estates wanted: clear variants ped=" .. tostring(a) .. " pid=" .. tostring(b) .. " i0=" .. tostring(c) .. " none=" .. tostring(d)) end
		end
		if ok and type(w) == "number" and w > 0 then
			local okc, rc = pcall(vise.native.call, "PLAYER::CLEAR_PLAYER_WANTED_LEVEL", "h->", ped)
			note("estates wanted: cleared from " .. w .. " ok=" .. tostring(okc) .. " " .. tostring(rc))
			say("Home", "The police lost you.")
		end
	end)
end
vise.log("estates 1.0.0 loaded: " .. #houses .. " houses")
