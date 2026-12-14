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

-- Inbouwen in de leveling-guides -------------------------------------------------

ZLD_Placements = {}  -- voor /zld lijst

local function inject()
	local leveling, dungeons, questguides = collect()
	if #leveling == 0 or #dungeons == 0 then return end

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

local frame = CreateFrame("Frame")
frame:RegisterEvent("ADDON_LOADED")
frame:SetScript("OnEvent", function(self, event, name)
	if name ~= ADDON then return end
	ZygorLevelingDungeonsDB = ZygorLevelingDungeonsDB or {}
	if ZygorLevelingDungeonsDB.enabled == nil then ZygorLevelingDungeonsDB.enabled = true end
	self:UnregisterEvent("ADDON_LOADED")
end)

local function refresh()
	if ZGV.UpdateFrame then ZGV:UpdateFrame(true) end
end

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
	elseif msg == "pickups" or msg == "onderweg" then
		print(PREFIX .. "dungeon quests you can pick up along the way:")
		for _, p in ipairs(ZLD_Pickups) do
			print(("  %s: %s in %s"):format(p.offer.name, p.npc or "?", p.guide.title_short))
		end
	else
		print(PREFIX .. "status: " .. (db.enabled == false and OFF or ON)
			.. ", pickups along the way: " .. (db.pickups == false and OFF or ON))
		print("  /zld on | off            - show or hide all dungeon steps")
		print("  /zld pickups on | off    - pick up dungeon quests along the way")
		print("  /zld list                - where each dungeon is offered")
		print("  /zld pickups             - where you can pick up dungeon quests along the way")
	end
end