-- Suivi des hauts faits sous le suivi des objectifs de Blizzard
-- (ObjectiveTrackerFrame), avec l'apparence du module des hauts faits du jeu
-- (Blizzard_AchievementObjectiveTracker.lua) et nos données.
--
--   - Liste par personnage, MAX_TRACKED hauts faits au plus
--     (Database:GetTracked).
--   - Pour chaque haut fait : son nom, puis ses conditions non remplies
--     (MAX_CRITERIA au plus, puis « ... »).
--   - Clic : ouvre la fenêtre sur le haut fait ; Maj + clic : ne plus le
--     suivre ; clic droit : menu.
--   - Mis à jour à chaque évaluation du moteur ; un haut fait obtenu sort
--     du suivi.
--
-- Le module n'est pas inscrit dans le suivi de Blizzard
-- (ObjectiveTrackerManager:SetModuleContainer) : tout ce qu'un addon écrit
-- dans ses tables est « teinté », et le suivi de Blizzard, en relisant ces
-- valeurs, ne peut plus lire les auras secrètes (erreur de
-- GetAuraDataByIndex dans son module Scénario). Le module vit donc dans
-- notre propre conteneur (HFFTrackerContainer), avec nos propres réserves
-- de cadres :
--   - collé sous la dernière section du suivi de Blizzard, ou à sa place
--     quand il est masqué ;
--   - replié avec lui, avec la même opacité de fond et la même taille de
--     texte.
-- Du suivi de Blizzard, on ne fait que lire l'état et s'accrocher par
-- hooksecurefunc et HookScript, qui ne le teintent pas.
-- Les cadres sont dans UI/Tracker.xml, chargé après ce fichier.
local _, ns = ...

local L = ns.L
local Log = ns.Log

local Tracker = {}
ns.Tracker = Tracker

local MAX_TRACKED = 10
local MAX_CRITERIA = 5
local CRITERIA_TYPE_ACHIEVEMENT = "achievement"
local CRITERIA_FLAG_PROGRESS_BAR = 0x00000001
-- Écarts du conteneur de Blizzard (ObjectiveTrackerContainerTemplate) : son
-- fond déborde de 30 à gauche et de 5 à droite, et descend de 10 sous la
-- dernière section.
local BACKGROUND_LEFT = 30
local BACKGROUND_RIGHT = 5
local BOTTOM_PADDING = 10
-- Marge laissée en bas de l'écran, et place donnée au module tant que le
-- conteneur n'a pas encore de position.
local SCREEN_BOTTOM_MARGIN = 10
local FALLBACK_HEIGHT = 400

local function ShowError(message)
	UIErrorsFrame:AddMessage(message, 1.0, 0.1, 0.1, 1.0)
end

local function GetModule()
	return HFFAchievementTracker
end

local function Refresh()
	local module = GetModule()
	if module then
		module:MarkDirty()
	end
end

function Tracker:IsTracked(achievementID)
	return ns.Database:IsTracked(achievementID)
end

-- Ajoute ou retire un haut fait du suivi. true s'il est suivi après l'appel.
function Tracker:Toggle(achievementID)
	if ns.Database:IsTracked(achievementID) then
		self:Untrack(achievementID)
		return false
	end
	if #ns.Database:GetTracked() >= MAX_TRACKED then
		ShowError(L.TRACK_TOO_MANY:format(MAX_TRACKED))
		return false
	end
	local completed
	ns.API.RunAsSelf(function()
		completed = select(4, ns.API.GetAchievementInfo(achievementID))
	end)
	if completed then
		ShowError(L.TRACK_COMPLETED)
		return false
	end
	ns.Database:SetTracked(achievementID, true)
	Refresh()
	return true
end

function Tracker:Untrack(achievementID)
	ns.Database:SetTracked(achievementID, false)
	Refresh()
	-- La case « Suivre » de la fenêtre suit.
	if ns.AchievementList.Refresh and HFFAchievementFrame and HFFAchievementFrame:IsShown() then
		ns.AchievementList:Refresh()
	end
end

-- [[ Réserves de cadres ]]
-- Celles du gestionnaire de Blizzard (ObjectiveTrackerManager:AcquireFrame)
-- sont partagées par modèle avec ses propres modules : un bloc ou une ligne
-- rendu par nous y serait repris teinté.

local pools = nil
local frameTypes = {} -- [modèle] = type de cadre

local function AcquireFrame(parent, template)
	if not pools then
		pools = CreateFramePoolCollection()
	end
	local frameType = frameTypes[template]
	if not frameType then
		local info = C_XMLUtil.GetTemplateInfo(template)
		frameType = info and info.type or "Frame"
		frameTypes[template] = frameType
	end
	local frame, isNew = pools:GetOrCreatePool(frameType, parent, template):Acquire()
	if isNew then
		frame.template = template -- lu par FreeBlock et GetLine
	end
	return frame, isNew
end

local function ReleaseFrame(frame)
	pools:Release(frame)
end

