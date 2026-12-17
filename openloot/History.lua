local OL = OpenLoot

OL.History = {}
local History = OL.History

local SESSION_W = 150
local SESSION_H = 32
local NAME_W = 104
local ITEM_X = 116
local RESPONSE_W = 76
local TIME_W = 86
local AWARD_H = 22
local HEAD_Y = 28
local ALL = "*all*"

-- The By player view: where each number sits.
local PLAYER_COLS = {
	{ key = "name", label = "Player", x = 6, width = 104 },
	{ key = "total", label = "Items", x = 116, width = 50 },
	{ key = "bis", label = "BIS", x = 170, width = 50, response = "BIS" },
	{ key = "upgrade", label = "Upgrade", x = 224, width = 60, response = "UPGRADE" },
	{ key = "offspec", label = "Offspec", x = 288, width = 60, response = "OFFSPEC" },
}

function History:Init()
	self.selected = nil
end

function History:Ensure(id, when, instance, mapID)
	local store = OL.db.history
	local existing = store.sessions[id]
	if existing then
		existing.instance = existing.instance or instance
		existing.mapID = existing.mapID or mapID
		return existing
	end
	local entry = { id = id, time = when or time(), instance = instance, mapID = mapID, awards = {} }
	store.sessions[id] = entry
	table.insert(store.order, 1, id)
	self.selected = id
	if self.frame and self.frame:IsShown() then
		self:Refresh()
	end
	return entry
end

function History:Find(sessionId, index)
	local session = OL.db.history and OL.db.history.sessions[sessionId]
	if not session then
		return nil
	end
	for _, award in ipairs(session.awards) do
		if award.index == index then
			return award
		end
	end
	return nil
end

function History:ItemParts(link)
	local itemString = type(link) == "string" and link:match("(item:[%-?%d:]+)") or ""
	local itemID = itemString:match("^item:(%d+)") or ""
	return itemString, itemID
end

local function classOf(name)
	local member = OL:Roster().byShort[OL:ShortName(name)]
	return member and member.classFile or ""
end

-- gear1 and gear2 are the winner's equipped items, packed or as links.
function History:Record(id, index, winner, link, response, when, votes, gear1, gear2, note)
	local function full(gear)
		if gear and gear ~= "" and not gear:find("item:", 1, true) then
			gear = OL.Items:Unpack(gear)
		end
		return gear and (OL.Items:Link(gear)) or ""
	end
	return {
		index = index,
		id = id,
		winner = winner or "",
		link = link or "",
		response = response or "",
		time = when or time(),
		votes = votes,
		class = classOf(winner),
		gear1 = full(gear1),
		gear2 = full(gear2),
		note = note or "",
	}
end

-- What the awarding officer knows about an award: the council votes for the
-- winner, and the winner's gear and note from their response.
function History:Capture(sessionId, index, item, winner, response, when)
	local short = OL:ShortName(winner)
	local vote = item.votes[short]
	local votes = 0
	for _, choice in pairs(item.ballots) do
		if choice == short then
			votes = votes + 1
		end
	end
	return self:Record(sessionId, index, short, item.link, response, when, votes,
		vote and vote.s1, vote and vote.s2, vote and vote.note)
end

-- How many awards each player has in one session, by short name.
function History:SessionCounts(sessionId)
	local counts = {}
	local session = sessionId and OL.db.history and OL.db.history.sessions[sessionId]
	if session then
		for _, award in ipairs(session.awards) do
			local short = OL:ShortName(award.winner or "")
			counts[short] = (counts[short] or 0) + 1
		end
	end
	return counts
end

local RECENT_DAYS = 28

