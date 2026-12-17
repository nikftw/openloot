local OL = OpenLoot

-- /ol config: window scale, text size, locking, how a new loot session gets
-- your attention, and the minimap button. Everything is
-- kept in OL.db.settings; the defaults are in Core.lua.
OL.Settings = {}
local Settings = OL.Settings

local WIDTH = 320
local SCALE_MIN, SCALE_MAX = 0.7, 1.4
local FONT_MIN, FONT_MAX = 11, 14

local function db()
	return OL.db.settings
end

function Settings:Init()
	OL.db.settings = OL.db.settings or {}
	self.loadedFont = db().fontSize
	self:SyncMinimap()
end

function Settings:Set(key, value)
	db()[key] = value
end

-- A new loot session reached this player: a sound, the taskbar icon, and a
-- line in chat, so it is not missed while tabbed out or busy.
function Settings:NotifySession(count)
	if OL.UI:Setting("sound", true) then
		pcall(PlaySound, (SOUNDKIT and SOUNDKIT.READY_CHECK) or 8960, "Master")
	end
	if OL.UI:Setting("flash", true) and FlashClientIcon then
		pcall(FlashClientIcon)
	end
	if count then
		OL:Print(string.format("Loot session started: %d %s. Pick BIS, Upgrade, Offspec or Pass in the loot window.", count, count == 1 and "item" or "items"))
	end
end

-- Left-click on the minimap button: show or hide the session's windows.
function Settings:ToggleLootWindows()
	local session = OL.Session
	if not session:IsActive() then
		if UnitIsGroupLeader("player") and IsInRaid() then
			OL:Print("No loot session running. Start one with /ol run.")
		else
			OL:Print("No loot session running.")
		end
		return
	end
	local raider = OL.RaiderFrame.frame and OL.RaiderFrame.frame:IsShown()
	local council = OL.CouncilFrame.frame and OL.CouncilFrame.frame:IsShown()
	if raider or council then
		OL.RaiderFrame:Hide()
		OL.CouncilFrame:Hide()
	else
		session:OpenSessionWindows()
		session:ShowUI()
	end
end

function Settings:ToggleMinimap()
	local on = not OL.UI:Setting("minimap", true)
	self:Set("minimap", on)
	self:SyncMinimap()
	self:SyncControls()
	OL:Print(on and "Minimap button shown." or "Minimap button hidden. /ol minimap brings it back.")
end

-- Minimap button -----------------------------------------------------------

local function placeOnMinimap(button, angle)
	local radius = (Minimap:GetWidth() or 140) / 2 + 5
	local rad = math.rad(angle or 200)
	button:ClearAllPoints()
	button:SetPoint("CENTER", Minimap, "CENTER", math.cos(rad) * radius, math.sin(rad) * radius)
end

