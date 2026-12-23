local OL = OpenLoot

OL.Items = {}
local Items = OL.Items

local MIN_QUALITY = Enum.ItemQuality.Rare
local ARMOR = Enum.ItemClass.Armor
local WEAPON = Enum.ItemClass.Weapon
local SUBCLASS_READERS = { C_Item.GetItemSubClassInfo, GetItemSubClassInfo }

local TRADE_NEEDLE = "You may trade this item"
if BIND_TRADE_TIME_REMAINING then
	TRADE_NEEDLE = (BIND_TRADE_TIME_REMAINING:match("^(.-)%%s") or TRADE_NEEDLE):gsub("%s+$", "")
end

local SLOT_FALLBACK = {
	INVTYPE_HEAD = "Head",
	INVTYPE_NECK = "Neck",
	INVTYPE_SHOULDER = "Shoulder",
	INVTYPE_CHEST = "Chest",
	INVTYPE_ROBE = "Chest",
	INVTYPE_WAIST = "Waist",
	INVTYPE_LEGS = "Legs",
	INVTYPE_FEET = "Feet",
	INVTYPE_WRIST = "Wrist",
	INVTYPE_HAND = "Hands",
	INVTYPE_FINGER = "Finger",
	INVTYPE_TRINKET = "Trinket",
	INVTYPE_CLOAK = "Back",
	INVTYPE_WEAPON = "One-Hand",
	INVTYPE_2HWEAPON = "Two-Hand",
	INVTYPE_WEAPONMAINHAND = "Main Hand",
	INVTYPE_WEAPONOFFHAND = "Off Hand",
	INVTYPE_HOLDABLE = "Off Hand",
	INVTYPE_SHIELD = "Off Hand",
	INVTYPE_RANGED = "Ranged",
	INVTYPE_RANGEDRIGHT = "Ranged",
	INVTYPE_THROWN = "Thrown",
	INVTYPE_RELIC = "Relic",
}

local ALWAYS_VISIBLE = {
	INVTYPE_CLOAK = true,
	INVTYPE_NECK = true,
	INVTYPE_FINGER = true,
	INVTYPE_TRINKET = true,
}

local SLOT_MAP = {
	INVTYPE_HEAD = { 1 },
	INVTYPE_NECK = { 2 },
	INVTYPE_SHOULDER = { 3 },
	INVTYPE_BODY = { 4 },
	INVTYPE_CHEST = { 5 },
	INVTYPE_ROBE = { 5 },
	INVTYPE_WAIST = { 6 },
	INVTYPE_LEGS = { 7 },
	INVTYPE_FEET = { 8 },
	INVTYPE_WRIST = { 9 },
	INVTYPE_HAND = { 10 },
	INVTYPE_FINGER = { 11, 12 },
	INVTYPE_TRINKET = { 13, 14 },
	INVTYPE_CLOAK = { 15 },
	INVTYPE_WEAPON = { 16, 17 },
	INVTYPE_2HWEAPON = { 16 },
	INVTYPE_WEAPONMAINHAND = { 16 },
	INVTYPE_WEAPONOFFHAND = { 17 },
	INVTYPE_HOLDABLE = { 17 },
	INVTYPE_SHIELD = { 17 },
	-- WoW Forever has a ranged slot of its own, beside the two hands.
	INVTYPE_RANGED = { 18 },
	INVTYPE_RANGEDRIGHT = { 18 },
	INVTYPE_THROWN = { 18 },
	INVTYPE_RELIC = { 18 },
}

local ARMOR_SUBCLASS = {
	WARRIOR = 4,
	PALADIN = 4,
	DEATHKNIGHT = 4,
	HUNTER = 3,
	SHAMAN = 3,
	EVOKER = 3,
	ROGUE = 2,
	DRUID = 2,
	MONK = 2,
	DEMONHUNTER = 2,
	MAGE = 1,
	PRIEST = 1,
	WARLOCK = 1,
}

