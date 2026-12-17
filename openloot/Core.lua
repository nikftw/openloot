local ADDON = "openloot"

OpenLoot = OpenLoot or {}
local OL = OpenLoot

-- Demo.lua replaces this. WoW only loads a file newly added to the .toc after
-- a full game restart, so until then the rest of the addon sees "no demo".
OL.Demo = {
	IsOn = function()
		return false
	end,
	Roster = function()
		return nil
	end,
	Info = function()
		return nil
	end,
	Slash = function()
		OL:Print("The demo is not loaded yet: fully quit and restart WoW (a /reload is not enough for a new addon file).")
	end,
}
-- Settings.lua replaces this, for the same reason: a /reload after updating
-- does not load the new file, and OpenLoot must keep working until a restart.
OL.Settings = {
	Init = function() end,
	NotifySession = function() end,
	Toggle = function()
		OL:Print("Settings need a full restart of WoW after this update (a /reload is not enough).")
	end,
	ToggleLootWindows = function()
		OL.Session:ShowUI()
	end,
	ToggleMinimap = function()
		OL.Settings.Toggle()
	end,
}
local events
local listening = {}

OL.PREFIX = "OpenLoot"
OL.RESPONSES = {
	{ id = "BIS", text = "BIS", code = "B" },
	{ id = "UPGRADE", text = "Upgrade", code = "U" },
	{ id = "OFFSPEC", text = "Offspec", code = "O" },
	{ id = "PASS", text = "Pass", code = "P" },
}
local responseById, responseByCode = {}, {}
for _, response in ipairs(OL.RESPONSES) do
	responseById[response.id] = response
	responseByCode[response.code] = response
end

local defaults = {
	history = { sessions = {}, order = {} },
	trades = {},
	activeRaid = nil,
	declinedMap = nil,
	passTouch = nil,
	looted = {},
	frames = {},
	-- What /ol config changes. See Settings.lua.
	settings = {
		scale = 1,
		fontSize = 12,
		locked = false,
		sound = true,
		flash = true,
		minimap = true,
		minimapAngle = 200,
	},
}

local function copyDefaults(dst, src)
	if type(dst) ~= "table" then
		dst = {}
	end
	for key, value in pairs(src) do
		if type(value) == "table" then
			dst[key] = copyDefaults(dst[key], value)
		elseif dst[key] == nil then
			dst[key] = value
		end
	end
	return dst
end

function OL:Print(message)
	print("|cff6cb6ffOpenLoot|r: " .. tostring(message))
end

function OL:RememberWindow(name, shown)
	if not self.db then
		return
	end
	self.db.windows = self.db.windows or {}
	self.db.windows[name] = shown and true or false
end

function OL:WatchWindow(frame, name)
	frame:HookScript("OnShow", function()
		OL:RememberWindow(name, true)
	end)
	frame:HookScript("OnHide", function()
		OL:RememberWindow(name, false)
	end)
end

-- A name's short form never changes, so each is worked out once.
local shortNames = {}

function OL:ShortName(name)
	if not name or name == "" then
		return ""
	end
	if issecretvalue and issecretvalue(name) then
		return ""
	end
	local known = shortNames[name]
	if known then
		return known
	end
	local ok, short = pcall(Ambiguate, name, "short")
	if not ok or not short or short == "" then
		return ""
	end
	shortNames[name] = short
	return short
end

-- The group, read once after each roster change: everyone's name, short
-- name, class, unit and online state in roster order, by short name, and the
-- leader. Solo, it holds just this character.
local roster

