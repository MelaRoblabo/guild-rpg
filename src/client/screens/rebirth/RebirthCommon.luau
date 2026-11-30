--!strict
-- 転生の画面（S-43a〜d、D-224・D-322）で共有する部品。雇用の S-21c・d・e と同じ配置（左に肖像、右に能力の面）。
--   流れ（D-322）：確認（S-43a）→ 演出 → 顔とギフト → 能力（チャージ・比較）→ 完了。
--   - 能力の棒：長さ＝引き継ぐ分＋加算分の上限。引き継ぐ分（くすんだ茶と ▼）、加算分（暖かい色）、残りの余地（縁だけ）。
--     数字は棒の中に白で1つ（S-43a は引き継ぐ値、S-43b 以降は転生後の値）。差は加算分の ▲▼（v3 の決め事）。
--   - 良い値は上限の statGoodRatio 以上、特別な演出は rebirthGreatRatio 以上（07章・D-224）。

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HireCommon = require("../hire/HireCommon")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Rebirth = require("@game/ReplicatedStorage/Core/Rebirth")
local Words = require("../../ui/Words")
local Root = require("../../ui/Root")
local Tokens = require("../../ui/Tokens")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local RebirthCommon = {}

RebirthCommon.STATS = HireCommon.STATS
RebirthCommon.portrait = HireCommon.portrait
RebirthCommon.icon = {
	rebirth = "@rebirth", -- 転生回数の札
	inherit = "@inherit", -- 引き継ぐ分の印
	keep = "@look_keep", -- 形見のロケット（顔を残す：D-255・D-322）
	look = "@look_change", -- 見た目変更ポーション（顔の引き直し：D-322）
}

local STAT_COLOR = {
	str = C.statStr,
	mag = C.statMag,
	agi = C.statAgi,
	dex = C.statDex,
	hp = C.statHp,
}

-- 決まっていく順：雇用の面接と同じく上から順、最後に HP（D-322 ⑤・D-312）
function RebirthCommon.chargeOrder(): { string }
	local out = {}
	for _, st in RebirthCommon.STATS do
		table.insert(out, st.key)
	end
	return out
end

-- Total（HP を除く4項目の合計：Q-006）と、その光り方（D-322 ⑤）。
-- 加算分の合計÷加算分の最大の合計を、行と同じ境目（statGoodRatio・rebirthGreatRatio）で比べる
local TOTAL_KEYS = { "str", "mag", "agi", "dex" }
function RebirthCommon.total(stats: any): number
	local n = 0
	for _, k in TOTAL_KEYS do
		n += stats[k]
	end
	return n
end
function RebirthCommon.totalTier(bonus: any, bonusMax: any): string | false
	local q = RebirthCommon.quality(RebirthCommon.total(bonus), RebirthCommon.total(bonusMax))
	return if q == "great" then "amazing" elseif q == "good" then "great" else false
end
function RebirthCommon.finalStats(inherited: any, bonus: any): any
	local out = {}
	for _, st in RebirthCommon.STATS do
		out[st.key] = inherited[st.key] + bonus[st.key]
	end
	return out
end

-- 今見せる顔（D-322）：顔の段で決めた顔 → 段の途中なら今の顔 → 冒険者の顔
function RebirthCommon.face(r: any?, adv: any): string
	local a = r and r.appearance
	if a then
		return a.chosenId or a.currentId
	end
	return adv.appearanceId
end

-- 加算分の出来（"great"＝特別、"good"＝良い）
function RebirthCommon.quality(bonus: number, bonusMax: number): string?
	if bonusMax <= 0 then
		return nil
	end
	local r = bonus / bonusMax
	if r >= master.K.rebirthGreatRatio then
		return "great"
	end
	if r >= master.K.statGoodRatio then
		return "good"
	end
	return nil
end

-- 転生の見込み（始める前の画面用）：引き継ぐ分と加算分の上限
function RebirthCommon.preview(adv: any): any
	return {
		inherited = Rebirth.inherited(adv.baseStats),
		bonusMax = Rebirth.bonusMax(adv.baseStats, master),
	}
end

-- 転生できない理由（S-43a の札）。nil なら押せる
function RebirthCommon.blockReason(view: any, adv: any): string?
	if Party.isAdventurerBusy(view, adv.uid) then
		return "BUSY"
	end
	local err = Rebirth.canRebirth(adv, master)
	if err then
		return err
	end
	if view.gold < Rebirth.cost(adv, master) then
		return "NOT_ENOUGH_GOLD"
	end
	return nil
end

function RebirthCommon.cost(adv: any): number
	return Rebirth.cost(adv, master)
end

export type Row = {
	frame: Frame,
	bonusFill: Frame,
	number: TextLabel,
	delta: TextLabel,
	total: number,
}