function Items:IsTradeable(bag, slot)
	if TRADE_NEEDLE == "" then
		return false
	end
	local data = C_TooltipInfo.GetBagItem(bag, slot)
	for _, line in ipairs(data and data.lines or {}) do
		local text = line.leftText
		if type(text) == "string" and text:find(TRADE_NEEDLE, 1, true) then
			return true
		end
	end
	return false
end

-- Item links travel as their item string, minus "item:" and trailing colons.
function Items:Pack(link)
	local itemString = type(link) == "string" and link:match("item:([%-%d:]+)")
	return itemString and (itemString:gsub(":+$", "")) or ""
end

-- The same item, random suffix included. The rest of a link (the viewer's
-- level and so on) differs from one client to the next.
function Items:SameItem(left, right)
	local function key(link)
		local packed = self:Pack(link)
		local id = packed:match("^%d+")
		return id and id .. ":" .. (packed:match("^%d+:[^:]*:[^:]*:[^:]*:[^:]*:[^:]*:([%-%d]+)") or "0")
	end
	local wanted = key(left)
	return wanted ~= nil and wanted == key(right)
end

function Items:Unpack(packed)
	if not packed or packed == "" then
		return nil
	end
	return "item:" .. packed
end

-- The full link when this client knows the item, else a stand-in link that
-- still shows a tooltip. The second value says whether the link is the real one.
function Items:Link(itemString)
	if not itemString then
		return nil, true
	end
	local _, link = C_Item.GetItemInfo(itemString)
	if link then
		return link, true
	end
	local itemID = C_Item.GetItemInfoInstant(itemString)
	if not itemID then
		return nil, true
	end
	return "|cffffffff|H" .. itemString .. "|h[" .. itemID .. "]|h|r", false
end

function Items:WhenLoaded(itemString, callback)
	local itemID = C_Item.GetItemInfoInstant(itemString)
	if itemID then
		Item:CreateFromItemID(itemID):ContinueOnItemLoad(callback)
	end
end

function Items:Describe(item)
	local _, _, _, equipLoc, texture, classID, subClassID = C_Item.GetItemInfoInstant(item.link)
	item.equipLoc = equipLoc or ""
	item.texture = texture
	item.classID = classID
	item.subClassID = subClassID
	return item
end

function Items:SlotLabel(equipLoc)
	if not equipLoc or equipLoc == "" then
		return ""
	end
	local globalName = _G[equipLoc]
	if type(globalName) == "string" and globalName ~= "" then
		return globalName
	end
	return SLOT_FALLBACK[equipLoc] or ""
end

function Items:TypeLabel(classID, subClassID)
	if classID == nil or subClassID == nil then
		return ""
	end
	for _, reader in pairs(SUBCLASS_READERS) do
		if reader then
			local ok, name = pcall(reader, classID, subClassID)
			if ok and type(name) == "string" and name ~= "" then
				return name
			end
		end
	end
	return ""
end

local function trim(text)
	if not text or text == "" then
		return ""
	end
	return (text:gsub("^%s+", ""):gsub("%s+$", ""))
end

