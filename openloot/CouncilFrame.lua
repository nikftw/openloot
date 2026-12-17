local OL = OpenLoot

OL.CouncilFrame = {}
local Frame = OL.CouncilFrame

local RESPONSE_ORDER = {
	BIS = 1,
	UPGRADE = 2,
	OFFSPEC = 3,
}

local function noteOrder(note)
	local text = tostring(note or ""):lower():match("^%s*(.-)%s*$") or ""
	if text == "main" then
		return 0
	end
	local clone = text:match("^clone%s*(%d+)$")
	if clone then
		return tonumber(clone)
	end
	return 1000
end

local function byRank(a, b)
	if a.pass ~= b.pass then
		return not a.pass
	end
	if a.group ~= b.group then
		return a.group < b.group
	end
	if a.rank ~= b.rank then
		return a.rank < b.rank
	end
	return a.lower < b.lower
end

local function hideTip()
	OL.UI:HideTip()
end

local ROW_H = 22
local HEAD_H = 36
local ICON_SIZE = 36
local ICONS_PER_COLUMN = 10

local COLS = {
	{ key = "name", label = "Name", width = 124 },
	{ key = "rank", label = "Rank", width = 84 },
	{ key = "officerNote", label = "Officer note", width = 68 },
	{ key = "response", label = "Response", width = 64 },
	{ key = "playerNote", label = "", width = 20 },
	{ key = "slotIlvl", label = "iLvl", width = 32 },
	{ key = "diff", label = "+/-", width = 34 },
	{ key = "s1", label = "Gear", width = 22 },
	{ key = "s2", label = "", width = 22 },
	{ key = "votes", label = "Votes", width = 38 },
}

-- Columns a click on the header sorts by. Numbers sort highest first; an
-- empty value always goes last. Response is the default order (BIS first,
-- passes last, mains before clones), so clicking it goes back to that.
local SORTS = {
	name = { get = function(entry) return entry.lower end },
	rank = { get = function(entry) return entry.rankIndex end },
	officerNote = { get = function(entry) return entry.group end },
	slotIlvl = { get = function(entry) return entry.ilvl end, desc = true },
	diff = { get = function(entry) return entry.diff end, desc = true },
	votes = { get = function(entry) return entry.votes end, desc = true },
}

local UP_ARROW = " \226\134\145"
local DOWN_ARROW = " \226\134\147"

local function sorter(key, desc)
	local get = SORTS[key].get
	return function(a, b)
		local x, y = get(a), get(b)
		if x == nil and y ~= nil then
			return false
		end
		if y == nil and x ~= nil then
			return true
		end
		if x ~= nil and x ~= y then
			if desc then
				return x > y
			end
			return x < y
		end
		return byRank(a, b)
	end
end

local function walkCols(apply)
	local x = 0
	local gap = OL.UI:P(4)
	for _, col in ipairs(COLS) do
		local width = OL.UI:P(col.width)
		apply(col, gap + x, width)
		x = x + width + gap
	end
end

-- The width the window needs: the icon column, then a row of every column
-- and, after a small gap, the hovered row's Vote and Award buttons, plus
-- room for the scroll bar. No more, so the buttons sit next to Votes.
local ACTIONS = 116
local SCROLL_ROOM = 10
local PANE_GAP = 6

function Frame:WantWidth(iconWidth)
	local columnsEnd = 0
	walkCols(function(_, left, width)
		columnsEnd = left + width
	end)
	local ui = OL.UI
	local row = columnsEnd + ui:P(12) + ui:P(ACTIONS) + ui:P(4)
	return ui:Snap(iconWidth + ui:P(PANE_GAP) + row + ui:P(SCROLL_ROOM) + 2 * ui:Pad())
end

local function iconStep()
	return OL.UI:Snap(OL.UI:P(ICON_SIZE) + 3 * OL.UI:Pixel())
end

