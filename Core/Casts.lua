-- Sorts lancés par le joueur (critère « cast ») : boule de neige sur un chef
-- de l'autre camp, gui sur un PNJ, gâteau mangé en tenue d'hiver... Le jeu
-- n'en garde aucune trace : seuls les sorts vus en direct comptent
-- (UNIT_SPELLCAST_SUCCEEDED du joueur). Les conditions du critère (créature
-- en cible, objets portés, fête en cours) sont lues au moment du lancer : la
-- créature doit être la cible du joueur, pas seulement sous la souris.
-- Un sort illisible (valeur secrète) est ignoré.
-- Pas rétroactif. Trace : Database:RecordAction.
local _, ns = ...

local Log = ns.Log

local Casts = {}
ns.Casts = Casts

-- Fêtes, à l'heure du royaume (calendrier du jeu) : de from à to (exclu),
-- chacun { mois, jour, heure }. Une fête peut finir l'année suivante.
local HOLIDAYS = {
	-- Fête du Voile d'hiver : du 15 décembre au 2 janvier, 6 h.
	winterVeil = { from = { 12, 15, 6 }, to = { 1, 2, 6 } },
}

local eventFrame = CreateFrame("Frame")
local playerGUID = nil
local criteriaBySpell = {} -- [spellID] = { critère, ... }

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- Moment de l'année, comparable : MMJJHH.
local function Stamp(month, day, hour)
	return (month * 100 + day) * 100 + hour
end

-- Pour la vérification des données (Core/CriteriaTypes.lua).
function Casts:IsKnownHoliday(name)
	return HOLIDAYS[name] ~= nil
end

local function IsHolidayActive(name)
	local holiday = HOLIDAYS[name]
	local now = C_DateAndTime.GetCurrentCalendarTime()
	if not (holiday and now) then
		return false
	end
	local stamp = Stamp(now.month, now.monthDay, now.hour)
	local from, to = Stamp(unpack(holiday.from)), Stamp(unpack(holiday.to))
	if from <= to then
		return stamp >= from and stamp < to
	end
	return stamp >= from or stamp < to
end

-- true si le joueur porte un objet de chaque groupe.
local function IsWearing(groups)
	for _, group in ipairs(groups) do
		local found = false
		for _, itemID in ipairs(group) do
			if C_Item.IsEquippedItem(itemID) then
				found = true
				break
			end
		end
		if not found then
			return false
		end
	end
	return true
end

local function IsFulfilled(criterion)
	if criterion.holiday and not IsHolidayActive(criterion.holiday) then
		return false
	end
	if criterion.npc and ns.Engine:GetNpcID(UnitGUID("target")) ~= criterion.npc then
		return false
	end
	if criterion.equipped and not IsWearing(criterion.equipped) then
		return false
	end
	return true
end

local function OnSpellCast(spellID)
	if IsSecret(spellID) then
		return
	end
	local criteria = criteriaBySpell[spellID]
	if not criteria then
		return
	end
	local recorded = false
	for _, criterion in ipairs(criteria) do
		if IsFulfilled(criterion) and ns.Database:RecordAction(criterion.key, playerGUID) then
			Log.Debug("Casts: critère rempli", criterion.key)
			recorded = true
		end
	end
	if recorded then
		ns.Engine:RequestEvaluation("sort")
	end
end

-- UNIT_SPELLCAST_SUCCEEDED : unité, castGUID, spellID.
eventFrame:SetScript("OnEvent", function(_, _, _, _, spellID)
	OnSpellCast(spellID)
end)

-- Appelé au PLAYER_LOGIN, après Engine:Start : index des sorts des critères
-- « cast » chargés par le registre (ceux de l'autre camp n'y sont pas).
function Casts:Start()
	playerGUID = UnitGUID("player")
	for _, achievement in ns.Registry:Iterate() do
		for _, criterion in ipairs(achievement.criteria) do
			if criterion.type == "cast" then
				for _, spellID in ipairs(criterion.spells) do
					local list = criteriaBySpell[spellID] or {}
					criteriaBySpell[spellID] = list
					list[#list + 1] = criterion
				end
			end
		end
	end
	if next(criteriaBySpell) then
		eventFrame:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")
	end
end
