local OL = OpenLoot

OL.UI = {}
local UI = OL.UI

UI.WHITE = "Interface\\Buttons\\WHITE8X8"
UI.FONT = "Fonts\\ARIALN.ttf"
UI.FONT_SIZE = 12
UI.TITLE_H = 24
UI.PAD = 4

-- One palette for every window: a cool, dark slate with the OpenLoot blue as
-- the accent. Everything that draws a colour takes it from here.
UI.C = {
	bg = { 0.055, 0.060, 0.075, 0.97 },
	title = { 0.085, 0.092, 0.115, 1 },
	row = { 0.085, 0.092, 0.112, 1 },
	rowAlt = { 0.070, 0.076, 0.094, 1 },
	hover = { 0.135, 0.150, 0.190, 1 },
	well = { 0.040, 0.044, 0.056, 1 },
	border = { 0.190, 0.205, 0.250, 1 },
	borderSoft = { 0.130, 0.140, 0.170, 1 },
	accent = { 0.424, 0.714, 1.000, 1 },
	text = { 0.920, 0.930, 0.950, 1 },
	muted = { 0.560, 0.590, 0.650, 1 },
	faint = { 0.380, 0.400, 0.450, 1 },
	good = { 0.330, 0.850, 0.470, 1 },
	bad = { 0.950, 0.360, 0.310, 1 },
	warn = { 0.980, 0.780, 0.300, 1 },
	disenchant = { 0.720, 0.500, 1.000, 1 },
}
UI.ACCENT_HEX = "|cff6cb6ff"
UI.MUTED_HEX = "|cff8f97a6"

-- Each response keeps one colour everywhere: buttons, the council table,
-- history and the raider's own pick.
UI.RESPONSE_COLORS = {
	BIS = { 1.000, 0.560, 0.160 },
	UPGRADE = { 0.330, 0.850, 0.470 },
	OFFSPEC = { 0.420, 0.660, 1.000 },
	PASS = { 0.560, 0.590, 0.650 },
}

function UI:Color(name)
	local color = self.C[name] or self.C.text
	return color[1], color[2], color[3], color[4] or 1
end

function UI:ResponseColor(id)
	local color = id and self.RESPONSE_COLORS[id]
	if not color then
		return self:Color("text")
	end
	return color[1], color[2], color[3], 1
end

local function hex(red, green, blue)
	return string.format("|cff%02x%02x%02x", math.floor(red * 255 + 0.5), math.floor(green * 255 + 0.5), math.floor(blue * 255 + 0.5))
end
UI.Hex = function(_, red, green, blue)
	return hex(red, green, blue)
end

function UI:ResponseMarkup(id)
	if not id or id == "" then
		return ""
	end
	local red, green, blue = self:ResponseColor(id)
	return hex(red, green, blue) .. OL:ResponseText(id) .. "|r"
end

function UI:Zebra(index)
	return (index % 2 == 0) and self.C.rowAlt or self.C.row
end

-- The item's quality colour, read from its link's own colour code.
function UI:QualityColor(link)
	if type(link) ~= "string" then
		return nil
	end
	local red, green, blue = link:match("|c%x%x(%x%x)(%x%x)(%x%x)")
	if not red then
		return nil
	end
	return tonumber(red, 16) / 255, tonumber(green, 16) / 255, tonumber(blue, 16) / 255
end

-- Settings the windows read. They live in OL.db.settings (see Settings.lua).
function UI:Setting(key, fallback)
	local settings = OL.db and OL.db.settings
	local value = settings and settings[key]
	if value == nil then
		return fallback
	end
	return value
end

-- Every OpenLoot window is scaled by this, on top of the game's UI scale.
function UI:WindowScale()
	local scale = tonumber(self:Setting("scale", 1)) or 1
	if scale < 0.6 or scale > 1.6 then
		return 1
	end
	return scale
end

function UI:Locked()
	return self:Setting("locked", false) and true or false
end

-- One screen pixel, in the units an OpenLoot window is laid out in.
function UI:Pixel()
	if self.pixel then
		return self.pixel
	end
	local _, height = GetPhysicalScreenSize()
	local scale = UIParent:GetEffectiveScale() * self:WindowScale()
	if not height or height == 0 or not scale or scale == 0 then
		return 1
	end
	self.pixel = (768 / height) / scale
	return self.pixel
end

function UI:Snap(value)
	local pixel = self:Pixel()
	if not value or not pixel or pixel == 0 then
		return value
	end
	return math.floor((value / pixel) + 0.5) * pixel
end

function UI:P(value)
	return self:Snap(value)
end

-- The inner margin between a window's edge and its content.
function UI:Pad()
	return self:P(self.PAD)
end

function UI:FitHeight(contentHeight)
	local pad = self:Pad()
	local title = self:P(self.TITLE_H)
	return self:Snap(title + pad + contentHeight + pad)
end

function UI:Face(widget, size, flags)
	if not widget or not widget.SetFont then
		return widget
	end
	local delta = tonumber(self:Setting("fontSize", self.FONT_SIZE)) or self.FONT_SIZE
	delta = math.max(-2, math.min(4, delta - self.FONT_SIZE))
	pcall(widget.SetFont, widget, self.FONT, (size or self.FONT_SIZE) + delta, flags or "")
	if widget.SetShadowOffset then
		pcall(widget.SetShadowOffset, widget, 1, -1)
	end
	if widget.SetShadowColor then
		pcall(widget.SetShadowColor, widget, 0, 0, 0, 0.6)
	end
	return widget
end

function UI:Text(parent, layer, template, size)
	local text = parent:CreateFontString(nil, layer or "OVERLAY", template or "GameFontHighlightSmall")
	self:Face(text, size)
	if not template or template == "GameFontHighlightSmall" or template == "GameFontHighlight" then
		text:SetTextColor(self:Color("text"))
	elseif template == "GameFontDisableSmall" or template == "GameFontDisable" then
		text:SetTextColor(self:Color("muted"))
	end
	return text
end
UI.ICON_CROP = { 0.08, 0.92, 0.08, 0.92 }
UI.UNKNOWN_ICON = "Interface\\InventoryItems\\WoWUnknownItem01"
UI.UNKNOWN_CROP = { 0.22, 0.78, 0.22, 0.78 }

local function missingIcon(icon)
	if not icon or icon == "" or icon == 0 or icon == "0" then
		return true
	end
	if icon == 134400 or icon == 136235 then
		return true
	end
	if type(icon) == "string" then
		local lower = icon:lower()
		if lower:find("questionmark", 1, true) or lower:find("wowunknownitem", 1, true) then
			return true
		end
	end
	return false
end