function Frame:Ensure()
	if self.frame then
		return
	end
	local ui = OL.UI
	local frame = ui:CreateWindow("OpenLoot Council", 800, 430)
	if not frame.gripSized then
		-- Tall enough for one full column of item icons.
		local height = ui:FitHeight(ICONS_PER_COLUMN * iconStep() - 3 * ui:Pixel())
		frame:SetHeight(height)
		frame.expandedHeight = height
	end
	frame.CloseAction = function()
		if OL.Demo:IsOn() then
			OL.Demo:Stop()
			return
		end
		if UnitIsGroupLeader("player") and OL.Session and OL.Session:IsActive() then
			OL.Session:End()
		end
	end
	self.frame = frame
	OL:WatchWindow(frame, "council")
	self.selected = 1
	self.icons = {}
	self.rows = {}

	self.iconPane = CreateFrame("Frame", nil, frame.content)
	self.iconPane:SetPoint("TOPLEFT", 0, 0)
	self.iconPane:SetPoint("BOTTOMLEFT", 0, 0)
	self.iconPane:SetWidth(40)
	self.iconPane:SetFrameLevel(frame:GetFrameLevel() + 20)

	self.main = CreateFrame("Frame", nil, frame.content)
	self.main:SetPoint("TOPLEFT", self.iconPane, "TOPRIGHT", ui:P(PANE_GAP), 0)
	self.main:SetPoint("BOTTOMRIGHT", 0, 0)

	-- The selected item: icon, name, details, and what can be done with it.
	self.itemIcon = ui:Icon(self.main, 32)
	self.itemIcon:SetPoint("TOPLEFT", 0, -ui:P(2))
	self.itemIcon:EnableMouse(true)
	self.itemIcon:SetScript("OnEnter", function(icon)
		OL.UI:ItemTip(icon, icon.link)
	end)
	self.itemIcon:SetScript("OnLeave", hideTip)

	self.disenchant = ui:FlatButton(self.main, "Disenchant", 80, 20)
	self.disenchant:SetKind("tint", ui:Color("disenchant"))
	self.disenchant:SetPoint("TOPRIGHT", 0, -ui:P(7))
	self.disenchant:SetTip("Disenchant", "Nobody gets it: it goes to the enchanter.")
	self.skip = ui:FlatButton(self.main, "Skip", 50, 20)
	self.skip:SetPoint("RIGHT", self.disenchant, "LEFT", -ui:P(6), 0)
	self.skip:SetTip("Skip", "Close this item without awarding it.")
	self.skip:SetScript("OnClick", function()
		OL.Session:Close(self.selected, "skip")
	end)
	self.disenchant:SetScript("OnClick", function()
		OL.Session:Close(self.selected, "disenchant")
	end)
	-- A settled item: put it back up for a new award, skip or disenchant.
	self.reopen = ui:FlatButton(self.main, "Reopen", 64, 20)
	self.reopen:SetPoint("TOPRIGHT", 0, -ui:P(7))
	self.reopen:SetTip("Reopen", "Put this item back up for a new decision.")
	self.reopen:SetScript("OnClick", function()
		OL.Session:ReopenItem(self.selected)
	end)
	self.status = ui:Pill(self.main, 20)
	self.status:SetPoint("RIGHT", self.reopen, "LEFT", -ui:P(6), 0)
	self.status:Hide()

	self.itemText = ui:Text(self.main, "OVERLAY", "GameFontHighlight", 14)
	self.itemText:SetJustifyH("LEFT")
	self.itemText:SetWordWrap(false)
	self.itemIlvl = ui:Text(self.main, "OVERLAY", "GameFontDisableSmall")
	self.itemIlvl:SetPoint("TOPLEFT", self.itemIcon, "TOPRIGHT", ui:P(8), -ui:P(19))
	self.itemIlvl:SetPoint("RIGHT", self.main, "RIGHT", 0, 0)
	self.itemIlvl:SetJustifyH("LEFT")
	self.itemIlvl:SetWordWrap(false)

	-- Column titles, with a line under them.
	self.header = CreateFrame("Frame", nil, self.main)
	self.header:SetPoint("TOPLEFT", 0, -ui:P(HEAD_H + 3))
	self.header:SetPoint("TOPRIGHT", 0, -ui:P(HEAD_H + 3))
	self.header:SetHeight(ui:P(18))
	self.headerLabels = {}
	walkCols(function(col, left, width)
		local hit = CreateFrame("Button", nil, self.header)
		hit:SetPoint("LEFT", self.header, "LEFT", left, 0)
		hit:SetSize(width, ui:P(18))
		local label = ui:Text(hit, "OVERLAY", "GameFontDisableSmall", 11)
		label:SetPoint("LEFT", 0, 0)
		label:SetWidth(width + ui:P(20))
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		label:SetText(col.label)
		self.headerLabels[col.key] = label
		if SORTS[col.key] or col.key == "response" then
			hit:SetScript("OnClick", function()
				self:SortBy(col.key)
			end)
			hit:SetScript("OnEnter", function()
				label:SetTextColor(ui:Color("text"))
				GameTooltip:SetOwner(hit, "ANCHOR_TOP")
				GameTooltip:AddLine("Sort by " .. (col.label ~= "" and col.label or col.key), 1, 1, 1)
				if col.key == "response" then
					GameTooltip:AddLine("The default order: BIS first, passes last.", 0.75, 0.78, 0.84, true)
				else
					GameTooltip:AddLine("Click again to reverse, a third time for the default order.", 0.75, 0.78, 0.84, true)
				end
				GameTooltip:Show()
			end)
			hit:SetScript("OnLeave", function()
				self:PaintHeader()
				GameTooltip:Hide()
			end)
		end
	end)
	self:PaintHeader()
	local line = ui:Separator(self.header, ui.C.border[1], ui.C.border[2], ui.C.border[3], 1)
	line:SetPoint("BOTTOMLEFT", 0, 0)
	line:SetPoint("BOTTOMRIGHT", 0, 0)

	local scroll = ui:CreateScroll(self.main)
	scroll:SetPoint("TOPLEFT", self.header, "BOTTOMLEFT", 0, -ui:P(2))
	scroll:SetPoint("BOTTOMRIGHT", 0, 0)
	local wheel = scroll:GetScript("OnMouseWheel")
	scroll:SetScript("OnMouseWheel", function(selfScroll, delta)
		if wheel then
			wheel(selfScroll, delta)
		end
		Frame:ReleaseHover()
	end)
	self.scroll = scroll

	self.empty = ui:EmptyText(self.main, "")
	self.empty:ClearAllPoints()
	self.empty:SetPoint("TOP", self.header, "BOTTOM", 0, -ui:P(40))
