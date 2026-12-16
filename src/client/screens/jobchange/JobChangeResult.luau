--!strict
-- ジョブチェンジの結果の1枚「Job Change!」（D-453）。演出（JobChangeTransform）のあとに出す。
--   - 真ん中に顔（金の縁）、その下に前の職 ▶ 新しい職（新しい職は大きく金の縁）。
--   - 良くなったことを1行ずつ順に出す（有益さで見せる）：
--       上限レベル（上がるときだけ。Max Lv をカウントアップ）・新しい職の伸びやすさ（Growth ▲）・
--       上位ジョブなら New Ability の帯（特殊能力の名前と説明の1行。転生の New Gift の帯と同じ形）。
--   - 倉庫へ移った装備は出さない（メイン画面の倉庫ボタンが脈打つ：D-452）。
--   - 右下の金の Nice で冒険者の詳細へ戻る。右上の × は出さない。
--   params：{ uid, fromJobId, toJobId, fromCap, toCap }

local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local HireCommon = require("../hire/HireCommon")
local JobChangeCommon = require("./JobChangeCommon")
local Loc = require("../../ui/Loc")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local Words = require("../../ui/Words")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

-- 行が順に出る間（見た目の長さ。ゲームの数値ではない）
local STEP = 0.45

local function jobPill(job: any, size: number): Frame
	local p = WarehouseCommon.pill(
		if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
		if job then Loc.jobName(job) else "?",
		size,
		nil,
		"tag"
	)
	return p
end