-- A border drawn inside the frame's edge, thickness in screen pixels.
function UI:Hairline(frame, red, green, blue, alpha, thickness)
	local px = self:Pixel() * (thickness or 1)
	local lines = frame.hairline
	if not lines then
		lines = {}
		for index = 1, 4 do
			local tex = frame:CreateTexture(nil, "OVERLAY", nil, 7)
			tex:SetTexture(self.WHITE)
			lines[index] = tex
		end
		frame.hairline = lines
	end
	local r, g, b, a = red or 0.19, green or 0.205, blue or 0.25, alpha or 1
	for _, tex in ipairs(lines) do
		tex:SetVertexColor(r, g, b, a)
		tex:Show()
	end
	if frame.hairlineSize == px then
		return
	end
	frame.hairlineSize = px
	local top, bottom, left, right = lines[1], lines[2], lines[3], lines[4]
	top:ClearAllPoints()
	top:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	top:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	top:SetHeight(px)
	bottom:ClearAllPoints()
	bottom:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, 0)
	bottom:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, 0)
	bottom:SetHeight(px)
	left:ClearAllPoints()
	left:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, -px)
	left:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT", 0, px)
	left:SetWidth(px)
	right:ClearAllPoints()
	right:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, -px)
	right:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", 0, px)
	right:SetWidth(px)
end

-- Recolour a border without moving it.
function UI:HairlineColor(frame, red, green, blue, alpha)
	if not frame.hairline then
		self:Hairline(frame, red, green, blue, alpha)
		return
	end
	for _, tex in ipairs(frame.hairline) do
		tex:SetVertexColor(red, green, blue, alpha or 1)
		tex:Show()
	end
end

function UI:ClearHairline(frame)
	if not frame.hairline then
		return
	end
	for _, tex in ipairs(frame.hairline) do
		tex:Hide()
	end
end

local function paint(frame, red, green, blue, alpha)
	frame:SetBackdrop({ bgFile = UI.WHITE })
	frame:SetBackdropColor(red, green, blue, alpha or 1)
	UI:Hairline(frame, UI:Color("border"))
end
UI.Paint = function(_, frame, red, green, blue, alpha)
	paint(frame, red, green, blue, alpha)
end

-- A filled strip, for separators and the coloured edge of a row.
function UI:Strip(parent, layer, red, green, blue, alpha)
	local tex = parent:CreateTexture(nil, layer or "ARTWORK")
	tex:SetTexture(self.WHITE)
	tex:SetVertexColor(red or 0, green or 0, blue or 0, alpha or 1)
	return tex
end

function UI:Separator(parent, red, green, blue, alpha)
	local line = self:Strip(parent, "ARTWORK", red or self.C.borderSoft[1], green or self.C.borderSoft[2], blue or self.C.borderSoft[3], alpha or 1)
	line:SetHeight(self:Pixel())
	return line
end

-- Buttons ------------------------------------------------------------------

local LOOKS = {
	neutral = {
		bg = { 0.135, 0.145, 0.175, 1 }, hot = { 0.180, 0.198, 0.240, 1 },
		edge = { 0.220, 0.235, 0.285, 1 }, hotEdge = { 0.360, 0.500, 0.700, 1 },
		text = { 0.900, 0.910, 0.940 },
	},
	primary = {
		bg = { 0.120, 0.290, 0.490, 1 }, hot = { 0.160, 0.370, 0.610, 1 },
		edge = { 0.250, 0.490, 0.790, 1 }, hotEdge = { 0.450, 0.720, 1.000, 1 },
		text = { 1, 1, 1 },
	},
	success = {
		bg = { 0.105, 0.310, 0.185, 1 }, hot = { 0.135, 0.395, 0.235, 1 },
		edge = { 0.215, 0.540, 0.335, 1 }, hotEdge = { 0.350, 0.800, 0.500, 1 },
		text = { 1, 1, 1 },
	},
	danger = {
		bg = { 0.340, 0.115, 0.115, 1 }, hot = { 0.460, 0.150, 0.150, 1 },
		edge = { 0.600, 0.235, 0.215, 1 }, hotEdge = { 0.900, 0.360, 0.320, 1 },
		text = { 1, 0.920, 0.920 },
	},
	ghost = {
		bg = { 0, 0, 0, 0 }, hot = { 0.180, 0.198, 0.240, 1 },
		edge = { 0, 0, 0, 0 }, hotEdge = { 0.220, 0.235, 0.285, 1 },
		text = { 0.700, 0.730, 0.800 }, hotText = { 1, 1, 1 },
	},
	close = {
		bg = { 0, 0, 0, 0 }, hot = { 0.620, 0.180, 0.160, 1 },
		edge = { 0, 0, 0, 0 }, hotEdge = { 0.800, 0.280, 0.240, 1 },
		text = { 0.700, 0.730, 0.800 }, hotText = { 1, 1, 1 },
	},
}
local DISABLED = { bg = { 0.100, 0.106, 0.126, 1 }, edge = { 0.150, 0.160, 0.190, 1 }, text = { 0.400, 0.420, 0.460 } }

-- A button in one colour, such as a response: dark fill, coloured text, and a
-- coloured edge on hover.
local function tintLook(red, green, blue)
	return {
		bg = { 0.050 + red * 0.13, 0.055 + green * 0.13, 0.068 + blue * 0.13, 1 },
		hot = { 0.040 + red * 0.28, 0.045 + green * 0.28, 0.055 + blue * 0.28, 1 },
		edge = { red * 0.42, green * 0.42, blue * 0.42, 1 },
		hotEdge = { red, green, blue, 1 },
		text = { 0.30 + red * 0.70, 0.30 + green * 0.70, 0.30 + blue * 0.70 },
		hotText = { 1, 1, 1 },
	}
end

local function paintButton(button)
	local look = button.look or LOOKS.neutral
	if button.active then
		look = button.activeLook or LOOKS.primary
	end
	local bg, edge, text
	if not button:IsEnabled() then
		bg, edge, text = DISABLED.bg, DISABLED.edge, DISABLED.text
	elseif button.hot then
		bg, edge, text = look.hot, look.hotEdge, look.hotText or look.text
	else
		bg, edge, text = look.bg, look.edge, look.text
	end
	button:SetBackdropColor(bg[1], bg[2], bg[3], bg[4] or 1)
	UI:HairlineColor(button, edge[1], edge[2], edge[3], edge[4] or 1)
	local label = button:GetFontString()
	if label then
		label:SetTextColor(text[1], text[2], text[3])
	end
end

local function buttonEnter(button)
	button.hot = true
	paintButton(button)
	if button.tipTitle then
		GameTooltip:SetOwner(button, "ANCHOR_TOP")
		GameTooltip:AddLine(button.tipTitle, 1, 1, 1)
		if button.tipBody then
			GameTooltip:AddLine(button.tipBody, 0.75, 0.78, 0.84, true)
		end
		GameTooltip:Show()
	end