end

-- First click sorts a column, the second reverses it, the third goes back to
-- the default order.
function Frame:SortBy(key)
	local spec = SORTS[key]
	if not spec then
		self.sortKey = nil
	elseif self.sortKey ~= key then
		self.sortKey = key
		self.sortDesc = spec.desc and true or false
	elseif self.sortDesc == (spec.desc and true or false) then
		self.sortDesc = not self.sortDesc
	else
		self.sortKey = nil
	end
	self:PaintHeader()
	self:Refresh()
end

function Frame:PaintHeader()
	local ui = OL.UI
	for _, col in ipairs(COLS) do
		local label = self.headerLabels and self.headerLabels[col.key]
		if label then
			local active = (self.sortKey == col.key) or (not self.sortKey and col.key == "response")
			local text = col.label
			if self.sortKey == col.key then
				text = text .. (self.sortDesc and DOWN_ARROW or UP_ARROW)
			end
			label:SetText(text)
			label:SetTextColor(ui:Color(active and "accent" or "muted"))
		end
	end
end

function Frame:ClearRowHover(row)
	local base = row.baseColor or OL.UI.C.row
	row:SetBackdropColor(base[1], base[2], base[3], base[4] or 1)
	if row.actions then
		row.actions:Hide()
	end
end

function Frame:HoverRow(row)
	for _, other in ipairs(self.rows) do
		if other ~= row then
			self:ClearRowHover(other)
		end
	end
	if not row then
		return
	end
	row:SetBackdropColor(OL.UI:Color("hover"))
	if not row.actions then
		return
	end
	local winner = row.item and row.item.awardedTo
	if row.awarded and winner == row.short then
		row.actions:Hide()
		return
	end
	local votes = row.actions.vote
	votes:SetShown(not row.awarded)
	local mine = row.item and row.item.ballots and row.item.ballots[OL:Me()] == row.short
	votes:SetText(mine and "Voted" or "Vote")
	votes:SetActive(mine)
	votes:SetTip(mine and "Take back your vote" or "Vote for " .. (row.short or ""))
	local award = row.actions.award
	award:SetText(row.awarded and "Reassign" or "Award")
	award:SetWidth(OL.UI:P(row.awarded and 68 or 58))
	award:SetTip(row.awarded and ("Give it to " .. (row.short or "") .. " instead") or ("Give it to " .. (row.short or "")))
	row.actions:Show()
end

function Frame:QueueHoverCheck(row)
	if row.hoverTimer then
		row.hoverTimer:Cancel()
		row.hoverTimer = nil
	end
	row.hoverTimer = C_Timer.NewTimer(0, function()
		row.hoverTimer = nil
		if row:IsShown() and row:IsMouseOver() then
			self:HoverRow(row)
		else
			self:ClearRowHover(row)
		end
	end)
end

function Frame:ReleaseHover()
	for _, row in ipairs(self.rows) do
		if row.hoverTimer then
			row.hoverTimer:Cancel()
			row.hoverTimer = nil
		end
		self:ClearRowHover(row)
	end
end

function Frame:Show()
	self:Ensure()
	self.frame:Show()
	self:Refresh()
end

function Frame:Hide()
	if self.frame then
		self.frame:Hide()
	end
end

-- What a settled item went to, short enough for the band under its icon.
local function settledLabel(item)
	if item.awardedTo then
		return OL:ShortName(item.awardedTo)
	end
	if item.closed == "disenchant" then
		return "DE"
	end
	return "Skip"
