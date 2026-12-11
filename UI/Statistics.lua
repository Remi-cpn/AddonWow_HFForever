-- Onglet « Statistiques » : colonne des catégories à gauche, valeurs à
-- droite (cadres StatisticsCategories et Statistics de UI/MainWindow.xml).
--
--   - « HF Forever » en tête : les compteurs de l'addon, dont ceux que le jeu
--     ne garde pas (rares tués, plus haute chute, tabards portés...).
--   - Puis les catégories de statistiques du jeu, comme la fenêtre de
--     Blizzard (GetStatisticsCategoryList) ; valeurs lues par GetStatistic,
--     affichées telles que le jeu les donne (« -- » : jamais arrivé). Ce sont
--     les fonctions du jeu, pas celles de ns.API.
-- Toujours les données du joueur, même pendant une inspection.
local _, ns = ...

local L = ns.L
local Log = ns.Log

local Statistics = {}
ns.Statistics = Statistics

local CATEGORY_TEMPLATE = "HFFCategoryTemplate"
local HEADER_TEMPLATE = "HFFChangelogHeaderTemplate"
local CATEGORIES_WIDTH = 175
local HFF_ID = "hff"
local HEADER_HEIGHT = 20
local HEADER_INSET = 20
local ROW_HEIGHT = 18
local ROW_PADDING = 4
local FIRST_ROW_GAP = 8
local STRIPE_ALPHA = 0.08
local MAX_TRACKED = 10

local categoriesFrame, panel, content = nil, nil, nil
local headerPool = nil
local elements = {}
local selected = nil
local rows = {} -- { name, value, stripe }, réutilisées
local usedRows = 0

-- [[ Compteurs de HF Forever ]]

local function CountRareCriteria()
	local total = 0
	for _, achievement in ns.Registry:Iterate() do
		for _, criterion in ipairs(achievement.criteria) do
			if criterion.type == "rare" then
				total = total + 1
			end
		end
	end
	return total
end

local function YesNo(value)
	return value and L.STAT_YES or L.STAT_NO
end