end

local function buttonLeave(button)
	button.hot = false
	paintButton(button)
	if button.tipTitle and GameTooltip:IsOwned(button) then
		GameTooltip:Hide()
	end
end

-- kind: neutral (default), primary, success, danger, ghost or close. Hover
-- and tooltip scripts are hooked, so callers add their own with HookScript.
function UI:FlatButton(parent, text, width, height, kind)
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	button:SetSize(self:P(width or 64), self:P(height or 20))
	button:SetBackdrop({ bgFile = UI.WHITE })
	self:Hairline(button, self:Color("border"))
	local label = self:Text(button, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("CENTER", 0, 0)
	label:SetWordWrap(false)
	button:SetFontString(label)
	button:SetText(text or "")
	button.look = LOOKS[kind or "neutral"] or LOOKS.neutral
	button:SetScript("OnEnter", buttonEnter)
	button:SetScript("OnLeave", buttonLeave)
	button:SetScript("OnEnable", paintButton)
	button:SetScript("OnDisable", paintButton)
	function button:SetKind(nextKind, red, green, blue)
		if nextKind == "tint" then
			self.look = tintLook(red or 1, green or 1, blue or 1)
		else
			self.look = LOOKS[nextKind or "neutral"] or LOOKS.neutral
		end
		paintButton(self)
	end
	-- A toggle that is on wears the primary look.
	function button:SetActive(on)
		self.active = on and true or false
		paintButton(self)
	end
	function button:SetTip(title, body)
		self.tipTitle = title
		self.tipBody = body
	end
	-- Older callers pick a plain fill colour.
	function button:SetBaseColor(red, green, blue, alpha)
		local base = { red, green, blue, alpha or 1 }
		self.look = {
			bg = base,
			hot = { math.min(1, red + 0.06), math.min(1, green + 0.06), math.min(1, blue + 0.07), alpha or 1 },
			edge = LOOKS.neutral.edge,
			hotEdge = LOOKS.neutral.hotEdge,
			text = LOOKS.neutral.text,
		}
		paintButton(self)
	end
	paintButton(button)
	return button
end

-- A small rounded-looking label with a coloured fill, for states such as a
-- response or "Awarded".
function UI:Pill(parent, height)
	local pill = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	pill:SetHeight(self:P(height or 18))
	pill:SetBackdrop({ bgFile = UI.WHITE })
	pill.text = self:Text(pill, "OVERLAY", "GameFontHighlightSmall")
	pill.text:SetPoint("CENTER", 0, 0)
	pill.text:SetWordWrap(false)
	function pill:Set(text, red, green, blue)
		red, green, blue = red or 0.7, green or 0.7, blue or 0.7
		self:SetBackdropColor(0.040 + red * 0.16, 0.045 + green * 0.16, 0.055 + blue * 0.16, 1)
		UI:HairlineColor(self, red * 0.55, green * 0.55, blue * 0.55, 1)
		self.text:SetText(text or "")
		self.text:SetTextColor(0.35 + red * 0.65, 0.35 + green * 0.65, 0.35 + blue * 0.65)
		self:SetWidth(UI:Snap((self.text:GetStringWidth() or 0) + UI:P(14)))
	end
	return pill
end

-- A one-line input in the window's style: dark well, accent edge while typing,
-- and a grey hint while empty.
function UI:EditBox(parent, hint, maxLetters)
	local holder = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	holder:SetHeight(self:P(20))
	holder:SetBackdrop({ bgFile = UI.WHITE })
	holder:SetBackdropColor(self:Color("well"))
	self:Hairline(holder, self:Color("border"))
	local box = CreateFrame("EditBox", nil, holder)
	local inset = self:Pixel()
	box:SetPoint("TOPLEFT", inset, -inset)
	box:SetPoint("BOTTOMRIGHT", -inset, inset)
	box:SetAutoFocus(false)
	box:SetFontObject(GameFontHighlightSmall)
	self:Face(box)
	box:SetTextColor(self:Color("text"))
	box:SetMaxLetters(maxLetters or 80)
	box:SetTextInsets(self:P(5), self:P(5), 0, 0)
	local hintText = self:Text(holder, "OVERLAY", "GameFontDisableSmall")
	hintText:SetPoint("LEFT", self:P(6), 0)
	hintText:SetPoint("RIGHT", -self:P(6), 0)
	hintText:SetJustifyH("LEFT")
	hintText:SetWordWrap(false)
	hintText:SetText(hint or "")
	hintText:SetTextColor(self:Color("faint"))
	local function syncHint()
		hintText:SetShown(not box:HasFocus() and (box:GetText() or "") == "" and box:IsEnabled())
	end
	box:HookScript("OnEditFocusGained", function()
		UI:HairlineColor(holder, UI:Color("accent"))
		syncHint()
	end)
	box:HookScript("OnEditFocusLost", function()
		UI:HairlineColor(holder, UI:Color("border"))
		syncHint()
	end)
	box:HookScript("OnTextChanged", syncHint)
	box:SetScript("OnEscapePressed", function(self)
		self:ClearFocus()
	end)
	holder.box = box
	holder.SyncHint = syncHint
	function holder:SetEnabled(on)
		box:SetEnabled(on)
		self:SetAlpha(on and 1 or 0.5)
		syncHint()
	end
	syncHint()
	return holder
end

-- A centred grey line for a list with nothing in it.
function UI:EmptyText(parent, text)
	local label = self:Text(parent, "OVERLAY", "GameFontDisable", 13)
	label:SetPoint("TOP", 0, -self:P(28))
	label:SetWidth(self:P(260))
	label:SetJustifyH("CENTER")
	label:SetWordWrap(true)
	label:SetText(text or "")
	label:Hide()
	return label
end

-- A checkbox: a small box that fills blue when on, and its label. The whole
-- line is clickable. onChange gets the new state.
function UI:Check(parent, text, onChange)
	local check = CreateFrame("Button", nil, parent)
	check:SetHeight(self:P(20))
	local box = CreateFrame("Frame", nil, check, "BackdropTemplate")
	box:SetSize(self:P(14), self:P(14))
	box:SetPoint("LEFT", 0, 0)
	box:SetBackdrop({ bgFile = UI.WHITE })
	box:SetBackdropColor(self:Color("well"))
	self:Hairline(box, self:Color("border"))
	local fill = self:Strip(box, "ARTWORK", self:Color("accent"))
	fill:SetPoint("TOPLEFT", self:P(3), -self:P(3))
	fill:SetPoint("BOTTOMRIGHT", -self:P(3), self:P(3))
	fill:Hide()
	local label = self:Text(check, "OVERLAY", "GameFontHighlightSmall")
	label:SetPoint("LEFT", box, "RIGHT", self:P(8), 0)
	label:SetPoint("RIGHT", 0, 0)
	label:SetJustifyH("LEFT")
	label:SetWordWrap(false)
	label:SetText(text or "")
	check.label = label
	function check:SetChecked(on)
		self.checked = on and true or false
		fill:SetShown(self.checked)
	end
	function check:GetChecked()
		return self.checked
	end
	check:SetScript("OnClick", function(self)
		self:SetChecked(not self.checked)
		if onChange then
			onChange(self.checked)
		end
	end)
	check:SetScript("OnEnter", function(self)
		UI:HairlineColor(box, UI:Color("accent"))
		if self.tipBody then
			GameTooltip:SetOwner(self, "ANCHOR_TOP")
			GameTooltip:AddLine(text, 1, 1, 1)
			GameTooltip:AddLine(self.tipBody, 0.75, 0.78, 0.84, true)
			GameTooltip:Show()
		end
	end)
	check:SetScript("OnLeave", function(self)
		UI:HairlineColor(box, UI:Color("border"))
		if self.tipBody and GameTooltip:IsOwned(self) then
			GameTooltip:Hide()
		end
	end)
	return check
end

function UI:Icon(parent, size)
	local holder = CreateFrame("Button", nil, parent, "BackdropTemplate")
	size = self:P(size)
	holder:SetSize(size, size)
	holder:SetFrameLevel((parent:GetFrameLevel() or 0) + 10)
	holder:SetClipsChildren(true)
	holder:SetBackdrop({ bgFile = UI.WHITE })
	holder:SetBackdropColor(0, 0, 0, 1)
	local texture = holder:CreateTexture(nil, "ARTWORK")
	texture:SetAllPoints()
	texture:SetTexCoord(unpack(self.ICON_CROP))
	holder.texture = texture
	function holder:ApplyCrop()
		local crop = self.crop or UI.ICON_CROP
		texture:SetTexCoord(crop[1], crop[2], crop[3], crop[4])
	end
	-- A border in the item's quality colour, or plain when there is none.
	function holder:SetQuality(link, thickness)
		local red, green, blue = UI:QualityColor(link)
		if red then
			UI:Hairline(self, red, green, blue, 0.9, thickness or 1)
		else
			UI:Hairline(self, UI.C.border[1], UI.C.border[2], UI.C.border[3], 1, thickness or 1)
		end
	end
	function holder:SetIcon(icon)
		if icon ~= nil and icon == self.icon then
			return
		end
		self.icon = icon
		local missing = missingIcon(icon)
		self.crop = missing and UI.UNKNOWN_CROP or UI.ICON_CROP
		if missing then
			texture:SetTexture(UI.UNKNOWN_ICON)
		else
			texture:SetTexture(icon)
		end
		self:ApplyCrop()
		C_Timer.After(0, function()
			local shown = texture:GetTexture()
			if missingIcon(shown) then
				holder.crop = UI.UNKNOWN_CROP
				if shown ~= UI.UNKNOWN_ICON then
					texture:SetTexture(UI.UNKNOWN_ICON)
				end
			end
			holder:ApplyCrop()
		end)
	end
	return holder
end

function UI:CreateScroll(parent)
	local scroll = CreateFrame("ScrollFrame", nil, parent)
	scroll:SetClipsChildren(true)
	local child = CreateFrame("Frame", nil, scroll)
	child:SetSize(100, 1)
	scroll:SetScrollChild(child)
	scroll.content = child
	scroll:EnableMouseWheel(true)
	scroll:SetScript("OnMouseWheel", function(self, delta)
		local nextScroll = UI:Snap(self:GetVerticalScroll() - delta * UI:P(28))
		local maxScroll = self:GetVerticalScrollRange()
		if nextScroll < 0 then
			nextScroll = 0
		elseif nextScroll > maxScroll then
			nextScroll = UI:Snap(maxScroll)
		end
		self:SetVerticalScroll(nextScroll)
	end)
	UI:AddScrollBar(scroll)
	return scroll
end

-- A thin bar on the right of a scroll area, in the window's flat style: a
-- dark track and a grey thumb that turns blue on hover and while dragged. Drag
-- the thumb, click the track to page, or use the wheel. It shows only when
-- the rows do not fit; then the rows narrow to make room. A list that adds
-- empty space below its last row (so that row can scroll to the top) sets
-- scroll.realHeight to the rows' own height, so a list that fits shows no bar.
local BAR_WIDTH = 5
local BAR_GAP = 4
local THUMB_MIN = 18
local THUMB_IDLE = { 0.260, 0.280, 0.340, 1 }
local THUMB_HOT = { 0.424, 0.714, 1.000, 1 }

function UI:AddScrollBar(scroll)
	local child = scroll.content
	local bar = CreateFrame("Button", nil, scroll)
	bar:SetWidth(self:P(BAR_WIDTH))
	bar:SetPoint("TOPRIGHT", scroll, "TOPRIGHT", 0, 0)
	bar:SetPoint("BOTTOMRIGHT", scroll, "BOTTOMRIGHT", 0, 0)
	bar:SetFrameLevel(scroll:GetFrameLevel() + 30)
	local track = bar:CreateTexture(nil, "BACKGROUND")
	track:SetAllPoints()
	track:SetTexture(self.WHITE)
	track:SetVertexColor(self:Color("well"))
	local thumb = CreateFrame("Button", nil, bar)
	thumb:SetWidth(self:P(BAR_WIDTH))
	thumb:SetFrameLevel(bar:GetFrameLevel() + 1)
	local fill = thumb:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetTexture(self.WHITE)
	bar:Hide()
	scroll.bar = bar

	local function paintThumb()
		local color = (thumb.dragging or thumb:IsMouseOver()) and THUMB_HOT or THUMB_IDLE
		fill:SetVertexColor(color[1], color[2], color[3], color[4])
	end
	paintThumb()

	local function layout()
		local view = scroll:GetHeight() or 0
		local range = scroll:GetVerticalScrollRange() or 0
		local rows = scroll.realHeight or child:GetHeight() or 0
		local show = view > 0 and range > 0.5 and rows > view + 0.5
		local width = scroll:GetWidth() or 0
		if show ~= bar:IsShown() or scroll.barWidthFor ~= width then
			bar:SetShown(show)
			scroll.barWidthFor = width
			child:SetWidth(UI:Snap(math.max(1, width - (show and UI:P(BAR_WIDTH + BAR_GAP) or 0))))
		end
		if not show then
			return
		end
		local barHeight = bar:GetHeight() or view
		local size = math.max(UI:P(THUMB_MIN), UI:Snap(barHeight * view / (view + range)))
		size = math.min(size, barHeight)
		local travel = barHeight - size
		local offset = travel * math.min(1, math.max(0, (scroll:GetVerticalScroll() or 0) / range))
		thumb:SetHeight(size)
		thumb:ClearAllPoints()
		thumb:SetPoint("TOP", bar, "TOP", 0, -UI:Snap(offset))
		scroll.barTravel = travel
	end
	scroll.UpdateBar = layout

	local function scrollTo(value)
		local range = scroll:GetVerticalScrollRange() or 0
		scroll:SetVerticalScroll(UI:Snap(math.min(range, math.max(0, value))))
	end

	local function cursorY()
		local _, y = GetCursorPosition()
		return y / (bar:GetEffectiveScale() or 1)
	end
	thumb:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then
			return
		end
		self.dragging = true
		self.startY = cursorY()
		self.startScroll = scroll:GetVerticalScroll() or 0
		paintThumb()
		self:SetScript("OnUpdate", function()
			local travel = scroll.barTravel or 0
			if travel <= 0 then
				return
			end
			local moved = self.startY - cursorY()
			scrollTo(self.startScroll + moved * (scroll:GetVerticalScrollRange() or 0) / travel)
		end)
	end)
	thumb:SetScript("OnMouseUp", function(self)
		self.dragging = false
		self:SetScript("OnUpdate", nil)
		paintThumb()
	end)
	thumb:SetScript("OnEnter", paintThumb)
	thumb:SetScript("OnLeave", paintThumb)
	-- Clicking the track above or below the thumb moves one view's worth.
	bar:SetScript("OnClick", function()
		local top = thumb:GetTop()
		local page = scroll:GetHeight() or 0
		if top and cursorY() > top then
			scrollTo((scroll:GetVerticalScroll() or 0) - page)
		else
			scrollTo((scroll:GetVerticalScroll() or 0) + page)
		end
	end)
	bar:SetScript("OnMouseWheel", function(_, delta)
		local wheel = scroll:GetScript("OnMouseWheel")
		if wheel then
			wheel(scroll, delta)
		end
	end)

	scroll:SetScript("OnSizeChanged", layout)
	scroll:SetScript("OnScrollRangeChanged", layout)
	scroll:SetScript("OnVerticalScroll", layout)
	child:HookScript("OnSizeChanged", layout)