end

function Frame:Refresh()
	if not self.frame or not self.frame:IsShown() then
		return
	end
	local ui = OL.UI
	local session = OL.Session.active
	local items = session and session.items or {}
	local count = #items
	if self.selected > count then
		self.selected = 1
	end
	local cols = math.max(1, math.ceil(math.max(count, 1) / ICONS_PER_COLUMN))
	local iconSize = ui:P(ICON_SIZE)
	local colStep = ui:P(ICON_SIZE + 4)
	local rowStep = iconStep()
	local iconWidth = (cols - 1) * colStep + iconSize
	self.iconPane:SetWidth(iconWidth)
	if not self.frame.collapsed then
		-- Columns have fixed widths, so any extra width is empty space between
		-- Votes and the buttons: the width always fits. Height stays resizable.
		local want = self:WantWidth(iconWidth)
		if math.abs(self.frame:GetWidth() - want) > 0.5 then
			self.frame:SetWidth(want)
		end
		self.frame.expandedHeight = self.frame:GetHeight()
	end

	local roster = OL.Session:Roster()
	local total = #roster
	for index = 1, count do
		local button = self.icons[index]
		if not button then
			button = self:CreateIcon()
			self.icons[index] = button
		end
		local item = items[index]
		local col = math.floor((index - 1) / ICONS_PER_COLUMN)
		local row = (index - 1) % ICONS_PER_COLUMN
		button:ClearAllPoints()
		button:SetPoint("TOPLEFT", self.iconPane, "TOPLEFT", col * colStep, -row * rowStep)
		button:SetIcon(item.texture)
		local responded = 0
		for _, member in ipairs(roster) do
			local vote = item.votes[member.short]
			if vote and vote.response and vote.response ~= "" then
				responded = responded + 1
			end
		end
		local done = item.awardedTo or item.closed
		local complete = total > 0 and responded >= total
		button:Paint(index == self.selected, done, complete, item)
		if done then
			button.count:SetText(settledLabel(item))
		else
			button.count:SetText(responded .. "/" .. total)
		end
		button.index = index
		button.link = item.link
		button:Show()
	end
	for index = count + 1, #self.icons do
		self.icons[index]:Hide()
	end

	local item = items[self.selected]
	local open = item and not item.awardedTo and not item.closed
	self.skip:SetShown(open and true or false)
	self.disenchant:SetShown(open and true or false)
	self.reopen:SetShown(item and not open and true or false)
	self.itemIcon:SetShown(item and true or false)
	self.itemIlvl:SetShown(item and true or false)
	self.header:SetShown(item and true or false)
	if item then
		self.itemIcon:SetIcon(item.texture)
		self.itemIcon:SetQuality(item.link)
		self.itemIcon.link = item.link
	end
	self:ShowStatus(item, open)
	self.itemText:ClearAllPoints()
	if item then
		self.itemText:SetPoint("TOPLEFT", self.itemIcon, "TOPRIGHT", ui:P(8), -ui:P(2))
	else
		self.itemText:SetPoint("TOPLEFT", self.main, "TOPLEFT", 0, -ui:P(10))
	end
	if open then
		self.itemText:SetPoint("RIGHT", self.skip, "LEFT", -ui:P(8), 0)
	elseif item then
		self.itemText:SetPoint("RIGHT", self.status, "LEFT", -ui:P(8), 0)
	else
		self.itemText:SetPoint("RIGHT", self.main, "RIGHT", 0, 0)
	end
	self.itemText:SetText(item and item.link or "")
	self.itemIlvl:SetText(item and OL.Items:RowMeta(item) or "")
	if not session then
		self.empty:SetText("No loot session running.\nThe raid leader starts one with /ol run.")
	else
		self.empty:SetText("No items in this session.")
	end
	self.empty:SetShown(not item)
	self:FillRoster(item, item and roster or {})
end

-- The settled item's outcome, as a coloured label by Reopen.
function Frame:ShowStatus(item, open)
	local ui = OL.UI
	if not item or open then
		self.status:Hide()
		return
	end
	if item.awardedTo then
		local winner = OL:ShortName(item.awardedTo)
		local vote = item.votes and item.votes[winner]
		local text = "Awarded to " .. winner
		if vote and vote.response and vote.response ~= "" then
			text = text .. " \194\183 " .. OL:ResponseText(vote.response)
		end
		self.status:Set(text, ui:Color("good"))
	elseif item.closed == "disenchant" then
		self.status:Set("Disenchanted", ui:Color("disenchant"))
	else
		self.status:Set("Skipped", ui:Color("muted"))
	end
	self.status:Show()
end

