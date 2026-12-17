local OL = OpenLoot

OL.RaiderFrame = {}
local Frame = OL.RaiderFrame

local ROW_HEIGHT = 50
local ROW_INSET = 4
local CONTROL_H = 20

local ROW_BUTTONS = {
	{ id = "BIS", text = "BIS", width = 40 },
	{ id = "UPGRADE", text = "Upgrade", width = 60 },
	{ id = "OFFSPEC", text = "Offspec", width = 56 },
	{ id = "PASS", text = "Pass", width = 40 },
}

local BUTTON_TIPS = {
	BIS = "Best in slot for you.",
	UPGRADE = "An upgrade over what you wear.",
	OFFSPEC = "For your other spec.",
	PASS = "You don't want it.",
}

local CONTROL_WIDTH = 0
for index, spec in ipairs(ROW_BUTTONS) do
	CONTROL_WIDTH = CONTROL_WIDTH + spec.width
	if index > 1 then
		CONTROL_WIDTH = CONTROL_WIDTH + 4
	end
end

local ICON_COLUMN = 50
-- Both halves of a row, the gap between them, the window's margins and room
-- for the scroll bar.
local FULL_WIDTH = CONTROL_WIDTH * 2 + 2 * 4 + 24
local COMPACT_WIDTH = 2 * 4 + ICON_COLUMN + 4 + CONTROL_WIDTH + ROW_INSET + 10

local function rowStride()
	return OL.UI:Snap(OL.UI:P(ROW_HEIGHT) + OL.UI:P(2))
end

function Frame:Ensure()
	if self.frame then
		return
	end
	local ui = OL.UI
	local frame = ui:CreateWindow("OpenLoot", FULL_WIDTH, 596)
	self.frame = frame
	OL:WatchWindow(frame, "raider")
	self.rows = {}
	self.showAll = false
	self.onlyVoted = false
	self.compact = false

	-- The toolbar along the bottom: view toggles on the left, progress right.
	self.layout = ui:FlatButton(frame.content, "Compact", 64, 20)
	self.layout:SetPoint("BOTTOMLEFT", frame.content, "BOTTOMLEFT", 0, 0)
	self.layout:SetTip("Compact view", "Show only the item icons and your answers.")

	self.toggle = ui:FlatButton(frame.content, "All items", 66, 20)
	self.toggle:SetPoint("BOTTOMLEFT", self.layout, "BOTTOMRIGHT", ui:P(4), 0)
	self.toggle:SetTip("All items", "Also show items your class can't use.")

	self.voted = ui:FlatButton(frame.content, "Only voted", 78, 20)
	self.voted:SetPoint("BOTTOMLEFT", self.toggle, "BOTTOMRIGHT", ui:P(4), 0)
	self.voted:SetTip("Only voted", "Show only items you picked BIS, Upgrade or Offspec on.")

	self.progress = ui:Text(frame.content, "OVERLAY", "GameFontDisableSmall")
	self.progress:SetPoint("LEFT", self.voted, "RIGHT", ui:P(6), 0)
	self.progress:SetPoint("RIGHT", frame.content, "RIGHT", -ui:P(2), 0)
	self.progress:SetJustifyH("RIGHT")
	self.progress:SetWordWrap(false)

	local divider = ui:Separator(frame.content)
	divider:SetPoint("BOTTOMLEFT", self.layout, "TOPLEFT", 0, ui:P(3))
	divider:SetPoint("RIGHT", frame.content, "RIGHT", 0, 0)

	local scroll = ui:CreateScroll(frame.content)
	scroll:SetPoint("TOPLEFT", frame.content, "TOPLEFT", 0, 0)
	scroll:SetPoint("TOPRIGHT", frame.content, "TOPRIGHT", 0, 0)
	scroll:SetPoint("BOTTOM", self.layout, "TOP", 0, ui:P(6))
	self.scroll = scroll

	self.empty = ui:EmptyText(frame.content, "")

	self.layout:SetScript("OnClick", function()
		if not self.compact then
			self.expandedWidth = self.frame:GetWidth()
		end
		self.compact = not self.compact
		self:ShowLayoutMark()
		self:ApplyWidth()
		self:RememberView()
		self:Refresh()
	end)
	self.toggle:SetScript("OnClick", function()
		self.showAll = not self.showAll
		self.toggle:SetActive(self.showAll)
		self:RememberView()
		self:Refresh()
	end)
	self.voted:SetScript("OnClick", function()
		self.onlyVoted = not self.onlyVoted
		self.voted:SetActive(self.onlyVoted)
		self:RememberView()
		self:Refresh()
		self.scroll:SetVerticalScroll(0)
	end)
	self:ApplySavedView()