local function minimapTip(button)
	GameTooltip:SetOwner(button, "ANCHOR_LEFT")
	GameTooltip:AddLine(OL.UI.ACCENT_HEX .. "OpenLoot|r " .. OL:Version())
	local session = OL.Session.active
	if session then
		local open = 0
		for _, item in ipairs(session.items or {}) do
			if not item.awardedTo and not item.closed then
				open = open + 1
			end
		end
		GameTooltip:AddLine(string.format("Loot session: %d items, %d open", #(session.items or {}), open), 0.33, 0.85, 0.47)
	else
		GameTooltip:AddLine("No loot session running", 0.56, 0.59, 0.65)
	end
	GameTooltip:AddLine(" ")
	GameTooltip:AddDoubleLine("Click", "Loot window", 1, 1, 1, 0.75, 0.78, 0.84)
	GameTooltip:AddDoubleLine("Shift-click", "History", 1, 1, 1, 0.75, 0.78, 0.84)
	GameTooltip:AddDoubleLine("Right-click", "Settings", 1, 1, 1, 0.75, 0.78, 0.84)
	GameTooltip:AddDoubleLine("Drag", "Move this button", 1, 1, 1, 0.75, 0.78, 0.84)
	GameTooltip:Show()
end

function Settings:EnsureMinimap()
	if self.minimap or not Minimap then
		return
	end
	local button = CreateFrame("Button", "OpenLootMinimapButton", Minimap)
	button:SetSize(31, 31)
	button:SetFrameStrata("MEDIUM")
	button:SetFrameLevel(8)
	button:RegisterForClicks("LeftButtonUp", "RightButtonUp")
	button:RegisterForDrag("LeftButton")
	button:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight")
	local background = button:CreateTexture(nil, "BACKGROUND")
	background:SetSize(20, 20)
	background:SetTexture("Interface\\Minimap\\UI-Minimap-Background")
	background:SetPoint("TOPLEFT", 7, -5)
	local icon = button:CreateTexture(nil, "ARTWORK")
	icon:SetSize(17, 17)
	icon:SetTexture("Interface\\Icons\\INV_Misc_Coin_01")
	icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
	icon:SetPoint("TOPLEFT", 7, -6)
	local border = button:CreateTexture(nil, "OVERLAY")
	border:SetSize(53, 53)
	border:SetTexture("Interface\\Minimap\\MiniMap-TrackingBorder")
	border:SetPoint("TOPLEFT")
	button:SetScript("OnClick", function(_, mouse)
		if mouse == "RightButton" then
			Settings:Toggle()
		elseif IsShiftKeyDown() then
			OL.History:Toggle()
		else
			Settings:ToggleLootWindows()
		end
	end)
	button:SetScript("OnEnter", minimapTip)
	button:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	-- Dragging moves the button around the minimap's edge. Watched only
	-- while the mouse button is held.
	button:SetScript("OnDragStart", function(self)
		GameTooltip:Hide()
		self:SetScript("OnUpdate", function()
			local centerX, centerY = Minimap:GetCenter()
			local cursorX, cursorY = GetCursorPosition()
			local scale = Minimap:GetEffectiveScale()
			local angle = math.deg(math.atan2(cursorY / scale - centerY, cursorX / scale - centerX))
			Settings:Set("minimapAngle", angle)
			placeOnMinimap(self, angle)
		end)
	end)
	button:SetScript("OnDragStop", function(self)
		self:SetScript("OnUpdate", nil)
	end)
	self.minimap = button
end

function Settings:SyncMinimap()
	if OL.UI:Setting("minimap", true) then
		self:EnsureMinimap()
		if self.minimap then
			placeOnMinimap(self.minimap, OL.UI:Setting("minimapAngle", 200))
			self.minimap:Show()
		end
	elseif self.minimap then
		self.minimap:Hide()
	end
end

-- Settings window ------------------------------------------------------------

function Settings:Toggle()
	self:Ensure()
	if self.frame:IsShown() then
		self.frame:Hide()
	else
		self:SyncControls()
		self.frame:Show()
	end
end

local function section(parent, text, y)
	local ui = OL.UI
	local label = ui:Text(parent, "OVERLAY", "GameFontHighlightSmall", 11)
	label:SetPoint("TOPLEFT", 0, -y)
	label:SetText(text:upper())
	label:SetTextColor(ui:Color("accent"))
	local line = ui:Separator(parent)
	line:SetPoint("LEFT", label, "RIGHT", ui:P(8), 0)
	line:SetPoint("RIGHT", parent, "RIGHT", 0, 0)
	return label
end

function Settings:Ensure()
	if self.frame then
		return
	end
	local ui = OL.UI
	local frame = ui:CreateWindow("OpenLoot Settings", WIDTH, 420)
	self.frame = frame
	local content = frame.content
	local inner = ui:P(8)
	local y = ui:P(6)

	-- Windows
	section(content, "Windows", y)
	y = y + ui:P(24)

	local scaleLabel = ui:Text(content, "OVERLAY", "GameFontHighlightSmall")
	scaleLabel:SetPoint("TOPLEFT", inner, -y)
	scaleLabel:SetText("Window size")
	self.scaleValue = ui:Text(content, "OVERLAY", "GameFontDisableSmall")
	self.scaleValue:SetPoint("TOPRIGHT", -inner, -y)
	y = y + ui:P(18)
	local slider = CreateFrame("Slider", nil, content)
	slider:SetPoint("TOPLEFT", inner, -y)
	slider:SetPoint("TOPRIGHT", -inner, -y)
	slider:SetHeight(ui:P(16))
	slider:SetOrientation("HORIZONTAL")
	slider:SetMinMaxValues(SCALE_MIN, SCALE_MAX)
	slider:SetValueStep(0.05)
	if slider.SetObeyStepOnDrag then
		slider:SetObeyStepOnDrag(true)
	end
	slider:EnableMouse(true)
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	track:SetHeight(ui:P(3))
	track:SetTexture(ui.WHITE)
	track:SetVertexColor(ui:Color("border"))
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(ui.WHITE)
	thumb:SetVertexColor(ui:Color("accent"))
	thumb:SetSize(ui:P(8), ui:P(16))
	slider:SetThumbTexture(thumb)
	-- The value shows while dragging; the windows rescale on release, so this
	-- window does not change size under the mouse.
	slider:SetScript("OnValueChanged", function(_, value)
		value = math.floor(value * 20 + 0.5) / 20
		self.scaleValue:SetText(math.floor(value * 100 + 0.5) .. "%")
		self.pendingScale = value
		if not IsMouseButtonDown("LeftButton") then
			self:ApplyPendingScale()
		end
	end)
	slider:SetScript("OnMouseUp", function()
		self:ApplyPendingScale()
	end)
	self.scaleSlider = slider
	y = y + ui:P(26)

	local fontLabel = ui:Text(content, "OVERLAY", "GameFontHighlightSmall")
	fontLabel:SetPoint("TOPLEFT", inner, -(y + ui:P(3)))
	fontLabel:SetText("Text size")
	self.fontPlus = ui:FlatButton(content, "+", 22, 20)
	self.fontPlus:SetPoint("TOPRIGHT", -inner, -y)
	self.fontValue = ui:Text(content, "OVERLAY", "GameFontHighlightSmall")
	self.fontValue:SetPoint("RIGHT", self.fontPlus, "LEFT", -ui:P(6), 0)
	self.fontValue:SetWidth(ui:P(20))
	self.fontValue:SetJustifyH("CENTER")
	self.fontMinus = ui:FlatButton(content, "-", 22, 20)
	self.fontMinus:SetPoint("RIGHT", self.fontValue, "LEFT", -ui:P(6), 0)
	local function stepFont(delta)
		local size = math.max(FONT_MIN, math.min(FONT_MAX, (db().fontSize or 12) + delta))
		self:Set("fontSize", size)
		self:SyncControls()
	end
	self.fontPlus:SetScript("OnClick", function()
		stepFont(1)
	end)
	self.fontMinus:SetScript("OnClick", function()
		stepFont(-1)
	end)
	y = y + ui:P(26)
	self.reloadHint = ui:Text(content, "OVERLAY", "GameFontDisableSmall")
	self.reloadHint:SetPoint("TOPLEFT", inner, -(y + ui:P(3)))
	self.reloadHint:SetText("New text size applies after a reload.")
	self.reloadHint:SetTextColor(ui:Color("warn"))
	self.reload = ui:FlatButton(content, "Reload", 64, 20, "primary")
	self.reload:SetPoint("TOPRIGHT", -inner, -y)
	self.reload:SetScript("OnClick", function()
		ReloadUI()
	end)
	y = y + ui:P(26)

	self.locked = ui:Check(content, "Lock windows in place", function(on)
		self:Set("locked", on)
	end)
	self.locked.tipBody = "Windows can't be dragged while locked."
	self.locked:SetPoint("TOPLEFT", inner, -y)
	self.locked:SetPoint("RIGHT", -inner, 0)
	y = y + ui:P(32)

	-- Loot session
	section(content, "Loot session", y)
	y = y + ui:P(24)
	local function check(key, text, tip)
		local box = ui:Check(content, text, function(on)
			self:Set(key, on)
		end)
		box.tipBody = tip
		box:SetPoint("TOPLEFT", inner, -y)
		box:SetPoint("RIGHT", -inner, 0)
		y = y + ui:P(24)
		return box
	end
	self.sound = check("sound", "Play a sound when a session starts", "The ready-check sound, so you notice the loot window.")
	self.flash = check("flash", "Flash the taskbar icon", "Flashes WoW in the taskbar when a session starts while you're tabbed out.")
	self.test = ui:FlatButton(content, "Test sound and flash", 150, 20)
	self.test:SetPoint("TOPLEFT", inner, -(y + ui:P(2)))
	self.test:SetScript("OnClick", function()
		self:NotifySession(nil)
	end)
	y = y + ui:P(34)

	-- Minimap
	section(content, "Minimap", y)
	y = y + ui:P(24)
	self.minimapCheck = check("minimap", "Show the minimap button", "Click: loot window. Shift-click: history. Right-click: settings.")
	self.minimapCheck:SetScript("OnClick", function(box)
		box:SetChecked(not box.checked)
		self:Set("minimap", box.checked)
		self:SyncMinimap()
	end)

	frame:SetHeight(ui:FitHeight(y + ui:P(4)))
	frame.expandedHeight = frame:GetHeight()
end

function Settings:ApplyPendingScale()
	local value = self.pendingScale
	if not value then
		return
	end
	self.pendingScale = nil
	if math.abs((db().scale or 1) - value) < 0.001 then
		return
	end
	self:Set("scale", value)
	OL.UI:ApplyScale()
end

function Settings:SyncControls()
	if not self.frame then
		return
	end
	local settings = db()
	self.scaleSlider:SetValue(settings.scale or 1)
	self.pendingScale = nil
	self.scaleValue:SetText(math.floor((settings.scale or 1) * 100 + 0.5) .. "%")
	local size = settings.fontSize or 12
	self.fontValue:SetText(tostring(size))
	self.fontMinus:SetEnabled(size > FONT_MIN)
	self.fontPlus:SetEnabled(size < FONT_MAX)
	local changed = size ~= self.loadedFont
	self.reloadHint:SetShown(changed)
	self.reload:SetShown(changed)
	self.locked:SetChecked(settings.locked)
	self.sound:SetChecked(settings.sound ~= false)
	self.flash:SetChecked(settings.flash ~= false)
	self.minimapCheck:SetChecked(settings.minimap ~= false)
end