export type RowProps = {
	stat: string,
	label: string,
	inherited: number,
	bonusMax: number,
	bonus: number?, -- nil＝まだ決まっていない（S-43a）
	prevBonus: number?, -- 前回の加算分（S-43c：棒の上の縦線）
	big: boolean?,
	scale: number?, -- 棒の満杯にあたる値（面の5行で共通）
}

-- 加算分の表記（D-322 ⑤）
function RebirthCommon.plus(n: number): string
	return "+" .. tostring(n)
end

-- 能力の行（アイコン・表記・棒・加算分）
function RebirthCommon.row(p: RowProps): Row
	local row: Frame = new("Frame", {
		Name = "Stat_" .. p.stat,
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = C.ch75,
		[CHILDREN] = { Components.corner(6) },
	})
	-- 能力のアイコン（Components.statRow と同じ絵と色）
	local icon = Components.text({
		text = "@stat_" .. p.stat,
		size = 30,
		color = STAT_COLOR[p.stat] or C.inkMid,
		font = Tokens.font.number,
	})
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0, 0.5)
	icon.Position = UDim2.new(0, 12, 0.5, 0)
	icon.Parent = row
	local label = Components.text({
		text = p.label,
		size = Tokens.text.body,
		color = C.inkDark,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.AnchorPoint = Vector2.new(0, 0.5)
	label.Position = UDim2.new(0, 54, 0.5, 0)
	label.Size = UDim2.fromOffset(64, 30)
	label.Parent = row
	local barH = if p.big then Tokens.size.barHLg else Tokens.size.barH
	local track: Frame = new("Frame", {
		Name = "Bar",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 126, 0.5, 0),
		Size = UDim2.new(1, -(126 + 88), 0, barH),
		BackgroundColor3 = C.barTrack,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar) },
		Parent = row,
	})
	-- 棒の尺度は面の5行で共通（値の大小と棒の長さをそろえる）。scale がなければこの行の上限
	local total = math.max(1, p.scale or (p.inherited + p.bonusMax))
	local inhFrac = p.inherited / total
	-- 引き継ぐ分（くすんだ茶と ▼）
	local inh: Frame = new("Frame", {
		Name = "Inherited",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(inhFrac, -2, 1, -4),
		BackgroundColor3 = C.ch45,
		[CHILDREN] = { Components.corner(6) },
		Parent = track,
	})
	local mark =
		Components.text({ text = RebirthCommon.icon.inherit, size = 15, color = C.ch16, font = Tokens.font.number })
	mark.AnchorPoint = Vector2.new(1, 0.5)
	mark.Position = UDim2.new(1, -4, 0.5, 0)
	mark.Parent = inh
	-- 加算分の余地（縁だけ）
	new("Frame", {
		Name = "Room",
		Position = UDim2.new(inhFrac, 0, 0, 2),
		Size = UDim2.new(p.bonusMax / total, -2, 1, -4),
		BackgroundTransparency = 1,
		[CHILDREN] = { Components.corner(6), Components.stroke(C.bronzeHi, 2, 0.4) },
		Parent = track,
	})
	-- 加算分
	local bonus = p.bonus or 0
	local bonusFill: Frame = new("Frame", {
		Name = "Bonus",
		Position = UDim2.new(inhFrac, 0, 0, 2),
		Size = UDim2.new(bonus / total, 0, 1, -4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 2,
		[CHILDREN] = { Components.corner(6), Components.gradient(C.barFill, C.barFillLow) },
		Parent = track,
	})
	if p.prevBonus then
		new("Frame", {
			Name = "PrevTick",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale((p.inherited + p.prevBonus) / total, 0),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = C.inkLight,
			ZIndex = 3,
			Parent = track,
		})
	end
	local num = Components.text({
		text = tostring(p.inherited + bonus),
		size = 23,
		color = C.inkWhite,
		font = Tokens.font.number,
		stroke = true,
	})
	num.AutomaticSize = Enum.AutomaticSize.None
	num.Size = UDim2.fromScale(1, 1)
	num.ZIndex = 4
	num.Parent = track
	-- 右の列は加算分だけ（「+12」。転生直後の半分の値から増えた分：D-322 ⑤）。前の結果との差は出さない（縦線だけ）
	local delta = Components.text({
		text = if p.bonus then RebirthCommon.plus(p.bonus) else "",
		size = Tokens.text.body,
		color = C.up,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	delta.AutomaticSize = Enum.AutomaticSize.None
	delta.AnchorPoint = Vector2.new(1, 0.5)
	delta.Position = UDim2.new(1, -8, 0.5, 0)
	delta.Size = UDim2.fromOffset(72, 30)
	delta.Parent = row
	return { frame = row, bonusFill = bonusFill, number = num, delta = delta, total = total }
end

export type Panel = {
	frame: Frame,
	content: Frame,
	rows: { [string]: Row },
	total: Frame?, -- Total の行（D-322 ⑤）
	totalValue: TextLabel?,
	totalDelta: TextLabel?, -- Total の加算分の合計（「+13」）
	footer: Frame,
}

-- 能力の面（題の札＝名前、職業と転生回数の札、5行、下の段）
function RebirthCommon.statPanel(
	parent: Frame,
	adv: any,
	data: any, -- { inherited, bonusMax }
	bonus: any?, -- 加算分（nil＝まだ）
	prevBonus: any?,
	rebirthCount: number?,
	noTotal: boolean?
): Panel
	local band = Root.bandBottom()
	local job = master.jobs[adv.jobId]
	local frame, content = Components.panel({
		size = UDim2.fromOffset(700, 448),
		position = UDim2.new(1, -40, 0, band + 44),
		anchor = Vector2.new(1, 0),
		title = adv.name,
	})
	frame.Name = "Stats"
	frame.Parent = parent
	new("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Parent = content,
	})
	local tags = Components.chip(if job and job.attackType == "magic" then "@job_magic" else "@job_physical", {
		if job then job.nameEn else adv.jobId,
		RebirthCommon.icon.rebirth,
		tostring(rebirthCount or adv.rebirthCount),
	}, C.inkLight)
	tags.Name = "Tags"
	tags.AnchorPoint = Vector2.new(1, 0.5)
	tags.Position = UDim2.new(1, -96, 0, 0) -- 右上の × を避ける
	tags.ZIndex = 8
	tags.Parent = frame
	local attack = HireCommon.attackStat(adv.jobId)
	local rows: { [string]: Row } = {}
	local scale = 1
	for _, s in RebirthCommon.STATS do
		scale = math.max(scale, data.inherited[s.key] + data.bonusMax[s.key])
	end
	for i, s in RebirthCommon.STATS do
		local r = RebirthCommon.row({
			stat = s.key,
			label = s.label,
			inherited = data.inherited[s.key],
			bonusMax = data.bonusMax[s.key],
			bonus = if bonus then bonus[s.key] else nil,
			prevBonus = if prevBonus then prevBonus[s.key] else nil,
			big = s.key == attack or s.key == "hp",
			scale = scale,
		})
		r.frame.LayoutOrder = i
		-- 雇用の面と同じ高さ（5行＋Total＋下の段：D-322 ⑤）
		r.frame.Size = UDim2.new(1, 0, 0, 46)
		r.frame.Parent = content
		rows[s.key] = r
	end
	local totalRow: Frame? = nil
	if not noTotal then
		local value = RebirthCommon.total(RebirthCommon.finalStats(data.inherited, bonus or data.inherited))
		-- 右の列は加算分の合計（「+13」：D-322 ⑤）。差の札を作らせてから文字を替える
		local tr = HireCommon.totalRow(if bonus then value else 0, 0)
		local d = tr:FindFirstChild("Delta", true) :: TextLabel?
		if d then
			d.Text = if bonus then RebirthCommon.plus(RebirthCommon.total(bonus)) else ""
			d.TextColor3 = C.up
		end
		tr.LayoutOrder = 8
		tr.Parent = content
		HireCommon.paintTotal(
			tr,
			if bonus then value else nil,
			if bonus then RebirthCommon.totalTier(bonus, data.bonusMax) else false
		)
		totalRow = tr
	end
	local footer: Frame = new("Frame", {
		Name = "Footer",
		LayoutOrder = 10,
		Size = UDim2.new(1, 0, 0, 70),
		BackgroundTransparency = 1,
		Parent = content,
	})
	return {
		frame = frame,
		content = content,
		rows = rows,
		total = totalRow,
		totalValue = if totalRow then totalRow:FindFirstChild("Value", true) :: TextLabel else nil,
		totalDelta = if totalRow then totalRow:FindFirstChild("Delta", true) :: TextLabel else nil,
		footer = footer,
	}
end

-- 途中から開く（D-131）：顔の段なら顔とギフト、能力の段なら比較、なければ確認（S-43a）
function RebirthCommon.entry(view: any, advUid: string?): (string, any?)
	local r = view.rebirthSession
	if r then
		if r.stage == "appearance" then
			return "RebirthFace", nil
		end
		return "RebirthCompare", nil
	end
	return "RebirthRitual", { uid = advUid }
end

-- 確認の画面の説明（D-322 ②）
RebirthCommon.info = { Words.rebirthInfo1, Words.rebirthInfo2 }

return RebirthCommon
