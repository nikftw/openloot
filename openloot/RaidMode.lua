local OL = OpenLoot

OL.RaidMode = {}
local Raid = OL.RaidMode

-- Loot while OpenLoot is on. The collector is the pack mule, or the raid
-- leader when no mule is set. Only the raid leader can be master looter.
--
--   Group loot   the collector has Pass on Loot off and needs every roll;
--                everyone else (the leader too, when a mule is set) passes.
--   Master loot  the leader loots the boss and every item goes straight to
--                the collector, with no prompt and no chat message.
--
-- Nothing here sends addon messages during the raid. The leader broadcasts
-- the state once when OpenLoot is turned on or the mule changes. Everyone
-- else with the addon asks the leader once after logging in, reloading or
-- joining the group, inside the instance or not, and the answer sets their
-- Pass on Loot.
--
-- Pass on Loot is only ever forced for the raid whose leader turned OpenLoot
-- on. The saved state names that leader and is dropped (Pass on Loot put back)
-- when: the group is left; we are not in a raid group a few seconds after
-- logging in (the group broke up while we were offline); the raid has a
-- different leader; the leader does not confirm it within CONFIRM_WAIT of
-- being asked; or, for the runner, we are no longer the raid leader.

local function mapID()
	return select(8, GetInstanceInfo())
end

local PROMPT_RETRY = 2
local PROMPT_TRIES = 30
local CONFIRM_WAIT = 30
local LOGIN_SETTLE = 10

function Raid:Init()
	self.wasInRaidInstance = false
	self.needAsk = true
	self.promptWanted = false
	OL.db.declinedMap = nil
end

-- Ask once a raid group and its leader are known; a party never asks. needAsk
-- is set at login or reload, and again after leaving a group, so the next
-- raid gets asked too (a party converted to a raid asks on that roster update).
function Raid:MaybeAsk()
	if not self.needAsk or not IsInRaid() or UnitIsGroupLeader("player") or not self:LeaderName() then
		return
	end
	self.needAsk = false
	-- Start waiting before asking: the answer can arrive inside the send.
	self:AwaitLeader()
	OL.Session:AskLeader()
end

-- Saved raider state is only kept if the leader confirms it. A leader who is
-- not running OpenLoot (or has an older addon that stays silent) never does.
function Raid:AwaitLeader()
	local raid = OL.db.activeRaid
	if not raid or not raid.on or raid.isRunner then
		return
	end
	local token = {}
	self.awaiting = token
	C_Timer.After(CONFIRM_WAIT, function()
		if self.awaiting ~= token then
			return
		end
		self.awaiting = nil
		local now = OL.db.activeRaid
		if now and now.on and not now.isRunner then
			self:Drop("the raid leader is not running it.")
		end
	end)
end

-- Is the saved state still about the raid we are in? strict also drops it
-- when we are not in a raid group at all; that is only trusted once group
-- info has had time to load after a login or loading screen.
function Raid:Validate(strict)
	local raid = OL.db.activeRaid
	if not raid or not raid.on then
		return
	end
	if not IsInRaid() then
		if strict then
			self:Drop("you are not in a raid group.")
		end
		return
	end
	if raid.isRunner then
		if not UnitIsGroupLeader("player") then
			self:Drop("you are no longer the raid leader.")
		end
		return
	end
	local leader = OL:Roster().leader
	if leader and raid.leader and OL:ShortName(leader) ~= raid.leader then
		self:Drop("this raid has a different leader.")
	end
end

function Raid:ValidateSoon()
	local token = {}
	self.settling = token
	C_Timer.After(LOGIN_SETTLE, function()
		if self.settling == token then
			self.settling = nil
			-- Group info has loaded: drop the group events if we are solo.
			OL:SyncGroupListen()
			self:Validate(true)
		end
	end)
end

function Raid:Drop(why)
	self.awaiting = nil
	self:Off()
	self.needAsk = true
	OL:Print("OpenLoot is off: " .. why .. " Pass on Loot is back as it was.")
end

function Raid:GetPass()
	return GetOptOutOfLoot() and true or false
end

function Raid:SetPass(enabled)
	enabled = enabled and true or false
	if self:GetPass() ~= enabled then
		SetOptOutOfLoot(enabled)
	end
end

function Raid:RememberPass()
	if not OL.db.passTouch then
		OL.db.passTouch = { previous = self:GetPass() }
	end
end

function Raid:ApplyRaiderPass()
	self:RememberPass()
	self:SetPass(true)
end

function Raid:RestorePass()
	if OL.db.passTouch then
		self:SetPass(OL.db.passTouch.previous and true or false)
		OL.db.passTouch = nil
	end
end

