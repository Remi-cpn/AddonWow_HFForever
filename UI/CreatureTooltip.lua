-- Infobulle des créatures liées à un haut fait, comme All The Things : au
-- survol, une ligne par haut fait qui demande cette créature, avec l'état de
-- sa condition (faite ou non).
--
-- Index « numéro de créature -> conditions », construit au premier survol :
--   - critère « rare » : son id est le numéro du rare ;
--   - tout critère avec un champ npcs = { numéro, ... } (facultatif, à
--     ajouter aux boss de donjon et aux donneurs de quête).
-- État lu par ns.API.GetAchievementCriteriaInfo, avec les données du joueur
-- (même pendant une inspection). Rien pour un joueur ni pour une créature
-- dont le numéro est illisible (valeur secrète).
local _, ns = ...

local L = ns.L

local CreatureTooltip = {}
ns.CreatureTooltip = CreatureTooltip

local SHIELD_SIZE = 14
local NAME_COLOR = { 1, 0.82, 0 }
local DONE_COLOR = { 0.1, 1, 0.1 }
local TODO_COLOR = { 0.6, 0.6, 0.6 }

local index = nil -- [npcID] = { { achievementID, criteriaIndex }, ... }

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function AddEntry(npcID, achievementID, criteriaIndex)
	index[npcID] = index[npcID] or {}
	table.insert(index[npcID], { achievementID, criteriaIndex })
end

local function BuildIndex()
	index = {}
	for achievementID, achievement in ns.Registry:Iterate() do
		for criteriaIndex, criterion in ipairs(achievement.criteria) do
			if criterion.type == "rare" then
				AddEntry(criterion.id, achievementID, criteriaIndex)
			end
			for _, npcID in ipairs(criterion.npcs or {}) do
				AddEntry(npcID, achievementID, criteriaIndex)
			end
		end
	end
end

-- Numéro de créature d'une unité, ou nil (joueur, valeur secrète).
local function GetNpcID(unit)
	local guid = UnitGUID(unit)
	if type(guid) ~= "string" or IsSecret(guid) then
		return nil
	end
	local kind, _, _, _, _, npcID = strsplit("-", guid)
	if kind == "Creature" or kind == "Vehicle" then
		return tonumber(npcID)
	end
	return nil
end

local function OnUnitTooltip(tooltip)
	if tooltip ~= GameTooltip then
		return
	end
	local _, unit = tooltip:GetUnit()
	if not unit or IsSecret(unit) then
		return
	end
	local npcID = GetNpcID(unit)
	if not npcID then
		return
	end
	if not index then
		BuildIndex()
	end
	local entries = index[npcID]
	if not entries then
		return
	end
	local shield = ns.ShieldMarkup(SHIELD_SIZE)
	ns.API.RunAsSelf(function()
		for _, entry in ipairs(entries) do
			local achievementID, criteriaIndex = entry[1], entry[2]
			local _, name, _, achievementDone = ns.API.GetAchievementInfo(achievementID)
			if name then
				local _, criterionType, criterionDone = ns.API.GetAchievementCriteriaInfo(achievementID, criteriaIndex)
				local done = achievementDone or criterionDone
				local status = done and L.CREATURE_DONE or L.CREATURE_TODO
				if criterionType ~= "rare" then
					status = done and L.CREATURE_DONE_GENERIC or L.CREATURE_TODO_GENERIC
				end
				local color = done and DONE_COLOR or TODO_COLOR
				tooltip:AddDoubleLine(shield .. " " .. name, status,
					NAME_COLOR[1], NAME_COLOR[2], NAME_COLOR[3], color[1], color[2], color[3])
			end
		end
	end)
end

-- Appelé à ADDON_LOADED, après Registry:Build.
function CreatureTooltip:Init()
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, OnUnitTooltip)
end
