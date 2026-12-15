--!strict
-- ローカライズ表（D-436）を Key で引いて文字を出す（D-437）。
--   AutoLocalize は英語が表の Source と同じときしか訳さないので、つないで作る文字（品名・Lv 12・名前の入った文など）は
--   ここで Key から引いて組み立てる。引いた文字を入れる部品は AutoLocalize を切る（Loc.set／Loc.off）。二重に訳さないため。
--   言語はプレイヤーの Roblox の言語（GetTranslatorForPlayerAsync）。表に訳がない言語・行は英語（Source）。
--   表が読めない・Key がないときは、コードの英語の型で出す（今までと同じ見た目）。

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")

local EquipmentLook = require("@game/ReplicatedStorage/Core/EquipmentLook")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local LocText = require("@game/ReplicatedStorage/Core/LocText")
local Fmt = require("./Fmt")
local master = require("../Master")
local Words = require("./Words")

local Loc = {}

local translator: Translator? = nil
local aliases: { [string]: string } = (master.raw and master.raw.LocAliases) or {}
local sourceRoutes: any = master.raw and master.raw.LocSources

-- 型を取り出すための仮の値（{1}→"{1}"）。FormatByKey に渡すと、その言語の型がそのまま返る
local PLACEHOLDERS = { "{1}", "{2}", "{3}", "{4}", "{5}", "{6}", "{7}", "{8}", "{9}" }
-- Key → その言語の型（false＝表にない）
local templates: { [string]: string | false } = {}
-- 英語の Source → 今の言語（Loc.src）
local sources: { [string]: string } = {}

-- 表を読むのを待つ長さ（秒）。読めなければ英語のまま始める（読み込み画面の間に済む長さ）
local INIT_WAIT = 5

-- 表を読む（ゲームに入ったときに1回。読み終わるか、待ちきれなくなるまで待つ）
local started = false
function Loc.init(maxWait: number?)
	if started then
		return
	end
	started = true
	local done = false
	task.spawn(function()
		local player = Players.LocalPlayer
		local ok, t = pcall(LocalizationService.GetTranslatorForPlayerAsync, LocalizationService, player)
		if ok then
			translator = t
		else
			warn("[Loc] 表を読めなかった。英語で出す:", t)
		end
		templates = {}
		sources = {}
		done = true
	end)
	local waited = 0
	local cap = maxWait or INIT_WAIT
	while not done and waited < cap do
		waited += task.wait(0.05)
	end
end

-- 今の言語（"ja"・"de" など2文字。表が読めないときは "en"）
function Loc.lang(): string
	local id = if translator then translator.LocaleId else nil
	if id == nil or id == "" then
		id = LocalizationService.RobloxLocaleId
	end
	if id == nil or id == "" then
		return "en"
	end
	return string.lower(string.sub(id, 1, 2))
end

-- Key の今の言語の型（{1}{2} 入り）。表にないときは nil
local function templateOf(key: string): string?
	local k = LocText.resolveKey(key, aliases)
	local hit = templates[k]
	if hit ~= nil then
		return if hit == false then nil else hit
	end
	local t = translator
	if t == nil then
		return nil
	end
	local ok, s = pcall(t.FormatByKey, t, k, PLACEHOLDERS)
	local value: string | false = if ok and type(s) == "string" and s ~= "" then s else false
	templates[k] = value
	return if value == false then nil else value
end

-- Key で引いて {1}{2} を埋める。表にない・読めないときは英語の型 en で
function Loc.key(key: string, en: string, args: { string }?): string
	local template = templateOf(key) or en
	return LocText.fill(template, args or {})
end

-- 値の入らない語（表にないときは en）
function Loc.text(key: string, en: string): string
	return templateOf(key) or en
end