function OL:Roster()
	local demo = self.Demo and self.Demo:Roster()
	if demo then
		return demo
	end
	if roster then
		return roster
	end
	local list, byShort, leader = {}, {}, nil
	local function add(name, classFile, unit, online, isLeader)
		local member = { name = name, short = self:ShortName(name), classFile = classFile, unit = unit, online = online }
		list[#list + 1] = member
		byShort[member.short] = member
		if isLeader then
			leader = name
		end
	end
	if IsInRaid() then
		for index = 1, GetNumGroupMembers() do
			local name, rank, _, _, _, classFile, _, online = GetRaidRosterInfo(index)
			if name then
				add(name, classFile, "raid" .. index, online ~= false, rank == 2)
			end
		end
	else
		add(self:FullName("player"), select(2, UnitClass("player")), "player", true, UnitIsGroupLeader("player"))
		for index = 1, GetNumSubgroupMembers() do
			local unit = "party" .. index
			if UnitExists(unit) then
				add(self:FullName(unit), select(2, UnitClass(unit)), unit, true, UnitIsGroupLeader(unit))
			end
		end
	end
	roster = { list = list, byShort = byShort, leader = leader }
	return roster
end

function OL:RosterChanged()
	roster = nil
end

function OL:FullName(unit)
	unit = unit or "player"
	return GetUnitName(unit, true) or UnitName(unit) or ""
end

function OL:Me()
	if not self.me then
		local short = self:ShortName(self:FullName("player"))
		if short == "" then
			return short
		end
		self.me = short
	end
	return self.me
end

-- The demo is a development tool. The .toc of a development copy says
-- "## X-Demo: 1" and lists Demo.lua; build.sh leaves both out of a release.
function OL:HasDemo()
	return C_AddOns.GetAddOnMetadata(ADDON, "X-Demo") == "1"
end

function OL:Version()
	return C_AddOns.GetAddOnMetadata(ADDON, "Version") or "0"
end

function OL:CompareVersion(left, right)
	local function parts(text)
		local values = {}
		for piece in tostring(text or "0"):gmatch("%d+") do
			values[#values + 1] = tonumber(piece) or 0
		end
		return values
	end
	local a = parts(left)
	local b = parts(right)
	local count = math.max(#a, #b)
	for index = 1, count do
		local av = a[index] or 0
		local bv = b[index] or 0
		if av < bv then
			return -1
		end
		if av > bv then
			return 1
		end
	end
	return 0
end

function OL:GroupUnit(name)
	local short = self:ShortName(name)
	if short == "" then
		return nil
	end
	if short == self:Me() then
		return "player"
	end
	local member = self:Roster().byShort[short]
	return member and member.unit or nil
end

function OL:ResponseText(id)
	local response = responseById[id]
	return response and response.text or id or ""
end

function OL:ResponseCode(id)
	local response = responseById[id]
	return response and response.code or ""
end

function OL:ResponseFromCode(code)
	local response = responseByCode[code]
	return response and response.id or nil
end

function OL:IsLive()
	local _, instanceType = GetInstanceInfo()
	return instanceType == "raid"
end

function OL:Listen(eventName, enabled)
	if enabled then
		if listening[eventName] then
			return
		end
		if pcall(events.RegisterEvent, events, eventName) then
			listening[eventName] = true
		end
	elseif listening[eventName] then
		listening[eventName] = nil
		pcall(events.UnregisterEvent, events, eventName)
	end
end

function OL:IsListening(eventName)
	return listening[eventName] and true or false
end

-- Group events only while they can matter. Solo: just GROUP_JOINED. In a
-- party: roster changes (a party made a raid) and leaving. In a raid: addon
-- messages too, the busiest event a raid has. force keeps the group events on
-- for the few seconds after a loading screen, before group info has loaded.
function OL:SyncGroupListen(force)
	local grouped = force or IsInGroup()
	local raid = force or IsInRaid()
	self:Listen("GROUP_JOINED", true)
	-- A client without GROUP_JOINED has to watch the roster to see a join.
	local needRoster = grouped or not self:IsListening("GROUP_JOINED")
	self:Listen("GROUP_ROSTER_UPDATE", needRoster)
	self:Listen("GROUP_LEFT", grouped)
	self:Listen("CHAT_MSG_ADDON", raid)
end

function OL:Wake(arrived)
	self.awake = true
	self.RaidMode:SyncListen()
	self.Council:EnsureSelf()
	self.RaidMode:OnEnter(arrived)
	if self.Trade then
		self.Trade:ShowIfPending()
	end
end

function OL:Sleep()
	self.RaidMode:OnZone()
	if not self.awake then
		return
	end
	self.awake = false
	self:Listen("START_LOOT_ROLL", false)
	self:Listen("CONFIRM_LOOT_ROLL", false)
	self:Listen("LOOT_READY", false)
	self:Listen("CONFIRM_LOOT_DISTRIBUTION", false)
	self:Listen("CHAT_MSG_LOOT", false)
end

-- loading: a login, reload or loading screen. Inside a raid that, or the
-- first zone change that puts us inside, asks the leader about OpenLoot.
function OL:SyncPresence(loading)
	if self:IsLive() then
		self:Wake(loading or not self.RaidMode.wasInRaidInstance)
	else
		self:Sleep()
		self.Session:CatchUp()
		self.RaidMode:MaybeAsk()
	end
end

function OL:InitDB()
	OpenLootDB = copyDefaults(OpenLootDB, defaults)
	self.db = OpenLootDB
end

function OL:Slash(message)
	local cmd = message:match("^(%S*)")
	cmd = (cmd or ""):lower()
	if cmd == "run" then
		self.Session:Run()
	elseif cmd == "demo" and self:HasDemo() then
		self.Demo:Slash(message:match("^%S+%s+(.+)$"))
	elseif cmd == "h" or cmd == "history" then
		self.History:Toggle()
	elseif cmd == "trade" then
		self.Trade:Show()
	elseif cmd == "v" or cmd == "version" then
		self.Versions:Toggle()
	elseif cmd == "config" or cmd == "settings" or cmd == "options" then
		self.Settings:Toggle()
	elseif cmd == "show" or cmd == "loot" then
		self.Settings:ToggleLootWindows()
	elseif cmd == "minimap" then
		self.Settings:ToggleMinimap()
	elseif cmd == "mule" then
		local name = message:match("^%S+%s+(.+)$")
		self.RaidMode:SetMule(name)
	else
		self:Help()
	end
end

local HELP = {
	{ "run", "Start a loot session (raid leader)" },
	{ "show", "Show or hide the loot windows" },
	{ "mule {name}", "That character collects the loot; /ol mule alone clears it" },
	{ "trade", "Items in your bags awarded to someone else" },
	{ "h", "Award history: search, by player, CSV export" },
	{ "v", "Who has which OpenLoot version" },
	{ "config", "Settings: size, text, lock, sound, minimap" },
	{ "minimap", "Show or hide the minimap button" },
}

function OL:Help()
	self:Print("Commands (/ol or /openloot):")
	local lines = {}
	for _, entry in ipairs(HELP) do
		lines[#lines + 1] = entry
	end
	if self:HasDemo() then
		lines[#lines + 1] = { "demo", "A sample loot session on your client only; /ol demo off ends it" }
	end
	for _, entry in ipairs(lines) do
		print("   |cff6cb6ff/ol " .. entry[1] .. "|r  |cff8f97a6" .. entry[2] .. "|r")
	end
end

local handlers = {}

function handlers.ADDON_LOADED(name)
	if name ~= ADDON then
		return
	end
	OL:InitDB()
	OL.Items:PruneLoot()
	OL.Comms:Init()
	OL.Council:Init()
	OL.RaidMode:Init()
	OL.Session:Init()
	OL.History:Init()
	OL.Trade:Init()
	OL.Versions:Init()
	OL.Settings:Init()
	OL.ready = true
	OL:Listen("ADDON_LOADED", false)
end

-- Every loading screen: login, reload, and zoning into or out of an
-- instance. Entering or leaving a raid always has one, so no zone events.
function handlers.PLAYER_ENTERING_WORLD()
	OL:SyncGroupListen(true)
	OL:SyncPresence(true)
	OL.RaidMode:ValidateSoon()
end

function handlers.GROUP_JOINED()
	OL:SyncGroupListen()
	handlers.GROUP_ROSTER_UPDATE()
end

function handlers.GROUP_LEFT()
	OL:RosterChanged()
	OL.RaidMode:OnGroupLeft()
	if not OL:IsLive() then
		OL:Sleep()
	end
	OL:SyncGroupListen()
end

function handlers.START_LOOT_ROLL(rollID)
	OL.RaidMode:OnLootRoll(rollID)
end

function handlers.CONFIRM_LOOT_ROLL(rollID, rollType)
	OL.RaidMode:SkipRollConfirm(rollID, rollType)
end

-- A raid forming, or anyone joining, going offline or changing role, fires a
-- burst of these. The roster is re-read once, a moment after the burst.
local rosterQueued = false

local function rosterSettled()
	rosterQueued = false
	OL:SyncGroupListen()
	OL.RaidMode:OnRoster()
end

function handlers.GROUP_ROSTER_UPDATE()
	OL:RosterChanged()
	if not rosterQueued then
		rosterQueued = true
		C_Timer.After(0.3, rosterSettled)
	end
end

function handlers.CHAT_MSG_LOOT(text)
	OL.Items:RecordLoot(text)
end

function handlers.LOOT_READY()
	OL.RaidMode:OnMasterLoot()
end

function handlers.CONFIRM_LOOT_DISTRIBUTION(slot)
	OL.RaidMode:SkipLootConfirm(slot)
end

function handlers.CHAT_MSG_ADDON(prefix, message, _, sender)
	if prefix == OL.PREFIX then
		OL.Comms:OnMessage(sender, message)
	end
end

function handlers.TRADE_SHOW()
	OL.Trade:OnTradeShow()
end

function handlers.TRADE_CLOSED()
	OL.Trade:OnTradeClosed()
end

function handlers.TRADE_ACCEPT_UPDATE()
	OL.Trade:OnAccept()
end

function handlers.UI_INFO_MESSAGE(...)
	OL.Trade:OnInfo(...)
end

-- An error in OpenLoot is printed in chat, once per message, and passed to
-- the game's error handler (BugSack and the like) without breaking the rest.
local reported = {}

local function report(err)
	local text = tostring(err)
	if not reported[text] then
		reported[text] = true
		print("|cffff5555OpenLoot error|r: " .. text .. " (version " .. OL:Version() .. ")")
		local handler = geterrorhandler and geterrorhandler()
		if handler then
			pcall(handler, err)
		end
	end
	return text
end

events = CreateFrame("Frame")
OL:Listen("ADDON_LOADED", true)
OL:Listen("PLAYER_ENTERING_WORLD", true)
OL:SyncGroupListen(true)
events:SetScript("OnEvent", function(_, eventName, ...)
	if OL.ready or eventName == "ADDON_LOADED" then
		xpcall(handlers[eventName], report, ...)
	end
end)

SLASH_OPENLOOT1 = "/openloot"
SLASH_OPENLOOT2 = "/ol"
SlashCmdList.OPENLOOT = function(message)
	xpcall(OL.Slash, report, OL, message or "")
end