-- A short stat line for an item, e.g. "+10 Sta +9 Int 35 SP 2% Crit", from
-- the item's stats and its Equip: lines. Empty until the client has the item;
-- the windows redraw when it loads. Worked out once per link.
local STAT_ORDER = {
	{ "ITEM_MOD_STRENGTH_SHORT", "Str" },
	{ "ITEM_MOD_AGILITY_SHORT", "Agi" },
	{ "ITEM_MOD_STAMINA_SHORT", "Sta" },
	{ "ITEM_MOD_INTELLECT_SHORT", "Int" },
	{ "ITEM_MOD_SPIRIT_SHORT", "Spi" },
	{ "ITEM_MOD_SPELL_POWER_SHORT", "SP" },
	{ "ITEM_MOD_SPELL_DAMAGE_DONE_SHORT", "SP" },
	{ "ITEM_MOD_SPELL_HEALING_DONE_SHORT", "Heal" },
	{ "ITEM_MOD_ATTACK_POWER_SHORT", "AP" },
	{ "ITEM_MOD_RANGED_ATTACK_POWER_SHORT", "RAP" },
	{ "ITEM_MOD_CRIT_RATING_SHORT", "Crit" },
	{ "ITEM_MOD_HASTE_RATING_SHORT", "Haste" },
	{ "ITEM_MOD_HIT_RATING_SHORT", "Hit" },
	{ "ITEM_MOD_MASTERY_RATING_SHORT", "Mast" },
	{ "ITEM_MOD_VERSATILITY", "Vers" },
	{ "ITEM_MOD_EXPERTISE_RATING_SHORT", "Exp" },
	{ "ITEM_MOD_DEFENSE_SKILL_RATING_SHORT", "Def" },
	{ "ITEM_MOD_DODGE_RATING_SHORT", "Dodge" },
	{ "ITEM_MOD_PARRY_RATING_SHORT", "Parry" },
	{ "ITEM_MOD_BLOCK_RATING_SHORT", "Block" },
	{ "ITEM_MOD_MANA_REGENERATION_SHORT", "MP5" },
	{ "ITEM_MOD_POWER_REGEN0_SHORT", "MP5" },
	{ "RESISTANCE2_NAME", "FR" },
	{ "RESISTANCE3_NAME", "NR" },
	{ "RESISTANCE4_NAME", "FrR" },
	{ "RESISTANCE5_NAME", "SR" },
	{ "RESISTANCE6_NAME", "AR" },
}
-- Equip: lines older items use instead of stats. Lowercased before matching.
local EQUIP_LINES = {
	{ "damage and healing done by magical spells and effects by up to (%d+)", "SP" },
	{ "spell power by (%d+)", "SP" },
	{ "healing done by spells and effects by up to (%d+)", "Heal" },
	{ "attack power by (%d+)", "AP" },
	{ "critical strike with spells by (%d+)%%", "Spell Crit", "%" },
	{ "critical strike by (%d+)%%", "Crit", "%" },
	{ "hit with spells by (%d+)%%", "Spell Hit", "%" },
	{ "chance to hit by (%d+)%%", "Hit", "%" },
	{ "(%d+) mana per 5 sec", "MP5" },
	{ "defense by (%d+)", "Def" },
	{ "dodge an attack by (%d+)%%", "Dodge", "%" },
}
local STAT_COLOR = "|cffaab4c4"
local statCache = {}

local function readStats(link)
	if C_Item and C_Item.GetItemStats then
		local ok, stats = pcall(C_Item.GetItemStats, link)
		if ok and type(stats) == "table" then
			return stats
		end
	end
	if GetItemStats then
		local stats = {}
		local ok, result = pcall(GetItemStats, link, stats)
		if ok then
			return type(result) == "table" and result or stats
		end
	end
	return nil
end

