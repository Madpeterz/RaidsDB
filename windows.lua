local api = require("api")

-- The addon's two windows, both in the look of PlayerDB's settings window:
--   settings  opened with the cog in the addon manager, one checkbox per icon
--   warning   asks before recording drops outside an instance
local windows = {}

local IMAGE_DIR = api.baseDir .. "/RaidsDB/images/"
local BACKGROUND = IMAGE_DIR .. "settingsbackground.png"
local CHECKED = IMAGE_DIR .. "controls/checkbox_checked.png"
local UNCHECKED = IMAGE_DIR .. "controls/checkbox_unchecked.png"
local CLICK_SOUND = "auction_put_up"

local PADDING = 25
local TITLE_Y = 10
local DIVIDER_Y = 40
-- first row below the title
local TOP = 55
local FONT_SIZE = 14

local SETTINGS_WIDTH = 300
local ROW_HEIGHT = 30
local CHECKBOX_SIZE = 25

local WARNING_WIDTH = 380
local LINE_HEIGHT = 20
local BUTTON_WIDTH = 120
local BUTTON_HEIGHT = 26

-- each is { window, clickables = { widget, ... } }, nil until first opened
local settingsPanel = nil
local warningPanel = nil

local function attachDrag(window)
	function window:OnDragStart()
		window:StartMoving()
		api.Cursor:ClearCursor()
		api.Cursor:SetCursorImage(CURSOR_PATH.MOVE, 0, 0)
	end
	window:SetHandler("OnDragStart", window.OnDragStart)
	function window:OnDragStop()
		window:StopMovingOrSizing()
		api.Cursor:ClearCursor()
	end
	window:SetHandler("OnDragStop", window.OnDragStop)
	if window.RegisterForDrag ~= nil then
		window:RegisterForDrag("LeftButton")
	end
	window:EnableDrag(true)
end

