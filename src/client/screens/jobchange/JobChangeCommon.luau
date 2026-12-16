--!strict
-- ジョブチェンジの画面で共通に使うもの（D-452・D-453）。
--   - 職の系統の色（演出の光。指南書の表紙と同じ系統の色：戦士系＝赤・探索系＝緑・魔法系＝紫・支援系＝青）。見た目の調整用でゲームの数値ではない
--   - 上位ジョブの特殊能力の名前と説明の1行（数値はマスターデータの ability から：06章）
--   - Key で引いた文字を札・欄に入れ直す（Create・pill は文字を Loc.src に通すため、表にない文が Roblox の翻訳器で崩れる）

local Loc = require("../../ui/Loc")

local JobChangeCommon = {}

JobChangeCommon.LINE_COLORS = {
	warrior = { tint = Color3.fromRGB(255, 120, 90), hi = Color3.fromRGB(255, 205, 185) },
	scout = { tint = Color3.fromRGB(110, 220, 140), hi = Color3.fromRGB(205, 255, 215) },
	mage = { tint = Color3.fromRGB(185, 140, 255), hi = Color3.fromRGB(230, 215, 255) },
	support = { tint = Color3.fromRGB(120, 180, 255), hi = Color3.fromRGB(215, 235, 255) },
} :: { [string]: { tint: Color3, hi: Color3 } }

-- 上位ジョブの特殊能力の名前と説明の1行。特殊能力のない職は nil
function JobChangeCommon.ability(job: any): (string?, string?)
	local ab = job and job.ability
	if ab == nil then
		return nil, nil
	end
	local function pct(x: number): string
		return tostring(math.floor(x * 100 + 0.5)) .. "%"
	end
	local base = "jobAbility." .. ab.kind
	local desc
	if ab.kind == "cover" then
		desc = Loc.words(base .. ".desc", tostring(ab.damageMult))
	elseif ab.kind == "assassinate" then
		desc = Loc.words(base .. ".desc", pct(ab.chance))
	elseif ab.kind == "openingStrike" then
		desc = Loc.words(base .. ".desc", tostring(ab.mult), tostring(ab.bossMult))
	elseif ab.kind == "revive" then
		desc = Loc.words(base .. ".desc", pct(ab.hpRate))
	else
		return nil, nil
	end
	return Loc.words(base .. ".name"), desc
end

-- 札（pill）の中の文字、または文字の欄に、引いた文字を入れ直す
function JobChangeCommon.keepText(g: Instance, text: string)
	if g:IsA("TextLabel") then
		Loc.set(g, text)
		return
	end
	for _, d in g:GetDescendants() do
		if d:IsA("TextLabel") and d.Text ~= "" then
			Loc.set(d, text)
			return
		end
	end
end

return JobChangeCommon
