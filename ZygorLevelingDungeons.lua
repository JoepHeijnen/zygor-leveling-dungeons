-- ZygorLevelingDungeons
-- Voegt optionele dungeon-stappen toe aan het einde van de Zygor leveling-guides.
-- De guide-bestanden van Zygor zelf worden niet aangepast: dit addon past de guide-tekst
-- aan in het geheugen, voordat Zygor een guide inleest. Een Zygor-update overschrijft dit dus niet.

local ZGV = ZygorGuidesViewer
if not ZGV or not ZGV.registeredguides then return end

local ADDON = "ZygorLevelingDungeons"
local PREFIX = "|cfff4bf2aZygor Dungeons:|r "

-- Instellingen ---------------------------------------------------------------

-- Een dungeon wordt aangeboden aan het einde van de eerste leveling-guide
-- waarvan het eindlevel minstens (minimumlevel dungeon + OFFER_OFFSET) is.
local OFFER_OFFSET = 2

-- Dungeons met een minimumlevel vanaf dit level zijn endgame en worden niet aangeboden.
local ENDGAME_MIN = 58

-- Handmatige plaatsing (optioneel). Sleutel: naam van de dungeon zoals in de
-- dungeon-guide-lijst, zonder levels. Waarde: exacte titel van de leveling-guide.
-- Voorbeeld:
--   ["The Deadmines"] = "Leveling Guides\\Redridge & Westfall (19-21)",
local PLACEMENT = {
	-- Aan het einde van Darkshore ga je via Ironforge naar Loch Modan: dan kom je langs de ingang.
	["Hall of Thanes"] = "Leveling Guides\\Darkshore (15-18)",
}

-- Dungeons die voor een faction niet logisch zijn (te ver weg of in vijandig gebied).
-- Die worden voor die faction niet aangeboden, ook niet als quest onderweg.
local FACTION_EXCLUDE = {
	Alliance = { ["Ruins of Lordaeron"] = true, ["Wailing Caverns"] = true, ["Ragefire Chasm"] = true },
	Horde = { ["Hall of Thanes"] = true, ["The Stockade"] = true },
}

-- Zone(s) waar de dungeon ligt. Als er rond het juiste level een leveling-guide
-- in die zone is, komt de dungeon daar (in plaats van puur op level).
local ZONES = {
	["Hall of Thanes"] = { "Dun Morogh", "Loch Modan" },
	["Ragefire Chasm"] = { "Orgrimmar", "Durotar", "Barrens" },
	["Wailing Caverns"] = { "Barrens" },
	["Ruins of Lordaeron"] = { "Silverpine", "Tirisfal" },
	["The Deadmines"] = { "Westfall" },
	["Shadowfang Keep"] = { "Silverpine", "Hillsbrad" },
	["The Stockade"] = { "Duskwood", "Redridge", "Westfall" },
	["Blackfathom Deeps"] = { "Ashenvale" },
	["Excavation Site"] = { "Wetlands" },
	["Gnomeregan"] = { "Dun Morogh", "Loch Modan", "Wetlands" },
	["City of Dalaran"] = { "Alterac", "Hillsbrad" },
	["Razorfen Kraul"] = { "Barrens", "Thousand Needles" },
	["Scarlet Monastery"] = { "Tirisfal", "Hillsbrad" },
	["Razorfen Downs"] = { "Barrens", "Thousand Needles" },
	["The Drowned City"] = { "Stranglethorn" },
	["Krol'dok Stronghold"] = { "Riverglades" },
	["Uldaman"] = { "Badlands" },
	["Zul'Farrak"] = { "Tanaris" },
	["Maraudon"] = { "Desolace" },
	["Alcaz Prison"] = { "Dustwallow" },
	["The Temple of Atal'Hakkar"] = { "Swamp of Sorrows" },
	["Blackrock Depths"] = { "Searing Gorge", "Burning Steppes" },
	["Lower Blackrock Spire"] = { "Burning Steppes", "Searing Gorge" },
	["Upper Blackrock Spire"] = { "Burning Steppes", "Searing Gorge" },
	["Blackmaw Hold"] = { "Azshara" },
	["Shaper's Terrace"] = { "Un'Goro" },
}
-- Een zone-match mag maximaal zoveel levels later liggen dan het "level-moment".
local ZONE_WINDOW = 3

-- Nieuwe Forever-dungeons waar (nog) geen Zygor-guide voor is.
-- De stap wijst dan de ingang aan; bazen, loot en quests vind je in de Dungeon Journal (/dj).
local EXTRA_DUNGEONS = {
	{ name = "Blackmaw Hold", minlevel = 55, maxlevel = 60, entrance = "Azshara/0 38.60,33.20" },
	{ name = "Shaper's Terrace", minlevel = 58, maxlevel = 60, entrance = "Un'Goro Crater/0 48.10,6.10",
	  tip = "On the hill above Marshal's Refuge: climb the stairs to the titan temple." },
}

-- Hulpfuncties ---------------------------------------------------------------

local function norm(s)
	s = s:lower()
	s = s:gsub("^the ", "")
	s = s:gsub("[^%w]", "")
	return s
end

local function escapetitle(title)
	-- In guide-tekst staat een backslash dubbel, net als in de originele Zygor-guides.
	return (title:gsub("\\", "\\\\"))
end

-- Functies voor de |only if-voorwaarden en |autoscript in de stappen ---------
-- (Zygor zoekt onbekende namen in _G op.)