function Items:StatText(link)
	if type(link) ~= "string" or link == "" then
		return ""
	end
	local known = statCache[link]
	if known then
		return known
	end
	if not C_Item.GetItemInfo(link) then
		return ""
	end
	local amounts, order, percent = {}, {}, {}
	local function add(label, value, unit)
		value = tonumber(value)
		if not value or value == 0 then
			return
		end
		if not amounts[label] then
			order[#order + 1] = label
		end
		amounts[label] = (amounts[label] or 0) + value
		percent[label] = unit
	end
	local stats = readStats(link) or {}
	for _, entry in ipairs(STAT_ORDER) do
		add(entry[2], stats[entry[1]])
	end
	local tip = C_TooltipInfo and C_TooltipInfo.GetHyperlink and C_TooltipInfo.GetHyperlink(link)
	for _, line in ipairs(tip and tip.lines or {}) do
		local text = type(line.leftText) == "string" and line.leftText:lower() or ""
		if text:find("^equip:") then
			for _, pattern in ipairs(EQUIP_LINES) do
				local value = text:match(pattern[1])
				if value then
					if not amounts[pattern[2]] then
						add(pattern[2], value, pattern[3])
					end
					break
				end
			end
		end
	end
	local parts = {}
	for _, label in ipairs(order) do
		local value = amounts[label]
		if percent[label] then
			parts[#parts + 1] = value .. "% " .. label
		elseif label == "SP" or label == "Heal" or label == "AP" or label == "RAP" or label == "MP5" then
			parts[#parts + 1] = value .. " " .. label
		else
			parts[#parts + 1] = "+" .. value .. " " .. label
		end
	end
	local text = table.concat(parts, " ")
	if text ~= "" then
		statCache[link] = text
	end
	return text
end

function Items:RowMeta(item)
	local parts = {}
	if item.ilvl and item.ilvl > 0 then
		parts[#parts + 1] = trim(tostring(item.ilvl))
	end
	local typeName = trim(self:TypeLabel(item.classID, item.subClassID))
	local misc = item.classID == ARMOR and item.subClassID == 0
	if not misc and typeName ~= "" then
		local lower = typeName:lower()
		if lower ~= "miscellaneous" and lower ~= "misc" then
			parts[#parts + 1] = typeName
		end
	end
	local slotName = trim(self:SlotLabel(item.equipLoc))
	if slotName ~= "" then
		parts[#parts + 1] = slotName
	end
	local text = table.concat(parts, "· ")
	local stats = self:StatText(item.link)
	if stats ~= "" then
		text = text .. "   " .. STAT_COLOR .. stats .. "|r"
	end
	return text
end

function Items:PlayerCanUse(link, equipLoc, classID, subClassID)
	if ALWAYS_VISIBLE[equipLoc] then
		return true
	end
	if classID ~= ARMOR and classID ~= WEAPON then
		return true
	end
	if classID == ARMOR and subClassID and subClassID >= 1 and subClassID <= 4 then
		local _, classFile = UnitClass("player")
		local heaviest = ARMOR_SUBCLASS[classFile]
		if not heaviest then
			return true
		end
		return subClassID <= heaviest
	end
	if link then
		local itemID = C_Item.GetItemInfoInstant(link)
		if itemID then
			local ok, canUse = pcall(C_PlayerInfo.CanUseItem, itemID)
			if ok and type(canUse) == "boolean" then
				return canUse
			end
		end
	end
	return true
end

function Items:ItemLevel(link, location)
	if location and C_Item.DoesItemExist(location) then
		local current = C_Item.GetCurrentItemLevel(location)
		if current and current > 0 then
			return current
		end
	end
	if link then
		return C_Item.GetDetailedItemLevelInfo(link)
	end
	return nil
end

-- The loot ledger: what this character looted inside a raid instance while
-- in a raid group, by item id, map and time. Only these items go into a
-- loot session, so BoEs bought, crafted or carried in from elsewhere never do.
-- It is kept across reloads and forgotten after LOOT_KEEP seconds.
local LOOT_KEEP = 12 * 60 * 60
local LOOT_MAX = 300

-- The fixed start of each "you received" loot line, e.g. "You receive loot: ".
-- Other players' loot lines start with their name, so they never match.
local selfPrefixes = {}
for _, key in ipairs({ "LOOT_ITEM_SELF", "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_PUSHED_SELF_MULTIPLE" }) do
	local format = _G[key]
	local prefix = type(format) == "string" and format:match("^([^%%]+)%%") or nil
	if prefix and #prefix >= 3 then
		selfPrefixes[prefix] = true
	end
end
if next(selfPrefixes) == nil then
	selfPrefixes["You receive loot: "] = true
	selfPrefixes["You receive item: "] = true
end

local function plain(text)
	if type(text) ~= "string" then
		return nil
	end
	if issecretvalue then
		local ok, secret = pcall(issecretvalue, text)
		if not ok or secret then
			return nil
		end
	end
	return text
end

local function currentMap()
	return select(8, GetInstanceInfo())
end

function Items:RecordLoot(text)
	text = plain(text)
	if not text or not IsInRaid() or not OL:IsLive() then
		return
	end
	local mine = false
	for prefix in pairs(selfPrefixes) do
		if text:sub(1, #prefix) == prefix then
			mine = true
			break
		end
	end
	if not mine then
		return
	end
	local itemID = tonumber(text:match("|Hitem:(%d+)"))
	if not itemID then
		return
	end
	local count = tonumber(text:match("|h|r%s*x(%d+)")) or 1
	local looted = OL.db.looted
	looted[#looted + 1] = { id = itemID, n = count, map = currentMap(), t = time() }
	while #looted > LOOT_MAX do
		table.remove(looted, 1)
	end
end

function Items:PruneLoot()
	local looted = OL.db.looted
	if type(looted) ~= "table" then
		OL.db.looted = {}
		return
	end
	local cutoff = time() - LOOT_KEEP
	for index = #looted, 1, -1 do
		local entry = looted[index]
		if type(entry) ~= "table" or not entry.id or (entry.t or 0) < cutoff then
			table.remove(looted, index)
		end
	end
end

-- How many of each item id this character looted in the current raid.
function Items:LootedHere()
	self:PruneLoot()
	local map = currentMap()
	local counts = {}
	for _, entry in ipairs(OL.db.looted) do
		if entry.map == map then
			counts[entry.id] = (counts[entry.id] or 0) + (entry.n or 1)
		end
	end
	return counts
end

-- What a loot council hands out: gear, plus the tokens, recipes and quest
-- items that bosses drop. Never ammo, quivers, bags, consumables, reagents,
-- trade goods, gems, enchants or keys, and never shirts or tabards.
local CLASS = Enum.ItemClass or {}
local COUNCIL_CLASS = {
	[CLASS.Weapon or 2] = true,
	[CLASS.Armor or 4] = true,
	[CLASS.Recipe or 9] = true,
	[CLASS.Questitem or 12] = true,
	[CLASS.Miscellaneous or 15] = true,
}
local NOT_GEAR = {
	INVTYPE_AMMO = true,
	INVTYPE_QUIVER = true,
	INVTYPE_BAG = true,
	INVTYPE_BODY = true,
	INVTYPE_TABARD = true,
}

function Items:IsCouncilLoot(link)
	local _, _, _, equipLoc, _, classID = C_Item.GetItemInfoInstant(link)
	if classID == nil or not COUNCIL_CLASS[classID] then
		return false
	end
	if (classID == (CLASS.Weapon or 2) or classID == (CLASS.Armor or 4)) and (NOT_GEAR[equipLoc] or equipLoc == nil or equipLoc == "") then
		return false
	end
	return true
end

-- Items already awarded and waiting to be traded are not offered again.
local function owedGuids()
	local owed = {}
	OL.Trade:LocateAll()
	for _, entry in ipairs(OL.db.trades or {}) do
		if type(entry.guid) == "string" and entry.guid ~= "" then
			owed[entry.guid] = true
		end
	end
	return owed
end

-- Every rare-or-better item in the bags that can still change hands and was
-- looted in this raid, with where it sits so the holder can find it again
-- to trade.
function Items:ScanBags()
	local found = {}
	local allowed = self:LootedHere()
	local owed = owedGuids()
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
			if C_Item.DoesItemExist(location) then
				local link = C_Container.GetContainerItemLink(bag, slot)
				local quality = C_Item.GetItemQuality(location)
				local itemID = link and C_Item.GetItemInfoInstant(link)
				local ok, guid = pcall(C_Item.GetItemGUID, location)
				guid = ok and type(guid) == "string" and guid ~= "" and guid or nil
				-- A bound item still in its trade window is fresh boss loot,
				-- recorded or not. An unbound one could be anything (a BoE
				-- from the auction house), so it needs a recorded loot line.
				local bound = C_Item.IsBound(location)
				local fresh = bound and self:IsTradeable(bag, slot)
				local recorded = itemID and (allowed[itemID] or 0) > 0
				if link and quality and quality >= MIN_QUALITY
					and itemID and (fresh or (not bound and recorded))
					and self:IsCouncilLoot(link)
					and not (guid and owed[guid]) then
					if recorded then
						allowed[itemID] = allowed[itemID] - 1
					end
					found[#found + 1] = {
						link = link,
						ilvl = self:ItemLevel(link, location) or 0,
						bag = bag,
						slot = slot,
						guid = guid,
					}
				end
			end
		end
	end
	return found
end

function Items:Equipped(equipLoc)
	local slots = SLOT_MAP[equipLoc]
	if not slots then
		return nil, nil
	end
	local first = GetInventoryItemLink("player", slots[1])
	local second = slots[2] and GetInventoryItemLink("player", slots[2]) or nil
	-- A one-hander takes the place of an off-hand weapon, never of a shield
	-- or a held item.
	if second and equipLoc == "INVTYPE_WEAPON" and select(6, C_Item.GetItemInfoInstant(second)) ~= WEAPON then
		second = nil
	end
	if not first then
		first, second = second, nil
	end
	return first, second
end

local function levelOf(link)
	if not link then
		return nil
	end
	return C_Item.GetDetailedItemLevelInfo(link)
end

local function idOf(link)
	if not link then
		return nil
	end
	return C_Item.GetItemInfoInstant(link)
end

function Items:Compare(lootLink, lootIlvl, equipLoc)
	local first, second = self:Equipped(equipLoc)
	local lootID = idOf(lootLink)
	local firstLevel = levelOf(first)
	local secondLevel = levelOf(second)
	local base
	if lootID and idOf(first) == lootID and firstLevel then
		base = firstLevel
	elseif lootID and idOf(second) == lootID and secondLevel then
		base = secondLevel
	elseif firstLevel and secondLevel then
		base = math.min(firstLevel, secondLevel)
	else
		base = firstLevel or secondLevel
	end
	local diff
	if lootIlvl and base then
		diff = lootIlvl - base
	end
	return base, diff, first, second
end

function Items:FindTradeSlot(entry, reserved)
	local function free(bag, slot)
		return bag and slot and not reserved[bag .. ":" .. slot]
	end
	local function guidAt(bag, slot)
		if not entry.guid then
			return nil
		end
		local location = ItemLocation:CreateFromBagAndSlot(bag, slot)
		if not C_Item.DoesItemExist(location) then
			return nil
		end
		local ok, guid = pcall(C_Item.GetItemGUID, location)
		if ok then
			return guid
		end
		return nil
	end
	local function sameGuid(bag, slot)
		local current = guidAt(bag, slot)
		if not current or not entry.guid then
			return false
		end
		local ok, match = pcall(function()
			return current == entry.guid
		end)
		return ok and match or false
	end
	if entry.bag and entry.slot then
		local info = C_Container.GetContainerItemInfo(entry.bag, entry.slot)
		local keptGuid = sameGuid(entry.bag, entry.slot)
		local sameLink = info and info.hyperlink == entry.link
		if free(entry.bag, entry.slot) and (keptGuid or sameLink) then
			return entry.bag, entry.slot
		end
	end
	local linkBag, linkSlot, sameBag, sameSlot
	for bag = 0, NUM_BAG_SLOTS do
		for slot = 1, C_Container.GetContainerNumSlots(bag) do
			if free(bag, slot) then
				if sameGuid(bag, slot) then
					return bag, slot
				end
				local info = C_Container.GetContainerItemInfo(bag, slot)
				-- By link, or the same item with another client's link (one
				-- handed over in a trade). Never a copy bound for good.
				if not linkBag and info and self:SameItem(info.hyperlink, entry.link)
					and (not C_Item.IsBound(ItemLocation:CreateFromBagAndSlot(bag, slot)) or self:IsTradeable(bag, slot)) then
					if info.hyperlink == entry.link then
						linkBag, linkSlot = bag, slot
					elseif not sameBag then
						sameBag, sameSlot = bag, slot
					end
				end
			end
		end
	end
	return linkBag or sameBag, linkSlot or sameSlot
end

function Items:CleanNote(text)
	text = text or ""
	text = text:gsub("%c", " ")
	if #text > 80 then
		-- Cut on a character boundary, never inside a multi-byte one.
		text = text:sub(1, 80):gsub("[\192-\255][\128-\191]*$", "")
	end
	return text
end