function Frame:AdvanceFrom(index)
	local items = OL.Session.active and OL.Session.active.items or {}
	if self.selected == index then
		local nextIndex = index + 1
		while items[nextIndex] and (items[nextIndex].awardedTo or items[nextIndex].closed) do
			nextIndex = nextIndex + 1
		end
		if items[nextIndex] then
			self.selected = nextIndex
		end
	end
end

local function iconClick(button)
	Frame.selected = button.index
	Frame:Refresh()
end

local function iconEnter(button)
	button.hot = true
	button:Repaint()
	OL.UI:ItemTip(button, button.link)
end

local function iconLeave(button)
	button.hot = false
	button:Repaint()
	hideTip()
end

-- An item in the left column: its icon with a band along the bottom that
-- shows how many raiders answered, or who got it. The selected item has a
-- blue frame; settled items go grey with a green band; items everyone
-- answered get a blue band.
function Frame:CreateIcon()
	local ui = OL.UI
	local button = ui:Icon(self.iconPane, ICON_SIZE)
	button:EnableMouse(true)
	button:SetScript("OnClick", iconClick)
	button:SetScript("OnEnter", iconEnter)
	button:SetScript("OnLeave", iconLeave)
	local tint = button:CreateTexture(nil, "OVERLAY")
	tint:SetDrawLayer("OVERLAY", 0)
	tint:SetAllPoints()
	tint:SetTexture(ui.WHITE)
	tint:Hide()
	button.tint = tint
	local band = button:CreateTexture(nil, "OVERLAY")
	band:SetDrawLayer("OVERLAY", 1)
	band:SetTexture(ui.WHITE)
	band:SetPoint("BOTTOMLEFT", 0, 0)
	band:SetPoint("BOTTOMRIGHT", 0, 0)
	band:SetHeight(ui:P(12))
	button.band = band
	button.count = ui:Text(button, "OVERLAY", "GameFontHighlightSmall", 9)
	button.count:SetDrawLayer("OVERLAY", 2)
	button.count:SetPoint("BOTTOMLEFT", band, "BOTTOMLEFT", ui:P(1), 0)
	button.count:SetPoint("TOPRIGHT", band, "TOPRIGHT", -ui:P(1), 0)
	button.count:SetJustifyH("CENTER")
	button.count:SetWordWrap(false)
	function button:Paint(selected, done, complete, item)
		self.selectedState = selected
		self.doneState = done and true or false
		self.completeState = complete
		self.itemLink = item and item.link
		self:Repaint()
	end
	function button:Repaint()
		local C = OL.UI.C
		self.texture:SetDesaturated(self.doneState and true or false)
		if self.doneState then
			self.tint:SetVertexColor(0, 0, 0, 0.35)
			self.tint:Show()
			self.band:SetVertexColor(0.08, 0.30, 0.15, 0.92)
			self.count:SetTextColor(0.75, 1, 0.8)
		elseif self.completeState then
			self.tint:Hide()
			self.band:SetVertexColor(0.10, 0.25, 0.48, 0.92)
			self.count:SetTextColor(1, 1, 1)
		else
			self.tint:Hide()
			self.band:SetVertexColor(0, 0, 0, 0.72)
			self.count:SetTextColor(0.85, 0.87, 0.9)
		end
		if self.selectedState then
			OL.UI:Hairline(self, C.accent[1], C.accent[2], C.accent[3], 1, 2)
		elseif self.hot then
			OL.UI:Hairline(self, 0.75, 0.78, 0.85, 1, 1)
		else
			self:SetQuality(self.itemLink, 1)
		end
	end
	return button
end

local sorted = {}

