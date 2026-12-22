--!strict
-- 画面いっぱいの画面で共有する骨組み（雇用・宝箱・転生・ギルド）。
--   - 場面（仮の絵）、帯のすぐ下の右上の ×（D-222）、右下のボタンの並び（D-219 ③）。
--   - 左上の画面のタイトル（D-264 ②）と、金のメインの左の Back（ギルドの3ページ：D-326 ⑤）。

local Art = require("../ui/Art")
local Components = require("../ui/Components")
local Create = require("../ui/Create")
local Root = require("../ui/Root")
local Tokens = require("../ui/Tokens")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local World3D = require("../hub/World3D")

local MAP_VEIL = 0.35 -- マップの上に重ねる膜の透明度（画面の見え方の値。ゲームの数値ではない）

local Screen = {}

-- 画面いっぱいの場面。背景は 3D マップ（旋回しているカメラの今の景色）を暗い膜ごしに透かす（D-428）。
-- カメラは動かさず、下に重なった画面とホームの GUI は隠し、画面が消えたら戻す。
-- ギルドのページ（広間・Hire・Training・Upgrades）は上に Screen.backdrop でギルドの絵を敷く
function Screen.scene(name: string): Frame
	local frame: Frame = new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = MAP_VEIL,
		[CHILDREN] = { Components.gradient(C.ch17, C.ch05) },
	})
	local show = Screen.hideBelow(frame)
	frame.Destroying:Connect(show)
	return frame
end

-- 3D マップを背景に透かす場面（冒険者・倉庫・宝箱の一覧）。開くとカメラをギルドのある街へ寄せ、
-- ホームの GUI（下のボタン・パーティの一覧など）は隠す。マップは暗い膜ごしに見せ、触っても動かない（Nav の受け皿が止める）。
-- 返した関数を destroy で呼ぶと、隠した GUI を元に戻す
function Screen.mapScene(name: string): (Frame, () -> ())
	local frame: Frame = new("Frame", {
		Name = name,
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Color3.new(1, 1, 1),
		BackgroundTransparency = MAP_VEIL,
		[CHILDREN] = { Components.gradient(C.ch17, C.ch05) },
	})
	World3D.focusGuild()
	return frame, Screen.hideBelow(frame)
end

-- 画面いっぱいの背景の絵（Images.scenes のキー）。一番奥（ZIndex 0）に切り抜いて敷く。
-- dim を渡すと、上に暗い膜を重ねる（文字や札の多いページで、絵が前に出ないように）
function Screen.backdrop(parent: Frame, key: string, dim: number?, z: number?): ImageLabel?
	local image = Art.scene(key)
	if image == nil then
		return nil
	end
	local img: ImageLabel = new("ImageLabel", {
		Name = "Backdrop_" .. key,
		Image = image,
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ScaleType = Enum.ScaleType.Crop,
		ZIndex = z or 0,
		Parent = parent,
	})
	if dim and dim > 0 then
		new("Frame", {
			Name = "Dim",
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = C.ch05,
			BackgroundTransparency = 1 - dim,
			BorderSizePixel = 0,
			ZIndex = img.ZIndex,
			Parent = img,
		})
	end
	return img
end

-- 3D の舞台を透かして見せる画面（宝箱の演出・転生の演出）で、下に重なった画面（宝箱の一覧・冒険者の詳細など）と
-- メインの帯を隠す。frame が画面に置かれてから隠す（build の中では親がまだない）。返した関数で元に戻す
-- 隠した数（いくつもの画面が同じ物を隠すことがある。全部が戻すまで出さない：D-428）
local hiddenBy: { [GuiObject]: number } = {}
-- 隠さない層：吹き出し・飛ぶ物の層（Motion.layer。この画面の理由の吹き出しが見えなくなる）、所持金の札を包む枠（ui/GoldBand の GoldBandHolder。
-- 出す・隠すは Nav の noGold で決める：D-365）、受付嬢の会話の枠（NoraTalk）とあとの案内（NoraHint）。
-- 受付嬢の2つは自分で出し入れする。隠している間に自分で閉じると、戻すときに Visible を true にして、
-- 薄くし終えた案内の顔だけ・前の行の会話の枠が残っていた（2026-12-20）
-- 勧めの窓（shop/Offer の OfferWindow）は、画面を作っている途中でこの画面の上に出すので隠さない
local KEEP = { MotionLayer = true, GoldBandHolder = true, NoraTalk = true, NoraHint = true, OfferWindow = true }

