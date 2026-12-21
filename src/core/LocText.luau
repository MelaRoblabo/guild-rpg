--!strict
-- ローカライズ表（D-436）から引く文字の、Roblox を使わない部分（D-437）。
--   ・Words の %s・%d の型を、表の {1}{2} の型と、そこへ入れる文字の並びに直す
--   ・{1}{2} の型に文字を入れる（表に行がないときの英語もこれで作る）
--   ・同じ英語を1行にまとめて消えた Key を、残した Key に読み替える（LocAliases）
--   ・英語の名前・品から、表の Key を出す
-- 実際に表から引くのは src/client/ui/Loc.luau（Translator は Roblox の API なので client に置く）。

local LocText = {}

-- 「%s / %d / %%」の型を「{1} / {2} / %」の型に直し、値を型どおりの文字にした並びを返す。
--   %d は整数の文字（string.format("%d")）、%s は tostring。値が足りない所は空の文字
function LocText.fromPrintf(fmt: string, args: { any }): (string, { string })
	local out: { string } = {}
	local n = 0
	local template = string.gsub(fmt, "%%(.)", function(spec: string)
		if spec == "%" then
			return "%"
		end
		n += 1
		local v = args[n]
		if spec == "d" then
			out[n] = if type(v) == "number" then string.format("%d", v) else tostring(v or "")
		else
			out[n] = if v == nil then "" else tostring(v)
		end
		return "{" .. n .. "}"
	end)
	return template, out
end

-- 「{1} {2}」の型に文字を入れる。型にない番号は無視、文字のない番号はそのまま残す
function LocText.fill(template: string, args: { string }): string
	return (
		string.gsub(template, "{(%d+)}", function(d: string)
			local v = args[tonumber(d) :: number]
			return if v == nil then nil else v
		end)
	)
end

-- まとめて消えた Key を残した Key に読み替える（aliases：消えた Key → 残した Key）
function LocText.resolveKey(key: string, aliases: { [string]: string }?): string
	return if aliases and aliases[key] then aliases[key] else key
end

-- 英語の文字を Source で引くときの引き方（同じ英語が別の意味の行にもあるときの取り違えを防ぐ）
--   "key", Key：その Key で引く（重なる語は Context のない行）
--   "none"：訳さない（エンチャントの語など、Key で引く所だけで訳す語）
--   "source"：表の Source で引いてよい
--   タグ（RichText の <font> など）の入った文は、表から組み立て済みの文なので訳さない。
--   Roblox の Translate に通すとタグの空白が消えて「<fontcolor=」と文字のまま出た（探索のログ）
function LocText.sourceRoute(text: string, sources: any?): (string, string?)
	if string.find(text, "<", 1, true) then
		return "none", nil
	end
	if sources then
		local k = sources.prefer and sources.prefer[text]
		if k then
			return "key", k
		end
		if sources.keyOnly and sources.keyOnly[text] then
			return "none", nil
		end
	end
	return "source", nil
end

-- Words の場所（"chestOpen.equippedBy"）の表の Key（"UI.chestOpen.equippedBy"）
function LocText.wordsKey(path: string): string
	return "UI." .. path
end

-- 英語の名前 → 表の Key（ランダムな名前は Names.<性別>.<名前>、固有キャラは Uniques.<id>.name）。
--   名前のリストから1回だけ作る。同じ名前が2か所にあれば先の方（固有キャラ → 男 → 女 → 亜人）
function LocText.nameKeys(names: any, uniques: any): { [string]: string }
	local map: { [string]: string } = {}
	for _, u in uniques or {} do
		if type(u.name) == "string" and map[u.name] == nil then
			map[u.name] = "Uniques." .. u.id .. ".name"
		end
	end
	for _, gender in { "m", "f", "dem" } do
		for _, name in (names and names[gender]) or {} do
			if map[name] == nil then
				map[name] = "Names." .. gender .. "." .. name
			end
		end
	end
	return map
end

-- 品の名前の表の Key（特産品 → 見た目 → 基本アイテム。EquipmentLook.nameEn と同じ順）
function LocText.itemKey(item: any, look: any?, master: any): string
	if item.signatureId and master.signatures and master.signatures[item.signatureId] then
		return "Signatures." .. item.signatureId .. ".name"
	end
	if item.relicId and master.relics and master.relics[item.relicId] then
		return "Relics." .. item.relicId .. ".name" -- レリック（D-444）
	end
	if look then
		return "EquipmentLooks." .. look.id .. ".name"
	end
	return "EquipmentBases." .. tostring(item.baseId) .. ".name"
end

-- 修飾語（エンチャントの語）の表の Key
function LocText.modifierKey(mod: any): string
	return "Modifiers." .. mod.id .. ".name"
end

-- エンチャントの効果の1行の表の Key（D-315 の descEn）
function LocText.modifierDescKey(mod: any): string
	return "Modifiers." .. mod.id .. ".desc"
end

-- 特産品の固有の効果の1行の表の Key（D-411 の descEn）
function LocText.signatureDescKey(sig: any): string
	return "Signatures." .. sig.id .. ".desc"
end

-- レリックの効果の1行（D-444）
function LocText.relicDescKey(relic: any): string
	-- 効果の英語を変えたレリックは Key の末尾に版の数を付ける（訳の表は既存の行の英語を上げ直しで変えられない）
	local rev = relic.descRev or 0
	return "Relics." .. relic.id .. ".desc" .. (if rev > 0 then tostring(rev) else "")
end

-- 品名の型（修飾語＋装備名）の Key と英語の型（{1}＝修飾語、{2}＝装備名）
LocText.itemNameWithEnchantKey = "UI.Loc.itemNameWithEnchant"
LocText.itemNameWithEnchantEn = "{1} {2}"

return LocText