end

local titleOrder = 0

-- UIParent's top-left corner in the window's own (scaled) units.
local function parentCorner(frame)
	local parentLeft = UIParent:GetLeft() or 0
	local parentTop = UIParent:GetTop()
	if not parentTop then
		return nil, nil
	end
	local ratio = UIParent:GetEffectiveScale() / (frame:GetEffectiveScale() or 1)
	return parentLeft * ratio, parentTop * ratio
end

local function rememberPlace(frame)
	if not OL.db or not frame.placeKey then
		return
	end
	local left = frame:GetLeft()
	local top = frame:GetTop()
	local parentLeft, parentTop = parentCorner(frame)
	if not left or not top or not parentTop then
		return
	end
	OL.db.frames = OL.db.frames or {}
	OL.db.frames[frame.placeKey] = {
		x = UI:Snap(left - parentLeft),
		y = UI:Snap(top - parentTop),
		w = UI:Snap(frame.layoutWidth or frame:GetWidth()),
		h = UI:Snap(frame:GetHeight()),
		a = frame.alphaValue or 1,
		s = frame.gripSized and true or nil,
	}
end

local function pinTop(frame)
	local left = frame:GetLeft()
	local top = frame:GetTop()
	local parentLeft, parentTop = parentCorner(frame)
	if not left or not top or not parentTop then
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", UI:Snap(left - parentLeft), UI:Snap(top - parentTop))
	rememberPlace(frame)
