--!strict
local fs = require("@lune/fs")

local LocText = require("../src/core/LocText")
local Data = require("../src/data")
local Words = require("../src/client/ui/Words")

-- ローカライズ表の CSV の Key（各行の先頭の欄）
local CSV = "assets/localization/SendHeroesForLoot_all.csv"
local function csvKeys(): { [string]: boolean }
	local keys = {}
	for line in string.gmatch(fs.readFile(CSV), "[^\n]+") do
		local k = string.match(line, "^([%w_]+%.[^,]+),")
		if k then
			keys[k] = true
		end
	end
	return keys
end

-- CSV の行（Key・Source・Context）。改行を含む欄（二重引用符）も読む
local function csvRows(): { { key: string, source: string, context: string } }
	local text = fs.readFile(CSV)
	local rows = {}
	local fields: { string } = {}
	local cur = ""
	local i = 1
	local quoted = false
	local n = #text
	local first = true
	while i <= n do
		local ch = string.sub(text, i, i)
		if quoted then
			if ch == '"' then
				if string.sub(text, i + 1, i + 1) == '"' then
					cur ..= '"'
					i += 1
				else
					quoted = false
				end
			else
				cur ..= ch
			end
		elseif ch == '"' then
			quoted = true
		elseif ch == "," then
			table.insert(fields, cur)
			cur = ""
		elseif ch == "\n" or ch == "\r" then
			if ch == "\r" and string.sub(text, i + 1, i + 1) == "\n" then
				i += 1
			end
			table.insert(fields, cur)
			cur = ""
			if not first and #fields >= 3 then
				table.insert(rows, { key = fields[1], source = fields[2], context = fields[3] })
			end
			first = false
			fields = {}
		else
			cur ..= ch
		end
		i += 1
	end
	return rows
end

-- コードが Loc.key・Fmt.key で引く Key（文字で書いた所）
local function codeKeys(dir: string, out: { [string]: string })
	for _, name in fs.readDir(dir) do
		local path = dir .. "/" .. name
		if fs.isDir(path) then
			codeKeys(path, out)
		elseif string.sub(name, -5) == ".luau" then
			for key in string.gmatch(fs.readFile(path), '[LF][om][ct]%.key%("([^"]+)"') do
				out[key] = path
			end
		end
	end
end