-- Words の場所（"chestOpen.equippedBy"）で引く。... は Words の %s・%d に入れる値（名前は先に Loc.name で）
function Loc.words(path: string, ...: any): string
	local node: any = Words
	for part in string.gmatch(path, "[^%.]+") do
		node = if type(node) == "table" then node[part] else nil
	end
	if type(node) ~= "string" then
		return path
	end
	local template, args = LocText.fromPrintf(node, { ... })
	return Loc.key(LocText.wordsKey(path), template, args)
end

-- Words の英語の型 → Words の場所（string.format(Words.x, ...) を Loc.fmt(Words.x, ...) に置き換えるため）
local wordsPaths: { [string]: string }? = nil
local function collectWords(node: any, prefix: string, out: { [string]: string })
	for k, v in node do
		if type(k) ~= "string" then
			continue
		end
		local path = if prefix == "" then k else prefix .. "." .. k
		if type(v) == "string" then
			if out[v] == nil then
				out[v] = path
			end
		elseif type(v) == "table" then
			collectWords(v, path, out)
		end
	end
end

-- string.format の代わり。fmt が Words の語なら表から引き、そうでなければ string.format のまま
function Loc.fmt(fmt: string, ...: any): string
	if wordsPaths == nil then
		local out = {}
		collectWords(Words, "", out)
		wordsPaths = out
	end
	local path = (wordsPaths :: { [string]: string })[fmt]
	if path == nil then
		-- 既に {1}{2} の型（Loc.wordsTemplate から作った型）なら埋めるだけ
		if string.find(fmt, "{%d+}") and not string.find(fmt, "%%[%a%%]") then
			local args = {}
			for i, v in { ... } do
				args[i] = tostring(v)
			end
			return LocText.fill(fmt, args)
		end
		return string.format(fmt, ...)
	end
	local template, args = LocText.fromPrintf(fmt, { ... })
	return Loc.key(LocText.wordsKey(path), template, args)
end

-- Words の場所の、今の言語の型（{1}{2} 入り）と、英語の型の何番目が %d だったか（数字に色を付ける所）
function Loc.wordsTemplate(path: string): (string, { [number]: boolean })
	local node: any = Words
	for part in string.gmatch(path, "[^%.]+") do
		node = if type(node) == "table" then node[part] else nil
	end
	if type(node) ~= "string" then
		return path, {}
	end
	local numbers: { [number]: boolean } = {}
	local n = 0
	for spec in string.gmatch(node, "%%(.)") do
		if spec ~= "%" then
			n += 1
			numbers[n] = spec == "d"
		end
	end
	local en = LocText.fromPrintf(node, {})
	return Loc.text(LocText.wordsKey(path), en), numbers
end

-- 英語の文字を表の Source で引く（モンスター名・ダンジョン名・職業名など、Key を持たない所で文に入れる語）。
--   Context のある行（エンチャントの語など）は当たらない。表にないときはそのまま
function Loc.src(text: string?): string
	if text == nil or text == "" then
		return text or ""
	end
	local hit = sources[text]
	if hit then
		return hit
	end
	-- 同じ英語が別の意味の行にもある語は Key で、エンチャントの語は訳さない（「Sage」が叡智の になった件）
	local route, routeKey = LocText.sourceRoute(text, sourceRoutes)
	if route == "key" then
		return Loc.text(routeKey :: string, text)
	elseif route == "none" then
		return text
	end
	local t = translator
	if t == nil then
		return text
	end
	local ok, s = pcall(t.Translate, t, game, text)
	local value = if ok and type(s) == "string" and s ~= "" then s else text
	sources[text] = value
	return value
end

-- Lv の札（「Lv 12」「Lv12」「Lv▲ 12」）
function Loc.lv(level: number | string, kind: ("tight" | "up")?): string
	local n = tostring(level)
	if kind == "tight" then
		return Loc.key("UI.Common.levelNTight", "Lv{1}", { n })
	elseif kind == "up" then
		return Loc.key("UI.Common.levelUpCount", "Lv▲ {1}", { n })
	end
	return Loc.key("UI.Common.levelN", "Lv {1}", { n })