function Frame:FillRoster(item, shared)
	wipe(sorted)
	local roster = sorted
	if item then
		local ballots = {}
		for _, choice in pairs(item.ballots or {}) do
			ballots[choice] = (ballots[choice] or 0) + 1
		end
		for index, member in ipairs(shared) do
			local vote = item.votes[member.short]
			local response = vote and vote.response or nil
			local info = OL.Council:Info(member.name)
			local ilvl = vote and vote.slotIlvl or nil
			sorted[index] = {
				name = member.name,
				short = member.short,
				classFile = member.classFile,
				pass = response == "PASS",
				group = noteOrder(info and info.officerNote or ""),
				rank = RESPONSE_ORDER[response] or 4,
				lower = member.short:lower(),
				rankIndex = info and info.rankIndex or nil,
				ilvl = ilvl,
				diff = ilvl and item.ilvl and item.ilvl > 0 and (item.ilvl - ilvl) or nil,
				votes = ballots[member.short],
			}
		end
		if self.sortKey and SORTS[self.sortKey] then
			table.sort(sorted, sorter(self.sortKey, self.sortDesc))
		else
			table.sort(sorted, byRank)
		end
	end
	local session = OL.Session.active
	self.wins = OL.History:SessionCounts(session and session.id)
	local done = item and (item.awardedTo ~= nil or item.closed ~= nil) or false
	local mine = OL:Me()
	local y = 0
	for rowIndex, member in ipairs(roster) do
		local row = self.rows[rowIndex]
		if not row then
			row = self:CreateRow(self.scroll.content)
			self.rows[rowIndex] = row
		end
		self:FillRow(row, member, item, mine, rowIndex)
		row.awarded = done
		if done and row.short == item.awardedTo then
			row.actions:Hide()
		end
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
		row:Show()
		-- Still hovered: redraw its buttons for the new state (Vote/Voted).
		if row.actions:IsShown() then
			self:HoverRow(row)
		end
		y = y + OL.UI:P(ROW_H)
	end
	for rowIndex = #roster + 1, #self.rows do
		self:ClearRowHover(self.rows[rowIndex])
		self.rows[rowIndex]:Hide()
	end
	self.scroll.content:SetHeight(math.max(1, y))
end

local function rowOf(widget)
	while widget and not widget.isCouncilRow do
		widget = widget:GetParent()
	end
	return widget
end

local function rowEnter(widget)
	Frame:HoverRow(rowOf(widget))
end

local function rowLeave(widget)
	Frame:QueueHoverCheck(rowOf(widget))
end

local function tipLeave(widget)
	OL.UI:HideTip()
	Frame:QueueHoverCheck(rowOf(widget))
end

local function noteEnter(cell)
	local row = rowOf(cell)
	OL.UI:NoteTip(cell, row.note)
	Frame:HoverRow(row)
end

local function votesEnter(cell)
	local row = rowOf(cell)
	Frame:HoverRow(row)
	if not row.voters then
		return
	end
	GameTooltip:SetOwner(cell, "ANCHOR_RIGHT")
	GameTooltip:AddLine("Votes", 1, 1, 1)
	GameTooltip:AddLine(row.voters, 0.9, 0.9, 0.9, true)
	GameTooltip:Show()
end

-- Hovering a name: who it is and what OpenLoot has given them so far.
local function nameEnter(cell)
	local row = rowOf(cell)
	Frame:HoverRow(row)
	Frame:PlayerTip(cell, row)
end

local function gearEnter(icon)
	OL.UI:ItemTip(icon, icon.link)
	Frame:HoverRow(rowOf(icon))
end

local function voteClick(button)
	OL.Session:CastBallot(Frame.selected, rowOf(button).short)
end

local function awardClick(button)
	OL.Session:Award(Frame.selected, rowOf(button).short)
end

-- A small speech bubble, drawn from two squares, for a raider's note.
local function noteBubble(cell)
	local ui = OL.UI
	local body = ui:Strip(cell, "ARTWORK", ui:Color("accent"))
	body:SetSize(ui:P(13), ui:P(9))
	body:SetPoint("LEFT", ui:P(2), ui:P(2))
	local tail = ui:Strip(cell, "ARTWORK", ui:Color("accent"))
	tail:SetSize(ui:P(4), ui:P(3))
	tail:SetPoint("TOPLEFT", body, "BOTTOMLEFT", ui:P(2), 0)
	local dots = ui:Text(cell, "OVERLAY", "GameFontHighlightSmall", 10)
	dots:SetPoint("CENTER", body, "CENTER", 0, ui:P(2))
	dots:SetText("...")
	dots:SetTextColor(0.05, 0.1, 0.2)
	dots:SetShadowOffset(0, 0)
	return { body, tail, dots }
end