return function(t)
	local describe, it, expect = t.describe, t.it, t.expect

	describe("Words の名前", function()
		it(
			"D-322 Words の同じ名前を2度定義しない（後の定義が前の語を消し、転生・雇用の Great で画面が落ちた）",
			function()
				local seen: { [string]: number } = {}
				local n = 0
				for line in string.gmatch(fs.readFile("src/client/ui/Words.luau"), "[^\n]+") do
					n += 1
					local name = string.match(line, "^Words%.([%w_]+)%s*=")
					if name then
						if seen[name] then
							error(`Words.{name} が {seen[name]} 行目と {n} 行目で2度定義されている`)
						end
						seen[name] = n
					end
				end
			end
		)
		it("D-322 Total の段の語（Great・Amazing）は文字", function()
			expect(type(Words.greatTier)).toBe("string")
			expect(type(Words.amazing)).toBe("string")
		end)
	end)

	describe("D-437 Words の型を表の型に直す", function()
		it("D-437 %s・%d を出てくる順に {1}{2} にし、値を文字にする", function()
			local template, args = LocText.fromPrintf("%s hits %s for %d", { "Aldo", "Slime", 12 })
			expect(template).toBe("{1} hits {2} for {3}")
			expect(args).toEqual({ "Aldo", "Slime", "12" })
		end)
		it("D-437 %% は % のまま残し、番号に数えない", function()
			local template, args = LocText.fromPrintf("Magic ATK +%s%%", { "10" })
			expect(template).toBe("Magic ATK +{1}%")
			expect(args).toEqual({ "10" })
		end)
		it("D-437 英語の型を埋めると string.format と同じ文になる", function()
			local fmt = "Inventory %d / %d"
			local template, args = LocText.fromPrintf(fmt, { 12, 40 })
			expect(LocText.fill(template, args)).toBe(string.format(fmt, 12, 40))
		end)
	end)

	describe("D-437 型を埋める", function()
		it("D-437 言語ごとに並べ替えた型でも番号どおりに入る（品名の型）", function()
			expect(LocText.fill("{1} {2}", { "Mighty", "Iron Sword" })).toBe("Mighty Iron Sword")
			expect(LocText.fill("{2} {1}", { "der Stärke", "Eisenschwert" })).toBe("Eisenschwert der Stärke")
			expect(LocText.fill("{1}{2}", { "剛力の", "鉄の剣" })).toBe("剛力の鉄の剣")
		end)
		it("D-437 値のない番号はそのまま残す", function()
			expect(LocText.fill("Lv {1}", {})).toBe("Lv {1}")
		end)
	end)

	describe("D-437 Key", function()
		it("D-437 まとめて消えた Key は残した Key に読み替える", function()
			expect(LocText.resolveKey("EquipmentBases.eq_wpn_staff.name", Data.LocAliases)).toBe(
				"EquipmentLooks.eq_wpn_oak_staff.name"
			)
			expect(LocText.resolveKey("EquipmentLooks.eq_wpn_iron_sword.name", Data.LocAliases)).toBe(
				"EquipmentLooks.eq_wpn_iron_sword.name"
			)
		end)
		it("D-437 読み替えの先は、どれも消えた側にない（読み替えが続かない）", function()
			for from, to in Data.LocAliases do
				expect(Data.LocAliases[to]).toBe(nil)
				expect(from ~= to).toBe(true)
			end
		end)
		it("D-437 Words の場所は UI. を付けた Key", function()
			expect(LocText.wordsKey("chestOpen.equippedBy")).toBe("UI.chestOpen.equippedBy")
		end)
	end)

	describe("D-437 引く Key が表にある", function()
		local keys = csvKeys()
		it("D-437 コードで引く Key（Loc.key・Fmt.key）は全部表にある", function()
			local used = {}
			codeKeys("src/client", used)
			expect(next(used) ~= nil).toBe(true)
			for key, path in used do
				if not keys[LocText.resolveKey(key, Data.LocAliases)] then
					error(`表にない Key: {key}（{path}）`)
				end
			end
		end)
		it("D-437 品名の型の Key は表にある", function()
			expect(keys[LocText.itemNameWithEnchantKey]).toBe(true)
		end)
		it("D-437 値の入る Words の語（%s・%d）は全部表に UI.<場所> の Key がある", function()
			local function walk(node: any, prefix: string)
				for k, v in node do
					local path = if prefix == "" then k else prefix .. "." .. k
					if type(v) == "string" and string.find(v, "%%[sd]") then
						local key = LocText.resolveKey(LocText.wordsKey(path), Data.LocAliases)
						if not keys[key] then
							error(`表にない Words の Key: {key}`)
						end
					elseif type(v) == "table" then
						walk(v, path)
					end
				end
			end
			walk(Words, "")
		end)
		it(
			"D-484 伝説の鍛冶屋の語・押せない理由・強化石は、全部表にある（英語も同じ）",
			function()
				local source = {}
				for _, r in csvRows() do
					source[r.key] = r.source
				end
				for name, word in Words.smith do
					expect(source[LocText.resolveKey("UI.smith." .. name, Data.LocAliases)]).toBe(word)
				end
				for _, name in { "smithLeaving", "nothingToForge", "gradeMax", "noForgeStones" } do
					expect(source["UI.reason." .. name]).toBe(Words.reason[name])
				end
				for _, item in Data.Items do
					if item.id == "itm_forge_stone" then
						expect(source["Items.itm_forge_stone.name"]).toBe(item.nameEn)
						expect(source["Items.itm_forge_stone.desc"]).toBe(item.descEn)
						expect(source["Items.itm_forge_stone.use"]).toBe(item.useEn)
					end
				end
			end
		)
		it("D-436 名前のリストと固有キャラの名前は全部表にある", function()
			for _, key in LocText.nameKeys(Data.Names, Data.Uniques) do
				expect(keys[key]).toBe(true)
			end
		end)
		it("D-437 エンチャントと特産品の効果の行は表にある", function()
			for _, m in Data.Modifiers do
				expect(keys[LocText.resolveKey(LocText.modifierDescKey(m), Data.LocAliases)]).toBe(true)
			end
			for _, sig in Data.Signatures do
				expect(keys[LocText.resolveKey(LocText.signatureDescKey(sig), Data.LocAliases)]).toBe(true)
			end
		end)
		it("D-444 大型ダンジョンの名前とレリックの名前・効果の行は表にある", function()
			for _, d in Data.GreatDungeons do
				expect(keys["Dungeons." .. d.id .. ".name"]).toBe(true)
			end
			for _, r in Data.Relics do
				expect(keys[LocText.resolveKey("Relics." .. r.id .. ".name", Data.LocAliases)]).toBe(true)
				expect(keys[LocText.resolveKey(LocText.relicDescKey(r), Data.LocAliases)]).toBe(true)
			end
		end)
		it("D-437 モンスター・チュートリアルの行は表にある", function()
			for _, m in Data.Monsters do
				expect(keys["Monsters." .. m.id .. ".name"]).toBe(true)
			end
			for id in Data.Tutorial.text do
				expect(keys["Tutorial." .. id]).toBe(true)
			end
		end)
	end)

	describe("D-438 Roblox の自動翻訳を使わない", function()
		-- Instance.new で直接作る GUI の入口（ScreenGui・SurfaceGui・BillboardGui）と文字の部品は、次の行で AutoLocalize を切る
		local function scan(dir: string, bad: { string })
			for _, name in fs.readDir(dir) do
				local path = dir .. "/" .. name
				if fs.isDir(path) then
					scan(path, bad)
				elseif string.sub(name, -5) == ".luau" then
					local lines = string.split(fs.readFile(path), "\n")
					for i, line in lines do
						local var = string.match(line, '^%s*l?o?c?a?l?%s*([%w_]+)[^=]*= Instance%.new%("([%a]+)"%)%s*$')
						local cls = string.match(line, 'Instance%.new%("([%a]+)"%)')
						local watched = cls == "ScreenGui"
							or cls == "SurfaceGui"
							or cls == "BillboardGui"
							or cls == "TextLabel"
							or cls == "TextButton"
							or cls == "TextBox"
						if watched then
							local nextLine = lines[i + 1] or ""
							if var == nil or not string.find(nextLine, var .. ".AutoLocalize = false", 1, true) then
								table.insert(bad, `{path}:{i}`)
							end
						end
					end
				end
			end
		end
		it(
			"D-438 Instance.new で作る GUI の入口と文字の部品は、作った直後に AutoLocalize を切る",
			function()
				local bad = {}
				scan("src/client", bad)
				scan("src/first", bad)
				if #bad > 0 then
					error("AutoLocalize を切っていない: " .. table.concat(bad, ", "))
				end
			end
		)
		it("D-438 Create.new は GUI の部品の AutoLocalize を切り、文字は表から引く", function()
			local src = fs.readFile("src/client/ui/Create.luau")
			expect(string.find(src, "AutoLocalize = false", 1, true) ~= nil).toBe(true)
			expect(string.find(src, "Fmt.src(v)", 1, true) ~= nil).toBe(true)
		end)
		it("D-438 読み込み画面（ゲーム名）は訳さない", function()
			local src = fs.readFile("src/first/init.client.luau")
			expect(string.find(src, "AutoLocalize = false", 1, true) ~= nil).toBe(true)
		end)
	end)

	describe("D-437 Source で引くときに取り違えない", function()
		it(
			"D-437 同じ英語が2つ以上の行にあれば Context のない行の Key で引く（Sage は職業の賢者）",
			function()
				local route, key = LocText.sourceRoute("Sage", Data.LocSources)
				expect(route).toBe("key")
				expect(key).toBe("Jobs.job_sage.name")
			end
		)
		it("D-438 タグの入った文（探索のログ）は Source で訳さない", function()
			local line = 'Lyra hits Ghoul for <font color="#ffd36a"><b>808</b></font>'
			expect((LocText.sourceRoute(line, Data.LocSources))).toBe("none")
			expect((LocText.sourceRoute(line, nil))).toBe("none")
		end)
		it("D-437 エンチャントの語にしかない英語は Source では訳さない", function()
			expect((LocText.sourceRoute("Mighty", Data.LocSources))).toBe("none")
			expect((LocText.sourceRoute("Iron Sword", Data.LocSources))).toBe("source")
		end)
		it("D-437 LocSources は CSV と食い違っていない（表を作り直したら作り直す）", function()
			local by: { [string]: { any } } = {}
			for _, r in csvRows() do
				by[r.source] = by[r.source] or {}
				table.insert(by[r.source], r)
			end
			local prefer, keyOnly = {}, {}
			for source, list in by do
				local plain = nil
				for _, r in list do
					if r.context == "" and plain == nil then
						plain = r
					end
				end
				if plain == nil then
					keyOnly[source] = true
				elseif #list > 1 then
					prefer[source] = plain.key
				end
			end
			expect(Data.LocSources.prefer).toEqual(prefer)
			expect(Data.LocSources.keyOnly).toEqual(keyOnly)
		end)
	end)

	describe("D-436 A案 名前を表の Key にする", function()
		local keys = LocText.nameKeys(Data.Names, Data.Uniques)
		it("D-436 ランダムな名前は Names.<性別>.<英語の名前>", function()
			expect(keys["Aldo"]).toBe("Names.m.Aldo")
			expect(keys[Data.Names.f[1]]).toBe("Names.f." .. Data.Names.f[1])
			expect(keys[Data.Names.dem[1]]).toBe("Names.dem." .. Data.Names.dem[1])
		end)
		it("D-436 固有キャラは Uniques.<id>.name", function()
			expect(keys["Stargazer Lyra"]).toBe("Uniques.uni_lyra.name")
		end)
		it("D-436 名前のリストの名前は全部 Key を持つ", function()
			for _, gender in { "m", "f", "dem" } do
				for _, name in Data.Names[gender] do
					expect(keys[name] ~= nil).toBe(true)
				end
			end
		end)
		it(
			"D-436 リストにない名前（プレイヤーが付けた名前など）は Key を持たない",
			function()
				expect(keys["Someone Else"]).toBe(nil)
			end
		)
	end)

	describe("D-437 品の Key", function()
		local master = { signatures = { sig_x = { id = "sig_x" } } }
		it("D-437 特産品 → 見た目 → 基本アイテムの順", function()
			expect(LocText.itemKey({ signatureId = "sig_x", baseId = "eq_wpn_sword" }, nil, master)).toBe(
				"Signatures.sig_x.name"
			)
			expect(LocText.itemKey({ baseId = "eq_wpn_sword" }, { id = "eq_wpn_iron_sword" }, master)).toBe(
				"EquipmentLooks.eq_wpn_iron_sword.name"
			)
			expect(LocText.itemKey({ baseId = "eq_wpn_sword" }, nil, master)).toBe("EquipmentBases.eq_wpn_sword.name")
		end)
		it("D-437 修飾語は Modifiers.<id>.name", function()
			expect(LocText.modifierKey({ id = "mod_undying" })).toBe("Modifiers.mod_undying.name")
		end)
	end)
end