end

-- 数え上げ（Motion.countUp）の前に付ける Lv の語（型が「…{1}」で終わる言語はその前、そうでなければ英語の「Lv 」）
function Loc.lvPrefix(): string
	local t = Loc.key("UI.Common.levelN", "Lv {1}", { "\0" })
	local head = string.match(t, "^(.-)\0$")
	return head or "Lv "
end

-- 冒険者の名前（セーブの英語の名前 → 今の言語の名前：D-436 A案）。表にない名前（プレイヤー名など）はそのまま
local nameKeys: { [string]: string }? = nil
function Loc.name(name: string?): string
	if name == nil then
		return ""
	end
	if nameKeys == nil then
		nameKeys = LocText.nameKeys(master.raw and master.raw.Names, master.raw and master.raw.Uniques)
	end
	local k = (nameKeys :: { [string]: string })[name]
	return if k then Loc.text(k, name) else name
end

-- 装備名だけ（修飾語なし）
function Loc.gearName(item: any): string
	local look = if item.signatureId or item.relicId then nil else EquipmentLook.of(item, master)
	return Loc.text(LocText.itemKey(item, look, master), EquipmentLook.nameEn(item, master))
end

-- 修飾語の語（エンチャントの名前）
function Loc.modifierName(mod: any): string
	return Loc.text(LocText.modifierKey(mod), mod.nameEn)
end

-- 職業の名前（Jobs.<id>.name。英語が同じエンチャントの語「Sage」と取り違えないよう Key で引く）
function Loc.jobName(job: any): string
	return Loc.text("Jobs." .. tostring(job.id) .. ".name", job.nameEn or job.name or "")
end

-- エンチャントの効果の1行（「STR +3%」「vs Undead +10%」）
function Loc.modifierDesc(mod: any): string
	return Loc.text(LocText.modifierDescKey(mod), mod.descEn or "")
end

-- 特産品の固有の効果の1行
function Loc.signatureDesc(sig: any): string
	return Loc.text(LocText.signatureDescKey(sig), sig.descEn or "")
end

-- レリックの固有の効果の1行（D-444）
function Loc.relicDesc(relic: any): string
	return Loc.text(LocText.relicDescKey(relic), relic.descEn or "")
end

-- レリックの名前（D-444。品がなくても引く：ダンジョンの面の初回走破の札・手に入れた演出）
function Loc.relicName(relic: any): string
	return Loc.text("Relics." .. relic.id .. ".name", relic.nameEn or "")
end

-- 品の名前（修飾語＋装備名。語順は言語ごとの型 UI.Loc.itemNameWithEnchant）。修飾語は一番ランクの高いエンチャント（D-410）
function Loc.itemName(item: any): string
	local gear = Loc.gearName(item)
	local mod = Inventory.topModifier(item, master)
	if mod == nil then
		return gear
	end
	return Loc.key(LocText.itemNameWithEnchantKey, LocText.itemNameWithEnchantEn, { Loc.modifierName(mod), gear })
end

-- 文字欄の AutoLocalize を切る（Key で引いた文字を入れる欄。二重に訳さないため）
function Loc.off<T>(obj: T): T
	local o: any = obj
	if typeof(o) == "Instance" and (o:IsA("TextLabel") or o:IsA("TextButton") or o:IsA("TextBox")) then
		o.AutoLocalize = false
	end
	return obj
end

-- 引いた文字を欄に入れる（AutoLocalize も切る）
function Loc.set(obj: Instance, text: string)
	local o: any = obj
	o.AutoLocalize = false
	o.Text = text
end

-- Lune でもテストするモジュールの組み立て口（Fmt）を、表から引く形に差し替える
Fmt.format = Loc.fmt
Fmt.key = Loc.key
Fmt.name = Loc.name
Fmt.src = Loc.src

return Loc
