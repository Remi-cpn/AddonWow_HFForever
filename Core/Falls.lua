-- Chutes survécues (critère « fall »). Le jeu ne garde aucune trace de la
-- hauteur des chutes et ne donne pas l'altitude (UnitPosition renvoie Z = 0
-- sur Forever) : la hauteur est déduite de la durée de la chute (IsFalling),
-- avec la physique du jeu :
--   - gravité GRAVITY, vitesse plafonnée à TERMINAL_VELOCITY ;
--   - une chute qui commence par un saut (JumpOrAscendStart) monte d'abord
--     pendant JUMP_RISE_TIME jusqu'à JUMP_HEIGHT : retirés du calcul.
-- Ne comptent pas : chute ralentie (SLOW_FALL_AURAS), monture volante, taxi,
-- véhicule, atterrissage dans l'eau, mort à l'arrivée. Une aura illisible
-- (valeur secrète) annule la chute : rien n'est compté au hasard.
-- Pas rétroactif. Meilleure chute de chaque personnage :
-- Database:RecordFall.
local _, ns = ...

local Log = ns.Log

local Falls = {}
ns.Falls = Falls

local GRAVITY = 19.2911             -- mètres / s²
local TERMINAL_VELOCITY = 60.148    -- mètres / s
local TERMINAL_TIME = TERMINAL_VELOCITY / GRAVITY
local JUMP_RISE_TIME = 0.4124       -- secondes de montée d'un saut
local JUMP_HEIGHT = 1.6404          -- mètres gagnés par un saut
local JUMP_WINDOW = 0.25            -- saut juste avant le début de la chute
local CHECK_INTERVAL = 0.2          -- vérification des exclusions en l'air
local LANDING_DELAY = 0.3           -- dégâts de chute appliqués à l'arrivée

-- Ralentissent la chute : Chute lente (130, mage), Lévitation (1706,
-- prêtre), et des effets d'objets connus (élixir, parachutes). Liste à
-- compléter si un autre ralentissement est vu sur Forever.
local SLOW_FALL_AURAS = { 130, 1706, 16593, 12438, 44795, 55001 }

local eventFrame = CreateFrame("Frame")
local playerGUID = nil
local fallStart = nil   -- GetTime() du début de la chute en cours
local jumped = false    -- la chute en cours a commencé par un saut
local spoiled = false   -- la chute en cours ne compte pas
local lastJump = 0
local sinceCheck = 0

local function IsSecret(value)
	return issecretvalue ~= nil and issecretvalue(value)
end

-- Distance parcourue en chute libre pendant t secondes.
local function FreeFallDistance(t)
	if t <= 0 then
		return 0
	end
	if t <= TERMINAL_TIME then
		return 0.5 * GRAVITY * t * t
	end
	return 0.5 * GRAVITY * TERMINAL_TIME * TERMINAL_TIME + TERMINAL_VELOCITY * (t - TERMINAL_TIME)
end

-- Hauteur tombée pour une chute de duration secondes.
local function FallHeight(duration, startedWithJump)
	if startedWithJump then
		return FreeFallDistance(duration - JUMP_RISE_TIME) - JUMP_HEIGHT
	end
	return FreeFallDistance(duration)
end

local function HasSlowFall()
	if not (C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID) then
		return false
	end
	for _, spellID in ipairs(SLOW_FALL_AURAS) do
		local ok, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, spellID)
		if not ok or IsSecret(aura) then
			return true -- illisible : la chute ne compte pas
		end
		if aura then
			return true
		end
	end
	return false
end

-- true si la situation empêche de compter la chute.
local function IsSpoiled()
	return HasSlowFall() or IsFlying() or UnitOnTaxi("player") or UnitInVehicle("player")
end

local function OnLanded(duration, startedWithJump)
	C_Timer.After(LANDING_DELAY, function()
		if UnitIsDeadOrGhost("player") then
			return
		end
		local height = FallHeight(duration, startedWithJump)
		Log.Debug(("Falls: chute de %.1f m en %.2f s%s"):format(height, duration,
			startedWithJump and " (saut)" or ""))
		if height > 0 and ns.Database:RecordFall(playerGUID, height) then
			ns.Engine:RequestEvaluation("chute")
		end
	end)
end

local function OnUpdate(_, elapsed)
	local falling = IsFalling()
	if falling and not fallStart then
		fallStart = GetTime()
		jumped = fallStart - lastJump < JUMP_WINDOW
		spoiled = IsSpoiled()
		sinceCheck = 0
	elseif falling then
		sinceCheck = sinceCheck + elapsed
		if sinceCheck >= CHECK_INTERVAL then
			sinceCheck = 0
			spoiled = spoiled or IsSpoiled()
		end
	elseif fallStart then
		local duration = GetTime() - fallStart
		local startedWithJump = jumped
		local ruined = spoiled or IsSpoiled() or IsSwimming()
		fallStart = nil
		if not ruined then
			OnLanded(duration, startedWithJump)
		end
	end
end

-- Appelé au PLAYER_LOGIN.
function Falls:Start()
	playerGUID = UnitGUID("player")
	if JumpOrAscendStart then
		hooksecurefunc("JumpOrAscendStart", function()
			lastJump = GetTime()
		end)
	end
	eventFrame:SetScript("OnUpdate", OnUpdate)
end