function Frame:CreateRow(parent)
	local ui = OL.UI
	local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	row.isCouncilRow = true
	row:SetHeight(ui:P(ROW_H))
	row:SetBackdrop({ bgFile = ui.WHITE })
	row:SetBackdropColor(ui:Color("row"))
	row:EnableMouse(true)
	-- The winner's row gets a green strip on its left edge.
	row.stripe = ui:Strip(row, "ARTWORK", ui:Color("good"))
	row.stripe:SetPoint("TOPLEFT", 0, 0)
	row.stripe:SetPoint("BOTTOMLEFT", 0, 0)
	row.stripe:SetWidth(ui:P(3))
	row.stripe:Hide()
	row.cells = {}
	walkCols(function(col, left, width)
		local cell = CreateFrame("Frame", nil, row)
		cell:SetPoint("LEFT", row, "LEFT", left, 0)
		cell:SetSize(width, ui:P(ROW_H))
		cell:SetClipsChildren(true)
		cell:EnableMouse(col.key == "playerNote" or col.key == "votes" or col.key == "name")
		if col.key == "name" then
			cell:SetScript("OnEnter", nameEnter)
			cell:SetScript("OnLeave", tipLeave)
		end
		if col.key == "playerNote" then
			cell.bubble = noteBubble(cell)
			cell:SetScript("OnEnter", noteEnter)
			cell:SetScript("OnLeave", tipLeave)
		elseif col.key == "s1" or col.key == "s2" then
			cell.icon = ui:Icon(cell, 18)
			cell.icon:SetPoint("LEFT", 0, 0)
			cell.icon:SetScript("OnEnter", gearEnter)
			cell.icon:SetScript("OnLeave", tipLeave)
		else
			cell.text = ui:Text(cell, "OVERLAY", "GameFontHighlightSmall")
			cell.text:SetPoint("TOPLEFT", ui:P(col.key == "name" and 4 or 0), 0)
			cell.text:SetPoint("BOTTOMRIGHT", 0, 0)
			cell.text:SetJustifyH("LEFT")
			cell.text:SetWordWrap(false)
		end
		if col.key == "votes" then
			cell:SetScript("OnEnter", votesEnter)
			cell:SetScript("OnLeave", tipLeave)
		end
		row.cells[col.key] = cell
	end)
	row.cells.rank.text:SetTextColor(ui:Color("muted"))
	row.cells.officerNote.text:SetTextColor(ui:Color("muted"))
	row.cells.slotIlvl.text:SetTextColor(ui:Color("muted"))
	row.actions = CreateFrame("Frame", nil, row)
	row.actions:SetSize(ui:P(ACTIONS), ui:P(20))
	row.actions:SetPoint("RIGHT", -ui:P(4), 0)
	row.actions.award = ui:FlatButton(row.actions, "Award", 58, 18, "success")
	row.actions.award:SetPoint("RIGHT", row.actions, "RIGHT", 0, 0)
	row.actions.award:SetScript("OnClick", awardClick)
	row.actions.vote = ui:FlatButton(row.actions, "Vote", 50, 18)
	row.actions.vote:SetPoint("RIGHT", row.actions.award, "LEFT", -ui:P(4), 0)
	row.actions.vote:SetScript("OnClick", voteClick)
	row.actions:EnableMouse(true)
	row.actions:Hide()
	row:SetScript("OnEnter", rowEnter)
	row:SetScript("OnLeave", rowLeave)
	row.actions:SetScript("OnEnter", rowEnter)
	row.actions:SetScript("OnLeave", rowLeave)
	row.actions.vote:HookScript("OnEnter", rowEnter)
	row.actions.vote:HookScript("OnLeave", rowLeave)
	row.actions.award:HookScript("OnEnter", rowEnter)
	row.actions.award:HookScript("OnLeave", rowLeave)
	return row
end

local WINNER_ROW = { 0.085, 0.200, 0.125, 1 }

function Frame:FillRow(row, member, item, mine, position)
	local ui = OL.UI
	local short = member.short
	local vote = item.votes[short]
	local info = OL.Council:Info(member.name)
	local winner = item.awardedTo == short
	row.short = short
	row.note = vote and vote.note or nil
	row.baseColor = winner and WINNER_ROW or ui:Zebra(position or 1)
	row.stripe:SetShown(winner)
	-- A hovered row keeps its highlight through a refresh.
	if not row.actions:IsShown() then
		local base = row.baseColor
		row:SetBackdropColor(base[1], base[2], base[3], base[4] or 1)
	end
	row.classFile = member.classFile
	row.info = info
	local wins = self.wins and self.wins[short] or 0
	if wins > 0 then
		row.cells.name.text:SetText(short .. "  " .. ui.MUTED_HEX .. "(" .. wins .. ")|r")
	else
		row.cells.name.text:SetText(short)
	end
	row.cells.name.text:SetTextColor(ui:ClassColor(member.classFile))
	row.cells.rank.text:SetText(info and info.rankName or "")
	row.cells.officerNote.text:SetText(info and info.officerNote or "")
	local response = vote and vote.response
	if response and response ~= "" then
		row.cells.response.text:SetText(OL:ResponseText(response))
		row.cells.response.text:SetTextColor(ui:ResponseColor(response))
	else
		row.cells.response.text:SetText("waiting")
		row.cells.response.text:SetTextColor(ui:Color("faint"))
	end
	local hasNote = row.note and row.note ~= ""
	for _, part in ipairs(row.cells.playerNote.bubble) do
		part:SetShown(hasNote and true or false)
	end
	row.cells.slotIlvl.text:SetText(vote and vote.slotIlvl and tostring(vote.slotIlvl) or "")
	local diff = vote and vote.slotIlvl and item.ilvl and item.ilvl > 0 and (item.ilvl - vote.slotIlvl) or nil
	row.cells.diff.text:SetText(ui:DiffText(diff))
	row.cells.diff.text:SetTextColor(ui:DiffColor(diff))
	self:GearCell(row.cells.s1, vote and OL.Items:Unpack(vote.s1))
	self:GearCell(row.cells.s2, vote and OL.Items:Unpack(vote.s2))
	self:FillVotes(row, item, short, mine)
	row.item = item
