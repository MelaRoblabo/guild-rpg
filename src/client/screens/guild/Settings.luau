--!strict
-- S-61 設定（D-117・D-145・D-181・D-231 ⑧・D-237 ②③）。右上の歯車から開く羊皮紙のモーダル（後ろは幕 75%）。
--   - 左の列：Music・Sound・Voice の音量（棒を触った位置で 0〜volumeSteps。数字なし）、Chest opening。
--     Voice は受付嬢の声で、行のアイコンは Nora の顔、棒の左にオンオフ（D-377）。切っている間は棒を薄くし、棒を触るとオンに戻す。
--   - 右の列：Less flashing、Cut-ins、Notifications（Return alerts は 2026-12-21 になくした）。各行のアイコンの右に短い語（D-231 ⑧）。Other carts は D-371 でなくした。
--   - 押すとすぐ保存（SetSettings。サーバー：D-117）。Done ボタンはない。× は面の右上の角。
--   - 5段目（D-462）：左は Favorite（押すと Roblox のお気に入りの窓）、右は Community（押すと参加の窓。参加したらお礼を1回。
--     受け取ったあとは押せない色の Joined）。
--   - 通知：出せるなら茶のボタン（押すと Roblox の許可の画面）、出せないとき（許可済み・30日の待ち・13歳未満）は
--     押せない色（D-237 ②。Roblox から理由は分からないので見分けない）。

local Game = require("@game/ReplicatedStorage/Core/Game")
local AvatarEditorService = game:GetService("AvatarEditorService")