-- { { nom, valeur }, ... }
local function GetAddonRows()
	local db = ns.Database
	local total, completed = 0, 0
	local points = 0
	ns.API.RunAsSelf(function()
		total, completed = ns.API.GetNumCompletedAchievements()
		points = ns.API.GetTotalAchievementPoints()
	end)
	return {
		{ L.STAT_ACHIEVEMENTS, ("%d / %d"):format(completed, total) },
		{ L.STAT_POINTS, BreakUpLargeNumbers(points) },
		{ L.STAT_RARES, ("%d / %d"):format(db:CountRareKills(), CountRareCriteria()) },
		{ L.STAT_BOSSES, db:CountBossKills() },
		{ L.STAT_FALL, L.STAT_FALL_VALUE:format(math.floor(db:GetBestFall())) },
		{ L.STAT_TABARDS, db:CountTabards() },
		{ L.STAT_ROLL_NEED, YesNo(db:HasPerfectRoll("need")) },
		{ L.STAT_ROLL_GREED, YesNo(db:HasPerfectRoll("greed")) },
		{ L.STAT_TRACKED, ("%d / %d"):format(#db:GetTracked(), MAX_TRACKED) },
	}
end

-- [[ Statistiques du jeu ]]

local function GetGameRows(categoryID)
	local list = {}
	local count = GetCategoryNumAchievements(categoryID) or 0
	for index = 1, count do
		local statisticID, name = GetAchievementInfo(categoryID, index)
		if statisticID and name then
			local value = GetStatistic(statisticID)
			list[#list + 1] = { name, value ~= nil and value or "--" }
		end
	end
	return list
end

-- [[ Panneau de droite ]]

local function AcquireRow()
	usedRows = usedRows + 1
	local row = rows[usedRows]
	if not row then
		row = {
			stripe = content:CreateTexture(nil, "BACKGROUND"),
			name = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight"),
			value = content:CreateFontString(nil, "ARTWORK", "GameFontHighlight"),
		}
		row.stripe:SetColorTexture(1, 1, 1, STRIPE_ALPHA)
		row.name:SetJustifyH("LEFT")
		row.name:SetWordWrap(false)
		row.value:SetJustifyH("RIGHT")
		rows[usedRows] = row
	end
	return row
end

local function Clear()
	for index = 1, usedRows do
		local row = rows[index]
		row.stripe:Hide()
		row.name:Hide()
		row.value:Hide()
	end
	usedRows = 0
	headerPool:ReleaseAll()
end

local function Render(title, list)
	Clear()
	local width = panel.Scroll:GetWidth()
	content:SetWidth(width)

	local header = headerPool:Acquire()
	header:ClearAllPoints()
	header:SetPoint("TOPLEFT", content, "TOPLEFT", HEADER_INSET, 0)
	header:SetPoint("TOPRIGHT", content, "TOPRIGHT", -HEADER_INSET, 0)
	header.Title:SetText(title)
	header:Show()

	local y = HEADER_HEIGHT + FIRST_ROW_GAP
	for index, entry in ipairs(list) do
		local row = AcquireRow()
		row.stripe:ClearAllPoints()
		row.stripe:SetPoint("TOPLEFT", content, "TOPLEFT", 0, -y)
		row.stripe:SetSize(width, ROW_HEIGHT)
		row.stripe:SetShown(index % 2 == 0)
		row.value:ClearAllPoints()
		row.value:SetPoint("TOPRIGHT", content, "TOPRIGHT", -ROW_PADDING, -y - 2)
		row.value:SetText(tostring(entry[2]))
		row.value:Show()
		row.name:ClearAllPoints()
		row.name:SetPoint("TOPLEFT", content, "TOPLEFT", ROW_PADDING, -y - 2)
		row.name:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
		row.name:SetText(entry[1])
		row.name:Show()
		y = y + ROW_HEIGHT
	end
	if #list == 0 then
		local row = AcquireRow()
		row.name:ClearAllPoints()
		row.name:SetPoint("TOPLEFT", content, "TOPLEFT", ROW_PADDING, -y)
		row.name:SetPoint("RIGHT", content, "RIGHT", -ROW_PADDING, 0)
		row.name:SetText(L.STAT_EMPTY)
		row.name:Show()
		y = y + ROW_HEIGHT
	end
	content:SetHeight(y + 8)
	panel.Scroll:SetVerticalScroll(0)
end

local function ShowSelected()
	if not selected or not panel:IsVisible() then
		return
	end
	if selected.id == HFF_ID then
		Render(L.STAT_CATEGORY_HFF, GetAddonRows())
	else
		Render(selected.name, GetGameRows(selected.id))
	end
end

-- [[ Colonne de gauche ]]

-- « HF Forever », puis chaque catégorie mère du jeu suivie de ses filles.
-- Le jeu ne les donne pas dans cet ordre : les filles sont regroupées sous
-- leur mère d'après le numéro de mère (GetCategoryInfo). Les filles restent
-- cachées tant que leur mère n'est pas ouverte.
local function BuildElements()
	local list = { { id = HFF_ID, name = L.STAT_CATEGORY_HFF } }
	local ok, categories = pcall(GetStatisticsCategoryList)
	if not ok or type(categories) ~= "table" then
		return list
	end
	local parents, childrenOf = {}, {}
	for _, categoryID in ipairs(categories) do
		local name, parentID = GetCategoryInfo(categoryID)
		if name then
			local element = { id = categoryID, name = name }
			if parentID == nil or parentID == -1 then
				parents[#parents + 1] = element
			else
				element.isChild = true
				element.parent = parentID
				element.hidden = true
				childrenOf[parentID] = childrenOf[parentID] or {}
				table.insert(childrenOf[parentID], element)
			end
		end
	end
	for _, parent in ipairs(parents) do
		list[#list + 1] = parent
		parent.collapsed = true
		for _, child in ipairs(childrenOf[parent.id] or {}) do
			list[#list + 1] = child
		end
	end
	return list
end

local function UpdateDataProvider()
	local dataProvider = CreateDataProvider()
	for _, element in ipairs(elements) do
		if not element.hidden then
			dataProvider:Insert(element)
		end
	end
	categoriesFrame.ScrollBox:SetDataProvider(dataProvider, ScrollBoxConstants.RetainScrollPosition)
end

local function RefreshHighlight()
	categoriesFrame.ScrollBox:ForEachFrame(function(frame, element)
		if element == selected then
			frame.Button:LockHighlight()
		else
			frame.Button:UnlockHighlight()
		end
	end)
end

-- Un clic sur une mère l'ouvre (ou la ferme) et ferme les autres ; un clic
-- sur une fille ne change rien à la colonne.
function Statistics:Select(element)
	if not element.isChild then
		local open = element.collapsed
		for _, other in ipairs(elements) do
			if other.isChild then
				other.hidden = not (open and other.parent == element.id)
			elseif other ~= element then
				other.collapsed = true
			end
		end
		element.collapsed = not open
		UpdateDataProvider()
	end
	selected = element
	RefreshHighlight()
	ShowSelected()
	Log.Debug("Statistics:", element.id)
end

local function InitButton(frame, element)
	local button = frame.Button
	if not button.initialized then
		button:SetScript("OnClick", function()
			Statistics:Select(frame:GetElementData())
		end)
		button.initialized = true
	end
	if element.isChild then
		button:SetWidth(CATEGORIES_WIDTH - 25)
		button.Label:SetFontObject("GameFontHighlight")
		button.Background:SetVertexColor(0.6, 0.6, 0.6)
	else
		button:SetWidth(CATEGORIES_WIDTH - 10)
		button.Label:SetFontObject("GameFontNormal")
		button.Background:SetVertexColor(1, 1, 1)
	end
	button.Label:SetText(element.name)
	if element == selected then
		button:LockHighlight()
	else
		button:UnlockHighlight()
	end
end

-- Colonne construite à la première ouverture de l'onglet : les catégories
-- du jeu ne sont pas forcément prêtes au chargement de l'addon.
local function BuildColumn()
	elements = BuildElements()
	UpdateDataProvider()
	Log.Debug("Statistics:", #elements, "catégories")
end

-- À chaque arrivée sur l'onglet : « HF Forever » d'abord, valeurs relues.
function Statistics:OnTabShown()
	if #elements == 0 then
		BuildColumn()
	end
	if not selected then
		selected = elements[1]
		RefreshHighlight()
	end
	ShowSelected()
end

-- Appelé une fois par MainWindow:Init.
function Statistics:Init(window)
	categoriesFrame = window.StatisticsCategories
	panel = window.Statistics
	content = panel.Scroll.Content
	headerPool = CreateFramePool("Frame", content, HEADER_TEMPLATE)
	ScrollUtil.InitScrollFrameWithScrollBar(panel.Scroll, panel.ScrollBar)

	local view = CreateScrollBoxListLinearView()
	view:SetElementInitializer(CATEGORY_TEMPLATE, InitButton)
	ScrollUtil.InitScrollBoxListWithScrollBar(categoriesFrame.ScrollBox, categoriesFrame.ScrollBar, view)

	-- Valeurs relues après chaque évaluation, si l'onglet est affiché.
	ns.Engine:RegisterEvaluationListener(ShowSelected)
end