local function onClick(panel, widget, fn)
	widget:SetHandler("OnClick", fn)
	panel.clickables[#panel.clickables + 1] = widget
end

local function createLabel(panel, id, text, x, y, width, height, fontSize, color)
	local label = api.Interface:CreateWidget("label", id, panel.window)
	label:AddAnchor("TOPLEFT", panel.window, x, y)
	label:SetExtent(width, height)
	label:SetText(text)
	label.style:SetAlign(ALIGN.LEFT)
	label.style:SetFontSize(fontSize)
	label.style:SetColor(color[1], color[2], color[3], 1)
	label:Show(true)
	return label
end

-- centered window with background, title, divider and close button; hidden until shown
local function createPanel(id, titleText, width, height)
	local window = api.Interface:CreateEmptyWindow(id)
	window:Show(false)
	window:AddAnchor("CENTER", "UIParent", 0, 0)
	window:SetExtent(width, height)
	window:SetCloseOnEscape(true)
	local panel = { window = window, clickables = {} }

	local background = window:CreateImageDrawable(id .. "Background", "background")
	background:SetExtent(width, height)
	background:AddAnchor("TOPLEFT", window, "TOPLEFT", 0, 0)
	background:SetTexture(BACKGROUND)
	background:Show(true)
	if background.Lower then
		background:Lower()
	end

	createLabel(panel, id .. "Title", titleText, PADDING, TITLE_Y, width - 2 * PADDING, 30, 20, FONT_COLOR.TITLE)

	local divider = window:CreateImageDrawable(id .. "Divider", "background")
	divider:SetExtent(width - 2 * PADDING, 3)
	divider:AddAnchor("TOPLEFT", window, "TOPLEFT", PADDING, DIVIDER_Y)
	divider:SetTexture("bg_quest")
	divider:SetColor(0, 0, 0, 0.5)
	divider:Show(true)

	local close = window:CreateChildWidget("button", id .. "Close", 0, true)
	close:AddAnchor("TOPLEFT", window, width - 20, 3)
	api.Interface:ApplyButtonSkin(close, BUTTON_BASIC.WINDOW_SMALL_CLOSE)
	onClick(panel, close, function()
		window:Show(false)
	end)
	close:Show(true)

	attachDrag(window)
	return panel
end

local function freePanel(panel)
	if panel == nil then
		return
	end
	for _, widget in ipairs(panel.clickables) do
		pcall(function()
			widget:ReleaseHandler("OnClick")
			widget:Show(false)
		end)
	end
	pcall(function()
		panel.window:ReleaseHandler("OnDragStart")
		panel.window:ReleaseHandler("OnDragStop")
	end)
	panel.window:Show(false)
	api.Interface:Free(panel.window)
end

-- checkbox image with one invisible button over both it and its text
local function createCheckbox(panel, id, text, y, checked, onChange)
	local box = panel.window:CreateImageDrawable(id .. "Box", "artwork")
	box:AddAnchor("TOPLEFT", panel.window, PADDING, y)
	box:SetExtent(CHECKBOX_SIZE, CHECKBOX_SIZE)
	box:SetTexture(checked and CHECKED or UNCHECKED)
	box:Show(true)

	local width = SETTINGS_WIDTH - 2 * PADDING
	createLabel(panel, id .. "Label", text, PADDING + CHECKBOX_SIZE + 5, y,
		width - CHECKBOX_SIZE - 5, CHECKBOX_SIZE, FONT_SIZE, { 0, 0, 0 })

	local click = panel.window:CreateChildWidget("button", id .. "Click", 0, true)
	click:AddAnchor("TOPLEFT", panel.window, PADDING, y)
	click:SetExtent(width, CHECKBOX_SIZE)
	if click.SetSounds ~= nil then
		click:SetSounds(CLICK_SOUND)
	end
	click:Show(true)
	click:Raise()
	onClick(panel, click, function()
		checked = not checked
		box:SetTexture(checked and CHECKED or UNCHECKED)
		onChange(checked)
	end)
end

-- rows is a list of { id, label }; isChecked(id) -> bool; setChecked(id, bool)
function windows.OpenSettings(rows, isChecked, setChecked)
	if settingsPanel == nil then
		settingsPanel = createPanel("RaidsDBSettings", "RaidsDB Settings", SETTINGS_WIDTH,
			TOP + #rows * ROW_HEIGHT + PADDING)
		for index, row in ipairs(rows) do
			createCheckbox(settingsPanel, "RaidsDBSettings_" .. row.id, row.label,
				TOP + (index - 1) * ROW_HEIGHT, isChecked(row.id),
				function(checked) setChecked(row.id, checked) end)
		end
	end
	settingsPanel.window:Show(true)
end

local function createTextButton(panel, id, text, x, y, fn)
	local widget = api.Interface:CreateWidget("button", id, panel.window)
	widget:AddAnchor("TOPLEFT", panel.window, x, y)
	-- the skin sets its own size, so size the button after applying it
	api.Interface:ApplyButtonSkin(widget, BUTTON_BASIC.DEFAULT)
	widget:SetExtent(BUTTON_WIDTH, BUTTON_HEIGHT)
	widget:SetText(text)
	onClick(panel, widget, fn)
	widget:Show(true)
end

-- Warns that the player isn't in an instance; onStart runs if they choose to start anyway.
function windows.OpenWarning(onStart)
	if warningPanel == nil then
		local lines = {
			"Warning: you're not in an instance.",
			"Drops and players will be logged in the open world",
			"until you stop the recording.",
		}
		local buttonY = TOP + #lines * LINE_HEIGHT + 10
		warningPanel = createPanel("RaidsDBWarning", "Start open world drop tracking", WARNING_WIDTH,
			buttonY + BUTTON_HEIGHT + PADDING)
		local panel = warningPanel
		for index, line in ipairs(lines) do
			createLabel(panel, "RaidsDBWarningLine" .. index, line, PADDING, TOP + (index - 1) * LINE_HEIGHT,
				WARNING_WIDTH - 2 * PADDING, LINE_HEIGHT, FONT_SIZE, { 0, 0, 0 })
		end
		createTextButton(panel, "RaidsDBWarningStart", "Start", PADDING, buttonY, function()
			panel.window:Show(false)
			panel.onStart()
		end)
		createTextButton(panel, "RaidsDBWarningCancel", "Cancel", WARNING_WIDTH - PADDING - BUTTON_WIDTH, buttonY,
			function() panel.window:Show(false) end)
	end
	warningPanel.onStart = onStart
	warningPanel.window:Show(true)
end

function windows.CloseWarning()
	if warningPanel ~= nil then
		warningPanel.window:Show(false)
	end
end

function windows.Free()
	local settingsToFree, warningToFree = settingsPanel, warningPanel
	settingsPanel, warningPanel = nil, nil
	freePanel(settingsToFree)
	freePanel(warningToFree)
end

return windows
