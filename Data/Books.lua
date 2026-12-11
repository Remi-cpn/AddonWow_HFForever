-- Listes de quêtes comptées par le critère « questCount »
-- (Core/CriteriaTypes.lua) : [nom de la liste] = { id de quête, ... }.
local _, ns = ...

ns.Data.questLists = {
	-- Harmonisation du repaire d'Onyxia : dernière quête de la suite de
	-- chaque camp, qui donne l'amulette drakefeu.
	onyxiaAttunement = {
		6502, -- Amulette drakefeu (Alliance)
		6602, -- Le sang du champion des dragons noirs (Horde)
	},

	-- « Garder le meilleur pour la fin », fin de la suite de Valthalak : une
	-- quête par classe et par camp. Les 18 du haut fait natif 62054 (table
	-- CriteriaTree de Forever), recoupées avec NaowhForever
	-- (NaowhForever_Discovery/Data/Attunements.lua, « best »).
	valthalakBest = {
		84195, 84196, 84197, 84198, 84199, 84200, 84201, 84202, -- Alliance
		97450, -- Chaman (Alliance)
		84203, 84204, 84205, 84206, 84207, 84208, 84209, 84210, -- Horde
		97414, -- Paladin (Horde)
	},

	-- Livres de bibliothèque : chaque livre est sa propre quête, rendue à
	-- Garion Wendell (Hurlevent) ou à Owen Thadd (Fossoyeuse). Les paliers
	-- 10 / 20 / 25 / 30 livres sont les quêtes 78150 « Ami de la
	-- bibliothèque » et 79536, 82208, 84394 « Mécène de la bibliothèque ».
	-- Source : addon NaowhForever (NaowhForever_Discovery/Data/Books.lua).
	-- Camp : A Alliance, H Horde, sinon les deux.
	libraryBooks = {
		-- Niveau 20
		79092, -- Archmage Theocritus' Research Journal
		79091, -- Archmage Antonidas: The Unabridged Autobiography (A)
		79093, -- Rumi of Gnomeregan: The Collected Works
		79095, -- The Apothecary's Metaphysical Primer
		79094, -- The Lessons of Ta'zo (H)
		79096, -- Ataeric: On Arcane Curiosities (H)
		78142, -- Bewitchments and Glamours
		78147, -- Crimes Against Anatomy
		78148, -- Runes of the Sorcerer-Kings
		78146, -- Goaz Scrolls
		78127, -- The Dalaran Digest, Vol. 23
		78124, -- Nar'thalas Almanac, Vol. 74
		78145, -- Arcanic Systems Manual
		79097, -- Baxtan: On Destructive Magics
		78143, -- Secrets of the Dreamers
		78149, -- Fury of the Land
		-- Niveau 35
		79535, -- Basilisks: Should Petrification be Feared?
		79947, -- Geomancy: The Stone-Cold Truth
		79948, -- Defensive Magics 101
		79952, -- RwlRwlRwlRwl!
		79949, -- A Web of Lies: Debunking Myths and Legends
		79950, -- Demons and You
		79951, -- Mummies: A Guide to the Unsavory Undead
		79953, -- A Luddite's Guide to Caring for Your Demonic Pet
		-- Niveau 45
		81947, -- Sanguine Sorcery
		81949, -- Legends of the Tidesages
		81952, -- Everyday Etiquette
		81953, -- Stonewrought Design
		81954, -- Venomous Journeys
		81955, -- A Mind of Metal
		81956, -- Conjurer's Codex
		81951, -- The Liminal and the Arcane (emplacement encore inconnu)
		-- Niveau 60
		84397, -- Northern Kalimdor - A Comprehensive Guide
		84402, -- Necromancy 101
		84398, -- A Study of the Light
		84399, -- Ka-Boom!
		84395, -- Undead Potatoes
		84396, -- Magma or Lava?
		84400, -- The Knight and the Lady
		84401, -- Scourge: Undead Menace or Misunderstood?
	},

	-- Fête du Voile d'hiver : une quête de chaque liste suffit. Chaque quête
	-- existe en deux versions (Alliance et Horde), plus une version récente
	-- (79xxx) pour certaines. Les 79xxx sans nom ci-dessous ne sont pas dans
	-- la base de quêtes de Questie pour Forever : gardées au cas où, elles ne
	-- gênent pas.
	winterVeilMetzen = {
		8746, -- Metzen the Reindeer (A)
		8762, -- Metzen the Reindeer (H)
		79492, -- Metzen the Reindeer
		79495, -- Metzen the Reindeer
	},
	winterVeilGreench = {
		7045, -- A Smokywood Pastures' Thank You! (A)
		6984, -- A Smokywood Pastures' Thank You! (H)
		79486,
		79487,
	},
	winterVeilTreats = {
		7025, -- Treats for Greatfather Winter (A)
		6962, -- Treats for Great-father Winter (H)
	},
	-- Demande la cuisine à 300 et le niveau 40, après Metzen.
	winterVeilHero = {
		8763, -- The Hero of the Day (A)
		8799, -- The Hero of the Day (H)
		79501,
		79502,
	},
	-- Cadeaux sous les arbres de Forgefer et d'Orgrimmar, le jour de Noël.
	winterVeilPresents = {
		8744, -- A Carefully Wrapped Present
		8767, -- A Gently Shaken Gift
		8768, -- A Gaily Wrapped Present
		8769, -- A Ticking Present
		8788, -- A Gently Shaken Gift
		8803, -- A Festive Gift
		79637, -- A Ticking Present
	},
}
