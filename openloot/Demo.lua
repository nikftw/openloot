local OL = OpenLoot

-- /ol demo: a simulated loot session on this client alone. Fourteen sample
-- raiders answer the items over about half a minute, three sample officers
-- vote, and you respond, vote, award, reassign, skip and disenchant as in a
-- real raid. Nothing is sent to anyone and nothing is kept: history, trades
-- and the saved session are put aside while it runs and put back after.

OL.Demo = {}
local Demo = OL.Demo

-- A reload or logout mid-demo saves the real data, never the demo's.
-- Listened to only while the demo runs.
local logout = CreateFrame("Frame")
logout:SetScript("OnEvent", function()
	if Demo.on then
		Demo:ReleaseSaves()
	end
end)

local TICK = 0.15

-- name, class, rank, officer note
local RAIDERS = {
	{ "Veyra", "PALADIN", "Officer", "Main" },
	{ "Nyx", "MAGE", "Officer", "Main" },
	{ "Holt", "WARRIOR", "Officer", "Main" },
	{ "Thorn", "HUNTER", "Raider", "Main" },
	{ "Sable", "ROGUE", "Raider", "Main" },
	{ "Bramble", "DRUID", "Raider", "Clone1" },
	{ "Quarrel", "WARRIOR", "Raider", "Main" },
	{ "Moss", "SHAMAN", "Raider", "Main" },
	{ "Cinder", "MAGE", "Raider", "Clone1" },
	{ "Lark", "PRIEST", "Raider", "Main" },
	{ "Ash", "WARLOCK", "Raider", "Main" },
	{ "Wren", "DRUID", "Raider", "Clone2" },
	{ "Piper", "HUNTER", "Raider", "Clone1" },
	{ "Gale", "SHAMAN", "Raider", "Main" },
}

-- Molten Core drops: item id, item level. The first DEMO_ITEMS the client
-- knows are used, repeated if it knows fewer. Two are held by raiders, not you,
-- to show the holder trading what was awarded.
local LOOT = {
	{ 16800, 66 }, { 16901, 76 }, { 18814, 78 }, { 17076, 77 },
	{ 18821, 67 }, { 19147, 66 }, { 17063, 78 }, { 18820, 66 },
	{ 16916, 76 }, { 17102, 78 }, { 17110, 70 }, { 18817, 78 },
	{ 17182, 80 }, { 19019, 80 }, { 18803, 66 }, { 18806, 66 },
	{ 18808, 66 }, { 18809, 66 }, { 18810, 66 }, { 18811, 66 },
	{ 18812, 66 }, { 18813, 66 }, { 18815, 66 }, { 18816, 70 },
	{ 18822, 68 }, { 18823, 66 }, { 18824, 66 }, { 18829, 66 },
	{ 18832, 70 }, { 18842, 70 }, { 19136, 71 }, { 19137, 74 },
	{ 19138, 78 }, { 17069, 75 }, { 17071, 68 }, { 17073, 68 },
}
local DEMO_ITEMS = 30
local HELD_BY = { [4] = "Thorn", [9] = "Moss" }
local GEAR = { "16812", "16814", "16822", "16830", "16835", "16839", "18203", "17069" }
local NOTES = { "Main set", "Off spec heals", "Minor upgrade", "For PvP set", "Would complete 3-set" }