local function hrow(order: number, parent: Instance, height: number): Frame
	return new("Frame", {
		Name = "Line" .. order,
		LayoutOrder = order,
		Size = UDim2.new(1, 0, 0, height),
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local p = params or {}
	local view = Session.view
	local frame = Screen.scene("JobChangeResult")
	local adv = view and view.adventurers[p.uid]
	local fromJob = master.jobs[p.fromJobId]
	local toJob = master.jobs[p.toJobId]
	if adv == nil or toJob == nil then
		task.defer(api.close)
		return { frame = frame, scrim = 1 }
	end
	local alive = true
	local band = Root.bandBottom()
	local fromCap, toCap = tonumber(p.fromCap) or 0, tonumber(p.toCap) or 0
	local abName, abDesc = JobChangeCommon.ability(toJob)
	-- 枠の高さは中身に合わせる（顔・職の段・伸びやすさ＋上限レベル・特殊能力の帯）
	local height = 140 + 205 + 56 + 54 + (if toCap > fromCap then 54 else 0) + (if abName then 58 else 0)
	local panel, content = Components.panel({
		size = UDim2.fromOffset(820, math.min(height, Screen.fitAboveActions(band + 16, 486))),
		position = UDim2.new(0.5, 0, 0, band + 16),
		anchor = Vector2.new(0.5, 0),
		title = Words.jobChangeDone,
	})
	panel.Name = "JobChange"
	panel.Parent = frame
	-- 題は Key で引いて入れ直す（表にない英文は Roblox の翻訳器で崩れるため）
	for _, d in panel:GetDescendants() do
		if d:IsA("TextLabel") and d.Text ~= "" then
			JobChangeCommon.keepText(d, Loc.words("jobChangeDone"))
			break
		end
	end
	new("UIListLayout", {
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		Padding = UDim.new(0, 10),
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})

	-- 顔（金の縁）
	local pic, picFill = Components.skin("well", {
		name = "Portrait",
		size = UDim2.fromOffset(190, 205),
		material = "well",
	})
	pic.LayoutOrder = 1
	pic.Parent = content
	new("Frame", {
		Name = "NewRim",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 4,
		[CHILDREN] = { Components.corner(10), Components.stroke(C.ctaGoldRim, 6) },
		Parent = pic,
	})
	Portrait.fill(picFill, adv.appearanceId)

	-- 前の職 ▶ 新しい職
	local jobs = hrow(2, content, 56)
	local before = jobPill(fromJob, 21)
	before.LayoutOrder = 1
	before.Parent = jobs
	local arrow = Components.text({ text = "▶", size = 30, color = C.ctaGoldLow, font = Tokens.font.display })
	arrow.LayoutOrder = 2
	arrow.Parent = jobs
	local after = jobPill(toJob, 30)
	after.LayoutOrder = 3
	after.Parent = jobs
	Components.stroke(C.ctaGoldRim, 3).Parent = after

	-- 良くなったこと（順に出す）
	local reveals: { () -> () } = {}
	local order = 3
	-- 上限レベル：上がるときだけ
	if toCap > fromCap then
		local row = hrow(order, content, 44)
		order += 1
		row.Visible = false
		local cp =
			WarehouseCommon.pill(Components.icon.up or "▲", Loc.words("jobMaxLv", fromCap), 25, C.upDark, "tag")
		JobChangeCommon.keepText(cp, Loc.words("jobMaxLv", fromCap))
		cp.Parent = row
		table.insert(reveals, function()
			row.Visible = true
			Motion.bump(row, 0.1)
			for _, d in cp:GetDescendants() do
				if d:IsA("TextLabel") and d.Text ~= "" then
					Motion.countUp(d, fromCap, toCap, {
						format = function(n: number): string
							return Loc.words("jobMaxLv", n)
						end,
					})
					break
				end
			end
		end)
	end
	-- 伸びやすさ
	do
		local row = hrow(order, content, 44)
		order += 1
		row.Visible = false
		local gw = Components.text({ text = Words.growth, size = 23, color = C.inkDark, font = Tokens.font.bodyStrong })
		gw.LayoutOrder = 1
		gw.Parent = row
		local gm = HireCommon.growthMarks(toJob.id)
		local k = 2
		for _, s in HireCommon.STATS do
			if gm[s.key] then
				local g = WarehouseCommon.pill("@up", s.label, 23, C.upDark, "tag")
				g.LayoutOrder = k
				g.Parent = row
				k += 1
			end
		end
		table.insert(reveals, function()
			row.Visible = true
			Motion.bump(row, 0.1)
		end)
	end
	-- 上位ジョブ：New Ability の帯（転生の New Gift の帯と同じ形）
	if abName and abDesc then
		local stripOuter: Frame = new("Frame", {
			Name = "NewAbility",
			LayoutOrder = order,
			Size = UDim2.fromOffset(0, 48),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.rewardGlow,
			Visible = false,
			[CHILDREN] = {
				Components.corner(24),
				Components.stroke(C.ctaGoldRim, 3),
			},
			Parent = content,
		})
		order += 1
		local strip: Frame = new("Frame", {
			Name = "Row",
			Size = UDim2.fromOffset(0, 48),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundTransparency = 1,
			ZIndex = 2,
			[CHILDREN] = {
				Components.padding(0, 20, 0, 20),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 14),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = stripOuter,
		})
		Components.backdrop(stripOuter, "pill", { material = "on" })
		for i, t in
			{
				{ "★ " .. Loc.words("abilityNew"), C.inkMid, Tokens.font.bodyStrong },
				{ abName, C.inkDark, Tokens.font.display },
				{ abDesc, C.inkDark, Tokens.font.bodyStrong },
			}
		do
			local l = Components.text({ text = "", size = 23, color = t[2], font = t[3] })
			JobChangeCommon.keepText(l, t[1])
			l.LayoutOrder = i
			l.Parent = strip
		end
		table.insert(reveals, function()
			stripOuter.Visible = true
			Motion.bump(stripOuter, 0.12)
		end)
	end
	task.spawn(function()
		for _, f in reveals do
			task.wait(STEP)
			if not alive then
				return
			end
			f()
		end
	end)

	-- 右下：Nice（冒険者の詳細へ戻る）
	local actions = Screen.actionRow(frame)
	local nice = Components.button({
		kind = "gold",
		width = 300,
		icon = "★",
		label = "Nice",
		name = "Nice",
		glyph = "A",
		onClick = function()
			api.close()
		end,
	})
	nice.LayoutOrder = 1
	nice.Parent = actions
	return {
		frame = frame,
		scrim = 1,
		locked = true,
		destroy = function()
			alive = false
		end,
	}
end

Nav.register("JobChangeResult", build)

return {}