function Raid:IsRunner()
	local raid = OL.db.activeRaid
	return raid and raid.on and raid.isRunner or false
end

function Raid:MuleName()
	local raid = OL.db.activeRaid
	local name = raid and raid.mule
	if not name or name == "" then
		return nil
	end
	return name
end

function Raid:IsMule()
	local mule = self:MuleName()
	return mule ~= nil and OL:ShortName(mule) == OL:Me()
end

function Raid:IsCollector()
	if not self:IsOn() then
		return false
	end
	if self:MuleName() then
		return self:IsMule()
	end
	return self:IsRunner()
end

function Raid:IsOn()
	local raid = OL.db.activeRaid
	return raid and raid.on or false
end

-- Rolls only matter to the collector, master loot only to the leader, and
-- both only inside the raid.
function Raid:SyncListen()
	local live = OL:IsLive()
	local collect = live and self:IsCollector() and true or false
	local runner = live and self:IsRunner() and true or false
	OL:Listen("START_LOOT_ROLL", collect)
	OL:Listen("CONFIRM_LOOT_ROLL", collect)
	OL:Listen("LOOT_READY", runner)
	OL:Listen("CONFIRM_LOOT_DISTRIBUTION", runner)
	-- Loot lines (for /ol run) in any raid instance, so loot from bosses
	-- killed before OpenLoot was turned on still counts. Cheap: loot only.
	OL:Listen("CHAT_MSG_LOOT", live and true or false)
end

function Raid:ApplyLootRole()
	local collect = self:IsCollector()
	self.collecting = collect
	self:SyncListen()
	if not self:IsOn() then
		return
	end
	if collect then
		self:RememberPass()
		self:SetPass(false)
	else
		self:ApplyRaiderPass()
	end
end

function Raid:LeaderName()
	if UnitIsGroupLeader("player") then
		return OL:FullName("player")
	end
	return OL:Roster().leader
end

-- Messages that only the leader may send check the sender here.
function Raid:IsLeader(sender)
	local leader = self:LeaderName()
	return leader ~= nil and OL:ShortName(sender) == OL:ShortName(leader)
end

-- The raid leader can run OpenLoot and start sessions, whatever their guild
-- rank: no officer rank or council check.
function Raid:CanLead()
	return UnitIsGroupLeader("player") and IsInRaid() and true or false
end

-- T  the leader's loot state: "1" and the mule (empty for none). target
-- whispers it to one raider who asked; nil tells the whole raid.
function Raid:Broadcast(target)
	local SEP = OL.Comms.SEP
	local stamp = self:Stamp(target)
	OL.Comms:Send("T" .. SEP .. "1" .. SEP .. (self:MuleName() or "") .. SEP .. tostring(OL.db.activeRaid.mapID or "") .. SEP .. stamp, target)
end

function Raid:Enable()
	local raid = OL.db.activeRaid
	if raid and raid.on and raid.isRunner and raid.mapID == mapID() then
		-- Already running here: keep the mule, and tell the raid again so
		-- anyone who dropped it while we were away picks it back up.
		self:ApplyLootRole()
		self:Broadcast()
		OL:Print("OpenLoot stays on for this raid.")
		return
	end
	OL.db.activeRaid = { on = true, mapID = mapID(), isRunner = true }
	self:ApplyLootRole()
	self:Broadcast()
	OL:Print("OpenLoot is on. You will automatically need on loot.")
end

-- The leader answered No while OpenLoot was on: turn it off for everyone.
function Raid:TurnOff()
	self:Off()
	self:BroadcastOff()
	OL:Print("OpenLoot is off for this raid.")
end

-- T with "0": OpenLoot is not running. target as in Broadcast.
function Raid:BroadcastOff(target)
	local SEP = OL.Comms.SEP
	OL.Comms:Send("T" .. SEP .. "0" .. SEP .. SEP .. SEP .. self:Stamp(target), target)
end

-- Every T carries when the leader's state last changed. Telling the whole
-- raid is a change and gets a new stamp; answering one raider repeats the
-- current one. Whispers queue behind raid messages, so an answer sent before
-- a change can arrive after it: the raider drops a T older than one it has.
function Raid:Stamp(target)
	if not target then
		OL.db.raidStamp = math.max(time(), (OL.db.raidStamp or 0) + 1)
	end
	return tostring(OL.db.raidStamp or 0)
end

function Raid:Off()
	OL.db.activeRaid = nil
	self.collecting = false
	self:SyncListen()
	self:RestorePass()
end

