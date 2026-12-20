--!strict
-- 開封演出の部品（D-318）。明かす画面（ChestReveal）の1拍目（溜め）を、段（fxLevel：D-317）ごとに差し替えられるようにする。
--   - 演出を作り替えるときは FxStages.byLevel[段] に新しい部品を入れるだけ。ChestReveal と core の判定（ChestFx）は触らない。
--   - 部品の約束：
--       ctx.holder に描き、終わったら done() を1回だけ呼ぶ（明かす画面の2拍目へ進む）。
--       最後は必ず実際のレアリティを見せ、途中で実際より上を見せない・降格しない（D-141）。
--       ctx.speed() で速め（触ると 4）、ctx.skipped() が真ならすぐ終える（長押し・X）。ctx.alive() が偽なら何もしない。
--       ctx.full が偽なら短い版（設定 Chest opening がオフ。初回は必ずフル：D-267 ④⑤）。
--   - 3D マップがあれば、3D の舞台で台本を演じる（FxDirector：D-321。語彙の部品は FxDirector.elements で差し替える）。
--     3D で見せられないとき（マップがない）は、仮の GUI の部品（レアリティの形が1段ずつ上がる）。

local TweenService = game:GetService("TweenService")

local ChestCommon = require("../screens/chest/ChestCommon")
local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local FxDirector = require("./FxDirector")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Tokens = require("../ui/Tokens")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

export type StageCtx = {
	holder: Frame, -- 1拍目を描く全画面の面（ChestReveal が用意し、明かすときに隠す）
	band: number, -- 上の帯の下端（Root.bandBottom）
	res: any, -- 開封の結果（rank・fxLevel・fxMargin・fxUid・equipmentUids）
	item: any?, -- 見せる品（res.fxUid の装備。なければ nil）
	lineup: boolean?, -- 前に宝箱が並ぶ場面（D-470）を見せたか（3D の舞台はその光から上げる）
	level: number, -- 段（ChestFx.SMALL〜ChestFx.MAX。一覧の段は宝箱一覧の GUI で見せ、ここへは来ない：D-363）
	full: boolean, -- フル（true）か短い版（false）
	speed: () -> number,
	skipped: () -> boolean,
	alive: () -> boolean,
}
export type Stage = (ctx: StageCtx, done: () -> ()) -> ()

local FxStages = {}

-- 仮の時間（本番の値は M8-FX で決めてマスターデータへ：D-143・D-144）
local STEP = 0.35 -- レアリティの形が1段上がる秒

-- 仮の部品：宝箱と光。下にレアリティの形が1段ずつ上がる（最後が実際のレアリティ）
function FxStages.rarityClimb(ctx: StageCtx, done: () -> ())
	local band = ctx.band
	local halo: Frame = new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, band + 294),
		Size = UDim2.fromOffset(460, 460),
		BackgroundColor3 = C.rewardGlow,
		BackgroundTransparency = 0.85,
		[CHILDREN] = { Components.corner(230) },
		Parent = ctx.holder,
	})
	local chest =
		Components.text({ text = ChestCommon.icon.chest, size = 40, color = C.ch28, font = Tokens.font.number })
	chest.AutomaticSize = Enum.AutomaticSize.None
	chest.AnchorPoint = Vector2.new(0.5, 0.5)
	chest.Position = UDim2.new(0.5, 0, 0, band + 294)
	chest.Size = UDim2.fromOffset(300, 300)
	chest.TextScaled = true
	chest.TextColor3 = C.bronzeHi
	chest.Parent = ctx.holder
	local steps: Frame = new("Frame", {
		Name = "Steps",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, band + 512),
		Size = UDim2.fromOffset(0, 40),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = ctx.holder,
	})
	local top = ctx.res.rank or 1
	local from = if ctx.full then 1 else top -- 短い版は実際のレアリティだけ
	for rank = from, top do
		if not ctx.alive() then
			return
		end
		local s = Components.text({
			text = ChestCommon.rarityShape(rank),
			size = 34,
			color = ChestCommon.rarityColor(rank),
			font = Tokens.font.number,
		})
		s.LayoutOrder = rank
		s.Parent = steps
		halo.BackgroundColor3 = ChestCommon.rarityColor(rank)
		TweenService:Create(chest, TweenInfo.new(0.12, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true), {
			Rotation = if rank % 2 == 0 then 4 else -4,
		}):Play()
		if not ctx.skipped() then
			task.wait(STEP / ctx.speed())
		end
	end
	task.wait(if ctx.skipped() then 0.05 else 0.3 / ctx.speed())
	if ctx.alive() then
		done()
	end
end

-- 3D の舞台で台本を演じる（D-321）
function FxStages.stage3D(ctx: StageCtx, done: () -> ())
	FxDirector.play(ctx :: any, done)
end

-- レア演出の前に宝箱が並ぶ場面（D-470）。3D の舞台がなければ何もせず done
function FxStages.lineup(ctx: any, done: () -> ())
	if not FxDirector.available() then
		done()
		return
	end
	task.spawn(FxDirector.lineup, ctx, done)
end

-- 3D で見せるか（明かす画面が背景を透かすのに使う）
function FxStages.uses3D(): boolean
	return FxDirector.available()
end

-- 明かす画面を閉じたときの片付け（3D の舞台を消し、地図のカメラと光に戻す）
function FxStages.release()
	FxDirector.release()
end

-- 段 → 部品。演出を作ったらここを入れ替える（キーは ChestFx.SMALL〜ChestFx.MAX の数。一覧の段は ChestList：D-363）
FxStages.byLevel = {
	[ChestFx.SMALL] = FxStages.stage3D, -- 小
	[ChestFx.MEDIUM] = FxStages.stage3D, -- 中
	[ChestFx.BIG] = FxStages.stage3D, -- 大
	[ChestFx.MAX] = FxStages.stage3D, -- 最大（確定演出は台本の lock）
} :: { [number]: Stage }

-- 段に合った部品で1拍目を演じる。段に部品がなければ、それより下でいちばん近い段の部品（段を足しても止まらない：D-318）
function FxStages.play(ctx: StageCtx, done: () -> ())
	local stage: Stage? = nil
	for lv = ctx.level, 1, -1 do
		stage = FxStages.byLevel[lv]
		if stage then
			break
		end
	end
	local run: Stage = stage or FxStages.rarityClimb
	if not FxDirector.available() then
		run = FxStages.rarityClimb
	end
	task.spawn(run, ctx, done)
end

return FxStages