local Art = require("../../ui/Art")
local CommunityJoin = require("../../engage/CommunityJoin")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Nav = require("../../ui/Nav")
local NotificationPrompt = require("../../NotificationPrompt")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local function build(_params: any?, api: Nav.Api): Nav.Built
	local frame: Frame = new("Frame", {
		Name = "Settings",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local panel, content = Components.panel({
		size = UDim2.fromOffset(912, 530), -- 題の札の分（panelPadPlaque − panelPad）だけ高く。5段（D-462）
		position = UDim2.new(0.5, 0, 0.5, 24), -- 題の札が上の帯（Roblox）にかからないよう少し下げる
		anchor = Vector2.new(0.5, 0.5),
		title = { "@settings", Words.settings }, -- 題（D-264 ②）
	})
	panel.Name = "Panel"
	panel.Parent = frame
	local close = Components.closeButton(api.close)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = content,
	})
	local busy = false
	local canNotify: boolean? = nil
	local render: () -> ()

	local function send(cmd: any)
		busy = true
		Session.sendAndWait(cmd)
		busy = false
		render()
	end

	render = function()
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local p = Game.query.preferences(view, master)
		local steps = master.K.volumeSteps
		local ROW_H = 76 -- 行の高さ（押せる大きさ 66 のボタン・切り替えが縁にかからない高さ）
		local ROW_GAP = 10 -- 行どうしの間（スマホの縮小でくっついて見えないよう。5段に収めるため 14 → 10：D-462）
		local cols: { Frame } = {}
		for i = 1, 2 do
			-- 列の台：くぼんだ溝の部品（D-395）。並べる列（Row）は部品の中に分ける（並べる枠には下地を敷けない）
			local colOuter = Components.skin("well", {
				name = "Col" .. i,
				position = UDim2.new((i - 1) * 0.5, if i == 2 then 12 else 0, 0, 0),
				size = UDim2.new(0.5, -12, 0, 5 * ROW_H + 4 * ROW_GAP + 16),
				material = "well",
				fillTransparency = 0.45,
			})
			colOuter.Parent = body
			cols[i] = new("Frame", {
				Name = "Row",
				Size = UDim2.fromScale(1, 1),
				BackgroundTransparency = 1,
				ZIndex = 3,
				[CHILDREN] = {
					Components.padding(8, 8, 8, 8),
					new("UIListLayout", { Padding = UDim.new(0, ROW_GAP), SortOrder = Enum.SortOrder.LayoutOrder }),
				},
				Parent = colOuter,
			})
		end
		local SLIDER_W = 130 -- Voice の行にオンオフも並べるため、3本とも同じ幅にする
		local function row(col: number, order: number, icon: string, word: string, face: boolean?): Frame
			local r: Frame = new("Frame", {
				Name = "Row_" .. word,
				LayoutOrder = order,
				Size = UDim2.new(1, 0, 0, ROW_H),
				BackgroundColor3 = C.ch75,
				[CHILDREN] = { Components.corner(6), Components.padding(0, 6, 0, 14) },
				Parent = cols[col],
			})
			-- 行の地：羊皮紙のカードの部品（D-395。余白の外まで敷く）
			Components.backdrop(r, "card", { material = "parchment", grain = 0.85 })
			if face then
				-- 受付嬢の声：アイコンの代わりに Nora の顔（大きな絵の上の方を切り抜く。会話の小さい枠の顔と同じ角）。
				-- 顔の枠はくぼんだ溝の部品（D-395）。絵は溝の面の中で切り抜く
				local f, fFill = Components.skin("well", {
					name = "Face",
					anchor = Vector2.new(0, 0.5),
					position = UDim2.new(0, -4, 0.5, 0),
					size = UDim2.fromOffset(44, 44),
					material = "well",
				})
				f.ZIndex = 2
				fFill.ClipsDescendants = true
				f.Parent = r
				local art: Frame = new("Frame", {
					Name = "Art",
					BackgroundTransparency = 1,
					AnchorPoint = Vector2.new(0.5, 0),
					Position = UDim2.new(0.5, 0, 0, -3),
					Size = UDim2.fromOffset(97, 114),
					ZIndex = 2,
					Parent = fFill,
				})
				Art.put(art, Art.npc("npc_receptionist"))
			else
				local ic = Components.text({ text = icon, size = 28, color = C.inkDark, font = Tokens.font.number })
				ic.AnchorPoint = Vector2.new(0, 0.5)
				ic.Position = UDim2.fromScale(0, 0.5)
				ic.Parent = r
			end
			local w = Components.text({ text = word, size = 22, color = C.inkDark, font = Tokens.font.bodyStrong })
			w.AnchorPoint = Vector2.new(0, 0.5)
			w.Position = UDim2.new(0, 46, 0.5, 0)
			w.Parent = r
			return r
		end
		local function switchIn(r: Frame, key: string): TextButton
			local sw = WarehouseCommon.switch("Switch_" .. key, p[key], function()
				if not busy then
					send({ type = "SetSettings", [key] = not p[key] })
				end
			end)
			sw.AnchorPoint = Vector2.new(1, 0.5)
			sw.Parent = r
			return sw
		end
		local function switch(col: number, order: number, icon: string, word: string, key: string)
			local r = row(col, order, icon, word)
			local sw = WarehouseCommon.switch("Switch_" .. key, p[key], function()
				if not busy then
					send({ type = "SetSettings", [key] = not p[key] })
				end
			end)
			sw.AnchorPoint = Vector2.new(1, 0.5)
			sw.Position = UDim2.fromScale(1, 0.5)
			sw.Parent = r
		end
		-- onKey：棒の横のオンオフ（切っている間は棒を薄くし、触るとオンに戻す）
		local function slider(
			col: number,
			order: number,
			icon: string,
			word: string,
			key: string,
			onKey: string?,
			face: boolean?
		)
			local r = row(col, order, icon, word, face)
			local off = onKey ~= nil and p[onKey] == false
			if onKey then
				local sw = switchIn(r, onKey)
				sw.Position = UDim2.new(1, -SLIDER_W - 18, 0.5, 0)
			end
			local bar: TextButton = new("TextButton", {
				Name = "Slider_" .. key,
				Text = "",
				AutoButtonColor = false,
				AnchorPoint = Vector2.new(1, 0.5),
				Position = UDim2.new(1, -6, 0.5, 0),
				Size = UDim2.fromOffset(SLIDER_W, 66),
				BackgroundTransparency = 1,
				Parent = r,
			})
			-- 棒の溝：くぼんだ溝の部品（D-395）。中身の色の棒は溝の面の中に入れる（溝の内側の影がかかる）
			local track, trackFill = Components.skin("well", {
				name = "Track",
				position = UDim2.fromOffset(0, 20),
				size = UDim2.new(1, 0, 0, 26),
				material = "well",
			})
			track.Parent = bar
			local ratio = p[key] / math.max(1, steps)
			new("Frame", {
				Name = "Level",
				Position = UDim2.fromOffset(3, 3),
				Size = UDim2.new(ratio, -6, 1, -6),
				BackgroundColor3 = C.barFill,
				BackgroundTransparency = if off then 0.6 else 0,
				ZIndex = 2,
				[CHILDREN] = { Components.corner(6) },
				Parent = trackFill,
			})
			new("Frame", {
				Name = "Knob",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(ratio, 24 - 48 * ratio, 0.5, 0), -- つまみは棒の両端からはみ出さない
				Size = UDim2.fromOffset(48, 48),
				BackgroundColor3 = C.ch75,
				BackgroundTransparency = if off then 0.5 else 0,
				ZIndex = 3,
				[CHILDREN] = { Components.corner(24), Components.stroke(C.bronze, 3, if off then 0.5 else 0) },
				Parent = bar,
			})
			-- 触った位置で段を決める
			bar.InputBegan:Connect(function(input)
				local t = input.UserInputType
				if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
					return
				end
				local x = (input.Position.X - bar.AbsolutePosition.X) / math.max(1, bar.AbsoluteSize.X)
				local v = math.clamp(math.floor(x * steps + 0.5), 0, steps)
				if busy then
					return
				end
				if off and onKey then
					send({ type = "SetSettings", [key] = v, [onKey] = true })
				elseif v ~= p[key] then
					send({ type = "SetSettings", [key] = v })
				end
			end)
		end
		slider(1, 1, "@music", "Music", "musicVolume")
		slider(1, 2, "@sound", "Sound", "soundVolume")
		slider(1, 3, "", "Voice", "voiceVolume", "voice", true) -- 受付嬢の声（D-377）
		switch(1, 4, "@chest_open", "Chest opening", "chestAnimation")
		switch(2, 1, "@flash", "Less flashing", "lessFlashing")
		-- 帰還のトースト（Return alerts）はログインでも出さなくなったので、切り替えを置かない（2026-12-21）
		switch(2, 2, "@special", "Cut-ins", "cutIns")
		local nr = row(2, 3, "@call", "Notifications")
		local ok = canNotify == true
		local nb = Components.button({
			kind = if ok then "brown" else "disabled",
			width = 150,
			height = 66,
			icon = "@call",
			label = Words.allow,
			name = "Notify",
			onClick = function()
				if ok then
					NotificationPrompt.prompt(function()
						canNotify = nil
						task.spawn(function()
							canNotify = NotificationPrompt.canPrompt()
							if body.Parent then
								render()
							end
						end)
					end)
				end
			end,
		})
		nb.AnchorPoint = Vector2.new(1, 0.5)
		nb.Position = UDim2.fromScale(1, 0.5) -- 行（ROW_H）の中に収める
		nb.Parent = nr

		-- お気に入り・コミュニティ（D-462）
		local fr = row(1, 5, "@special", Words.engage.favorites)
		local fb = Components.button({
			kind = "brown",
			width = 190,
			height = 66,
			icon = "@special",
			label = Words.engage.add,
			name = "Favorite",
			onClick = function()
				local shown, err = pcall(function()
					AvatarEditorService:PromptSetFavorite(game.PlaceId, Enum.AvatarItemType.Asset, true)
				end)
				if not shown then
					warn(`[Settings] お気に入りの窓を出せなかった：{err}`)
				end
			end,
		})
		fb.AnchorPoint = Vector2.new(1, 0.5)
		fb.Position = UDim2.fromScale(1, 0.5)
		fb.Parent = fr
		local cr = row(2, 5, "@guild", Words.engage.community)
		local claimable = type(view.engage) ~= "table" or view.engage.communityClaimable ~= false
		local n = 0
		for _, c in master.engage.communityReward do
			n += c
		end
		local cb: GuiObject
		cb = Components.button({
			kind = if claimable then "brown" else "disabled",
			width = 220,
			height = 66,
			icon = if claimable then "@guild" else "@check",
			label = if claimable then Words.engage.join else Words.engage.member,
			cost = if claimable then "+" .. tostring(n) else nil,
			costIcon = if claimable then (Art.item("itm_slot_ticket") or "@ticket") else nil,
			name = "Community",
			onClick = function()
				if claimable and not busy then
					busy = true
					CommunityJoin.run(cb)
					busy = false
					render()
				end
			end,
		})
		cb.AnchorPoint = Vector2.new(1, 0.5)
		cb.Position = UDim2.fromScale(1, 0.5)
		cb.Parent = cr
	end

	render()
	-- 許可の画面を出せるかは待ちが入るので、あとで確かめて描き直す
	task.spawn(function()
		canNotify = NotificationPrompt.canPrompt()
		if body.Parent then
			render()
		end
	end)
	local conn = Session.changed:connect(function()
		if not busy then
			render()
		end
	end)
	return {
		frame = frame,
		destroy = function()
			conn.disconnect()
		end,
	}
end

Nav.register("Settings", build)

return {}