end

function Frame:RememberView()
	OL.db.windows = OL.db.windows or {}
	OL.db.windows.showAll = self.showAll and true or false
	OL.db.windows.onlyVoted = self.onlyVoted and true or false
	OL.db.windows.compact = self.compact and true or false
end

function Frame:ApplySavedView()
	local windows = OL.db and OL.db.windows
	if not windows then
		return
	end
	self.showAll = windows.showAll and true or false
	self.onlyVoted = windows.onlyVoted and true or false
	self.compact = windows.compact and true or false
	self.toggle:SetActive(self.showAll)
	self.voted:SetActive(self.onlyVoted)
	self:ShowLayoutMark()
	if self.compact then
		self.expandedWidth = self.frame:GetWidth()
		self:ApplyWidth()
	end
end

function Frame:ShowLayoutMark()
	self.layout:SetActive(self.compact)
end

function Frame:ApplyWidth()
	local frame = self.frame
	for _, row in ipairs(self.rows) do
		row.compact = self.compact
	end
	if self.compact then
		frame.layoutWidth = self.expandedWidth or FULL_WIDTH
		frame:SetWidth(OL.UI:Snap(COMPACT_WIDTH))
	else
		frame.layoutWidth = nil
		frame:SetWidth(self.expandedWidth or FULL_WIDTH)
	end
end

function Frame:Show()
	self:Ensure()
	self.frame:Show()
end

function Frame:Hide()
	if self.frame then
		self.frame:Hide()
	end
end

local function usable(item)
	return OL.Items:PlayerCanUse(item.link, item.equipLoc, item.classID, item.subClassID)
end

local function caresAbout(item)
	return item.myResponse == "BIS" or item.myResponse == "UPGRADE" or item.myResponse == "OFFSPEC"
end

local function finished(item)
	return item.awardedTo ~= nil or item.closed == "skip" or item.closed == "disenchant"
end

function Frame:ShowProgress(items)
	local open, answered = 0, 0
	for _, item in ipairs(items) do
		if (self.showAll or usable(item)) and not finished(item) then
			open = open + 1
			if item.myResponse then
				answered = answered + 1
			end
		end
	end
	if open == 0 then
		self.progress:SetText("")
	elseif answered >= open then
		self.progress:SetText("All answered")
		self.progress:SetTextColor(OL.UI:Color("good"))
	else
		self.progress:SetText(answered .. " of " .. open .. " answered")
		self.progress:SetTextColor(OL.UI:Color("muted"))
	end
end