-- Lignes d'un bloc, prises dans nos réserves : ObjectiveTrackerBlockMixin
-- GetLine et FreeLine, au gestionnaire près.
local BlockMixin = {}

function BlockMixin:GetLine(objectiveKey, optTemplate)
	local template = optTemplate or self.parentModule.lineTemplate
	local line = self:GetExistingLine(objectiveKey)
	if line and line.template ~= template then
		self:FreeLine(line)
		line = nil
	end
	if not line then
		line = AcquireFrame(self, template)
		line:SetParent(self)
		line:Show()
	end
	self.usedLines[objectiveKey] = line
	line.objectiveKey = objectiveKey
	line.parentBlock = self
	line.used = true
	return line
end

function BlockMixin:FreeLine(line)
	self.usedLines[line.objectiveKey] = nil
	ReleaseFrame(line)
	line:Hide()
	if line.OnFree then
		line:OnFree(self)
	end
end

-- [[ Module du suivi des objectifs ]]

local settings = {
	headerText = L.TRACKER_HEADER,
	blockTemplate = "ObjectiveTrackerAnimBlockTemplate",
	lineTemplate = "ObjectiveTrackerAnimLineTemplate",
}

HFFAchievementTrackerMixin = CreateFromMixins(ObjectiveTrackerModuleMixin, settings)

-- Les blocs aussi viennent de nos réserves (ObjectiveTrackerModuleMixin
-- AcquireFrame et FreeBlock, au gestionnaire près).
function HFFAchievementTrackerMixin:AcquireFrame(template)
	local frame, isNew = AcquireFrame(self, template)
	frame:SetParent(self.ContentsFrame)
	if isNew and frame.GetLine then
		Mixin(frame, BlockMixin)
	end
	return frame, isNew
end

function HFFAchievementTrackerMixin:FreeBlock(block)
	local fromFreeBlock = true
	self:RemoveBlockFromCache(block, fromFreeBlock)
	block:Free()
	self.usedBlocks[block.template][block.id] = nil
	ReleaseFrame(block)
	self:OnFreeBlock(block)
end

function HFFAchievementTrackerMixin:GetContextMenuParent()
	return self.parentContainer
end

-- Texte d'une condition, comme le module de Blizzard : « x/y nom » pour une
-- barre de progression, le nom du haut fait visé pour un méta.
local function GetCriterionText(criteriaString, criteriaType, flags, assetID, quantityString)
	if bit.band(flags, CRITERIA_FLAG_PROGRESS_BAR) == CRITERIA_FLAG_PROGRESS_BAR then
		return (quantityString:gsub(" / ", "/")) .. " " .. criteriaString
	end
	if criteriaType == CRITERIA_TYPE_ACHIEVEMENT and assetID then
		local _, name = ns.API.GetAchievementInfo(assetID)
		return name or criteriaString
	end
	return criteriaString
end

function HFFAchievementTrackerMixin:AddAchievement(achievementID, name)
	local block = self:GetBlock(achievementID)
	block:SetHeader(name)
	local colorStyle = OBJECTIVE_TRACKER_COLOR["Normal"]
	local numCriteria = ns.API.GetAchievementNumCriteria(achievementID)
	local numShown, numIncomplete = 0, 0
	for index = 1, numCriteria do
		local _, _, criteriaCompleted = ns.API.GetAchievementCriteriaInfo(achievementID, index)
		if not criteriaCompleted then
			numIncomplete = numIncomplete + 1
		end
	end
	for index = 1, numCriteria do
		local criteriaString, criteriaType, criteriaCompleted, _, _, _, flags, assetID, quantityString =
			ns.API.GetAchievementCriteriaInfo(achievementID, index)
		if not criteriaCompleted then
			if numShown == MAX_CRITERIA and numIncomplete > MAX_CRITERIA then
				block:AddObjective("Extra", "...", nil, nil, OBJECTIVE_DASH_STYLE_HIDE)
				break
			end
			local text = GetCriterionText(criteriaString, criteriaType, flags, assetID, quantityString)
			block:AddObjective(index, text, nil, nil, OBJECTIVE_DASH_STYLE_SHOW, colorStyle)
			numShown = numShown + 1
		end
	end
	return self:LayoutBlock(block)
end

function HFFAchievementTrackerMixin:LayoutContents()
	-- Les données du joueur, même si la fenêtre inspecte un autre joueur.
	ns.API.RunAsSelf(function()
		for _, achievementID in ipairs(ns.Database:GetTracked()) do
			local _, name, _, completed = ns.API.GetAchievementInfo(achievementID)
			if name and not completed then
				if not self:AddAchievement(achievementID, name) then
					return
				end
			end
		end
	end)
end

local function OpenAchievement(achievementID)
	-- En cours d'inspection : retour à ses propres hauts faits d'abord.
	if ns.API.GetInspectedName() then
		ns.MainWindow:Hide()
	end
	ns.MainWindow:ShowAchievement(achievementID)
end