-- Everything the history knows about one player's loot: this session's
-- items, the last four weeks, all time by response, and the latest award.
function History:PlayerSummary(short, sessionId)
	local summary = { session = {}, recent = 0, total = 0, byResponse = {}, last = nil, lastTime = nil }
	local store = OL.db.history
	if not store or not short or short == "" then
		return summary
	end
	local cutoff = time() - RECENT_DAYS * 86400
	for id, session in pairs(store.sessions) do
		for _, award in ipairs(session.awards) do
			if OL:ShortName(award.winner or "") == short then
				local when = award.time or session.time or 0
				summary.total = summary.total + 1
				local response = award.response or ""
				summary.byResponse[response] = (summary.byResponse[response] or 0) + 1
				if id == sessionId then
					summary.session[#summary.session + 1] = award
				end
				if when >= cutoff then
					summary.recent = summary.recent + 1
				end
				if not summary.lastTime or when > summary.lastTime then
					summary.last = award
					summary.lastTime = when
				end
			end
		end
	end
	return summary
end

function History:AddAward(sessionId, award)
	local session = self:Ensure(sessionId, award.time)
	for _, existing in ipairs(session.awards) do
		if existing.index == award.index then
			return
		end
	end
	session.awards[#session.awards + 1] = award
	if self.frame and self.frame:IsShown() then
		self:Refresh()
	end
end

function History:RemoveAward(sessionId, index)
	local session = OL.db.history and OL.db.history.sessions[sessionId]
	if not session then
		return
	end
	for position, existing in ipairs(session.awards) do
		if existing.index == index then
			table.remove(session.awards, position)
			break
		end
	end
	if self.frame and self.frame:IsShown() then
		self:Refresh()
	end
end

function History:Toggle()
	self:EnsureFrame()
	if self.frame:IsShown() then
		self.frame:Hide()
	else
		self.frame:Show()
		self:Refresh()
	end
end

function History:EnsureFrame()
	if self.frame then
		return
	end
	local ui = OL.UI
	local frame = ui:CreateWindow("OpenLoot History", 660, 406)
	self.frame = frame
	OL:WatchWindow(frame, "history")
	frame:HookScript("OnShow", function()
		local order = OL.db.history and OL.db.history.order
		self.selected = order and order[1] or nil
	end)
	self.sessionButtons = {}
	self.awardRows = {}
	self.playerRows = {}
	self.view = "awards"
	self.search = ""

	self.sessionPane = CreateFrame("Frame", nil, frame.content)
	self.sessionPane:SetPoint("TOPLEFT", 0, 0)
	self.sessionPane:SetPoint("BOTTOMLEFT", 0, 0)
	self.sessionPane:SetWidth(ui:P(SESSION_W))

	self.exportButton = ui:FlatButton(self.sessionPane, "Export CSV", SESSION_W, 22, "primary")
	self.exportButton:SetPoint("TOPLEFT", 0, 0)
	self.exportButton:SetTip("Export CSV", "The awards shown, with the search applied, ready to copy.")
	self.exportButton:SetScript("OnClick", function()
		self:ShowExport()
	end)

	local sessionScroll = ui:CreateScroll(self.sessionPane)
	sessionScroll:SetPoint("TOPLEFT", 0, -ui:P(30))
	sessionScroll:SetPoint("BOTTOMRIGHT", 0, 0)
	self.sessionScroll = sessionScroll

	local divider = ui:Strip(frame.content, "ARTWORK", ui:Color("borderSoft"))
	divider:SetPoint("TOPLEFT", self.sessionPane, "TOPRIGHT", ui:P(5), 0)
	divider:SetPoint("BOTTOMLEFT", self.sessionPane, "BOTTOMRIGHT", ui:P(5), 0)
	divider:SetWidth(ui:Pixel())

	self.main = CreateFrame("Frame", nil, frame.content)
	self.main:SetPoint("TOPLEFT", self.sessionPane, "TOPRIGHT", ui:P(10), 0)
	self.main:SetPoint("BOTTOMRIGHT", 0, 0)

	-- Search, and the two views: every award, or a line per player.
	self.searchBox = ui:EditBox(self.main, "Search player or item", 40)
	self.searchBox:SetPoint("TOPLEFT", 0, 0)
	self.searchBox:SetSize(ui:P(220), ui:P(22))
	self.searchBox.box:HookScript("OnTextChanged", function(box)
		local text = (box:GetText() or ""):lower():match("^%s*(.-)%s*$") or ""
		if text ~= self.search then
			self.search = text
			self:Refresh()
		end
	end)
	self.searchBox.box:SetScript("OnEscapePressed", function(box)
		box:SetText("")
		box:ClearFocus()
	end)
	self.searchBox.box:SetScript("OnEnterPressed", function(box)
		box:ClearFocus()
	end)
	self.playersButton = ui:FlatButton(self.main, "By player", 74, 22)
	self.playersButton:SetPoint("TOPRIGHT", 0, 0)
	self.playersButton:SetTip("By player", "How many items each player got, by response.")
	self.awardsButton = ui:FlatButton(self.main, "Awards", 64, 22)
	self.awardsButton:SetPoint("RIGHT", self.playersButton, "LEFT", -ui:P(4), 0)
	self.awardsButton:SetTip("Awards", "Every award, latest session first.")
	self.awardsButton:SetScript("OnClick", function()
		self:SetView("awards")
	end)
	self.playersButton:SetScript("OnClick", function()
		self:SetView("players")
	end)

	local function header(text)
		local label = ui:Text(self.main, "OVERLAY", "GameFontDisableSmall", 11)
		label:SetJustifyH("LEFT")
		label:SetWordWrap(false)
		label:SetText(text)
		return label
	end
	local headY = -ui:P(HEAD_Y)
	self.awardHeaders = {}
	self.headerName = header("Player")
	self.headerName:SetPoint("TOPLEFT", ui:P(6), headY)
	self.headerName:SetWidth(ui:P(NAME_W))
	self.headerItem = header("Item")
	self.headerItem:SetPoint("TOPLEFT", ui:P(ITEM_X), headY)
	self.headerTime = header("When")
	self.headerTime:SetPoint("TOPRIGHT", -ui:P(6), headY)
	self.headerTime:SetWidth(ui:P(TIME_W))
	self.headerTime:SetJustifyH("RIGHT")
	self.headerResponse = header("Response")
	self.headerResponse:SetPoint("TOPRIGHT", self.headerTime, "TOPLEFT", -ui:P(6), 0)
	self.headerResponse:SetWidth(ui:P(RESPONSE_W))
	self.awardHeaders = { self.headerItem, self.headerTime, self.headerResponse }

	self.playerHeaders = {}
	for _, column in ipairs(PLAYER_COLS) do
		local label = header(column.label)
		label:SetPoint("TOPLEFT", ui:P(column.x), headY)
		label:SetWidth(ui:P(column.width))
		self.playerHeaders[#self.playerHeaders + 1] = label
	end
	self.headerLast = header("Last item")
	self.headerLast:SetPoint("TOPRIGHT", -ui:P(6), headY)
	self.headerLast:SetWidth(ui:P(TIME_W))
	self.headerLast:SetJustifyH("RIGHT")
	self.playerHeaders[#self.playerHeaders + 1] = self.headerLast

	local line = ui:Separator(self.main, ui.C.border[1], ui.C.border[2], ui.C.border[3], 1)
	line:SetPoint("TOPLEFT", 0, -ui:P(HEAD_Y + 16))
	line:SetPoint("TOPRIGHT", 0, -ui:P(HEAD_Y + 16))

	local scroll = ui:CreateScroll(self.main)
	scroll:SetPoint("TOPLEFT", 0, -ui:P(HEAD_Y + 19))
	scroll:SetPoint("BOTTOMRIGHT", 0, 0)
	self.scroll = scroll

	self.empty = ui:EmptyText(self.main, "")
	self.empty:ClearAllPoints()
	self.empty:SetPoint("TOP", 0, -ui:P(HEAD_Y + 44))
	self:SetView("awards", true)
end

function History:SetView(view, quiet)
	self.view = view
	self.awardsButton:SetActive(view == "awards")
	self.playersButton:SetActive(view == "players")
	for _, label in ipairs(self.awardHeaders) do
		label:SetShown(view == "awards")
	end
	for _, label in ipairs(self.playerHeaders) do
		label:SetShown(view == "players")
	end
	self.headerName:SetShown(view == "awards")
	if not quiet then
		self.scroll:SetVerticalScroll(0)
		self:Refresh()
	end
end

function History:CsvCell(text)
	text = tostring(text or ""):gsub('"', '""')
	return '"' .. text .. '"'
end

function History:Csv()
	local lines = { "player,date,time,id,item,itemID,itemString,response,votes,class,instance,mapID,gear1,gear2,note" }
	for _, entry in ipairs(self:VisibleAwards()) do
		local award = entry.award
		local session = entry.session
		local when = award.time or session.time
		local link = award.link or ""
		local itemString, itemID = self:ItemParts(link)
		lines[#lines + 1] = table.concat({
			self:CsvCell(OL:ShortName(award.winner or "")),
			self:CsvCell(when and date("%Y-%m-%d", when) or ""),
			self:CsvCell(when and date("%H:%M:%S", when) or ""),
			self:CsvCell(award.id or session.id or ""),
			self:CsvCell(link),
			self:CsvCell(itemID or ""),
			self:CsvCell(itemString or ""),
			self:CsvCell(award.response and OL:ResponseText(award.response) or ""),
			self:CsvCell(award.votes ~= nil and tostring(award.votes) or ""),
			self:CsvCell(award.class or ""),
			self:CsvCell(session.instance or ""),
			self:CsvCell(session.mapID and tostring(session.mapID) or ""),
			self:CsvCell(award.gear1 or ""),
			self:CsvCell(award.gear2 or ""),
			self:CsvCell(award.note or ""),
		}, ",")
	end
	return table.concat(lines, "\n")
end

function History:EnsureExport()
	if self.exportFrame then
		return
	end
	local ui = OL.UI
	local frame = ui:CreateWindow("OpenLoot Export  (Ctrl+C to copy)", 520, 360, "OpenLoot Export")
	frame:SetFrameStrata("DIALOG")
	local well = CreateFrame("Frame", nil, frame.content, "BackdropTemplate")
	well:SetAllPoints()
	well:SetBackdrop({ bgFile = ui.WHITE })
	well:SetBackdropColor(ui:Color("well"))
	ui:Hairline(well, ui:Color("borderSoft"))
	local scroll = ui:CreateScroll(well)
	scroll:SetPoint("TOPLEFT", ui:P(6), -ui:P(6))
	scroll:SetPoint("BOTTOMRIGHT", -ui:P(4), ui:P(6))
	local box = CreateFrame("EditBox", nil, scroll.content)
	box:SetMultiLine(true)
	box:SetFontObject(GameFontHighlightSmall)
	ui:Face(box)
	box:SetTextColor(ui:Color("text"))
	box:SetAutoFocus(false)
	box:SetPoint("TOPLEFT", 0, 0)
	box:SetWidth(470)
	box:SetScript("OnEscapePressed", function()
		frame:Hide()
	end)
	self.exportBox = box
	self.exportScroll = scroll
	self.exportFrame = frame
end

function History:ShowExport()
	self:EnsureFrame()
	self:EnsureExport()
	local text = self:Csv()
	local lines = 1
	for _ in text:gmatch("\n") do
		lines = lines + 1
	end
	self.exportBox:SetText(text)
	self.exportBox:SetHeight(math.max(300, lines * 14))
	self.exportScroll.content:SetHeight(self.exportBox:GetHeight())
	self.exportBox:SetFocus()
	self.exportBox:HighlightText()
	self.exportFrame:Show()
end

local function itemName(link)
	return type(link) == "string" and (link:match("%[(.-)%]") or link) or ""
end

-- The awards of the selected session (or all of them), that match the search
-- by player or item name.
function History:VisibleAwards()
	local awards = {}
	local order = OL.db.history.order
	local search = self.search or ""
	for _, id in ipairs(order) do
		if not self.selected or self.selected == ALL or self.selected == id then
			local session = OL.db.history.sessions[id]
			if session then
				for _, award in ipairs(session.awards) do
					local keep = search == ""
						or OL:ShortName(award.winner or ""):lower():find(search, 1, true)
						or itemName(award.link):lower():find(search, 1, true)
					if keep then
						awards[#awards + 1] = { session = session, award = award }
					end
				end
			end
		end
	end
	return awards
end

-- One line per player: how many items, by response, and the latest.
function History:PlayerTotals(awards)
	local byName, list = {}, {}
	for _, entry in ipairs(awards) do
		local award = entry.award
		local winner = award.winner or ""
		if winner ~= "" and winner ~= "Skip" and winner ~= "Disenchant" then
			local short = OL:ShortName(winner)
			local line = byName[short]
			if not line then
				line = { short = short, class = award.class, total = 0, counts = {}, last = 0 }
				byName[short] = line
				list[#list + 1] = line
			end
			line.total = line.total + 1
			local response = award.response or ""
			line.counts[response] = (line.counts[response] or 0) + 1
			local when = award.time or entry.session.time or 0
			if when > line.last then
				line.last = when
			end
			if (not line.class or line.class == "") and award.class and award.class ~= "" then
				line.class = award.class
			end
		end
	end
	table.sort(list, function(a, b)
		if a.total ~= b.total then
			return a.total > b.total
		end
		return a.short:lower() < b.short:lower()
	end)
	return list
end

function History:PlaceSessionButton(button, y)
	button:ClearAllPoints()
	button:SetPoint("TOPLEFT", self.sessionScroll.content, "TOPLEFT", 0, -y)
	button:SetPoint("RIGHT", self.sessionScroll.content, "RIGHT", 0, 0)
	button:Show()
	return y + OL.UI:P(SESSION_H + 3)
end

function History:Refresh()
	self:EnsureFrame()
	if not self.frame:IsShown() then
		return
	end
	local ui = OL.UI
	local order = OL.db.history.order
	local sessions = OL.db.history.sessions
	if not self.selected or (self.selected ~= ALL and not sessions[self.selected]) then
		self.selected = order[1]
	end

	-- "All sessions" first, then each session, latest first.
	local y = 0
	if not self.allButton then
		self.allButton = self:CreateSessionButton(self.sessionScroll.content)
		self.allButton:SetScript("OnClick", function()
			self.selected = ALL
			self:Refresh()
		end)
	end
	local total = 0
	for _, id in ipairs(order) do
		local session = sessions[id]
		total = total + (session and #session.awards or 0)
	end
	self.allButton.title:SetText("All sessions")
	self.allButton.sub:SetText(#order .. (#order == 1 and " session" or " sessions") .. "  \194\183  " .. total .. (total == 1 and " item" or " items"))
	self.allButton.selected = self.selected == ALL
	self:PaintSession(self.allButton)
	if #order > 1 then
		y = self:PlaceSessionButton(self.allButton, y)
	else
		self.allButton:Hide()
	end
	for index, id in ipairs(order) do
		local button = self.sessionButtons[index]
		if not button then
			button = self:CreateSessionButton(self.sessionScroll.content)
			self.sessionButtons[index] = button
		end
		local session = sessions[id]
		if not session then
			button:Hide()
		else
			local count = #session.awards
			button.title:SetText(session.instance or "Loot session")
			button.sub:SetText(date("%d %b %H:%M", session.time) .. "  \194\183  " .. count .. (count == 1 and " item" or " items"))
			button.selected = self.selected == id
			self:PaintSession(button)
			button:SetScript("OnClick", function()
				self.selected = id
				self:Refresh()
			end)
			y = self:PlaceSessionButton(button, y)
		end
	end
	for index = #order + 1, #self.sessionButtons do
		self.sessionButtons[index]:Hide()
	end
	self.sessionScroll.content:SetHeight(math.max(1, y))

	local awards = self:VisibleAwards()
	self.exportButton:SetEnabled(#awards > 0)
	local shown
	if self.view == "players" then
		shown = self:FillPlayers(awards)
		self:FillAwards({})
	else
		self:FillPlayers({}, true)
		shown = self:FillAwards(awards)
	end
	if shown > 0 then
		self.empty:Hide()
	else
		if self.search ~= "" then
			self.empty:SetText("Nothing matches \"" .. self.search .. "\".")
		else
			self.empty:SetText("No awards yet.\nThey show up here as the council hands out loot.")
		end
		self.empty:Show()
	end
end

function History:FillAwards(awards)
	local ui = OL.UI
	local y = 0
	for index, entry in ipairs(awards) do
		local row = self.awardRows[index]
		if not row then
			row = self:CreateAwardRow(self.scroll.content)
			self.awardRows[index] = row
		end
		local award = entry.award
		row:SetBackdropColor(unpack(ui:Zebra(index)))
		row.icon:SetIcon(award.link ~= "" and select(5, C_Item.GetItemInfoInstant(award.link)) or nil)
		row.icon:SetQuality(award.link)
		row.name:SetText(OL:ShortName(award.winner or ""))
		-- Skip and Disenchant stand where a winner would be.
		if award.winner == "Disenchant" then
			row.name:SetTextColor(ui:Color("disenchant"))
		elseif award.winner == "Skip" then
			row.name:SetTextColor(ui:Color("muted"))
		else
			row.name:SetTextColor(ui:ClassColor(award.class ~= "" and award.class or nil))
		end
		row.time:SetText(date("%d %b %H:%M", award.time or entry.session.time))
		row.link:SetText(award.link or "")
		if award.response and award.response ~= "" then
			row.response:SetText(OL:ResponseText(award.response))
			row.response:SetTextColor(ui:ResponseColor(award.response))
		else
			row.response:SetText("")
		end
		row.linkHit:SetScript("OnEnter", function(selfHit)
			OL.UI:ItemTip(selfHit, award.link)
		end)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
		row:Show()
		y = y + ui:P(AWARD_H)
	end
	for index = #awards + 1, #self.awardRows do
		self.awardRows[index]:Hide()
	end
	if self.view ~= "players" then
		self.scroll.content:SetHeight(math.max(1, y))
	end
	return #awards
end

function History:FillPlayers(awards, hideOnly)
	local ui = OL.UI
	local list = hideOnly and {} or self:PlayerTotals(awards)
	local y = 0
	for index, line in ipairs(list) do
		local row = self.playerRows[index]
		if not row then
			row = self:CreatePlayerRow(self.scroll.content)
			self.playerRows[index] = row
		end
		row:SetBackdropColor(unpack(ui:Zebra(index)))
		row.short = line.short
		row.name:SetText(line.short)
		row.name:SetTextColor(ui:ClassColor(line.class ~= "" and line.class or nil))
		row.cells.total:SetText(tostring(line.total))
		for _, column in ipairs(PLAYER_COLS) do
			if column.response then
				local amount = line.counts[column.response] or 0
				row.cells[column.key]:SetText(amount > 0 and tostring(amount) or "-")
				if amount > 0 then
					row.cells[column.key]:SetTextColor(ui:ResponseColor(column.response))
				else
					row.cells[column.key]:SetTextColor(ui:Color("faint"))
				end
			end
		end
		row.last:SetText(line.last > 0 and date("%d %b", line.last) or "")
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
		row:Show()
		y = y + ui:P(AWARD_H)
	end
	for index = #list + 1, #self.playerRows do
		self.playerRows[index]:Hide()
	end
	if self.view == "players" then
		self.scroll.content:SetHeight(math.max(1, y))
	end
	return #list
end

-- A line in the By player view. Clicking it lists that player's awards.
function History:CreatePlayerRow(parent)
	local ui = OL.UI
	local row = CreateFrame("Button", nil, parent, "BackdropTemplate")
	row:SetHeight(ui:P(AWARD_H))
	row:SetBackdrop({ bgFile = ui.WHITE })
	row.name = ui:Text(row, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", ui:P(6), 0)
	row.name:SetWidth(ui:P(NAME_W))
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.cells = {}
	for _, column in ipairs(PLAYER_COLS) do
		if column.key ~= "name" then
			local cell = ui:Text(row, "OVERLAY", "GameFontHighlightSmall")
			cell:SetPoint("LEFT", ui:P(column.x), 0)
			cell:SetWidth(ui:P(column.width))
			cell:SetJustifyH("LEFT")
			cell:SetWordWrap(false)
			row.cells[column.key] = cell
		end
	end
	row.last = ui:Text(row, "OVERLAY", "GameFontDisableSmall")
	row.last:SetPoint("RIGHT", -ui:P(6), 0)
	row.last:SetWidth(ui:P(TIME_W))
	row.last:SetJustifyH("RIGHT")
	row:SetScript("OnClick", function(selfRow)
		self.searchBox.box:SetText(selfRow.short or "")
		self:SetView("awards")
	end)
	row:SetScript("OnEnter", function(selfRow)
		selfRow.saved = { selfRow:GetBackdropColor() }
		selfRow:SetBackdropColor(ui:Color("hover"))
		GameTooltip:SetOwner(selfRow, "ANCHOR_RIGHT")
		GameTooltip:AddLine("Show " .. (selfRow.short or "") .. "'s awards", 1, 1, 1)
		GameTooltip:Show()
	end)
	row:SetScript("OnLeave", function(selfRow)
		if selfRow.saved then
			selfRow:SetBackdropColor(unpack(selfRow.saved))
		end
		GameTooltip:Hide()
	end)
	return row
end

local SESSION_HOT = { 0.110, 0.120, 0.150, 1 }

function History:PaintSession(button)
	local ui = OL.UI
	local color = button.selected and ui.C.hover or (button.hot and SESSION_HOT or ui.C.row)
	button:SetBackdropColor(color[1], color[2], color[3], color[4] or 1)
	button.stripe:SetShown(button.selected and true or false)
	button.title:SetTextColor(ui:Color(button.selected and "text" or "muted"))
end

-- A session in the left list: where it was, then when and how many awards.
function History:CreateSessionButton(parent)
	local ui = OL.UI
	local button = CreateFrame("Button", nil, parent, "BackdropTemplate")
	button:SetHeight(ui:P(SESSION_H))
	button:SetBackdrop({ bgFile = ui.WHITE })
	button.stripe = ui:Strip(button, "ARTWORK", ui:Color("accent"))
	button.stripe:SetPoint("TOPLEFT", 0, 0)
	button.stripe:SetPoint("BOTTOMLEFT", 0, 0)
	button.stripe:SetWidth(ui:P(3))
	button.title = ui:Text(button, "OVERLAY", "GameFontHighlightSmall", 12)
	button.title:SetPoint("TOPLEFT", ui:P(9), -ui:P(4))
	button.title:SetPoint("RIGHT", -ui:P(6), 0)
	button.title:SetJustifyH("LEFT")
	button.title:SetWordWrap(false)
	button.sub = ui:Text(button, "OVERLAY", "GameFontDisableSmall", 11)
	button.sub:SetPoint("TOPLEFT", button.title, "BOTTOMLEFT", 0, -ui:P(2))
	button.sub:SetPoint("RIGHT", -ui:P(6), 0)
	button.sub:SetJustifyH("LEFT")
	button.sub:SetWordWrap(false)
	button:SetScript("OnEnter", function(selfButton)
		selfButton.hot = true
		History:PaintSession(selfButton)
	end)
	button:SetScript("OnLeave", function(selfButton)
		selfButton.hot = false
		History:PaintSession(selfButton)
	end)
	return button
end

function History:CreateAwardRow(parent)
	local ui = OL.UI
	local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	row:SetHeight(ui:P(AWARD_H))
	row:SetClipsChildren(true)
	row:SetBackdrop({ bgFile = ui.WHITE })
	row:SetBackdropColor(ui:Color("row"))
	row.name = ui:Text(row, "OVERLAY", "GameFontHighlightSmall")
	row.name:SetPoint("LEFT", ui:P(6), 0)
	row.name:SetWidth(ui:P(NAME_W))
	row.name:SetJustifyH("LEFT")
	row.name:SetWordWrap(false)
	row.time = ui:Text(row, "OVERLAY", "GameFontDisableSmall")
	row.time:SetWidth(ui:P(TIME_W))
	row.time:SetPoint("RIGHT", -ui:P(6), 0)
	row.time:SetJustifyH("RIGHT")
	row.time:SetWordWrap(false)
	row.response = ui:Text(row, "OVERLAY", "GameFontHighlightSmall")
	row.response:SetWidth(ui:P(RESPONSE_W))
	row.response:SetPoint("RIGHT", row.time, "LEFT", -ui:P(6), 0)
	row.response:SetJustifyH("LEFT")
	row.response:SetWordWrap(false)
	row.icon = ui:Icon(row, 18)
	row.icon:SetPoint("LEFT", ui:P(ITEM_X), 0)
	row.icon:EnableMouse(false)
	row.linkHit = CreateFrame("Button", nil, row)
	row.linkHit:SetHeight(ui:P(18))
	row.linkHit:SetClipsChildren(true)
	row.linkHit:SetPoint("LEFT", row.icon, "RIGHT", ui:P(6), 0)
	row.linkHit:SetPoint("RIGHT", row.response, "LEFT", -ui:P(6), 0)
	row.link = ui:Text(row.linkHit, "OVERLAY", "GameFontHighlightSmall")
	row.link:SetPoint("LEFT", 0, 0)
	row.link:SetPoint("RIGHT", 0, 0)
	row.link:SetJustifyH("LEFT")
	row.link:SetWordWrap(false)
	row.linkHit:SetScript("OnLeave", function()
		OL.UI:HideTip()
	end)
	return row
end