function Raid:SetMule(text)
	if not self:IsRunner() then
		OL:Print("Only the raid leader running OpenLoot can set the pack mule.")
		return
	end
	local token = text and text:match("^(%S+)") or nil
	local mule = nil
	if token then
		mule = OL:ShortName(token)
		if mule == "" then
			mule = token
		end
	end
	local raid = OL.db.activeRaid
	raid.mule = mule
	raid.muleSeen = mule and OL:GroupUnit(mule) and true or nil
	self:ApplyLootRole()
	self:Broadcast()
	if mule then
		OL:Print(mule .. " is the pack mule and will take the loot.")
	else
		OL:Print("Pack mule cleared. You will take the loot.")
	end
end

function Raid:OnRoster()
	self:Validate(false)
	-- Just given the lead inside a raid: ask whether to run OpenLoot.
	local leading = IsInRaid() and UnitIsGroupLeader("player") and true or false
	if leading and not self.wasLeading and OL:IsLive() then
		self:WantPrompt()
	end
	self.wasLeading = leading
	self:MaybeAsk()
	self:ConsiderPrompt()
	if not self:IsRunner() then
		return
	end
	local raid = OL.db.activeRaid
	local mule = raid and raid.mule
	if not mule then
		return
	end
	if OL:GroupUnit(mule) then
		raid.muleSeen = true
		return
	end
	if not raid.muleSeen then
		return
	end
	raid.mule = nil
	raid.muleSeen = nil
	self:ApplyLootRole()
	self:Broadcast()
	OL:Print(OL:ShortName(mule) .. " left the raid. You will take the loot.")
end

-- The raid leader is asked on every login, reload and zone-in to a raid
-- instance. Group and guild rank are often not known yet right after a
-- loading screen, so the ask waits for them: it retries for a minute, and a
-- roster or guild update tries again sooner.
function Raid:WantPrompt()
	self.promptWanted = true
	self.promptTries = 0
	self:ConsiderPrompt()
end

function Raid:ConsiderPrompt()
	if not self.promptWanted or self.promptOpen then
		return
	end
	if not OL:IsLive() then
		self.promptWanted = false
		return
	end
	if not self:CanLead() then
		-- Right after a loading screen the game can briefly say we are not
		-- the leader, and zoning fires no roster update, so keep retrying for
		-- a while (PROMPT_TRIES x PROMPT_RETRY seconds) after each zone-in.
		self:RetryPrompt()
		return
	end
	self.promptWanted = false
	self:ShowPrompt()
end

function Raid:RetryPrompt()
	if self.promptTimer or (self.promptTries or 0) >= PROMPT_TRIES then
		return
	end
	self.promptTries = (self.promptTries or 0) + 1
	self.promptTimer = true
	C_Timer.After(PROMPT_RETRY, function()
		self.promptTimer = nil
		self:ConsiderPrompt()
	end)
end

-- andThen runs after Yes turns OpenLoot on (/ol run uses it to start).
function Raid:ShowPrompt(andThen)
	self.promptOpen = true
	local running = self:IsRunner()
	local body = running and "OpenLoot is on for this raid. Keep running it?"
		or "Do you want to run OpenLoot for this raid?"
	OL.UI:Prompt("OpenLoot", body, {
		{ text = "Yes", onClick = function()
			self.promptOpen = false
			if OL:IsLive() and self:CanLead() then
				self:Enable()
				if andThen then
					andThen()
				end
			end
		end },
		{ text = "No", onClick = function()
			self.promptOpen = false
			if self:IsRunner() then
				self:TurnOff()
			end
		end },
		-- Closed with X: change nothing; the next reload or zone-in asks again.
		onClose = function()
			self.promptOpen = false
		end,
	})
end

-- Zoning never turns OpenLoot off; leaving the group does.
function Raid:OnZone()
	self.promptWanted = false
	self.wasInRaidInstance = OL:IsLive()
end

-- arrived: a login, reload or loading screen into the raid, or the first
-- zone change that puts us inside. Those ask the leader again.
function Raid:OnEnter(arrived)
	self.wasInRaidInstance = true
	self:RestoreIfSaved(mapID())
	OL.Session:CatchUp()
	self:MaybeAsk()
	if arrived then
		self:WantPrompt()
	else
		self:ConsiderPrompt()
	end
end

-- Saved state from a different raid is stale: drop it and ask again.
function Raid:RestoreIfSaved(map)
	self:Validate(false)
	local raid = OL.db.activeRaid
	if not raid or not raid.on then
		return
	end
	if raid.mapID and raid.mapID ~= map then
		self:Off()
		self.needAsk = true
		return
	end
	self:ApplyLootRole()
end

function Raid:OnGroupLeft()
	self.leaderStamp = nil
	self.awaiting = nil
	self.wasLeading = false
	if OL.Demo:IsOn() then
		OL.Demo:Stop(true)
	end
	self.needAsk = true
	self.promptOpen = false
	OL.Comms:Reset()
	self:Off()
	if OL.Session then
		OL.Session:Clear()
	end