function HFFAchievementTrackerMixin:OnBlockHeaderClick(block, mouseButton)
	local achievementID = block.id
	if ns.Links:WantsInsert() then
		ns.Links:Insert(achievementID)
	elseif IsModifiedClick("QUESTWATCHTOGGLE") then
		Tracker:Untrack(achievementID)
	elseif mouseButton ~= "RightButton" then
		OpenAchievement(achievementID)
	else
		MenuUtil.CreateContextMenu(self:GetContextMenuParent(), function(_, rootDescription)
			local name
			ns.API.RunAsSelf(function()
				name = select(2, ns.API.GetAchievementInfo(achievementID))
			end)
			rootDescription:CreateTitle(name or "")
			rootDescription:CreateButton(L.TRACKER_VIEW, function()
				OpenAchievement(achievementID)
			end)
			rootDescription:CreateButton(L.TRACKER_STOP, function()
				Tracker:Untrack(achievementID)
			end)
		end)
	end
end

-- [[ Conteneur ]]
-- Ce que le conteneur de Blizzard (ObjectiveTrackerContainerMixin) fait pour
-- ses modules, pour notre seul module : MarkDirty, IsCollapsed, Update.

HFFTrackerContainerMixin = {}

-- Replié avec le suivi de Blizzard, tant que celui-ci est affiché (masqué,
-- son bouton pour déplier n'est plus là).
function HFFTrackerContainerMixin:IsCollapsed()
	local blizzard = ObjectiveTrackerFrame
	return (blizzard and blizzard:IsShown() and blizzard:IsCollapsed()) and true or false
end

-- Mises à jour regroupées à l'image suivante.
function HFFTrackerContainerMixin:MarkDirty()
	if self.updatePending then
		return
	end
	self.updatePending = true
	C_Timer.After(0, function()
		self.updatePending = false
		self:Update()
	end)
end

-- Place jusqu'au bas de l'écran.
function HFFTrackerContainerMixin:GetAvailableHeight()
	local top = self:GetTop()
	if not top then
		return FALLBACK_HEIGHT
	end
	return math.max(top - (UIParent:GetBottom() or 0) - SCREEN_BOTTOM_MARGIN, 0)
end

function HFFTrackerContainerMixin:Update()
	local module = GetModule()
	module:Update(self:GetAvailableHeight())
	if module:GetContentsHeight() > 0 and not self:IsCollapsed() then
		self:SetHeight(module:GetHeight() + BOTTOM_PADDING)
		self:Show()
	else
		self:Hide()
	end
end

-- Sous la dernière section du suivi de Blizzard quand il est affiché : le bas
-- de son fond suit cette section. À sa place quand il est masqué (aucun
-- objectif à suivre).
function HFFTrackerContainerMixin:Reposition()
	local blizzard = ObjectiveTrackerFrame
	self:ClearAllPoints()
	if blizzard:IsShown() then
		self:SetPoint("TOPLEFT", blizzard.NineSlice, "BOTTOMLEFT", BACKGROUND_LEFT, 0)
		self:SetPoint("TOPRIGHT", blizzard.NineSlice, "BOTTOMRIGHT", -BACKGROUND_RIGHT, 0)
	else
		self:SetPoint("TOPLEFT", blizzard, "TOPLEFT")
		self:SetPoint("TOPRIGHT", blizzard, "TOPRIGHT")
	end
	self:MarkDirty()
end

-- Suit le suivi de Blizzard sans rien écrire dans ses tables : HookScript et
-- hooksecurefunc s'exécutent après lui, sans le teinter.
local function AttachToBlizzard(container)
	local blizzard = ObjectiveTrackerFrame
	local function Reposition()
		container:Reposition()
	end
	local function MarkDirty()
		container:MarkDirty()
	end
	blizzard:HookScript("OnShow", Reposition)
	blizzard:HookScript("OnHide", Reposition)
	hooksecurefunc(blizzard, "SetCollapsed", MarkDirty)
	hooksecurefunc(blizzard, "SetBackgroundAlpha", function(_, alpha)
		container.NineSlice:SetAlpha(alpha)
	end)
	if ObjectiveTrackerManager and ObjectiveTrackerManager.SetTextSize then
		hooksecurefunc(ObjectiveTrackerManager, "SetTextSize", MarkDirty)
	end
	container.NineSlice:SetAlpha(blizzard.NineSlice:GetAlpha())
	container:Reposition()
end

-- Appelé à ADDON_LOADED.
function Tracker:Init()
	local module, container = GetModule(), HFFTrackerContainer
	if not module or not container or not ObjectiveTrackerFrame then
		Log.Debug("Tracker: suivi des objectifs absent")
		return
	end
	module:SetContainer(container)
	AttachToBlizzard(container)
	ns.Engine:RegisterEvaluationListener(Refresh)
	ns.Engine:RegisterListener(function(achievementIDs)
		for _, achievementID in ipairs(achievementIDs) do
			ns.Database:UntrackEverywhere(achievementID)
		end
		Refresh()
	end)
end