end

local function placeWindow(frame)
	local saved = OL.db and OL.db.frames and frame.placeKey and OL.db.frames[frame.placeKey]
	local x = 100
	local y = -100
	if saved and saved.x and saved.y then
		x = saved.x
		y = saved.y
	end
	frame:ClearAllPoints()
	frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", UI:Snap(x), UI:Snap(y))
	if saved and saved.w and saved.h and saved.w > 40 and saved.h > 24 then
		frame:SetSize(UI:Snap(saved.w), UI:Snap(saved.h))
		frame.userSized = true
		frame.gripSized = saved.s and true or false
	end
	if frame.ApplyAlpha then
		frame:ApplyAlpha((saved and saved.a) or 1)
	end
	if frame.alphaSlider then
		frame.alphaSlider:SetValue(frame.alphaValue or 1)
	end
end

local function raiseWindow(frame)
	titleOrder = titleOrder + 1
	if titleOrder > 40 then
		titleOrder = 1
	end
	local strata = frame:GetFrameStrata() or "DIALOG"
	local level = 10 + titleOrder * 6
	frame:SetFrameLevel(level)
	local function lift(widget, offset)
		if not widget then
			return
		end
		widget:SetFrameStrata(strata)
		widget:SetFrameLevel(level + offset)
	end
	lift(frame.shadow, -1)
	lift(frame.titleBar, 2)
	lift(frame.closeButton, 4)
	lift(frame.alphaSlider, 4)
	if frame.grip then
		frame.grip:SetFrameStrata(strata)
		frame.grip:SetFrameLevel(level + 80)
	end
end

-- The resize grip sits in every window's bottom-right corner, faint until
-- hovered. Locked windows have none.
function UI:SyncGrip(frame)
	if not frame or not frame.grip then
		return
	end
	frame.grip:SetShown(frame:IsShown() and not frame.collapsed and not frame.noGrip and not self:Locked())
end

function UI:SyncAllGrips()
	for _, frame in ipairs(self.windows or {}) do
		self:SyncGrip(frame)
	end
end

-- /ol resize from older versions: the grips are always there now.
function UI:ToggleResize()
	if self:Locked() then
		OL:Print("Windows are locked. Unlock them in /ol config to move or resize them.")
	else
		OL:Print("Drag the bottom-right corner of any OpenLoot window to resize it.")
	end
end

local function scaleChrome(frame, scale)
	for _, widget in ipairs({ frame, frame.shadow, frame.titleBar, frame.closeButton, frame.alphaSlider }) do
		if widget then
			widget:SetScale(scale)
		end
	end
end

-- A new window scale for every window, keeping each one's top-left corner
-- where it is on screen. Lines stay sharpest after a /reload.
function UI:ApplyScale()
	local scale = self:WindowScale()
	self.pixel = nil
	for _, frame in ipairs(self.windows or {}) do
		local before = frame:GetEffectiveScale()
		local left, top = frame:GetLeft(), frame:GetTop()
		scaleChrome(frame, scale)
		if left and top then
			local ratio = before / frame:GetEffectiveScale()
			local parentLeft, parentTop = parentCorner(frame)
			frame:ClearAllPoints()
			frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", UI:Snap(left * ratio - parentLeft), UI:Snap(top * ratio - parentTop))
			rememberPlace(frame)
		end
	end