function Frame:Refresh()
	if not self.frame or not self.frame:IsShown() or self.refreshing then
		return
	end
	self.refreshing = true
	local session = OL.Session.active
	local items = session and session.items or {}
	local visible = {}
	for index, item in ipairs(items) do
		local shown = self.showAll or usable(item)
		if shown and self.onlyVoted then
			shown = caresAbout(item)
		end
		if shown then
			visible[#visible + 1] = { index = index, item = item }
		end
	end
	if not session then
		self.empty:SetText("No loot session running.\nThe raid leader starts one with /ol run.")
	elseif self.onlyVoted then
		self.empty:SetText("No items picked yet.\nTurn off \"Only voted\" to see everything.")
	else
		self.empty:SetText("No items you can use.\nClick \"All items\" to see the rest.")
	end
	self.empty:SetShown(#visible == 0)
	self:ShowProgress(items)

	local stride = rowStride()
	local y = 0
	for rowIndex, entry in ipairs(visible) do
		local row = self.rows[rowIndex]
		if not row then
			row = self:CreateRow(self.scroll.content)
			self.rows[rowIndex] = row
		end
		row:Show()
		self:FillRow(row, entry.index, entry.item, rowIndex)
		y = OL.UI:Snap((rowIndex - 1) * stride)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
	end
	for rowIndex = #visible + 1, #self.rows do
		self.rows[rowIndex]:Hide()
	end
	local view = self.scroll:GetHeight() or 0
	local step = stride
	local overscroll = 0
	if view > step then
		overscroll = view - step
	end
	local filled = #visible > 0 and OL.UI:Snap(#visible * stride) or 0
	self.scroll.realHeight = filled
	self.scroll.content:SetHeight(math.max(1, OL.UI:Snap(filled + overscroll)))
	local maxScroll = self.scroll:GetVerticalScrollRange() or 0
	local current = OL.UI:Snap(self.scroll:GetVerticalScroll() or 0)
	if current > maxScroll then
		current = maxScroll
	end
	if current < 0 then
		current = 0
	end
	self.scroll:SetVerticalScroll(OL.UI:Snap(current))
	self.refreshing = false
end

function Frame:AtTop(row)
	local content = self.scroll and self.scroll.content
	if not content or not row then
		return false
	end
	local rowTop = row:GetTop()
	local contentTop = content:GetTop()
	if not rowTop or not contentTop then
		return self.rows[1] == row
	end
	local offset = contentTop - rowTop
	local scroll = self.scroll:GetVerticalScroll() or 0
	return offset <= scroll + 8
end

function Frame:Advance(row)
	local step = rowStride()
	local hops = 1
	local index
	for candidateIndex, candidate in ipairs(self.rows) do
		if candidate == row then
			index = candidateIndex
			break
		end
	end
	if index then
		local cursor = index + 1
		while self.rows[cursor] and self.rows[cursor]:IsShown() and self.rows[cursor].finished do
			hops = hops + 1
			cursor = cursor + 1
		end
	end
	local scroll = self.scroll
	local nextScroll = scroll:GetVerticalScroll() + step * hops
	local maxScroll = scroll:GetVerticalScrollRange()
	if nextScroll > maxScroll then
		nextScroll = maxScroll
	end
	if nextScroll < 0 then
		nextScroll = 0
	end
	scroll:SetVerticalScroll(OL.UI:Snap(nextScroll))
end

-- Save is live only while the note differs from the one already sent.
local function syncSave(row)
	local entry = row.entry
	if not entry or row.finished then
		row.save:SetEnabled(false)
		return
	end
	local text = row.noteBox:GetText() or ""
	local dirty = text ~= (entry.myNote or "")
	row.save:SetEnabled(dirty)
	row.save:SetKind(dirty and "primary" or "neutral")
end

function Frame:CreateRow(parent)
	local ui = OL.UI
	local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	row:SetHeight(ui:P(ROW_HEIGHT))
	row:SetBackdrop({ bgFile = ui.WHITE })
	row:SetBackdropColor(ui:Color("row"))
	row:SetClipsChildren(false)

	row.item = CreateFrame("Frame", nil, row)
	row.item:SetPoint("TOPLEFT", 0, 0)
	row.item:SetPoint("BOTTOMLEFT", 0, 0)
	row.item:SetClipsChildren(true)
	row:SetScript("OnSizeChanged", function(self, width)
		if not width or width <= 0 then
			return
		end
		if self.compact then
			self.item:SetWidth(ui:P(ICON_COLUMN))
		else
			self.item:SetWidth(ui:Snap(width - ui:P(CONTROL_WIDTH + ROW_INSET + 12)))
		end
	end)

	-- The icon fills the row with exactly 3 screen pixels above and below.
	-- Counted in whole pixels, so it never sits a pixel off centre.
	local px = ui:Pixel()
	local rowPx = math.floor(ui:P(ROW_HEIGHT) / px + 0.5)
	local edgePx = 3
	row.icon = ui:Icon(row.item, (rowPx - 2 * edgePx) * px)
	row.icon:SetPoint("TOPLEFT", row.item, "TOPLEFT", ui:P(4), -edgePx * px)
	-- The name and the stat line, as one block centred on the icon.
	local lineGap = ui:P(3)
	-- The name (13) is taller than the stat line (11): shift the pair down
	-- by half the difference so the block, not the gap, is centred.
	local shift = (13 - 11) / 2
	row.link = ui:Text(row.item, "OVERLAY", "GameFontHighlight", 13)
	row.link:SetPoint("BOTTOMLEFT", row.icon, "RIGHT", ui:P(6), ui:Snap(lineGap / 2 - shift))
	row.link:SetPoint("RIGHT", -ui:P(4), 0)
	row.link:SetJustifyH("LEFT")
	row.link:SetWordWrap(false)
	row.meta = ui:Text(row.item, "OVERLAY", "GameFontDisableSmall")
	row.meta:SetPoint("TOPLEFT", row.icon, "RIGHT", ui:P(6), ui:Snap(-lineGap / 2 - shift))
	row.meta:SetPoint("RIGHT", -ui:P(4), 0)
	row.meta:SetJustifyH("LEFT")
	row.meta:SetWordWrap(false)

	row.controls = CreateFrame("Frame", nil, row)
	row.controls:SetPoint("TOPRIGHT", -ui:P(ROW_INSET), 0)
	row.controls:SetPoint("BOTTOMRIGHT", -ui:P(ROW_INSET), 0)

	row.buttons = {}
	local gap = ui:P(4)
	local top = ui:P(ROW_INSET)
	local x = 0
	local used = 0
	for _, spec in ipairs(ROW_BUTTONS) do
		local buttonWidth = ui:P(spec.width)
		local button = ui:FlatButton(row.controls, spec.text, spec.width, CONTROL_H)
		button:SetKind("tint", ui:ResponseColor(spec.id))
		button:SetTip(spec.text, BUTTON_TIPS[spec.id])
		button.responseId = spec.id
		button:SetPoint("TOPLEFT", row.controls, "TOPLEFT", x, -top)
		row.buttons[#row.buttons + 1] = button
		x = x + buttonWidth + gap
		used = used + buttonWidth
	end
	if #ROW_BUTTONS > 1 then
		used = used + gap * (#ROW_BUTTONS - 1)
	end
	row.controls:SetWidth(used)

	-- Once answered: the pick as a coloured label, and a way to change it.
	row.choice = ui:Pill(row.controls, CONTROL_H)
	row.choice:SetPoint("TOPLEFT", row.controls, "TOPLEFT", 0, -top)
	row.choice:Hide()
	row.back = ui:FlatButton(row.controls, "Change", 58, CONTROL_H, "ghost")
	row.back:SetPoint("LEFT", row.choice, "RIGHT", gap, 0)
	row.back:SetTip("Change your answer")
	row.back:Hide()

	row.save = ui:FlatButton(row.controls, "Save", 46, CONTROL_H)
	row.save:SetPoint("BOTTOMRIGHT", row.controls, "BOTTOMRIGHT", 0, top)
	row.save:SetTip("Save note", "Or press Enter in the note.")
	row.noteFrame = ui:EditBox(row.controls, "Add a note (optional)", 80)
	row.noteFrame:SetHeight(ui:P(CONTROL_H))
	row.noteFrame:SetPoint("BOTTOMLEFT", row.controls, "BOTTOMLEFT", 0, top)
	row.noteFrame:SetPoint("BOTTOMRIGHT", row.save, "BOTTOMLEFT", -gap, 0)
	row.noteBox = row.noteFrame.box

	local function compareTip(owner)
		local entry = row.entry
		if entry then
			OL.UI:CompareTip(owner, row.linkText, entry.ilvl, entry.equipLoc)
		end
	end
	row.icon:EnableMouse(true)
	row.icon:SetScript("OnEnter", compareTip)
	row.icon:SetScript("OnLeave", function()
		OL.UI:HideTip()
	end)
	-- The name and details show the same tooltip as the icon.
	row.linkHit = CreateFrame("Button", nil, row.item)
	row.linkHit:SetPoint("TOPLEFT", row.link, "TOPLEFT", 0, 0)
	row.linkHit:SetPoint("BOTTOMRIGHT", row.meta, "BOTTOMRIGHT", 0, 0)
	row.linkHit:SetScript("OnEnter", compareTip)
	row.linkHit:SetScript("OnLeave", function()
		OL.UI:HideTip()
	end)
	-- Shift-click puts the item link in chat, like anywhere else in WoW.
	local function linkClick()
		if IsModifiedClick and IsModifiedClick("CHATLINK") and row.linkText then
			ChatEdit_InsertLink(row.linkText)
		end
	end
	row.icon:SetScript("OnClick", linkClick)
	row.linkHit:SetScript("OnClick", linkClick)
	for _, button in ipairs(row.buttons) do
		button:SetScript("OnClick", function()
			local atTop = self:AtTop(row)
			OL.Session:SetResponse(row.index, button.responseId, row.entry.myNote)
			if atTop then
				self:Advance(row)
			end
		end)
	end
	row.back:SetScript("OnClick", function()
		OL.Session:ClearResponse(row.index)
	end)
	row.save:SetScript("OnClick", function()
		row.noteBox:ClearFocus()
		OL.Session:SetResponse(row.index, row.entry.myResponse, row.noteBox:GetText())
	end)
	row.noteBox:SetScript("OnEnterPressed", function(edit)
		edit:ClearFocus()
		if row.finished then
			return
		end
		OL.Session:SetResponse(row.index, row.entry.myResponse, edit:GetText())
	end)
	-- Escape drops an unsaved edit.
	row.noteBox:SetScript("OnEscapePressed", function(edit)
		edit:SetText(row.entry and row.entry.myNote or "")
		edit:ClearFocus()
	end)
	row.noteBox:HookScript("OnTextChanged", function()
		syncSave(row)
	end)
	return row
end

function Frame:FillRow(row, index, item, position)
	local ui = OL.UI
	row.linkText = item.link
	row.icon:SetIcon(item.texture)
	row.icon:SetQuality(item.link)
	row:SetBackdropColor(unpack(ui:Zebra(position or 1)))
	row.compact = self.compact
	row.link:SetShown(not self.compact)
	row.meta:SetShown(not self.compact)
	row.link:SetText(item.link)
	row.meta:SetText(OL.Items:RowMeta(item))
	local awarded = item.awardedTo ~= nil
	local closed = item.closed == "skip" or item.closed == "disenchant"
	row.finished = awarded or closed
	row.index = index
	row.entry = item
	local locked = item.myResponse ~= nil and not awarded and not closed
	for _, button in ipairs(row.buttons) do
		button:SetShown(not locked and not awarded and not closed)
		button:SetEnabled(not awarded and not closed)
	end
	row.choice:SetShown(locked or awarded or closed)
	if item.closed == "disenchant" then
		row.choice:Set("Disenchanted", ui:Color("disenchant"))
	elseif item.closed == "skip" then
		row.choice:Set("Skipped", ui:Color("faint"))
	elseif awarded then
		local winner = OL:ShortName(item.awardedTo or "")
		if winner ~= "" and winner == OL:Me() then
			row.choice:Set("You won this", ui:Color("good"))
		else
			row.choice:Set("Awarded to " .. winner, ui:Color("good"))
		end
	else
		row.choice:Set(OL:ResponseText(item.myResponse), ui:ResponseColor(item.myResponse))
	end
	row.back:SetShown(locked)
	-- A settled item steps back so open ones stand out.
	row:SetAlpha(row.finished and 0.6 or 1)
	row.noteFrame:SetEnabled(not awarded and not closed)
	row.save:SetShown(not awarded and not closed)
	if not row.noteBox:HasFocus() then
		row.noteBox:SetText(item.myNote or "")
	end
	row.noteFrame:SyncHint()
	syncSave(row)
	local height = ui:P(ROW_HEIGHT)
	row:SetHeight(height)
	return height
end

