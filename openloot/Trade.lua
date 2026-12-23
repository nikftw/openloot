local OL = OpenLoot

OL.Trade = {}
local Trade = OL.Trade

local TRADE_W = 340
local ROW_H = 30

local function plainText(value)
	if value == nil then
		return nil
	end
	local ok, secret = pcall(function()
		return issecretvalue and issecretvalue(value)
	end)
	if ok and secret then
		return nil
	end
	if type(value) ~= "string" or value == "" then
		return nil
	end
	return value
end

local function sameLink(left, right)
	if not left or not right then
		return false
	end
	if left == right then
		return true
	end
	local leftID = C_Item.GetItemInfoInstant(left)
	local rightID = C_Item.GetItemInfoInstant(right)
	return leftID and leftID == rightID
end

function Trade:Init()
	self.list = OL.db.trades
	self.trading = false
	self.partner = nil
	self.lastTarget = nil
	self.accepted = {}
	self.received = {}
	self.rows = {}
	self:SyncListen()
end

function Trade:WatchInfo(on)
	if on and self.infoTimer then
		self.infoTimer:Cancel()
		self.infoTimer = nil
	end
	OL:Listen("UI_INFO_MESSAGE", on)
end

-- Trade events only while something is owed, or a session is running and its
-- loot could be handed to this player.
function Trade:SyncListen()
	local watch = self.list and #self.list > 0 or (OL.Session:IsActive() and not OL.Demo:IsOn()) or false
	OL:Listen("TRADE_SHOW", watch)
	OL:Listen("TRADE_CLOSED", watch)
	OL:Listen("TRADE_ACCEPT_UPDATE", watch)
	if not watch then
		OL:Listen("UI_INFO_MESSAGE", false)
	end
end

function Trade:Save()
	OL.db.trades = self.list
	self:SyncListen()
end

function Trade:Holds(item)
	local holder = item and item.holder and OL:ShortName(item.holder) or ""
	return holder ~= "" and holder == OL:Me()
end

