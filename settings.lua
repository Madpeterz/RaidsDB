local api = require("api")

-- Which icons are shown, kept in the game's addon settings under "RaidsDB" (as PlayerDB does).
local settings = {}

local ADDON_NAME = "RaidsDB"
-- recorder id -> setting key; anything not saved yet counts as shown
local SHOW_KEYS = {
	raid = "ShowRaidIcon",
	instance = "ShowInstanceIcon",
}

local loaded = nil

local function ensureLoaded()
	if loaded == nil then
		local saved = api.GetSettings(ADDON_NAME)
		loaded = type(saved) == "table" and saved or {}
	end
	return loaded
end

function settings.IsShown(id)
	return ensureLoaded()[SHOW_KEYS[id]] ~= false
end

function settings.SetShown(id, shown)
	ensureLoaded()[SHOW_KEYS[id]] = shown == true
	api.SaveSettings(ADDON_NAME, loaded)
end

return settings
