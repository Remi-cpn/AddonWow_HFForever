-- Liens de hauts faits dans le chat.
--
-- Un haut fait s'écrit « [ Nom ] » (une espace à l'intérieur des crochets) :
-- texte simple pour qui n'a pas HF Forever, et forme reconnaissable, aucun
-- objet ni haut fait du jeu ne s'écrivant ainsi. Chez qui a l'addon, un
-- filtre des messages (ChatFrameUtil.AddMessageEventFilter) le remplace par
-- un lien local (« |Haddon:HFForever:ach:<id>|h ») précédé du bouclier :
--   - survol (ChatFrame.OnHyperlinkEnter) : infobulle du haut fait ;
--   - clic (SetItemRef) : ouvre la fenêtre dessus ; Maj + clic : le recopie
--     dans la saisie du chat.
-- Maj + clic sur un haut fait (fenêtre, suivi des objectifs) écrit
-- « [ Nom ] » dans la saisie du chat (Links:Insert).
--
-- Noms reconnus : ceux de la langue du client, et sur un client français
-- aussi les noms anglais (L.ACHIEVEMENT_NAMES_ENUS). Un message illisible
-- (valeur secrète, chat protégé en combat ou en instance) reste tel quel.
local _, ns = ...

local L = ns.L

local Links = {}
ns.Links = Links

local LINK_PREFIX = "addon:HFForever:ach:"
local LINK_COLOR = "ffffff00" -- couleur des liens de hauts faits du jeu
local SHIELD_SIZE = 14

local CHAT_EVENTS = {
	"CHAT_MSG_SAY", "CHAT_MSG_YELL", "CHAT_MSG_EMOTE",
	"CHAT_MSG_PARTY", "CHAT_MSG_PARTY_LEADER",
	"CHAT_MSG_RAID", "CHAT_MSG_RAID_LEADER", "CHAT_MSG_RAID_WARNING",
	"CHAT_MSG_INSTANCE_CHAT", "CHAT_MSG_INSTANCE_CHAT_LEADER",
	"CHAT_MSG_GUILD", "CHAT_MSG_OFFICER",
	"CHAT_MSG_WHISPER", "CHAT_MSG_WHISPER_INFORM",
	"CHAT_MSG_BN_WHISPER", "CHAT_MSG_BN_WHISPER_INFORM",
	"CHAT_MSG_CHANNEL", "CHAT_MSG_COMMUNITIES_CHANNEL",
}

local byName = nil -- [nom] = id, construit au premier besoin

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

local function BuildIndex()
	byName = {}
	for id, achievement in ns.Registry:Iterate() do
		byName[achievement.name] = id
	end
	-- Noms anglais en plus (client français) : un joueur anglophone peut
	-- envoyer un lien.
	for id, name in pairs(L.ACHIEVEMENT_NAMES_ENUS or {}) do
		if ns.Registry:GetAchievement(id) and not byName[name] then
			byName[name] = id
		end
	end
end

-- « [ Nom ] » d'un haut fait, à envoyer dans le chat.
function Links:GetText(achievementID)
	local achievement = ns.Registry:GetAchievement(achievementID)
	return achievement and ("[ " .. achievement.name .. " ]") or nil
end

-- Écrit « [ Nom ] » dans la saisie du chat ouverte ; false sans saisie.
function Links:Insert(achievementID)
	local text = self:GetText(achievementID)
	if not text or not ChatFrameUtil.GetActiveWindow() then
		return false
	end
	return ChatFrameUtil.InsertLink(text)
end

-- true si un Maj + clic doit insérer le lien (saisie du chat ouverte).
function Links:WantsInsert()
	return IsModifiedClick("CHATLINK") and ChatFrameUtil.GetActiveWindow() ~= nil
end

local function MakeLink(achievementID, name)
	return ("|c%s|H%s%d|h%s [%s]|h|r"):format(LINK_COLOR, LINK_PREFIX, achievementID,
		ns.ShieldMarkup(SHIELD_SIZE), name)
end

local function ReplaceLinks(message)
	if not byName then
		BuildIndex()
	end
	return (message:gsub("%[ ([^%[%]]-) %]", function(name)
		local id = byName[name]
		if id then
			return MakeLink(id, name)
		end
	end))
end

local function ChatFilter(_, _, message, ...)
	if type(message) ~= "string" or IsSecret(message) or not message:find("[ ", 1, true) then
		return false
	end
	local replaced = ReplaceLinks(message)
	if replaced == message then
		return false
	end
	return false, replaced, ...
end

local function GetLinkID(link)
	if type(link) ~= "string" or IsSecret(link) then
		return nil
	end
	return tonumber(link:match("^" .. LINK_PREFIX:gsub("%p", "%%%0") .. "(%d+)"))
end

-- Infobulle : nom, description, points, et obtenu ou non (données du
-- joueur, même pendant une inspection).
local function ShowTooltip(owner, achievementID)
	ns.API.RunAsSelf(function()
		local _, name, points, completed, month, day, year, description =
			ns.API.GetAchievementInfo(achievementID)
		if not name then
			return
		end
		GameTooltip:SetOwner(owner, "ANCHOR_CURSOR_RIGHT")
		GameTooltip:AddDoubleLine(name, L.LINK_POINTS:format(points),
			1, 0.82, 0, 1, 1, 1)
		GameTooltip:AddLine(description, 1, 1, 1, true)
		if completed then
			GameTooltip:AddLine(L.LINK_EARNED:format(FormatShortDate(day, month, year)), 0.1, 1, 0.1)
		else
			GameTooltip:AddLine(L.LINK_NOT_EARNED, 0.6, 0.6, 0.6)
		end
		GameTooltip:AddLine(L.LINK_CLICK_HINT, 0.5, 0.5, 0.5)
		GameTooltip:Show()
	end)
end

local shownByUs = false

local function OnHyperlinkEnter(_, chatFrame, link)
	local id = GetLinkID(link)
	if id then
		ShowTooltip(chatFrame, id)
		shownByUs = true
	end
end

local function OnHyperlinkLeave()
	if shownByUs then
		GameTooltip:Hide()
		shownByUs = false
	end
end

local function OnLinkClicked(_, link)
	local id = GetLinkID(link)
	if not id then
		return
	end
	if Links:WantsInsert() then
		Links:Insert(id)
		return
	end
	-- En cours d'inspection : retour à ses propres hauts faits d'abord.
	if ns.API.GetInspectedName() then
		ns.MainWindow:Hide()
	end
	ns.MainWindow:ShowAchievement(id)
end

-- Appelé à ADDON_LOADED, après Registry:Build.
function Links:Init()
	for _, event in ipairs(CHAT_EVENTS) do
		ChatFrameUtil.AddMessageEventFilter(event, ChatFilter)
	end
	EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkEnter", OnHyperlinkEnter, Links)
	EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkLeave", OnHyperlinkLeave, Links)
	EventRegistry:RegisterCallback("SetItemRef", OnLinkClicked, Links)
end