function Trade:Add(item, winner, sessionId, index)
	if not item or not self:Holds(item) then
		return
	end
	local short = OL:ShortName(winner)
	if short == "" or short == OL:Me() then
		return
	end
	-- The holder's own scan says where the item sat, and has the bag's own link.
	local held = item.ref and OL.db.scan and OL.db.scan[item.ref]
	if held and not sameLink(held.link, item.link) then
		held = nil
	end
	local key = tostring(sessionId or "") .. ":" .. tostring(index or item.link)
	local entry
	for _, existing in ipairs(self.list) do
		if existing.key == key then
			entry = existing
			break
		end
	end
	if not entry then
		entry = { key = key }
		self.list[#self.list + 1] = entry
	end
	entry.winner = short
	entry.link = held and held.link or item.link
	entry.texture = item.texture
	entry.bag = held and held.bag
	entry.slot = held and held.slot
	entry.guid = held and held.guid
	self:Locate(entry)
	self:Save()
	self:Show()
end

-- Find an item that is not from this character's own scan, such as one
-- traded to them, skipping any that another entry is already for.
function Trade:Locate(entry)
	if entry.guid then
		return
	end
	local taken, reserved = {}, {}
	for _, other in ipairs(self.list) do
		if other.guid then
			taken[other.guid] = true
		end
	end
	while true do
		local bag, slot = OL.Items:FindTradeSlot(entry, reserved)
		if not bag then
			return
		end
		local ok, guid = pcall(C_Item.GetItemGUID, ItemLocation:CreateFromBagAndSlot(bag, slot))
		if not ok or type(guid) ~= "string" or guid == "" then
			return
		end
		if not taken[guid] then
			entry.bag, entry.slot, entry.guid = bag, slot, guid
			return
		end
		reserved[bag .. ":" .. slot] = true
	end
end

function Trade:LocateAll()
	for _, entry in ipairs(self.list or {}) do
		self:Locate(entry)
	end
end

function Trade:ShowIfPending()
	if #self.list > 0 then
		self:Show()
	end
end

function Trade:Show()
	if #self.list == 0 then
		if OL.Session:IsHolder() then
			OL:Print("No trades waiting.")
		end
		self:Hide()
		return
	end
	self:Ensure()
	self.frame:SetWidth(OL.UI:Snap(TRADE_W))
	self.frame:Show()
	self:WatchRange(true)
	self:Refresh()
end

function Trade:Hide()
	self:WatchRange(false)
	if self.frame then
		self.frame:Hide()
	end
end

function Trade:WatchRange(on)
	if self.rangeTimer then
		self.rangeTimer:Cancel()
		self.rangeTimer = nil
	end
	if on then
		self.rangeTimer = C_Timer.NewTicker(1, function()
			self:PaintRange()
		end)
	end
end

function Trade:Ensure()
	if self.frame then
		return
	end
	local frame = OL.UI:CreateWindow("OpenLoot Trades", TRADE_W, 200)
	self.frame = frame
	OL:WatchWindow(frame, "trade")
	frame:HookScript("OnHide", function()
		self:WatchRange(false)
	end)
	self.scroll = OL.UI:CreateScroll(frame.content)
	self.scroll:SetPoint("TOPLEFT", 0, 0)
	self.scroll:SetPoint("BOTTOMRIGHT", 0, 0)
end

function Trade:ClassOf(name)
	local member = OL:Roster().byShort[name]
	return member and member.classFile or nil
end

function Trade:InRange(name)
	if not name or name == "" then
		return false
	end
	local unit = OL:GroupUnit(name)
	if not unit or not CheckInteractDistance then
		return false
	end
	local ok, near = pcall(CheckInteractDistance, unit, 2)
	return ok and near or false
end

-- In trade range: a green dot and a blue Trade button. Too far: grey.
function Trade:PaintRow(row, name)
	local ui = OL.UI
	local near = self:InRange(name)
	if near then
		row.dot:SetVertexColor(ui:Color("good"))
		row.range:SetText("in range")
		row.range:SetTextColor(ui:Color("good"))
	else
		row.dot:SetVertexColor(ui:Color("faint"))
		row.range:SetText("too far")
		row.range:SetTextColor(ui:Color("faint"))
	end
	if row.near ~= near then
		row.near = near
		row.trade:SetKind(near and "primary" or "neutral")
	end
end

function Trade:PaintRange()
	if not self.frame or not self.frame:IsShown() or not self.rows then
		return
	end
	for index, entry in ipairs(self.list) do
		local row = self.rows[index]
		if row and row:IsShown() and row.winner then
			self:PaintRow(row, entry.winner)
		end
	end
end

function Trade:Refresh()
	if not self.frame or not self.frame:IsShown() then
		return
	end
	local rowH = OL.UI:P(ROW_H)
	local stride = OL.UI:Snap(rowH + OL.UI:P(2))
	local y = 0
	for index, entry in ipairs(self.list) do
		local row = self.rows[index]
		if not row then
			row = self:CreateRow(self.scroll.content)
			self.rows[index] = row
		end
		row:SetBackdropColor(unpack(OL.UI:Zebra(index)))
		row.icon:SetIcon(entry.texture or select(5, C_Item.GetItemInfoInstant(entry.link)))
		row.icon:SetQuality(entry.link)
		row.icon:SetScript("OnEnter", function(icon)
			OL.UI:ItemTip(icon, entry.link)
		end)
		row.link:SetText(entry.link or "")
		row.winner:SetText("for " .. OL:ShortName(entry.winner or ""))
		row.winner:SetTextColor(OL.UI:ClassColor(self:ClassOf(entry.winner)))
		self:PaintRow(row, entry.winner)
		row.trade:SetTip("Trade " .. OL:ShortName(entry.winner or ""), "Opens a trade and puts the item in.")
		row.trade:SetScript("OnClick", function()
			self:Start(entry)
		end)
		row.remove:SetScript("OnClick", function(button)
			if button.lastClick and GetTime() - button.lastClick <= 0.5 then
				button.lastClick = nil
				self:Remove(entry.key)
			else
				button.lastClick = GetTime()
			end
		end)
		row:ClearAllPoints()
		row:SetPoint("TOPLEFT", self.scroll.content, "TOPLEFT", 0, -y)
		row:SetPoint("RIGHT", self.scroll.content, "RIGHT", 0, 0)
		row:Show()
		y = y + stride
	end
	for index = #self.list + 1, #self.rows do
		self.rows[index]:Hide()
	end
	self.scroll.content:SetHeight(math.max(1, y))
	if not self.frame.collapsed then
		local contentH = 4 * stride + rowH * 0.5
		local height = OL.UI:FitHeight(contentH)
		self.frame:SetHeight(height)
		self.frame.expandedHeight = height
		self.frame:SetWidth(OL.UI:Snap(TRADE_W))
	end
	if #self.list == 0 then
		self.frame:Hide()
	end
end

function Trade:CreateRow(parent)
	local ui = OL.UI
	local row = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	row:SetHeight(ui:P(ROW_H))
	row:SetClipsChildren(true)
	row:SetBackdrop({ bgFile = ui.WHITE })
	row:SetBackdropColor(ui:Color("row"))
	row.icon = ui:Icon(row, 24)
	row.icon:SetPoint("LEFT", ui:P(4), 0)
	row.icon:SetScript("OnLeave", function()
		OL.UI:HideTip()
	end)
	row.remove = ui:FlatButton(row, "\195\151", 20, 20, "ghost")
	ui:Face(row.remove:GetFontString(), 15)
	row.remove:SetPoint("RIGHT", -ui:P(6), 0)
	row.remove:SetTip("Remove", "Double-click to drop this item from the list.")
	row.trade = ui:FlatButton(row, "Trade", 56, 20)
	row.trade:SetPoint("RIGHT", row.remove, "LEFT", -ui:P(4), 0)
	row.link = ui:Text(row, "OVERLAY", "GameFontHighlightSmall")
	row.link:SetPoint("TOPLEFT", row.icon, "TOPRIGHT", ui:P(6), 0)
	row.link:SetPoint("RIGHT", row.trade, "LEFT", -ui:P(8), 0)
	row.link:SetJustifyH("LEFT")
	row.link:SetWordWrap(false)
	row.winner = ui:Text(row, "OVERLAY", "GameFontHighlightSmall", 11)
	row.winner:SetPoint("BOTTOMLEFT", row.icon, "BOTTOMRIGHT", ui:P(6), 0)
	row.winner:SetJustifyH("LEFT")
	row.winner:SetWordWrap(false)
	row.dot = ui:Strip(row, "ARTWORK", ui:Color("faint"))
	row.dot:SetSize(ui:P(5), ui:P(5))
	row.dot:SetPoint("LEFT", row.winner, "RIGHT", ui:P(8), 0)
	row.range = ui:Text(row, "OVERLAY", "GameFontDisableSmall", 11)
	row.range:SetPoint("LEFT", row.dot, "RIGHT", ui:P(4), 0)
	row.range:SetPoint("RIGHT", row.trade, "LEFT", -ui:P(8), 0)
	row.range:SetJustifyH("LEFT")
	row.range:SetWordWrap(false)
	return row
end

function Trade:Remove(key)
	for index, entry in ipairs(self.list) do
		if entry.key == key then
			table.remove(self.list, index)
			break
		end
	end
	self:Save()
	self:Refresh()
end

-- The item was reopened or reassigned: nothing is owed for it any more.
function Trade:Unaward(sessionId, index)
	local key = tostring(sessionId or "") .. ":" .. tostring(index)
	for position, entry in ipairs(self.list) do
		if entry.key == key then
			table.remove(self.list, position)
			self:Save()
			if self.frame and self.frame:IsShown() then
				if #self.list == 0 then
					self:Hide()
				else
					self:Refresh()
				end
			end
			return
		end
	end
end

function Trade:Start(entry)
	local unit = OL:GroupUnit(entry.winner)
	if not unit then
		OL:Print(OL:ShortName(entry.winner) .. " is not in the group.")
		return
	end
	if CheckInteractDistance then
		local ok, near = pcall(CheckInteractDistance, unit, 2)
		if ok and not near then
			OL:Print("Move closer to trade with " .. OL:ShortName(entry.winner) .. ".")
			return
		end
	end
	self.lastTarget = entry.winner
	self.lastTargetAt = GetTime()
	if not pcall(InitiateTrade, unit) then
		OL:Print("Couldn't open a trade with " .. OL:ShortName(entry.winner) .. ".")
	end
end

function Trade:FrameTarget()
	if not TradeFrameRecipientNameText or not TradeFrameRecipientNameText.GetText then
		return nil
	end
	local ok, value = pcall(TradeFrameRecipientNameText.GetText, TradeFrameRecipientNameText)
	local text = ok and plainText(value) or nil
	if not text then
		return nil
	end
	return text:gsub("%s*%(%*%)%s*$", "")
end

function Trade:NpcTarget()
	if not UnitExists("NPC") or UnitIsUnit("NPC", "player") then
		return nil
	end
	local ok, name = pcall(UnitName, "NPC")
	return ok and plainText(name) or nil
end

function Trade:OnTradeClosed()
	self.trading = false
	if self.infoTimer then
		self.infoTimer:Cancel()
	end
	self.infoTimer = C_Timer.NewTimer(1, function()
		self.infoTimer = nil
		self.accepted = {}
		self.received = {}
		self:WatchInfo(false)
	end)
end

function Trade:ForWinner(name)
	local short = OL:ShortName(name)
	local matches = {}
	for _, entry in ipairs(self.list) do
		if entry.winner == short then
			matches[#matches + 1] = entry
		end
	end
	return matches
end

function Trade:PartnerFromUnit()
	if not UnitExists("NPC") or UnitIsUnit("NPC", "player") then
		return nil
	end
	for _, entry in ipairs(self.list) do
		local unit = OL:GroupUnit(entry.winner)
		if unit and UnitIsUnit(unit, "NPC") then
			return entry.winner
		end
	end
	return self:NpcTarget()
end

function Trade:OnTradeShow()
	self.trading = true
	self.partner = nil
	self.accepted = {}
	self.received = {}
	self:WatchInfo(true)
	local recent = self.lastTarget
	if not self.lastTargetAt or GetTime() - self.lastTargetAt > 5 then
		recent = nil
	end
	local target = self:FrameTarget() or self:PartnerFromUnit() or recent
	if not target then
		return
	end
	self.partner = target
	local matches = self:ForWinner(target)
	if #matches > 0 then
		self:Place(matches)
	end
end

function Trade:PlaceOne(bag, slot, tradeSlot, entry)
	if not self.trading then
		return
	end
	local function fail()
		pcall(ClearCursor)
		OL:Print("Couldn't add " .. entry.link .. " to the trade.")
	end
	local info = C_Container.GetContainerItemInfo(bag, slot)
	if not info or info.isLocked or not info.hyperlink then
		fail()
		return
	end
	pcall(ClearCursor)
	if not pcall(C_Container.PickupContainerItem, bag, slot) or not pcall(ClickTradeButton, tradeSlot) then
		fail()
	end
end

function Trade:Place(entries)
	local reserved = {}
	local tradeSlot = 1
	local maxSlots = 6
	for _, entry in ipairs(entries) do
		if tradeSlot > maxSlots then
			break
		end
		local bag, slot = OL.Items:FindTradeSlot(entry, reserved)
		if bag and slot then
			reserved[bag .. ":" .. slot] = true
			local delay = (tradeSlot - 1) * 0.1
			local placeBag, placeSlot, placeIndex = bag, slot, tradeSlot
			if delay <= 0 then
				self:PlaceOne(placeBag, placeSlot, placeIndex, entry)
			else
				C_Timer.After(delay, function()
					self:PlaceOne(placeBag, placeSlot, placeIndex, entry)
				end)
			end
			tradeSlot = tradeSlot + 1
		else
			OL:Print("Couldn't find " .. entry.link .. " in your bags.")
		end
	end
	if tradeSlot > maxSlots then
		OL:Print("Added 6 items. Trade again for the rest.")
	end
end

local function tradeLinks(read)
	local links = {}
	for index = 1, 6 do
		local ok, link = pcall(read, index)
		if ok and plainText(link) then
			links[#links + 1] = link
		end
	end
	return links
end

function Trade:OnAccept()
	self.partner = self.partner or self:FrameTarget()
	self.accepted = tradeLinks(GetTradePlayerItemLink)
	self.received = tradeLinks(GetTradeTargetItemLink)
end

function Trade:OnInfo(errorType, message)
	if errorType ~= LE_GAME_ERR_TRADE_COMPLETE and message ~= ERR_TRADE_COMPLETE then
		return
	end
	local partner = self.partner and OL:ShortName(self.partner) or nil
	local removed = false
	-- Handing the leader loot to give out is not a mistake.
	local handover = partner and OL.Session:IsActive() and OL.RaidMode:IsLeader(partner)
	for _, link in ipairs(self.accepted) do
		local matchIndex
		local wrong
		for index, entry in ipairs(self.list) do
			if sameLink(entry.link, link) then
				if partner and entry.winner == partner then
					matchIndex = index
					wrong = nil
					break
				end
				wrong = wrong or entry
			end
		end
		if matchIndex then
			table.remove(self.list, matchIndex)
			removed = true
		elseif wrong and not handover then
			local other = partner and OL:ShortName(partner) or "someone else"
			OL:Print(wrong.link .. " was traded to " .. other .. " instead of " .. OL:ShortName(wrong.winner) .. ".")
		end
	end
	if removed then
		self:Save()
		self:Refresh()
	end
	local received = self.received
	self.accepted = {}
	self.received = {}
	OL.Session:Received(partner, received)
end
