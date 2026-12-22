--!strict
-- パーティのアイコン（D-271）：リーダーの顔の丸と、右上の動く状態の印。
--   待機（ギルド）＝Zzz（後ろの「.」が増えたり減ったり）、移動中・帰り道＝歩く人（歩く動き）、探索中＝剣（ぶつかる動き）。
--   左のパーティ一覧・マップの BillboardGui・パーティの面の題・出発の一覧で同じ形を使う。

local RunService = game:GetService("RunService")

local Party = require("@game/ReplicatedStorage/Core/Party")
local Components = require("./Components")
local Create = require("./Create")
local Portrait = require("./Portrait")
local Tokens = require("./Tokens")
local Loc = require("./Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local PartyIcon = {}

-- 動かす印（作り直しで消えたものは自然に外れる）
local badges: { [TextLabel]: string } = setmetatable({}, { __mode = "k" }) :: any

-- パーティの名前（「リーダー名's Party」：D-271 ②）。語順は言語ごとの型（D-437）
function PartyIcon.name(view: any, partyIndex: number): string
	local uid = view and Party.leader(view, partyIndex)
	local adv = uid and view.adventurers[uid]
	if adv then
		return Loc.key("UI.PartyIcon.leaderParty", "{1}'s Party", { Loc.name(adv.name) })
	end
	return Loc.key("UI.PartyIcon.partyN", "Party {1}", { tostring(partyIndex) })
end

-- 左の一覧に出す短い名前：リーダーの名前だけ（いなければ「Party 2」）
function PartyIcon.leaderName(view: any, partyIndex: number): string
	local uid = view and Party.leader(view, partyIndex)
	local adv = uid and view.adventurers[uid]
	if adv then
		return Loc.name(adv.name)
	end
	return Loc.key("UI.PartyIcon.partyN", "Party {1}", { tostring(partyIndex) })
end

-- 丸いアイコンを作る。size は直径。戻り値の枠に Set で中身を入れる
function PartyIcon.make(size: number): Frame
	local f: Frame = new("Frame", {
		Name = "PartyIcon",
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = C.ch13,
		[CHILDREN] = {
			Components.corner(size / 2),
			Components.stroke(C.bronze, math.max(2, math.floor(size / 24))),
		},
	})
	new("Frame", {
		Name = "Face",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		[CHILDREN] = { Components.corner(size / 2) },
		Parent = f,
	})
	local badgeSize = math.max(22, math.floor(size * 0.46))
	new("TextLabel", {
		Name = "State",
		Text = "",
		TextSize = math.max(14, math.floor(badgeSize * 0.62)),
		FontFace = Tokens.font.number,
		TextColor3 = C.inkLight,
		BackgroundColor3 = C.ch10,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -badgeSize * 0.15, 0, badgeSize * 0.15),
		Size = UDim2.fromOffset(badgeSize * 1.5, badgeSize),
		ZIndex = 5,
		[CHILDREN] = { Components.corner(badgeSize / 2), Components.stroke(C.bronze, 2) },
		Parent = f,
	})
	return f
end

-- 中身を入れる：リーダーの顔と状態の印（state は HubState.status の state）
function PartyIcon.set(f: Frame, view: any, partyIndex: number, state: string?)
	local uid = view and Party.leader(view, partyIndex)
	local adv = uid and view.adventurers[uid]
	local face = f:FindFirstChild("Face") :: Frame?
	if face == nil then
		return -- 閉じた画面のアイコン（中身はもうない）
	end
	-- 人（uid）と顔（appearanceId）の両方で見る。転生で同じ人の顔が変わったときも描き直す
	local key = (uid or "") .. "|" .. (if adv then adv.appearanceId or "" else "")
	if face:GetAttribute("Uid") ~= key then
		face:SetAttribute("Uid", key)
		for _, c in face:GetChildren() do
			if not c:IsA("UICorner") then
				c:Destroy()
			end
		end
		if not (adv and Portrait.fill(face, adv.appearanceId)) then
			local t = Components.text({
				text = tostring(partyIndex),
				size = 21,
				color = C.inkLight,
				font = Tokens.font.display,
			})
			t.AutomaticSize = Enum.AutomaticSize.None
			t.Size = UDim2.fromScale(1, 1)
			t.Parent = face
		end
	end
	local badge = f:FindFirstChild("State") :: TextLabel?
	if badge == nil then
		return
	end
	badge.Visible = state ~= nil
	if state then
		badges[badge] = state
	end
end

-- 一覧・マップの状態から印の状態へ：商人のところにいる間は買い物（D-336 ⑩）
function PartyIcon.stateOf(s: any): string?
	if s == nil then
		return nil
	end
	if s.state == "exploring" and s.merchant then
		return "shopping"
	end
	if s.state == "exploring" and s.smith then
		return "forging" -- 鍛冶屋のところ（D-484）
	end
	if s.greatCamp then
		return "greatCamp" -- 大型ダンジョンのキャンプで Go Deeper／Return を待っている（D-441 ④）
	end
	if s.camping and (s.state == "moving" or s.state == "returning") then
		return "camping" -- 道の途中のキャンプ（D-344）
	end
	return s.state
end

-- 状態の印の動き
local function animate(badge: TextLabel, state: string, t: number)
	if state == "shopping" then
		-- 買い物：カートが小さく弾む（D-336 ⑩）
		badge.Text = "🛒"
		badge.Rotation = math.sin(t * 5) * 6
		badge.TextTransparency = 0
	elseif state == "forging" then
		-- 鍛冶：槌を振り下ろす（D-484）
		badge.Text = "🔨"
		badge.Rotation = -20 * math.abs(math.sin(t * 5))
		badge.TextTransparency = 0
	elseif state == "greatCamp" then
		-- 大型ダンジョンのキャンプ：焚き火が大きく揺れる（答えを待っている。道の途中のキャンプより大きく）
		badge.Text = "🔥"
		badge.Rotation = math.sin(t * 6) * 8
		badge.TextTransparency = 0
	elseif state == "camping" then
		-- キャンプ：焚き火がゆらぐ（D-344）
		badge.Text = "🔥"
		badge.Rotation = math.sin(t * 6) * 5
		badge.TextTransparency = 0.15 * (1 + math.sin(t * 11)) / 2
	elseif state == "waiting" then
		-- Zzz の後ろの「.」が 0→3 と増えて戻る
		local n = math.floor(t * 2.5) % 4
		badge.Text = "Zzz" .. string.rep(".", n)
		badge.Rotation = 0
		badge.TextTransparency = 0
	elseif state == "exploring" then
		-- 剣がぶつかる：小刻みに傾いて弾む
		badge.Text = "⚔"
		local k = math.sin(t * 9)
		badge.Rotation = if k > 0 then 18 * k else 6 * k
		badge.TextTransparency = 0
	else
		-- 歩く：左右に体を揺らす
		badge.Text = "🚶"
		badge.Rotation = math.sin(t * 7) * 10
		badge.TextTransparency = 0
	end
end

RunService.RenderStepped:Connect(function()
	local t = os.clock()
	for badge, state in badges do
		if badge.Parent == nil then
			badges[badge] = nil
		elseif badge.Visible then
			animate(badge, state, t)
		end
	end
end)

return PartyIcon