end

local voterScratch = {}

function Frame:FillVotes(row, item, name, mine)
	local ballots = item and item.ballots or {}
	wipe(voterScratch)
	for voter, choice in pairs(ballots) do
		if choice == name then
			voterScratch[#voterScratch + 1] = voter
		end
	end
	local count = #voterScratch
	if count > 0 then
		table.sort(voterScratch)
		row.voters = table.concat(voterScratch, ", ")
	else
		row.voters = nil
	end
	local cell = row.cells.votes
	cell.text:SetText(count > 0 and tostring(count) or "")
	-- Your own vote shows in blue.
	if ballots[mine] == name then
		cell.text:SetTextColor(OL.UI:Color("accent"))
	else
		cell.text:SetTextColor(OL.UI:Color("text"))
	end
end

function Frame:GearCell(cell, link)
	if link and link ~= "" then
		cell.icon:Show()
		local _, _, _, _, icon = C_Item.GetItemInfoInstant(link)
		cell.icon:SetIcon(icon)
		cell.icon:SetQuality(link)
		cell.icon.link = link
	else
		cell.icon:Hide()
	end
end

local SESSION_LIST_MAX = 5

function Frame:PlayerTip(owner, row)
	if not row or not row.short then
		return
	end
	local ui = OL.UI
	local session = OL.Session.active
	local summary = OL.History:PlayerSummary(row.short, session and session.id)
	GameTooltip:SetOwner(owner, "ANCHOR_RIGHT")
	local red, green, blue = ui:ClassColor(row.classFile)
	GameTooltip:AddLine(row.short, red, green, blue)
	local info = row.info
	if info and (info.rankName or info.officerNote) then
		local parts = {}
		if info.rankName and info.rankName ~= "" then
			parts[#parts + 1] = info.rankName
		end
		if info.officerNote and info.officerNote ~= "" then
			parts[#parts + 1] = info.officerNote
		end
		if #parts > 0 then
			GameTooltip:AddLine(table.concat(parts, "  \194\183  "), 0.56, 0.59, 0.65)
		end
	end
	GameTooltip:AddLine(" ")
	if summary.total == 0 then
		GameTooltip:AddLine("No loot from OpenLoot yet.", 0.56, 0.59, 0.65)
		GameTooltip:Show()
		return
	end
	local count = #summary.session
	GameTooltip:AddDoubleLine("This session", count == 1 and "1 item" or (count .. " items"), 1, 1, 1, 1, 1, 1)
	for index, award in ipairs(summary.session) do
		if index > SESSION_LIST_MAX then
			GameTooltip:AddLine("  and " .. (count - SESSION_LIST_MAX) .. " more", 0.56, 0.59, 0.65)
			break
		end
		local responseRed, responseGreen, responseBlue = ui:ResponseColor(award.response)
		GameTooltip:AddDoubleLine("  " .. (award.link or ""), OL:ResponseText(award.response or ""), 1, 1, 1, responseRed, responseGreen, responseBlue)
	end
	GameTooltip:AddDoubleLine("Last 4 weeks", summary.recent == 1 and "1 item" or (summary.recent .. " items"), 1, 1, 1, 1, 1, 1)
	local parts = {}
	for _, response in ipairs(OL.RESPONSES) do
		local amount = summary.byResponse[response.id]
		if amount and amount > 0 and response.id ~= "PASS" then
			parts[#parts + 1] = ui:ResponseMarkup(response.id) .. " " .. amount
		end
	end
	GameTooltip:AddDoubleLine("All time", summary.total .. (summary.total == 1 and " item" or " items"), 1, 1, 1, 1, 1, 1)
	if #parts > 0 then
		GameTooltip:AddLine("  " .. table.concat(parts, "   "), 1, 1, 1)
	end
	if summary.last and count == 0 then
		GameTooltip:AddLine(" ")
		GameTooltip:AddDoubleLine("Last item", date("%d %b", summary.lastTime), 1, 1, 1, 0.56, 0.59, 0.65)
		GameTooltip:AddLine("  " .. (summary.last.link or ""), 1, 1, 1)
	end
	GameTooltip:Show()
end