function ZLD_Offer(id, minlevel, maxlevel)
	local db = ZygorLevelingDungeonsDB
	if db and db.enabled == false then return false end
	local level = UnitLevel("player") or 1
	return level < maxlevel
end

function ZLD_Pickup(minlevel, maxlevel)
	local db = ZygorLevelingDungeonsDB
	if db and (db.enabled == false or db.pickups == false) then return false end
	local level = UnitLevel("player") or 1
	return level < maxlevel
end

-- Is een quest al gedaan (of een "breadcrumb" die niet verplicht is)?
local function questdone(id)
	if ZGV.completedQuests and ZGV.completedQuests[id] then return true end
	if C_QuestLog and C_QuestLog.IsQuestFlaggedCompleted then
		return C_QuestLog.IsQuestFlaggedCompleted(id) and true or false
	end
	if IsQuestFlaggedCompleted then return IsQuestFlaggedCompleted(id) and true or false end
	return false
end

-- Kan de speler deze quest nu aannemen? Gebruikt de quest-ketens die Zygor zelf meelevert.
-- Zonder ketendata nemen we aan van wel.
-- Extra voorwaarden uit de quest-guides zelf: een quest die in dezelfde stap direct na een
-- inlevering wordt aangenomen, vereist die inlevering (bv. Moonbrook Espionage na The State of the Mines).
ZLD_GuidePrereqs = {}

local function cantake(qid)
	if questdone(qid) then return false end
	if ZGV.questsbyid and ZGV.questsbyid[qid] and ZGV.questsbyid[qid].inlog then return false end
	local own = ZLD_GuidePrereqs[qid]
	if own then
		for _, p in ipairs(own) do
			if not questdone(p) then return false end
		end
	end
	local prereqs = ZGV.Chains and ZGV.Chains[qid]
	if not prereqs then return true end
	local bread = ZGV.ChainsBreadcrumbs or {}
	if type(prereqs) == "number" then
		return bread[prereqs] or questdone(prereqs)
	end
	if prereqs[1] == "AND" then
		for _, p in pairs(prereqs) do
			if tonumber(p) and not (bread[p] or questdone(p)) then return false end
		end
		return true
	end
	local allbread = true
	for _, p in pairs(prereqs) do
		if tonumber(p) then
			if questdone(p) then return true end
			if not bread[p] then allbread = false end
		end
	end
	return allbread
end

-- Toon een "quest onderweg oppakken"-stap alleen als minstens één van de quests nu kan.
function ZLD_CanTake(...)
	for i = 1, select("#", ...) do
		if cantake(select(i, ...)) then return true end
	end
	return false
end

function ZLD_Reset(id)
	if ZGV.db and ZGV.db.char and ZGV.db.char.guideflags then
		ZGV.db.char.guideflags["ZLD" .. id] = nil
	end
end

-- Guides verzamelen ------------------------------------------------------------

local function collect()
	local leveling, dungeons, questguides = {}, {}, {}
	local exclude = FACTION_EXCLUDE[UnitFactionGroup("player") or ""] or {}

	for _, guide in ipairs(ZGV.registeredguides) do
		local title = guide.title
		if title and not guide.missing then
			local rest = title:match("^LEVELING\\(.+)$") or title:match("^Leveling Guides\\(.+)$")
			if rest and not rest:find("\\") then
				local a, b = rest:match("%((%d+)%-(%d+)%)$")
				if a then
					table.insert(leveling, { guide = guide, startlevel = tonumber(a), endlevel = tonumber(b) })
				end
			end

			local qname = title:match("^DUNGEONS\\Dungeon Quests\\(.+) Quests$") or title:match("^Dungeon Guides\\Dungeon Quests\\(.+) Quests$")
			if qname then
				qname = qname:gsub(" Side$", "")
				table.insert(questguides, { guide = guide, key = norm(qname) })
			end

			local dname = title:match("^DUNGEONS\\([^\\]+)$") or title:match("^Dungeon Guides\\([^\\]+)$")
			if dname and not dname:find("Raid") then
				local name, a, b = dname:match("^(.-) %((%d+)%-(%d+)%)$")
				if name then
					a, b = tonumber(a), tonumber(b)
					if a < ENDGAME_MIN and not exclude[name] then
						table.insert(dungeons, { guide = guide, name = name, minlevel = a, maxlevel = b, key = norm(name) })
					end
				end
			end
		end
	end

	-- Forever-dungeons zonder Zygor-guide toevoegen (als Zygor er later wel een heeft, wint die).
	for _, extra in ipairs(EXTRA_DUNGEONS) do
		local known = false
		for _, d in ipairs(dungeons) do
			if d.key == norm(extra.name) then known = true end
		end
		if not known and not exclude[extra.name] then
			table.insert(dungeons, { name = extra.name, minlevel = extra.minlevel, maxlevel = extra.maxlevel,
				key = norm(extra.name), entrance = extra.entrance, tip = extra.tip })
		end
	end

	return leveling, dungeons, questguides
end

local function zonesfor(offer)
	return ZONES[offer.placename] or ZONES[offer.name]
		or ZONES[(offer.placename:gsub(" %(.*%)$", ""))]
end