local function pick(list)
	return list[math.random(#list)]
end

function Demo:IsOn()
	return self.on and true or false
end

-- What the rest of the addon reads while the demo runs.
function Demo:Roster()
	return self.on and self.roster or nil
end

function Demo:Info(short)
	return self.on and self.council and self.council[short] or nil
end

function Demo:HoldSaves()
	local db = OL.db
	self.held = { history = db.history, trades = db.trades, session = db.session, scan = db.scan }
	db.history = { sessions = {}, order = {} }
	db.trades = {}
	db.session = nil
	db.scan = nil
	OL.Trade.list = db.trades
end

function Demo:ReleaseSaves()
	local held = self.held
	if not held or not OL.db then
		return
	end
	self.held = nil
	OL.db.history = held.history
	OL.db.trades = held.trades
	OL.db.session = held.session
	OL.db.scan = held.scan
	OL.Trade.list = OL.db.trades
	OL.Trade:SyncListen()
end

function Demo:BuildRoster()
	local myName = OL:FullName("player")
	local me = OL:Me()
	local _, myClass = UnitClass("player")
	local list, byShort = {}, {}
	local function add(name, classFile)
		local member = { name = name, short = OL:ShortName(name), classFile = classFile, online = true }
		if member.short == "" then
			member.short = name
		end
		list[#list + 1] = member
		byShort[member.short] = member
	end
	add(myName, myClass)
	self.council = {
		[me] = { name = myName, rankName = "Officer", rankIndex = 0, officerNote = "Main", council = true },
	}
	for _, raider in ipairs(RAIDERS) do
		add(raider[1], raider[2])
		self.council[raider[1]] = {
			name = raider[1],
			rankName = raider[3],
			rankIndex = raider[3] == "Officer" and 1 or 3,
			officerNote = raider[4],
			council = raider[3] == "Officer",
		}
	end
	self.roster = { list = list, byShort = byShort, leader = myName }
end

function Demo:Start()
	if self.on then
		self:Stop(true)
	end
	if OL.Session:IsActive() or OL.Session.pending then
		OL:Print("Close the current loot session before starting the demo.")
		return
	end
	if OL.RaidMode:IsOn() then
		OL:Print("OpenLoot is running for this raid. Start the demo outside a raid.")
		return
	end
	self:HoldSaves()
	self.on = true
	logout:RegisterEvent("PLAYER_LOGOUT")
	self:BuildRoster()
	OL:RosterChanged()

	local me = OL:Me()
	local items = {}
	local function add(itemID, ilvl, holder)
		if not itemID or not C_Item.GetItemInfoInstant("item:" .. itemID) then
			return
		end
		local item = OL.Session:Prepare({ packed = tostring(itemID), ilvl = ilvl, holder = holder or me })
		if item.link then
			items[#items + 1] = item
		end
	end
	for index, loot in ipairs(LOOT) do
		if #items < DEMO_ITEMS then
			add(loot[1], loot[2], HELD_BY[index])
		end
	end
	-- A client without those items: use what you are wearing instead.
	if #items < 4 then
		for slot = 1, 17 do
			local itemID = GetInventoryItemID("player", slot)
			local link = GetInventoryItemLink("player", slot)
			add(itemID, link and C_Item.GetDetailedItemLevelInfo(link) or 0)
		end
	end
	-- Repeat what the client knows until there are DEMO_ITEMS, so a long
	-- list always shows how the windows scroll.
	local known = #items
	for index = known + 1, known > 0 and DEMO_ITEMS or 0 do
		local source = items[(index - 1) % known + 1]
		local copy = OL.Session:Prepare({ packed = source.packed, ilvl = source.ilvl, holder = me })
		if copy.link then
			items[#items + 1] = copy
		end
	end
	if #items == 0 then
		self.on = false
		logout:UnregisterEvent("PLAYER_LOGOUT")
		self.roster = nil
		self.council = nil
		OL:RosterChanged()
		self:ReleaseSaves()
		OL:Print("The demo could not find any items to show.")
		return
	end
	local id = string.format("demo-%x", time())
	self.id = id
	OL.Session.active = { id = id, items = items, owner = OL:FullName("player") }
	OL.Session:OpenSessionWindows()
	OL.History:Ensure(id, time(), "OpenLoot demo", nil)
	OL.Session:Bind()
	OL.CouncilFrame.selected = 1
	OL.Session:ShowUI()

	self:QueueResponses(items)
	OL:Print("Demo on: " .. #RAIDERS .. " sample raiders are answering " .. #items .. " items. Respond in the loot window, then vote, award and reassign in the council window. Nothing is sent to anyone. /ol demo off, or close the council window, to end it.")
end

-- Every sample raider answers every item, in a random order, a few a tick.
-- Once an item has every answer, the sample officers vote on it.
function Demo:QueueResponses(items)
	local queue = {}
	for index = 1, #items do
		for _, raider in ipairs(RAIDERS) do
			queue[#queue + 1] = { index = index, name = raider[1] }
		end
	end
	for position = #queue, 2, -1 do
		local other = math.random(position)
		queue[position], queue[other] = queue[other], queue[position]
	end
	local left = {}
	for index = 1, #items do
		left[index] = #RAIDERS
	end
	self.ticker = C_Timer.NewTicker(TICK, function()
		local active = OL.Session.active
		if not self.on or not active or active.id ~= self.id then
			self:StopTicker()
			return
		end
		for _ = 1, math.random(1, 2) do
			local entry = table.remove(queue)
			if not entry then
				self:StopTicker()
				return
			end
			self:Answer(active, entry.index, entry.name)
			left[entry.index] = left[entry.index] - 1
			if left[entry.index] == 0 then
				self:Ballots(active, entry.index)
			end
		end
	end)
end

function Demo:StopTicker()
	if self.ticker then
		self.ticker:Cancel()
		self.ticker = nil
	end
end

function Demo:Answer(active, index, name)
	local item = active.items[index]
	if not item or item.awardedTo or item.closed then
		return
	end
	local roll = math.random(100)
	local response = roll <= 25 and "BIS" or roll <= 55 and "UPGRADE" or roll <= 75 and "OFFSPEC" or "PASS"
	local slotIlvl, note, first, second
	if response ~= "PASS" then
		slotIlvl = (item.ilvl or 0) > 0 and (item.ilvl - math.random(-4, 22)) or nil
		note = math.random(4) == 1 and pick(NOTES) or nil
		first = pick(GEAR)
		if item.equipLoc == "INVTYPE_FINGER" or item.equipLoc == "INVTYPE_TRINKET" then
			second = pick(GEAR)
		end
	end
	OL.Session:ApplyVote(active.id, index, name, response, slotIlvl, note, first, second)
end

-- Each sample officer votes for one of the strongest answers.
local ORDER = { BIS = 1, UPGRADE = 2, OFFSPEC = 3 }

function Demo:Ballots(active, index)
	local item = active.items[index]
	local best = {}
	for voter, vote in pairs(item.votes) do
		if ORDER[vote.response] then
			best[#best + 1] = { name = voter, order = ORDER[vote.response], gain = item.ilvl - (vote.slotIlvl or item.ilvl) }
		end
	end
	if #best == 0 then
		return
	end
	table.sort(best, function(a, b)
		if a.order ~= b.order then
			return a.order < b.order
		end
		return a.gain > b.gain
	end)
	local delay = 0.5
	for _, raider in ipairs(RAIDERS) do
		if raider[3] == "Officer" then
			local choice = best[math.random(math.min(2, #best))].name
			C_Timer.After(delay, function()
				if self.on and OL.Session.active and OL.Session.active.id == active.id and not item.awardedTo and not item.closed then
					OL.Session:ApplyBallot(active.id, index, raider[1], choice)
				end
			end)
			delay = delay + 0.4
		end
	end
end

function Demo:Stop(quiet)
	if not self.on then
		if not quiet then
			OL:Print("The demo is not running.")
		end
		return
	end
	self:StopTicker()
	OL.Session:Clear()
	self.on = false
	logout:UnregisterEvent("PLAYER_LOGOUT")
	self.roster = nil
	self.council = nil
	self.id = nil
	OL:RosterChanged()
	self:ReleaseSaves()
	if #OL.Trade.list == 0 then
		OL.Trade:Hide()
	elseif OL.Trade.frame and OL.Trade.frame:IsShown() then
		OL.Trade:Refresh()
	end
	if OL.History.frame and OL.History.frame:IsShown() then
		OL.History.selected = OL.db.history.order[1]
		OL.History:Refresh()
	end
	if not quiet then
		OL:Print("Demo off. Nothing from it was kept.")
	end
end

function Demo:Slash(rest)
	local sub = (rest or ""):lower()
	if sub == "off" or sub == "stop" or (sub == "" and self.on) then
		self:Stop(false)
		return
	end
	self:Start()
end