end

-- "OpenLoot Council" reads as the accent-blue name and a lighter part after.
function UI:TitleMarkup(title)
	title = tostring(title or "")
	local rest = title:match("^OpenLoot%s+(.+)$")
	if rest then
		return self.ACCENT_HEX .. "OpenLoot|r  |cffd6dbe4" .. rest .. "|r"
	end
	if title == "OpenLoot" then
		return self.ACCENT_HEX .. "OpenLoot|r"
	end
	return title
end

-- A soft shadow around a window: a few dark rings, widest and faintest last.
local SHADOW = { { 1, 0.34 }, { 3, 0.16 }, { 6, 0.08 }, { 10, 0.04 } }

function UI:CreateWindow(title, width, height, placeKey)
	local frame = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
	frame:SetSize(UI:Snap(width), UI:Snap(height))
	frame.placeKey = placeKey or title
	frame:SetMovable(true)
	frame:SetClampedToScreen(true)
	frame:SetFrameStrata("DIALOG")
	frame:SetFrameLevel(1)
	frame:SetClipsChildren(true)
	frame:EnableMouse(true)
	-- Flat, with no edge line: the title bar and the shadow mark the window.
	frame:SetBackdrop({ bgFile = UI.WHITE })
	frame:SetBackdropColor(UI:Color("bg"))

	local shadow = CreateFrame("Frame", nil, UIParent)
	shadow:SetFrameStrata("DIALOG")
	shadow:SetAllPoints(frame)
	for _, ring in ipairs(SHADOW) do
		local spread = UI:P(ring[1])
		local tex = shadow:CreateTexture(nil, "BACKGROUND")
		tex:SetTexture(UI.WHITE)
		tex:SetVertexColor(0, 0, 0, ring[2])
		tex:SetPoint("TOPLEFT", frame, "TOPLEFT", -spread, spread)
		tex:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", spread, -spread - UI:P(1))
	end
	shadow:Hide()
	frame.shadow = shadow

	local function chrome(self, shown)
		for _, widget in ipairs({ self.shadow, self.titleBar, self.closeButton, self.alphaSlider }) do
			if widget then
				widget:SetShown(shown)
			end
		end
	end
	frame:HookScript("OnShow", function(self)
		UI.pixel = nil
		chrome(self, true)
		UI:SyncGrip(self)
		raiseWindow(self)
	end)
	frame:HookScript("OnHide", function(self)
		chrome(self, false)
		if self.grip then
			self.grip:Hide()
		end
		self.sizing = false
	end)
	frame.expandedHeight = height

	local titleBar = CreateFrame("Button", nil, UIParent, "BackdropTemplate")
	titleBar:SetParent(UIParent)
	titleBar:SetFrameStrata("DIALOG")
	titleBar:SetFrameLevel(200)
	titleBar:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
	titleBar:SetPoint("TOPRIGHT", frame, "TOPRIGHT", 0, 0)
	titleBar:SetHeight(UI:P(UI.TITLE_H))
	titleBar:SetBackdrop({ bgFile = UI.WHITE })
	titleBar:SetBackdropColor(UI:Color("title"))
	titleBar:Hide()
	titleBar:RegisterForDrag("LeftButton")
	titleBar:SetScript("OnMouseDown", function(self, button)
		if button ~= "LeftButton" then
			return
		end
		self.downX, self.downY = GetCursorPosition()
		self.dragging = true
		self.moved = false
		raiseWindow(frame)
		-- Watched per frame only while the button is held, never otherwise.
		self:SetScript("OnUpdate", self.WatchDrag)
	end)
	function titleBar.WatchDrag(self)
		if not self.dragging then
			self:SetScript("OnUpdate", nil)
			return
		end
		if not IsMouseButtonDown("LeftButton") then
			if self.moved then
				frame:StopMovingOrSizing()
				pinTop(frame)
			end
			self.dragging = false
			self.moved = false
			self:SetScript("OnUpdate", nil)
			return
		end
		if self.moved then
			return
		end
		local x, y = GetCursorPosition()
		if self.downX and not UI:Locked() and (math.abs(x - self.downX) > 4 or math.abs(y - self.downY) > 4) then
			self.moved = true
			frame:StartMoving()
		end
	end
	titleBar:SetScript("OnMouseUp", function(self, button)
		if self.moved then
			frame:StopMovingOrSizing()
			pinTop(frame)
		end
		self.dragging = false
		self.moved = false
		self:SetScript("OnUpdate", nil)
		if button ~= "LeftButton" then
			return
		end
		local x, y = GetCursorPosition()
		local moved = self.downX and (math.abs(x - self.downX) > 4 or math.abs(y - self.downY) > 4)
		if moved then
			self.lastClick = nil
			return
		end
		if self.lastClick and GetTime() - self.lastClick <= 0.5 then
			self.lastClick = nil
			frame:ToggleCollapse()
		else
			self.lastClick = GetTime()
		end
	end)

	-- A thin accent line under the title, so the bar reads as a header.
	local underline = UI:Strip(titleBar, "OVERLAY", UI.C.accent[1], UI.C.accent[2], UI.C.accent[3], 0.35)
	underline:SetPoint("BOTTOMLEFT", 0, 0)
	underline:SetPoint("BOTTOMRIGHT", 0, 0)
	underline:SetHeight(UI:Pixel())

	local titleText = self:Text(titleBar, "OVERLAY", "GameFontHighlightSmall", 13)
	titleText:SetPoint("LEFT", UI:P(9), 0)
	titleText:SetText(self:TitleMarkup(title))
	frame.titleText = titleText
	function frame:SetTitle(text)
		titleText:SetText(UI:TitleMarkup(text))
	end

	local close = self:FlatButton(UIParent, "\195\151", 22, 18, "close")
	self:Face(close:GetFontString(), 16)
	close:SetFrameStrata("DIALOG")
	close:SetFrameLevel(titleBar:GetFrameLevel() + 2)
	close:SetPoint("RIGHT", titleBar, "RIGHT", -UI:P(4), 0)
	close:SetTip("Close")
	close:Hide()
	frame.closeButton = close
	close:SetScript("OnClick", function()
		if frame.CloseAction then
			frame:CloseAction()
		end
		frame:Hide()
	end)

	-- Opacity: a thin track with a small thumb that lights up on hover.
	local slider = CreateFrame("Slider", nil, UIParent)
	slider:SetFrameStrata("DIALOG")
	slider:SetFrameLevel(titleBar:GetFrameLevel() + 3)
	slider:SetSize(UI:P(48), UI:P(12))
	slider:SetPoint("RIGHT", close, "LEFT", -UI:P(8), 0)
	slider:SetOrientation("HORIZONTAL")
	slider:SetMinMaxValues(0.45, 1)
	slider:SetValueStep(0.05)
	slider:EnableMouse(true)
	if slider.SetObeyStepOnDrag then
		slider:SetObeyStepOnDrag(true)
	end
	local track = slider:CreateTexture(nil, "BACKGROUND")
	track:SetPoint("LEFT", 0, 0)
	track:SetPoint("RIGHT", 0, 0)
	track:SetHeight(UI:P(2))
	track:SetTexture(UI.WHITE)
	track:SetVertexColor(UI:Color("border"))
	local thumb = slider:CreateTexture(nil, "OVERLAY")
	thumb:SetTexture(UI.WHITE)
	thumb:SetVertexColor(UI:Color("muted"))
	slider:SetThumbTexture(thumb)
	thumb:SetSize(UI:P(6), UI:P(12))
	slider:SetScript("OnEnter", function(self)
		thumb:SetVertexColor(UI:Color("accent"))
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Opacity", 1, 1, 1)
		GameTooltip:Show()
	end)
	slider:SetScript("OnLeave", function()
		thumb:SetVertexColor(UI:Color("muted"))
		GameTooltip:Hide()
	end)
	slider:Hide()
	frame.alphaSlider = slider
	function frame:ApplyAlpha(value)
		if value < 0.45 then
			value = 0.45
		elseif value > 1 then
			value = 1
		end
		self.alphaValue = value
		self:SetAlpha(value)
		for _, widget in ipairs({ self.shadow, self.titleBar, self.closeButton, self.alphaSlider }) do
			if widget then
				widget:SetAlpha(value)
			end
		end
	end
	slider:SetScript("OnValueChanged", function(_, value)
		frame:ApplyAlpha(value)
		rememberPlace(frame)
	end)
	titleText:SetPoint("RIGHT", slider, "LEFT", -UI:P(8), 0)
	titleText:SetJustifyH("LEFT")
	titleText:SetWordWrap(false)

	local px = UI:Pixel()
	local grip = CreateFrame("Button", nil, frame)
	grip:SetFrameStrata("DIALOG")
	grip:SetFrameLevel(400)
	grip:SetSize(14 * px, 12 * px)
	grip:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -px, px)
	local gripLines = {}
	local function paintGrip(hot)
		for _, tex in ipairs(gripLines) do
			if hot then
				tex:SetVertexColor(UI:Color("accent"))
			else
				tex:SetVertexColor(UI.C.muted[1], UI.C.muted[2], UI.C.muted[3], 0.35)
			end
		end
	end
	local function gripLine(length, up)
		local tex = grip:CreateTexture(nil, "OVERLAY")
		tex:SetTexture(UI.WHITE)
		tex:SetSize(length * px, px)
		tex:SetPoint("BOTTOMRIGHT", grip, "BOTTOMRIGHT", -2 * px, up * px)
		gripLines[#gripLines + 1] = tex
	end
	gripLine(9, 2)
	gripLine(6, 4)
	gripLine(3, 6)
	paintGrip(false)
	grip:SetScript("OnEnter", function(self)
		paintGrip(true)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:AddLine("Drag to resize", 1, 1, 1)
		GameTooltip:Show()
	end)
	grip:SetScript("OnLeave", function(self)
		if not frame.sizing then
			paintGrip(false)
		end
		if GameTooltip:IsOwned(self) then
			GameTooltip:Hide()
		end
	end)
	grip.Paint = paintGrip
	grip:Hide()
	frame.grip = grip
	frame.minW = width * 0.6
	frame.minH = math.max(48, height * 0.5)
	frame.maxW = 1400
	frame.maxH = 1000
	local function finishSizing(target)
		if not target.sizing then
			return
		end
		target.sizing = false
		if target.grip then
			target.grip:SetScript("OnUpdate", nil)
		end
		target:StopMovingOrSizing()
		target.userSized = true
		target.gripSized = true
		target.expandedHeight = target:GetHeight()
		pinTop(target)
		if target.grip and target.grip.Paint and not target.grip:IsMouseOver() then
			target.grip.Paint(false)
		end
	end
	grip:SetScript("OnMouseDown", function(_, button)
		if button ~= "LeftButton" then
			return
		end
		local cursorX, cursorY = GetCursorPosition()
		local scale = frame:GetEffectiveScale()
		frame.sizing = true
		frame.sizeX = cursorX / scale
		frame.sizeY = cursorY / scale
		frame.sizeW = frame:GetWidth()
		frame.sizeH = frame:GetHeight()
		grip:SetScript("OnUpdate", grip.WatchSize)
	end)
	function grip.WatchSize()
		if not frame.sizing then
			grip:SetScript("OnUpdate", nil)
			return
		end
		if not IsMouseButtonDown("LeftButton") then
			finishSizing(frame)
			return
		end
		local cursorX, cursorY = GetCursorPosition()
		local scale = frame:GetEffectiveScale()
		local nextW = frame.sizeW + (cursorX / scale - frame.sizeX)
		local nextH = frame.sizeH + (frame.sizeY - cursorY / scale)
		if nextW < frame.minW then
			nextW = frame.minW
		elseif nextW > frame.maxW then
			nextW = frame.maxW
		end
		if nextH < frame.minH then
			nextH = frame.minH
		elseif nextH > frame.maxH then
			nextH = frame.maxH
		end
		frame:SetSize(UI:Snap(nextW), UI:Snap(nextH))
	end

	local content = CreateFrame("Frame", nil, frame)
	local pad = UI:Pad()
	content:SetPoint("TOPLEFT", pad, -UI:Snap(titleBar:GetHeight() + pad))
	content:SetPoint("BOTTOMRIGHT", -pad, pad)
	frame.content = content
	frame.titleBar = titleBar

	function frame:ToggleCollapse()
		pinTop(self)
		if self.collapsed then
			self.collapsed = false
			self.content:Show()
			self:SetHeight(self.expandedHeight)
			UI:SyncGrip(self)
		else
			self.collapsed = true
			self.expandedHeight = self:GetHeight()
			self.content:Hide()
			self:SetHeight(self.titleBar:GetHeight())
			UI:SyncGrip(self)
		end
	end

	UI.windows = UI.windows or {}
	UI.windows[#UI.windows + 1] = frame
	scaleChrome(frame, UI:WindowScale())
	placeWindow(frame)
	frame:Hide()
	return frame
end

local prompt
local promptQueue = {}

-- Prompts open in the middle of the screen, sized to their text, with the
-- buttons centred under it. The first button is the main answer and is blue,
-- unless a button names its own kind.
local PROMPT_WIDTH = 320
local PROMPT_PAD = 8
local PROMPT_BUTTON_W = 90
local PROMPT_BUTTON_H = 20

local function showPrompt(title, body, buttons)
	if not prompt then
		prompt = UI:CreateWindow("OpenLoot", PROMPT_WIDTH, 96, "OpenLoot Prompt")
		prompt.noGrip = true
		prompt:SetFrameStrata("FULLSCREEN_DIALOG")
		prompt.shadow:SetFrameStrata("FULLSCREEN_DIALOG")
		prompt.titleBar:SetFrameStrata("FULLSCREEN_DIALOG")
		prompt.closeButton:SetFrameStrata("FULLSCREEN_DIALOG")
		if prompt.alphaSlider then
			prompt.alphaSlider:SetFrameStrata("FULLSCREEN_DIALOG")
		end
		prompt:SetFrameLevel(20)
		prompt.body = UI:Text(prompt.content, "OVERLAY", "GameFontHighlight", 13)
		prompt.body:SetPoint("TOP", prompt.content, "TOP", 0, -UI:P(PROMPT_PAD))
		prompt.body:SetJustifyH("CENTER")
		prompt.body:SetWordWrap(true)
		prompt.buttons = {}
		-- Closing with X (or any hide without a button) counts as dismissing:
		-- tell the asker, then show the next queued prompt. A hide caused by
		-- the whole UI hiding leaves IsShown true, so it is not a dismissal.
		prompt:HookScript("OnHide", function(self)
			if self:IsShown() then
				return
			end
			local open = self.current
			self.current = nil
			if open and open.onClose then
				open.onClose()
			end
			local nextPrompt = table.remove(promptQueue, 1)
			if nextPrompt then
				showPrompt(nextPrompt[1], nextPrompt[2], nextPrompt[3])
			end
		end)
	end
	prompt.current = buttons
	prompt:SetTitle(title)
	local contentWidth = UI:Snap(PROMPT_WIDTH) - 2 * UI:Pad()
	prompt:SetWidth(UI:Snap(PROMPT_WIDTH))
	prompt.body:SetWidth(contentWidth - 2 * UI:P(PROMPT_PAD))
	prompt.body:SetText(body)
	local textHeight = prompt.body:GetStringHeight() or UI:P(14)
	prompt:SetHeight(UI:FitHeight(UI:Snap(UI:P(PROMPT_PAD) + textHeight + UI:P(10) + UI:P(PROMPT_BUTTON_H) + UI:P(PROMPT_PAD))))
	prompt:ClearAllPoints()
	prompt:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
	local gap = UI:P(6)
	local count = #buttons
	local rowWidth = count * UI:P(PROMPT_BUTTON_W) + math.max(0, count - 1) * gap
	local startX = UI:Snap((contentWidth - rowWidth) / 2)
	for _, button in ipairs(prompt.buttons) do
		button:Hide()
	end
	local previous
	for index, entry in ipairs(buttons) do
		local button = prompt.buttons[index]
		if not button then
			button = UI:FlatButton(prompt.content, entry.text, PROMPT_BUTTON_W, PROMPT_BUTTON_H)
			prompt.buttons[index] = button
		end
		button:SetText(entry.text)
		button:SetKind(entry.kind or ((index == 1 and count > 1) and "primary" or "neutral"))
		button:SetScript("OnClick", function()
			prompt.current = nil
			if entry.onClick then
				entry.onClick()
			end
			prompt:Hide()
		end)
		button:ClearAllPoints()
		if not previous then
			button:SetPoint("BOTTOMLEFT", prompt.content, "BOTTOMLEFT", startX, UI:P(PROMPT_PAD))
		else
			button:SetPoint("LEFT", previous, "RIGHT", gap, 0)
		end
		button:Show()
		previous = button
	end
	prompt:Show()
end

function UI:Prompt(title, body, buttons)
	if prompt and prompt:IsShown() then
		promptQueue[#promptQueue + 1] = { title, body, buttons }
		return
	end
	showPrompt(title, body, buttons)
end

function UI:ItemTip(owner, link)
	if not link or link == "" then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(link)
	GameTooltip:Show()
end

function UI:NoteTip(owner, note)
	if not note or note == "" then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:AddLine("Note", 1, 1, 1)
	GameTooltip:AddLine(note, 0.9, 0.9, 0.9, true)
	GameTooltip:Show()
end

-- The item, and beside it what you wear in that slot, with the item level
-- difference under the item.
function UI:CompareTip(owner, link, ilvl, equipLoc)
	if not link or link == "" then
		return
	end
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	GameTooltip:SetHyperlink(link)
	local base, diff, first, second = OL.Items:Compare(link, ilvl, equipLoc)
	if diff then
		local red, green, blue = self:DiffColor(diff)
		local text = diff == 0 and "Same item level as equipped" or (self:DiffText(diff) .. " item level vs equipped (" .. base .. ")")
		GameTooltip:AddLine(" ")
		GameTooltip:AddLine(text, red, green, blue)
	end
	GameTooltip:Show()
	local anchor = GameTooltip
	local tips = { ShoppingTooltip1, ShoppingTooltip2 }
	local roomRight = (UIParent:GetRight() or 0) - (GameTooltip:GetRight() or 0)
	for index, equipped in ipairs({ first, second }) do
		local tip = tips[index]
		if tip and equipped then
			tip:SetOwner(GameTooltip, "ANCHOR_NONE")
			tip:ClearAllPoints()
			if roomRight > 2 * (GameTooltip:GetWidth() or 300) then
				tip:SetPoint("TOPLEFT", anchor, "TOPRIGHT", 2, 0)
			else
				tip:SetPoint("TOPRIGHT", anchor, "TOPLEFT", -2, 0)
			end
			tip:SetHyperlink(equipped)
			tip:AddLine(" ")
			tip:AddLine("Currently equipped", 0.6, 0.62, 0.68)
			tip:Show()
			anchor = tip
			self.comparing = true
		end
	end
end

function UI:HideTip()
	GameTooltip:Hide()
	if self.comparing then
		self.comparing = false
		if ShoppingTooltip1 then
			ShoppingTooltip1:Hide()
		end
		if ShoppingTooltip2 then
			ShoppingTooltip2:Hide()
		end
	end
end

function UI:ClassColor(classFile)
	local color = classFile and RAID_CLASS_COLORS[classFile]
	if not color then
		return 1, 1, 1
	end
	return color.r, color.g, color.b
end

function UI:DiffColor(diff)
	if diff == nil then
		return self:Color("faint")
	end
	if diff > 0 then
		return self:Color("good")
	end
	if diff < 0 then
		return self:Color("bad")
	end
	return self:Color("muted")
end

function UI:DiffText(diff)
	if diff == nil then
		return ""
	end
	if diff > 0 then
		return "+" .. diff
	end
	return tostring(diff)
end
