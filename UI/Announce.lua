-- Annonce dans le chat des hauts faits obtenus, sur le modèle du message de
-- WoW (« X a obtenu le haut fait [Y] ! ») : un vrai message du joueur, au
-- groupe et en /dire, visible de tous, avec ou sans HF Forever. Le
-- personnage acclame ensuite (émote /cheer).
--
--   - Seulement les hauts faits obtenus en direct : jamais ceux détectés à
--     la connexion (rétroactifs), qui pourraient être des dizaines.
--   - Plusieurs hauts faits obtenus ensemble : un seul message.
--   - Pas en combat : l'annonce attend la fin du combat.
--   - Le nom n'est pas un lien cliquable (impossible pour un addon) : texte
--     entre crochets.
-- Les addons peuvent être empêchés d'écrire dans le chat
-- (C_ChatInfo.AreOutgoingAddonChatMessagesRestricted) : à vérifier en jeu
-- avec /hff annonce.
local _, ns = ...

local L = ns.L
local Log = ns.Log

local Announce = {}
ns.Announce = Announce

-- Un message du chat fait au plus 255 caractères.
local MAX_LENGTH = 255
local NAME_SEPARATOR = ", "

local eventFrame = CreateFrame("Frame")
local waiting = {} -- hauts faits à annoncer après le combat

-- « [ Nom ] » de chaque haut fait : un lien chez qui a HF Forever
-- (UI/Links.lua), du texte pour les autres.
local function GetBracketedNames(achievementIDs)
	local names = {}
	for _, achievementID in ipairs(achievementIDs) do
		local text = ns.Links:GetText(achievementID)
		if text then
			names[#names + 1] = text
		end
	end
	return names
end

-- Le message, raccourci si les noms dépassent la longueur permise.
local function BuildMessage(names)
	if #names == 1 then
		return L.ANNOUNCE_ONE:format(names[1])
	end
	local count = #names
	while count > 1 do
		local list = table.concat(names, NAME_SEPARATOR, 1, count)
		if count < #names then
			list = list .. NAME_SEPARATOR .. "..."
		end
		local message = L.ANNOUNCE_MANY:format(list)
		if #message <= MAX_LENGTH then
			return message
		end
		count = count - 1
	end
	return L.ANNOUNCE_ONE:format(names[1]):sub(1, MAX_LENGTH)
end

local function SendTo(message, chatType)
	local ok, err = pcall(C_ChatInfo.SendChatMessage, message, chatType)
	if not ok then
		Log.Debug("Announce: envoi refusé", chatType, err)
	end
end

-- Le personnage acclame (/cheer) ; sans message d'erreur s'il est en
-- mouvement. PerformEmote est restreinte, comme les messages : à vérifier en
-- jeu avec /hff annonce.
local CELEBRATE_EMOTE = "CHEER"

local function Celebrate()
	local ok, err = pcall(C_ChatInfo.PerformEmote, CELEBRATE_EMOTE, nil, true)
	if not ok then
		Log.Debug("Announce: émote refusée", err)
	end
end

-- Canal du groupe du joueur, ou nil s'il est seul : groupe d'instance
-- (recherche de groupe), raid, ou groupe.
local function GetGroupChannel()
	if IsInGroup(LE_PARTY_CATEGORY_INSTANCE) then
		return "INSTANCE_CHAT"
	end
	if IsInRaid() then
		return "RAID"
	end
	if IsInGroup() then
		return "PARTY"
	end
	return nil
end

-- Annonce ces hauts faits tout de suite : au groupe si le joueur en a un,
-- et en /dire en instance ; puis le personnage acclame. Pas en guilde :
-- trop intrusif. Hors instance, le jeu bloque le /dire d'un addon qui écrit
-- seul (vu en jeu le 2026-11-25 : la guilde passait, pas le /dire).
function Announce:Send(achievementIDs)
	local names = GetBracketedNames(achievementIDs)
	if #names == 0 then
		return
	end
	local message = BuildMessage(names)
	local groupChannel = GetGroupChannel()
	if groupChannel then
		SendTo(message, groupChannel)
	end
	if IsInInstance() then
		SendTo(message, "SAY")
	end
	Celebrate()
end

local function Flush()
	if #waiting == 0 then
		return
	end
	local ids = waiting
	waiting = {}
	Announce:Send(ids)
end

eventFrame:SetScript("OnEvent", function()
	eventFrame:UnregisterEvent("PLAYER_REGEN_ENABLED")
	Flush()
end)

-- Option « Annoncer mes hauts faits » (UI/Options.lua), activée par défaut.
-- La commande de test /hff annonce passe outre.
local function OnEarned(achievementIDs, retroactive)
	if retroactive or not ns.Database:IsAnnounceEnabled() then
		return
	end
	for _, achievementID in ipairs(achievementIDs) do
		waiting[#waiting + 1] = achievementID
	end
	if InCombatLockdown() then
		eventFrame:RegisterEvent("PLAYER_REGEN_ENABLED")
		return
	end
	Flush()
end

-- Appelé à ADDON_LOADED.
function Announce:Init()
	ns.Engine:RegisterListener(OnEarned)
end