function Screen.hideBelow(frame: GuiObject): () -> ()
	local hidden: { GuiObject } = {}
	local done = false
	local function hide()
		local holder = frame.Parent
		local canvas = holder and holder.Parent
		if done or not (holder and canvas) then
			return
		end
		for _, c in canvas:GetChildren() do
			if c ~= holder and c:IsA("GuiObject") and (c.Visible or hiddenBy[c] ~= nil) and not KEEP[c.Name] then
				c.Visible = false
				hiddenBy[c] = (hiddenBy[c] or 0) + 1
				table.insert(hidden, c)
			end
		end
	end
	task.defer(function()
		if frame.Parent then
			hide()
			return
		end
		-- 画面を作る途中で待ちが入ると、まだ置かれていない。置かれたときに隠す（隠さないと下の画面が透けて残る）
		local placed: RBXScriptConnection
		placed = frame.AncestryChanged:Connect(function()
			if frame.Parent then
				placed:Disconnect()
				hide()
			end
		end)
	end)
	return function()
		done = true
		for _, c in hidden do
			local n = (hiddenBy[c] or 1) - 1
			if n > 0 then
				hiddenBy[c] = n
			else
				hiddenBy[c] = nil
				if c.Parent then
					c.Visible = true
				end
			end
		end
		table.clear(hidden)
	end
end

-- 右上の ×（画面いっぱいの画面は帯のすぐ下の右上：D-222）
function Screen.closeTopRight(parent: Frame, onClick: () -> ()): TextButton
	local close = Components.closeButton(onClick)
	close.AnchorPoint = Vector2.new(1, 0)
	close.Position = UDim2.new(1, -40, 0, Root.bandBottom() + 12)
	close.Parent = parent
	return close
end

-- 画面のタイトルの中身（アイコンの丸＋1〜3語）。置く場所は呼ぶ側が決める
local function titleBlock(icon: string, word: string, wordSize: number?): Frame
	local holder: Frame = new("Frame", {
		Name = "Title",
		Size = UDim2.fromOffset(0, 58),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 12,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
	local disc: Frame = new("Frame", {
		Name = "Icon",
		LayoutOrder = 1,
		Size = UDim2.fromOffset(52, 52),
		BackgroundColor3 = C.ch17,
		ZIndex = 12,
		[CHILDREN] = { Components.corner(26), Components.stroke(C.bronze, 2) },
		Parent = holder,
	})
	Components.backdrop(disc, "round", { material = "tag" }) -- 二重の真鍮の輪（D-395）
	local i = Components.text({ text = icon, size = 28, color = C.bronzeHi, font = Tokens.font.number })
	i.AutomaticSize = Enum.AutomaticSize.None
	i.Size = UDim2.fromScale(1, 1)
	i.ZIndex = 13
	i.Parent = disc
	local t = Components.text({ text = word, size = wordSize or 32, color = C.inkLight, font = Tokens.font.display })
	t.LayoutOrder = 2
	t.ZIndex = 12
	t.Parent = holder
	return holder
end

-- 左上の画面のタイトル（アイコンの丸＋1〜3語：D-264 ②）。帯のすぐ下
function Screen.title(parent: Frame, icon: string, word: string): Frame
	local holder = titleBlock(icon, word)
	holder.Position = UDim2.fromOffset(40, Root.bandBottom() + 16)
	holder.Parent = parent
	return holder
end

-- 左上の列：タイトル → タブ → 道具のボタン を横に並べる（タブのある画面：D-264 ②）。
-- 戻り値の列に、タブや道具を LayoutOrder 1 から入れる（Position は付けない。縦は列の真ん中にそろう）
function Screen.header(parent: Frame, icon: string, word: string): Frame
	local row: Frame = new("Frame", {
		Name = "Header",
		Position = UDim2.fromOffset(40, Root.bandBottom() + 12),
		Size = UDim2.fromOffset(0, 74),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 10,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 24),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
	local title = titleBlock(icon, word, 28)
	title.LayoutOrder = 0
	title.Parent = row
	return row
end

-- 右下の並びの寸法（下から 24 の位置に高さ 85）と、その上に残す隙間
local ACTION_BOTTOM, ACTION_H, ACTION_GAP = 24, 85, 16

-- 上の端が top の面の高さ。右下の並びの上に隙間を残すまで縮める（画面の低い端末：iPhone など）。h はふだんの高さ。
-- 高さは実際の Canvas の高さ（小さい窓では縮めすぎないよう倍率に下限があり、基準の 720 より低くなる）
function Screen.fitAboveActions(top: number, h: number): number
	local H = Root.frame.height
	return math.min(h, H - ACTION_BOTTOM - ACTION_H - ACTION_GAP - top)
end

-- 右下の並び（右から順に置く。LayoutOrder の大きいものほど右）
function Screen.actionRow(parent: Frame): Frame
	return new("Frame", {
		Name = "Actions",
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -40, 1, -ACTION_BOTTOM),
		Size = UDim2.fromOffset(0, ACTION_H),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 20,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Right,
				VerticalAlignment = Enum.VerticalAlignment.Bottom,
				Padding = UDim.new(0, 16),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = parent,
	})
end

return Screen