end

function Raid:OnLootRoll(rollID)
	if not self:IsCollector() or not rollID then
		return
	end
	pcall(RollOnLoot, rollID, LOOT_ROLL_TYPE_NEED or 1)
end

function Raid:Dismiss(which, confirm, a, b)
	local function go()
		if confirm then
			pcall(confirm, a, b)
		end
		StaticPopup_Hide(which)
	end
	go()
	C_Timer.After(0, go)
end

function Raid:SkipRollConfirm(rollID, rollType)
	if not self:IsCollector() or not rollID then
		return
	end
	self:Dismiss("CONFIRM_LOOT_ROLL", ConfirmLootRoll, rollID, rollType)
end

function Raid:SkipLootConfirm(slot)
	if not self:IsRunner() then
		return
	end
	self:Dismiss("CONFIRM_LOOT_DISTRIBUTION", slot and ConfirmLootSlot or nil, slot)
end

function Raid:LootTarget()
	local mule = self:MuleName()
	if mule then
		return OL:ShortName(mule)
	end
	local leader = self:LeaderName()
	return leader and OL:ShortName(leader) or nil
end

function Raid:CandidateName(slot, index)
	if not GetMasterLootCandidate then
		return nil
	end
	local ok, name = pcall(GetMasterLootCandidate, slot, index)
	if ok and type(name) == "string" and name ~= "" then
		return name
	end
	ok, name = pcall(GetMasterLootCandidate, index)
	if ok and type(name) == "string" and name ~= "" then
		return name
	end
	return nil
end

function Raid:CandidateIndex(slot, target)
	local short = OL:ShortName(target)
	if short == "" then
		return nil
	end
	for index = 1, 40 do
		local name = self:CandidateName(slot, index)
		if not name then
			return nil
		end
		if OL:ShortName(name) == short then
			return index
		end
	end
	return nil
end

function Raid:IsLootItem(slot)
	if GetLootSlotType then
		local ok, kind = pcall(GetLootSlotType, slot)
		if ok and kind ~= nil then
			if kind == 2 or kind == 3 or kind == LOOT_SLOT_MONEY or kind == LOOT_SLOT_CURRENCY then
				return false
			end
			if kind == 1 or kind == LOOT_SLOT_ITEM then
				return true
			end
		end
	end
	if LootSlotHasItem then
		local ok, has = pcall(LootSlotHasItem, slot)
		return ok and has or false
	end
	return false
end

-- The leader opened a boss's loot under master loot: hand every item to the
-- collector at once, without a prompt or a chat line.
function Raid:OnMasterLoot()
	if not self:IsRunner() or C_PartyInfo.GetLootMethod() ~= Enum.LootMethod.Masterlooter then
		return
	end
	local now = GetTime()
	if self.lastMaster and now - self.lastMaster < 0.5 then
		return
	end
	self.lastMaster = now
	local target = self:LootTarget()
	if not target then
		return
	end
	for slot = GetNumLootItems(), 1, -1 do
		if self:IsLootItem(slot) then
			local index = self:CandidateIndex(slot, target)
			if index and pcall(GiveMasterLoot, slot, index) then
				self:SkipLootConfirm(slot)
			end
		end
	end
end

function Raid:OnComm(sender, op, fields)
	if not self:IsLeader(sender) or self:IsRunner() then
		return
	end
	local stamp = tonumber(fields[4])
	if stamp then
		local from = OL:ShortName(sender)
		if self.stampFrom == from and self.leaderStamp and stamp < self.leaderStamp then
			return
		end
		self.stampFrom = from
		self.leaderStamp = stamp
	end
	local wasOn = self:IsOn()
	local wasCollecting = self.collecting and true or false
	-- The leader answered: the wait for a confirmation is over either way.
	self.awaiting = nil
	if fields[1] == "0" then
		if wasOn then
			self:Off()
			OL:Print("The raid leader turned OpenLoot off. Pass on Loot is back as it was.")
		end
		return
	end
	local mule = fields[2]
	if mule == "" then
		mule = nil
	end
	OL.db.activeRaid = { on = true, mapID = tonumber(fields[3]) or mapID(), isRunner = false, mule = mule, leader = OL:ShortName(sender) }
	self:ApplyLootRole()
	if self:IsCollector() then
		if not wasCollecting then
			OL:Print("You will automatically need on loot.")
		end
	elseif not wasOn or wasCollecting then
		OL:Print("Pass on Loot is on for this OpenLoot raid.")
	end
end

OL.Comms:Route(Raid, "T")