local function findquestguide(dungeon, questguides)
	-- Eerst exacte match, daarna de langste quest-guide waarmee de dungeonnaam begint
	-- (bv. "Maraudon (Wicked Grotto - Purple)" -> "Maraudon Quests").
	local best
	for _, q in ipairs(questguides) do
		if q.key == dungeon.key then return q end
		if dungeon.key:sub(1, #q.key) == q.key and (not best or #q.key > #best.key) then
			best = q
		end
	end
	return best
end

-- Aanbiedingen opbouwen --------------------------------------------------------
-- Dungeons met dezelfde quest-guide (bv. de vier Maraudon-delen) worden één aanbod.

local function buildoffers(dungeons, questguides)
	local offers, byquest = {}, {}
	for _, d in ipairs(dungeons) do
		local q = findquestguide(d, questguides)
		local offer = q and byquest[q.guide.title]
		if offer then
			table.insert(offer.dungeons, d)
			offer.minlevel = math.min(offer.minlevel, d.minlevel)
			offer.maxlevel = math.max(offer.maxlevel, d.maxlevel)
		else
			offer = {
				name = q and q.guide.title:match("\\([^\\]+) Quests$"):gsub(" Side$", "") or d.name,
				questguide = q and q.guide,
				dungeons = { d },
				minlevel = d.minlevel,
				maxlevel = d.maxlevel,
				placename = d.name,
			}
			table.insert(offers, offer)
			if q then byquest[q.guide.title] = offer end
		end
	end
	table.sort(offers, function(x, y)
		if x.minlevel ~= y.minlevel then return x.minlevel < y.minlevel end
		return x.name < y.name
	end)
	for i, offer in ipairs(offers) do offer.id = i end
	return offers
end

local function placeoffer(offer, leveling)
	local manual = PLACEMENT[offer.placename] or PLACEMENT[offer.name]
	if manual then
		for _, l in ipairs(leveling) do
			if l.guide.title == ZGV:SanitizeGuideTitle(manual) then return l end
		end
	end
	local want = math.min(offer.minlevel + OFFER_OFFSET, offer.maxlevel - 1)
	local first
	for _, l in ipairs(leveling) do
		if l.endlevel >= want and l.startlevel < offer.maxlevel then
			first = l
			break
		end
	end
	if not first then return end

	-- Liefst een guide in de zone van de dungeon, als die niet te ver na het level-moment ligt.
	local zones = zonesfor(offer)
	if zones then
		for _, l in ipairs(leveling) do
			if l.endlevel >= want and l.endlevel <= first.endlevel + ZONE_WINDOW and l.startlevel < offer.maxlevel - 1 then
				for _, zone in ipairs(zones) do
					if l.guide.title:find(zone, 1, true) then return l end
				end
			end
		end
	end
	return first
end

-- Guide-tekst voor één aanbod ----------------------------------------------------

local function steptext(offer)
	local id = offer.id
	local lines = {}
	local function add(s) table.insert(lines, s) end

	-- Stap 1: de keuze
	add("step")
	add(("_Optional Dungeon:_ %s"):format(offer.name))
	add(("|tip Recommended level: %d-%d. You will need a group of 5 players."):format(offer.minlevel, offer.maxlevel))
	add("|tip Choose whether you want to run this dungeon, or skip it and continue leveling.")
	add(("Yes, I will run %s |confirm ZLD%d"):format(offer.name, id))
	add(("No, skip this dungeon |confirm |autoscript ZLD_Reset(%d)"):format(id))
	add(("|only if ZLD_Offer(%d,%d,%d)"):format(id, offer.minlevel, offer.maxlevel))

	-- Stap 2: alleen als je voor "Ja" gekozen hebt
	add("step")
	add(("_%s:_"):format(offer.name))
	add("|tip Click a line below to open that guide in a new tab.")
	add("|tip Your leveling guide stays in this tab. Come back here when you are done.")
	if offer.questguide then
		add(("Open the quest guide |loadguide \"%s\""):format(escapetitle(offer.questguide.title)))
	end
	for _, d in ipairs(offer.dungeons) do
		if d.guide then
			add(("Open the dungeon guide: %s |loadguide \"%s\""):format(d.name, escapetitle(d.guide.title)))
		end
		if d.entrance then
			add("|tip Zygor has no guide for this new Forever dungeon yet. Check the Dungeon Journal (/dj) for bosses, loot and quests.")
			if d.tip then add("|tip " .. d.tip) end
			add(("Go to the %s entrance |goto %s |n"):format(d.name, d.entrance))
		end
	end
	add("Done with the dungeon, continue leveling |confirm")
	add(("|only if guideflag(\"ZLD%d\")"):format(id))

	return table.concat(lines, "\n")
end

-- Dungeon-quests onderweg oppakken ------------------------------------------------
-- Komt de leveling-route langs een NPC die een dungeon-quest geeft, dan komt er
-- direct na die stap een optionele stap om die quest meteen mee te nemen.

-- Een leveling-guide doet mee als hij eindigt op minimaal (minimumlevel dungeon - PICKUP_EARLY).
local PICKUP_EARLY = 4

local function splitlines(s)
	local t = {}
	for line in (s .. "\n"):gmatch("(.-)\r?\n") do t[#t + 1] = line end
	return t
end

-- Geeft een lijst stappen terug; elke stap = { first = eerste regel, last = laatste regel }.
local function splitsteps(lines)
	local steps = {}
	for i, line in ipairs(lines) do
		if line:match("^%s*step%s*$") then
			if #steps > 0 then steps[#steps].last = i - 1 end
			steps[#steps + 1] = { first = i }
		end
	end
	if #steps > 0 then steps[#steps].last = #lines end
	return steps
end

-- Alle "talk NPC + accept quest"-stappen buiten de dungeon uit een quest-guide halen.
local function questgivers(questguide)
	local result = {}
	if type(questguide.rawdata) ~= "string" then return result end
	local lines = splitlines(questguide.rawdata)
	for _, st in ipairs(splitsteps(lines)) do
		local talkline, npcid, conds, accepts, turnins = nil, nil, {}, {}, {}
		for i = st.first + 1, st.last do
			local line = lines[i]
			local id = line:match("^%s*talk [^|]-##(%d+)")
			if id and not talkline then talkline, npcid = line, id end
			local tid = line:match("^%s*turnin [^|]-##(%d+)")
			if tid and not line:find("|only if", 1, true) then table.insert(turnins, tonumber(tid)) end
			local qid = line:match("^%s*accept [^|]-##(%d+)")
			if qid then
				table.insert(accepts, { line = line, qid = qid })
				local q = tonumber(qid)
				for _, t in ipairs(turnins) do
					if t ~= q then
						ZLD_GuidePrereqs[q] = ZLD_GuidePrereqs[q] or {}
						table.insert(ZLD_GuidePrereqs[q], t)
					end
				end
			end
			local cond = line:match("^%s*|only if (.+)$")
			if cond then table.insert(conds, cond) end
		end
		if npcid and #accepts > 0 then
			table.insert(result, { talkline = talkline, npcid = npcid, accepts = accepts, conds = conds })
		end
	end
	return result
end

local function pickuptext(offer, giver, accepts)
	local lines = { "step", giver.talkline }
	table.insert(lines, ("_Optional dungeon quest (%s):_"):format(offer.name))
	table.insert(lines, "|tip You are here anyway. Pick up this dungeon quest now so you do not have to come back later.")
	for _, a in ipairs(accepts) do
		-- per quest-regel: alleen tonen als die quest nu kan (als de regel nog geen eigen voorwaarde heeft)
		if a.line:find("|only if", 1, true) then
			table.insert(lines, a.line)
		else
			table.insert(lines, a.line .. (" |only if ZLD_CanTake(%s)"):format(a.qid))
		end
	end
	table.insert(lines, "Not now, skip |confirm")
	local ids = {}
	for _, a in ipairs(accepts) do table.insert(ids, a.qid) end
	local cond = ("ZLD_Pickup(%d,%d) and ZLD_CanTake(%s)"):format(offer.minlevel, offer.maxlevel, table.concat(ids, ","))
	for _, c in ipairs(giver.conds) do cond = cond .. " and (" .. c .. ")" end
	table.insert(lines, "|only if " .. cond)
	return table.concat(lines, "\n")
end

ZLD_Pickups = {}  -- voor /zld lijst

local function injectpickups(offers, leveling)
	-- Elke quest wordt maar één keer onderweg aangeboden. Uitzondering: de starter-guides
	-- (1-13) zijn alternatieve routes per ras, die krijgen hem elk.
	local ordered, starterseen, seen = {}, {}, {}
	for _, l in ipairs(leveling) do if l.startlevel <= 1 then table.insert(ordered, l) end end
	local nstarters = #ordered
	for _, l in ipairs(leveling) do if l.startlevel > 1 then table.insert(ordered, l) end end

	for idx, l in ipairs(ordered) do
		if idx == nstarters + 1 then
			for qid in pairs(starterseen) do seen[qid] = true end
		end
		local remember = (idx <= nstarters) and starterseen or seen
		local guide = l.guide
		if type(guide.rawdata) == "string" then
			-- quests die de route zelf al oppakt, hoeven later niet meer aangeboden te worden
			for qid in guide.rawdata:gmatch("\n%s*accept [^|\n]-##(%d+)") do remember[qid] = true end
		end
		if type(guide.rawdata) == "string" and not (guide.parsed or guide.steps) then
			local lines, steps, accepted
			local inserts = {}  -- [stapindex] = { teksten }

			for _, offer in ipairs(offers) do
				if offer.questguide and l.startlevel < offer.maxlevel and l.endlevel >= offer.minlevel - PICKUP_EARLY then
					if not lines then
						lines = splitlines(guide.rawdata)
						steps = splitsteps(lines)
						accepted = {}
						if idx > nstarters then
							for qid in pairs(seen) do accepted[qid] = true end
						end
						for qid in guide.rawdata:gmatch("\n%s*accept [^|\n]-##(%d+)") do accepted[qid] = true end
					end
					offer.givers = offer.givers or questgivers(offer.questguide)
					for _, giver in ipairs(offer.givers) do
						local todo = {}
						for _, a in ipairs(giver.accepts) do
							if not accepted[a.qid] then table.insert(todo, a) end
						end
						if #todo > 0 then
							-- laatste keer dat de leveling-guide met deze NPC praat
							local target
							local pattern = "^%s*talk [^|]-##" .. giver.npcid .. "%f[^%d]"
							for si, st in ipairs(steps) do
								for i = st.first + 1, st.last do
									if lines[i]:match(pattern) then target = si break end
								end
							end
							if target then
								inserts[target] = inserts[target] or {}
								table.insert(inserts[target], pickuptext(offer, giver, todo))
								for _, a in ipairs(todo) do accepted[a.qid] = true; remember[a.qid] = true end
								table.insert(ZLD_Pickups, { offer = offer, guide = guide, npc = giver.talkline:match("talk ([^#]+)##"), count = #todo })
							end
						end
					end
				end
			end

			if lines and next(inserts) then
				local out = {}
				for si, st in ipairs(steps) do
					if si == 1 then
						for i = 1, st.first - 1 do out[#out + 1] = lines[i] end  -- alles voor de eerste stap
					end
					for i = st.first, st.last do out[#out + 1] = lines[i] end
					if inserts[si] then
						for _, text in ipairs(inserts[si]) do out[#out + 1] = text end
					end
				end
				guide.rawdata = table.concat(out, "\n")
			end
		end
	end
end

-- Te lage quests automatisch overslaan --------------------------------------------
-- Een quest wordt verborgen (met de stappen om hem te doen) als hij te laag is voor je
-- level. Daarbij telt het hoogste level van de hele keten die erop volgt: een lage quest
-- die toegang geeft tot een quest die nog wel de moeite is, blijft staan.
-- Quests die in je log staan, blijven altijd zichtbaar.

-- Standaard: overslaan als je level minstens zoveel hoger is dan het questlevel.
-- 6 = je zou nog 80% of minder van de quest-XP krijgen; tot en met 5 levels verschil krijg je de volle XP.
local SKIP_DIFF = 6

-- Quests die ergens in een leveling-guide staan (accept, turnin of |q), gevuld door injectskips.
local GUIDEQUESTS = {}
local guidequestcount = 0

local chainmax = {}

-- Ketens afgeleid uit de leveling-guides zelf, voor quests waar Zygor geen ketendata
-- voor heeft (zoals de eigen Forever-quests, bv. Return the Statuette -> A Friend of the
-- Family -> The Shamed Lieutenant). In Zygor-guides staat een vervolgquest vrijwel altijd
-- als "turnin A" met direct daarna "accept B" in dezelfde stap.
-- GUIDENEXT[A] = { B, ... } (vervolgquests), GUIDEPREV[B] = { A, ... } (voorgangers).
local GUIDENEXT, GUIDEPREV = {}, {}

local function addlink(t, k, v)
	local l = t[k]
	if not l then t[k] = { v } return end
	for _, x in ipairs(l) do if x == v then return end end
	l[#l + 1] = v
end

local function guidechains(rawdata)
	local last  -- vorige quest-regel in deze stap: { kind = "turnin"/"accept", id = n }
	for line in (rawdata .. "\n"):gmatch("(.-)\r?\n") do
		if line:match("^%s*step%s*$") then
			last = nil
		else
			local kind, id = line:match("^%s*(turnin) [^|]-##(%d+)")
			if not kind then kind, id = line:match("^%s*(accept) [^|]-##(%d+)") end
			if kind then
				id = tonumber(id)
				-- Regels met een eigen voorwaarde (ras, class, ...) zijn geen betrouwbare koppeling.
				local plain = not line:find("|only if", 1, true)
				if kind == "accept" and plain and last and last.kind == "turnin" and last.plain and last.id ~= id then
					addlink(GUIDENEXT, last.id, id)
					addlink(GUIDEPREV, id, last.id)
				end
				last = { kind = kind, id = id, plain = plain }
			end
		end
	end
end

-- Vervolgquests volgens Zygor plus volgens de guides.
local function followups(id)
	local list = {}
	local f = ZGV.RevChains and ZGV.RevChains[id]
	if f then
		if type(f) ~= "table" then f = { f } end
		for _, n in pairs(f) do
			n = tonumber(n)
			if n then list[#list + 1] = n end
		end
	end
	for _, n in ipairs(GUIDENEXT[id] or {}) do list[#list + 1] = n end
	return list
end

-- Hoogste bekende level in de keten vanaf deze quest (de quest zelf meegerekend).
-- Vervolgquests zonder bekend level tellen niet mee (vaak quests van de andere faction
-- of quests die op Forever niet bestaan); hun eigen vervolgquests wel.
-- Vervolgquests die in geen enkele leveling-guide staan, tellen ook niet mee (hun eigen
-- vervolgquests wel): de guide stuurt je er nooit heen, dus ze houden een keten niet zichtbaar.
-- Geeft 0 als er niets bekend is.
local function chainlevel(id, depth)
	if chainmax[id] then return chainmax[id] end
	local counts = guidequestcount == 0 or GUIDEQUESTS[id]
	local lev = counts and ZLD_QuestLevels[id] or 0
	chainmax[id] = lev  -- tegen kringen in de ketendata
	if depth < 12 then
		for _, n in ipairs(followups(id)) do
			local m = chainlevel(n, depth + 1)
			if m > lev then lev = m end
		end
	end
	chainmax[id] = lev
	return lev
end

local function maxchainlevel(id)
	if not ZLD_QuestLevels[id] then return 999 end  -- level van de quest zelf onbekend: nooit overslaan
	return math.max(ZLD_QuestLevels[id], chainlevel(id, 0))
end

local function inlog(id)
	local q = ZGV.questsbyid and ZGV.questsbyid[id]
	if q and q.inlog then return true end
	if C_QuestLog and C_QuestLog.GetLogIndexForQuestID then
		return (C_QuestLog.GetLogIndexForQuestID(id) or 0) > 0
	end
	return false
end

-- Eigen WoW Forever-quests hebben ID's vanaf hier; Classic-quests zitten ver daaronder.
local FOREVER_QUESTS = 20000

-- Mist de voorganger van deze quest? Alleen voor eigen Forever-quests waar Zygor geen
-- ketendata voor heeft: dan tellen de voorgangers uit de guides. (Voor Classic-quests
-- zijn de ketens van Zygor betrouwbaar, en daar is "turnin A, accept B" vaak toeval:
-- bv. Down the Coast staat direct na The Shamed Lieutenant, maar heeft die niet nodig.)
-- De quest is te krijgen als minstens één voorganger gedaan is of in je log staat.
-- Zo verdwijnt de rest van een keten waarvan het begin is overgeslagen (of nooit gedaan),
-- in plaats van je naar een NPC te sturen die niets voor je heeft.
local function missingprereq(id)
	local prev = GUIDEPREV[id]
	if not prev or id < FOREVER_QUESTS or (ZGV.Chains and ZGV.Chains[id]) then return false end
	for _, p in ipairs(prev) do
		if questdone(p) or inlog(p) then return false end
	end
	return true
end

-- Moet deze quest getoond worden? (wordt aangeroepen vanuit |only if in de guide)
function ZLD_Q(id)
	local db = ZygorLevelingDungeonsDB
	if db and db.skiplow == false then return true end
	-- Zolang Zygor nog opstart (ketendata half geladen), niets verbergen.
	if ZGV.startups or not ZGV.RevChains then return true end
	if inlog(id) then return true end
	if missingprereq(id) and not questdone(id) then return false end
	local diff = (db and db.skipdiff) or SKIP_DIFF
	return (UnitLevel("player") or 1) - maxchainlevel(id, 0) < diff
end

-- Een stap blijft staan zolang minstens één van zijn quests nog getoond wordt.
function ZLD_Step(...)
	for i = 1, select("#", ...) do
		if ZLD_Q(select(i, ...)) then return true end
	end
	return false
end

-- Stappen met eigen logica laten we helemaal met rust.
local SKIP_UNTOUCHED = { ["if"] = true, ["local"] = true, run = true, linked = true, linkedhidden = true,
	defaultfor = true, talknpcs = true, turninany = true, ["else"] = true, ["elseif"] = true, ["end"] = true }
-- In een quest-stap zijn de andere regels (talk, goto, kill, click, use, collect |n, tekst)
-- uitleg bij die quest en verdwijnen ze mee. Behalve regels die los van de quest belangrijk zijn:
local KEEPWORDS = { fpath = true, home = true, ding = true, level = true, learn = true, learnspell = true,
	learnpet = true, learnmount = true, trainer = true, buy = true, bank = true, equip = true, confirm = true,
	skill = true, skillmax = true, openskill = true, hardcore = true, fly = true, hearth = true, rep = true }
-- Parameters of woorden die een regel belangrijk maken, los van de quest.
local KEEPPARAMS = { "|confirm", "|ding", "|loadguide", "|fpath", "|home", "|havebuff", "|nobuff", "|learn", "|skill",
	"Hearthstone##" }

-- Voeg een voorwaarde toe aan een regel; een bestaande "|only if" wordt gecombineerd.
local function addcond(line, cond)
	local pre, old, post = line:match("^(.-)|only if ([^|]-)%s*(|.*)$")
	if not pre then
		pre, old = line:match("^(.-)|only if (.-)%s*$")
		post = ""
	end
	if pre then
		if old == "default" or old == "ditto" then return line end  -- speciale Zygor-waarden
		return pre .. "|only if " .. cond .. " and (" .. old .. ")" .. (post ~= "" and (" " .. post) or "")
	end
	return line .. " |only if " .. cond
end

local function questref(line)
	local id = line:match("^%s*accept [^|]-##(%d+)") or line:match("^%s*turnin [^|]-##(%d+)")
		or line:match("|q (%d+)")
	return id and tonumber(id)
end

ZLD_SkipStats = { guides = 0, steps = 0, goals = 0 }

local function injectskips(leveling)
	for _, l in ipairs(leveling) do
		local guide = l.guide
		if type(guide.rawdata) == "string" then
			for id in guide.rawdata:gmatch("accept [^|\n]-##(%d+)") do GUIDEQUESTS[tonumber(id)] = true end
			for id in guide.rawdata:gmatch("turnin [^|\n]-##(%d+)") do GUIDEQUESTS[tonumber(id)] = true end
			for id in guide.rawdata:gmatch("|q (%d+)") do GUIDEQUESTS[tonumber(id)] = true end
			guidechains(guide.rawdata)
		end
		if type(guide.rawdata) == "string" and not (guide.parsed or guide.steps) then
			local lines = splitlines(guide.rawdata)
			local steps = splitsteps(lines)
			local extra = {}  -- [regelnummer] = toe te voegen stapregel
			local changed = false
			for _, st in ipairs(steps) do
				local untouched, hideable, ids, seen, steponly = false, true, {}, {}, nil
				for i = st.first + 1, st.last do
					local word = lines[i]:match("^%s*([%a_]+)")
					if word and SKIP_UNTOUCHED[word] then untouched = true break end
				end
				if not untouched then
					for i = st.first + 1, st.last do
						local line = lines[i]
						if line:match("^%s*|only if ") then
							steponly = i
						elseif line:match("^%s*$") or line:match("^%s*|") or line:match("^%s*//") then
							-- leeg, stap-parameter of commentaar
						else
							local id = questref(line)
							if id then
								if line:find("|only if default", 1, true) or line:find("|only if ditto", 1, true) then
									hideable = false
								else
									lines[i] = addcond(line, ("ZLD_Q(%d)"):format(id))
									ZLD_SkipStats.goals = ZLD_SkipStats.goals + 1
									changed = true
								end
								if not seen[id] then seen[id] = true; ids[#ids + 1] = id end
							else
								local word = line:match("^%s*(%l+)")
								local keep = word and KEEPWORDS[word]
								if not keep then
									for _, p in ipairs(KEEPPARAMS) do
										if line:find(p, 1, true) then keep = true break end
									end
								end
								if keep then hideable = false end
							end
						end
					end
					if hideable and #ids > 0 then
						local cond = ("ZLD_Step(%s)"):format(table.concat(ids, ","))
						if steponly then
							lines[steponly] = addcond(lines[steponly], cond)
						else
							extra[st.last] = "|only if " .. cond
						end
						ZLD_SkipStats.steps = ZLD_SkipStats.steps + 1
						changed = true
					end
				end
			end
			if changed then
				local out = {}
				for i, line in ipairs(lines) do
					out[#out + 1] = line
					if extra[i] then out[#out + 1] = extra[i] end
				end
				guide.rawdata = table.concat(out, "\n")
				ZLD_SkipStats.guides = ZLD_SkipStats.guides + 1
			end
		end
	end
end

-- Inbouwen in de leveling-guides -------------------------------------------------

ZLD_Placements = {}  -- voor /zld lijst

local function inject()
	local leveling, dungeons, questguides = collect()
	if #leveling == 0 then return end
	injectskips(leveling)
	for _ in pairs(GUIDEQUESTS) do guidequestcount = guidequestcount + 1 end
	if #dungeons == 0 then return end

	local offers = buildoffers(dungeons, questguides)
	injectpickups(offers, leveling)
	local perguide, order = {}, {}
	for _, offer in ipairs(offers) do
		local l = placeoffer(offer, leveling)
		if l then
			if not perguide[l.guide] then
				perguide[l.guide] = {}
				table.insert(order, l.guide)
			end
			table.insert(perguide[l.guide], offer)
			table.insert(ZLD_Placements, { offer = offer, guide = l.guide })
		end
	end

	for _, guide in ipairs(order) do
		if guide.parsed or guide.steps then
			-- Zou niet moeten gebeuren (we laden direct na Zygor). Laat de guide dan met rust.
			print(PREFIX .. "guide was already loaded, skipped: " .. guide.title_short)
		elseif type(guide.rawdata) == "string" then
			local blocks = {}
			for _, offer in ipairs(perguide[guide]) do
				table.insert(blocks, steptext(offer))
			end
			-- Achteraan toevoegen: bestaande stapnummers (je voortgang) blijven gelijk.
			guide.rawdata = guide.rawdata:gsub("%s*$", "") .. "\n" .. table.concat(blocks, "\n") .. "\n"
		end
	end
end

inject()

-- Opslag en slash-commando -------------------------------------------------------

local function refresh()
	if ZGV.UpdateFrame then ZGV:UpdateFrame(true) end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("PLAYER_LEVEL_UP")
frame:SetScript("OnEvent", function(self, event, name)
	if event == "PLAYER_LEVEL_UP" then
		-- Na een level-up de route direct opnieuw laten bekijken (UnitLevel loopt even achter).
		C_Timer.After(1, refresh)
		return
	end
	if name ~= ADDON then return end
	ZygorLevelingDungeonsDB = ZygorLevelingDungeonsDB or {}
	if ZygorLevelingDungeonsDB.enabled == nil then ZygorLevelingDungeonsDB.enabled = true end
	-- 1.1.2: standaardgrens van 7 naar 6. Een opgeslagen 7 (de oude standaard) gaat eenmalig mee.
	if not ZygorLevelingDungeonsDB.skipdiff6 then
		if ZygorLevelingDungeonsDB.skipdiff == 7 then ZygorLevelingDungeonsDB.skipdiff = SKIP_DIFF end
		ZygorLevelingDungeonsDB.skipdiff6 = true
	end
	self:UnregisterEvent("ADDON_LOADED")
end)

-- Wat slaat deze guide nu over? Quests die je al gedaan hebt tellen niet mee:
-- die zou je toch niet meer doen.
-- Geeft terug: aantal verborgen stappen, lijst met "Questnaam (level)".
local function skippedin(guide)
	local names, seen, hiddensteps = {}, {}, 0
	for _, step in ipairs(guide.steps or {}) do
		local ids = step.condition_visible_raw and step.condition_visible_raw:match("ZLD_Step%(([%d,]+)%)")
		if ids then
			local list, open = {}, false
			for n in ids:gmatch("%d+") do
				n = tonumber(n)
				list[#list + 1] = n
				if not questdone(n) then open = true end
			end
			if open and not ZLD_Step(unpack(list)) then hiddensteps = hiddensteps + 1 end
		end
		for _, goal in ipairs(step.goals or {}) do
			local id = goal.questid
			if id and not seen[id] and goal.condition_visible_raw and goal.condition_visible_raw:find("ZLD_Q", 1, true)
				and not questdone(id) and not ZLD_Q(id) then
				seen[id] = true
				local q = goal.quest
				local title = type(q) == "table" and q.title or q or ("#" .. id)
				names[#names + 1] = ("%s (%s)"):format(title, tostring(ZLD_QuestLevels[id] or "?"))
			end
		end
	end
	return hiddensteps, names
end

-- Melding in de chat: één regel per guide, en opnieuw na een level-up.
-- Alleen als er echt iets wordt overgeslagen.
local announced
local function announce()
	if ZGV.startups or not ZGV.RevChains then return end
	local db = ZygorLevelingDungeonsDB
	if db and db.skiplow == false then return end
	local guide = ZGV.CurrentGuide
	if not guide or not guide.steps then return end
	local key = guide.title .. "@" .. (UnitLevel("player") or 0)
	if key == announced then return end
	announced = key
	if not guide.title:lower():find("leveling", 1, true) then return end
	local hiddensteps, names = skippedin(guide)
	if hiddensteps > 0 or #names > 0 then
		print(PREFIX .. ("%d steps (%d quests) skipped in %s because they are too low for your level. Type /zld skipped for the list.")
			:format(hiddensteps, #names, guide.title_short or guide.title))
	end
end

C_Timer.NewTicker(3, announce)

SLASH_ZYGORLEVELINGDUNGEONS1 = "/zld"
SlashCmdList.ZYGORLEVELINGDUNGEONS = function(msg)
	msg = (msg or ""):lower():gsub("^%s+", ""):gsub("%s+$", "")
	local db = ZygorLevelingDungeonsDB
	local ON, OFF = "|cff00ff00ON|r", "|cffff4400OFF|r"
	if msg == "on" or msg == "aan" then
		db.enabled = true
		print(PREFIX .. "optional dungeon steps are " .. ON .. ".")
		refresh()
	elseif msg == "off" or msg == "uit" then
		db.enabled = false
		print(PREFIX .. "optional dungeon steps are " .. OFF .. ".")
		refresh()
	elseif msg == "pickups on" or msg == "pickups off" or msg == "onderweg aan" or msg == "onderweg uit" then
		db.pickups = (msg == "pickups on" or msg == "onderweg aan")
		print(PREFIX .. "picking up dungeon quests along the way is " .. (db.pickups and ON or OFF) .. ".")
		refresh()
	elseif msg == "list" or msg == "lijst" then
		print(PREFIX .. "dungeons and the leveling guide they are offered at the end of:")
		for _, p in ipairs(ZLD_Placements) do
			print(("  %s (%d-%d) -> %s"):format(p.offer.name, p.offer.minlevel, p.offer.maxlevel, p.guide.title_short))
		end
		print(PREFIX .. ("%d places where you can pick up a dungeon quest along the way (/zld pickups)."):format(#ZLD_Pickups))
	elseif msg == "skip on" or msg == "skip off" then
		db.skiplow = (msg == "skip on")
		announced = nil
		print(PREFIX .. "skipping quests that are too low for your level is " .. (db.skiplow and ON or OFF) .. ".")
		refresh()
	elseif msg:match("^skip %d+$") then
		local n = tonumber(msg:match("%d+"))
		if n < 3 or n > 15 then
			print(PREFIX .. "choose a number from 3 to 15.")
		else
			db.skipdiff = n
			announced = nil
			db.skiplow = true
			print(PREFIX .. ("quests are skipped when your level is %d or more above the quest level."):format(n))
			refresh()
		end
	elseif msg:match("^q %d+$") then
		local id = tonumber(msg:match("%d+"))
		print(PREFIX .. ("quest %d: level %s, chain up to %s, in log: %s, done: %s -> %s"):format(id,
			tostring(ZLD_QuestLevels[id] or "?"), tostring(maxchainlevel(id, 0)), tostring(inlog(id)),
			tostring(questdone(id)), ZLD_Q(id) and "|cff00ff00shown|r" or "|cffff4400skipped|r"))
		local f = followups(id)
		if #f > 0 then
			local t = {}
			for _, n in ipairs(f) do t[#t + 1] = ("%d(%s)"):format(n, tostring(ZLD_QuestLevels[n] or "?")) end
			print("  follow-ups: " .. table.concat(t, " "))
		end
		if missingprereq(id) then
			print("  needs one of these first (not done, not in log): " .. table.concat(GUIDEPREV[id], " "))
		end
	elseif msg == "skipped" or msg == "overgeslagen" then
		local guide = ZGV.CurrentGuide
		if not guide or not guide.steps then print(PREFIX .. "no guide loaded.") return end
		local hiddensteps, names = skippedin(guide)
		print(PREFIX .. ("%s: %d steps and %d quests skipped for your level."):format(guide.title_short or guide.title, hiddensteps, #names))
		for i, n in ipairs(names) do print("  " .. n) end
	elseif msg == "pickups" or msg == "onderweg" then
		print(PREFIX .. "dungeon quests you can pick up along the way:")
		for _, p in ipairs(ZLD_Pickups) do
			print(("  %s: %s in %s"):format(p.offer.name, p.npc or "?", p.guide.title_short))
		end
	else
		print(PREFIX .. "status: " .. (db.enabled == false and OFF or ON)
			.. ", pickups along the way: " .. (db.pickups == false and OFF or ON)
			.. ", skip low quests: " .. (db.skiplow == false and OFF or (ON .. (" (%d+ levels)"):format(db.skipdiff or SKIP_DIFF))))
		print(("  %d quest lines in %d leveling guides follow your level."):format(ZLD_SkipStats.goals, ZLD_SkipStats.guides))
		print("  /zld on | off            - show or hide all dungeon steps")
		print("  /zld skip on | off       - skip quests that are too low for your level")
		print("  /zld skip <number>       - how many levels above a quest before it is skipped (default 6)")
		print("  /zld skipped             - which quests the current guide skips for your level")
		print("  /zld pickups on | off    - pick up dungeon quests along the way")
		print("  /zld list                - where each dungeon is offered")
		print("  /zld pickups             - where you can pick up dungeon quests along the way")
	end
end