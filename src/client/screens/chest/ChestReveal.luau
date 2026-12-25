--!strict
-- S-31c・d 演出つきの宝箱を1つずつ明かす（D-089・D-144・D-223 ③）。
--   1拍目（溜め）：上に何個目かの★（2つ以上なら「Rare Chest 1 of 2」を添え、明かしたあとも左下に残す）。中身は段（fxLevel：D-317）ごとの演出の部品（client/chest/FxStages：D-318）。
--     ボタンなし（触ると速まる・長押しで飛ばす）。演出を作り替えるときは FxStages を差し替える（この画面は触らない）。
--   2拍目（明かす）：演出のもとになった品（fxUid）を見せる。左に品のカード（レアリティの形と色・名前・グレード・比べる値・修飾語、保護のピン）。
--     右に「誰が強くなるか」（バストアップ・名前の札・比べる値の行）。Equip が金、次の宝箱が茶（D-223 ③）。
--     強くなる人がいなければ品のカードだけ。強くなる人が探索中なら Equip は押せない（05章 §5）。
--   × は残りを飛ばして結果へ。
--   別の世界の演出（fxScript.world：D-532）は、触っても速まらず、長押し・X でも飛ばせない。× は品が見えるまで出さない（ほかの演出と間違えて飛ばさないように）。
--   D-351：開封の画面から1つずつ呼ぶとき（params.onDone）は、明かしたら閉じて開封の画面へ戻る。Equip と「誰が強くなるか」は出さない

local UserInputService = game:GetService("UserInputService")

local ChestCommon = require("./ChestCommon")
local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local FxStages = require("../../chest/FxStages")
local Game = require("@game/ReplicatedStorage/Core/Game")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Power = require("@game/ReplicatedStorage/Core/Power")
local Nav = require("../../ui/Nav")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Track = require("../../Track")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Words = require("../../ui/Words")
local Upgrades = require("../../chest/Upgrades")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local I = ChestCommon.icon
local new = Create.new
local CHILDREN = Create.Children

local HOLD_SKIP = 0.6
local WORLD_CLOSE_AFTER = 60 -- 別の世界の演出が何かの理由で終わらないとき、この秒数で × を出す（ふつうは20秒ほどで終わる）

-- 品のカード
-- power：装備の戦力（D-505）。0 なら出さない
local function itemCard(parent: Frame, item: any, x: number, band: number, onPin: () -> (), power: number): Frame
	local color = ChestCommon.rarityColor(item.rarity)
	local card, content = Components.panel({
		size = UDim2.fromOffset(460, Screen.fitAboveActions(band + 16, 486)),
		position = UDim2.fromOffset(x, band + 16),
	})
	card.Name = "ItemCard"
	card.Parent = parent
	Components.stroke(color, 3).Parent = card
	new("UIListLayout", {
		Padding = UDim.new(0, 10),
		HorizontalAlignment = Enum.HorizontalAlignment.Center,
		SortOrder = Enum.SortOrder.LayoutOrder,
		Parent = content,
	})
	-- レアリティの形と名前（色だけで分けない。形だけでは格が分からないので名前も：D-288）
	local shapes = Components.text({
		text = ChestCommon.rarityLabel(item.rarity),
		size = 36,
		color = color,
		font = Tokens.font.number,
	})
	shapes.LayoutOrder = 0
	shapes.Parent = content
	-- 装備の戦力（D-505）：語を小さく、数字を大きく出し、0 から数え上げる
	if power > 0 then
		local line: Frame = new("Frame", {
			Name = "Power",
			LayoutOrder = 1,
			Size = UDim2.new(),
			AutomaticSize = Enum.AutomaticSize.XY,
			BackgroundTransparency = 1,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 12),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = content,
		})
		local word = Components.text({ text = Words.power, size = 32, color = C.inkMid, font = Tokens.font.number })
		word.LayoutOrder = 1
		word.Parent = line
		local number = Components.text({
			text = "0",
			size = 64,
			color = C.inkDark, -- カードは明るい羊皮紙なので濃いインク（金だと背景に溶けて読めなかった）
			font = Tokens.font.number,
		})
		number.LayoutOrder = 2
		number.Parent = line
		Motion.countUp(number, 0, power, {
			format = HubState.formatNumber,
			float = false,
			loopSound = "odds_count_loop",
			endSound = "odds_count_fix",
			duration = 1.2,
		})
	end
	-- 絵（仮）と保護のピン
	-- 絵の下地はくぼみの部品（D-395）。エンチャントのランクは面の色（D-316）。レアリティはカードの縁と上の形の色で見せるので輪は出さない
	-- エンチャントの行が2段以上になる品は、その分だけ絵を低くしてカードに収める（D-410）
	local enchantText = ChestCommon.enchantText(item)
	local artShrink = if enchantText and (utf8.len(enchantText) or #enchantText) > 36 then 40 else 0
	local art, artFill = ChestCommon.equipWell(item, {
		name = "Art",
		size = UDim2.new(1, 0, 0, (if power > 0 then 150 else 220) - artShrink),
		ring = 0,
	})
	art.LayoutOrder = 2
	art.Parent = content
	local g = Components.text({
		text = if master.equipmentBases[item.baseId].slot == "weapon" then I.sword else I.armor,
		size = 40,
		color = C.ch45, -- くぼみの上の仮の印
		font = Tokens.font.number,
	})
	g.AutomaticSize = Enum.AutomaticSize.None
	g.Size = UDim2.fromScale(1, 1)
	g.ZIndex = 3
	g.Parent = art
	if Art.put(artFill, Art.equip(item), { inset = 8 }) then
		g.Visible = false -- 品の絵（D-254）
	end
	local pin: TextButton = new("TextButton", {
		Name = "Pin",
		Text = "",
		AutoButtonColor = false,
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		Size = UDim2.fromOffset(66, 66),
		BackgroundTransparency = 1,
		ZIndex = 5,
		Parent = art,
	})
	-- 押せる丸札の部品（保護中は金：D-395）。記号は下の子の文字
	Components.backdrop(pin, "pill", { material = if item.locked then "on" else "tab" })
	local pinGlyph = Components.text({
		text = I.pin,
		size = 30,
		color = if item.locked then C.inkDark else C.inkLight,
		font = Tokens.font.number,
	})
	pinGlyph.AutomaticSize = Enum.AutomaticSize.None
	pinGlyph.Size = UDim2.fromScale(1, 1)
	pinGlyph.ZIndex = 6
	pinGlyph.Parent = pin
	pin.Activated:Connect(onPin)
	-- 名前とグレード
	local name = Components.text({
		text = ChestCommon.itemName(item) .. (if item.grade > 0 then "  +" .. item.grade else ""),
		size = 30,
		color = C.inkDark,
		font = Tokens.font.display,
	})
	name.LayoutOrder = 3
	-- エンチャントの名前が前に付くと長くなるので、カードの幅で折り返す（D-410）
	name.AutomaticSize = Enum.AutomaticSize.Y
	name.Size = UDim2.fromScale(1, 0)
	name.TextWrapped = true
	name.Parent = content
	-- エンチャントの効果（品名の下：D-315）
	local enchant = ChestCommon.enchantLabel(item, 21)
	if enchant then
		enchant.LayoutOrder = 4
		enchant.Parent = content
	end
	-- 比べる値
	local stats: Frame = new("Frame", {
		LayoutOrder = 5,
		Size = UDim2.fromOffset(0, 56),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = content,
	})
	local value = Formulas.bulkSellValue(item, master)
	if value then
		local c = Components.chip(
			if master.equipmentBases[item.baseId].slot == "weapon" then I.sword else I.armor,
			tostring(value),
			C.bronzeHi
		)
		c.LayoutOrder = 1
		c.Parent = stats
	else
		-- 武器・防具でない品（盾などの副装備・指輪）は、倉庫と同じ値の札を並べる（前は何も出ず、カードの下が空いていた）
		for k, v in WarehouseCommon.values(item) do
			if v.icon ~= WarehouseCommon.icon.modifier then
				local c = Components.chip(v.icon, v.text, C.bronzeHi)
				c.LayoutOrder = k
				c.Parent = stats
			end
		end
	end
	return card
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local p = params :: any
	local batch: ChestCommon.Batch = p.batch
	local index: number = p.index
	local res = batch.special[index]
	local band = Root.bandBottom()
	local frame = Screen.scene("ChestReveal")
	local alive = true
	-- 3D の舞台で見せるときは背景を透かす（明かすときに暗い幕を少しかける：D-321）
	local use3D = FxStages.uses3D()
	local showBelow: (() -> ())? = nil
	if use3D then
		-- 下の宝箱の一覧・メインの帯が透けて演出の前に出ないように隠す（閉じるときに戻す）
		showBelow = Screen.hideBelow(frame)
		frame.BackgroundTransparency = 1
		local g = frame:FindFirstChildOfClass("UIGradient")
		if g then
			g:Destroy()
		end
	end

	-- 開封の画面（D-351）から1つずつ呼ばれたとき：明かしたら閉じて開封の画面へ戻る（ここで Equip は出さない）
	local fromList = p.onDone ~= nil
	local function goNext()
		if fromList then
			api.close()
			p.onDone(false)
			return
		end
		if index < #batch.special then
			api.replace("ChestReveal", { batch = batch, index = index + 1 })
		else
			api.close() -- 管理者の道具の FX 再生から開いたとき（開封の画面は onDone で戻る：D-351）
		end
	end
	local close = Screen.closeTopRight(frame, function()
		if fromList then
			api.close()
			p.onDone(true) -- 残りの演出も飛ばす
			return
		end
		api.close()
	end)

	-- 1拍目：溜め
	local buildUp: Frame = new("Frame", {
		Name = "BuildUp",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	-- 何個目か（★の列）。演出つきの宝箱が2つ以上なら「Rare Chest 1 of 2」の語を添え、明かしたあとも左下に残す
	-- （次にもう1つ来ることが分かるように。1つだけなら溜めの間だけ★を出す）
	local multi = #batch.special >= 2
	local pips: Frame = new("Frame", {
		Name = "Pips",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, band + 12),
		Size = UDim2.fromOffset(0, 44),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundTransparency = 1,
		ZIndex = 8,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 14),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = if multi then frame else buildUp,
	})
	if multi then
		local which = Components.text({
			text = Loc.fmt(Words.chestOpen.rareOf, index, #batch.special),
			size = Tokens.text.label,
			color = C.inkLight,
			font = Tokens.font.number,
			stroke = true,
		})
		which.LayoutOrder = 0
		which.ZIndex = 9
		which.Parent = pips
	end
	for i = 1, #batch.special do
		local on = i == index
		local pip: Frame = new("Frame", {
			LayoutOrder = i,
			Size = UDim2.fromOffset(44, 44),
			BackgroundColor3 = if on then C.ch16 else C.ch13,
			ZIndex = 8,
			[CHILDREN] = { Components.corner(22), Components.stroke(if on then C.selAmber else C.ch28, 3) },
			Parent = pips,
		})
		local s = Components.text({
			text = "★",
			size = 23,
			color = if i < index then C.ch45 elseif on then C.rewardGlow else C.ch28,
			font = Tokens.font.number,
		})
		s.AutomaticSize = Enum.AutomaticSize.None
		s.Size = UDim2.fromScale(1, 1)
		s.ZIndex = 9
		s.Parent = pip
	end

	-- 2拍目：明かす
	local revealed: Frame = new("Frame", {
		Name = "Revealed",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = frame,
	})
	-- 別の世界の演出を見終わった合図は1回だけ（品が見えた時か、途中で閉じた時）
	local worldPending = res.fxScript ~= nil and res.fxScript.world ~= nil
	local function worldDone()
		if worldPending then
			worldPending = false
			Track.worldSeen()
		end
	end
	-- × と B・Esc で閉じられるようにする（別の世界の演出の間だけ閉じられない）
	local built: Nav.Built
	local function allowClose()
		close.Visible = true
		if built then
			built.locked = nil
		end
	end
	local function showReveal()
		worldDone()
		allowClose()
		buildUp.Visible = false
		if multi then
			-- 明かしたあとは左下へ（上は品のカードと重なる。右下はボタンの列）
			pips.AnchorPoint = Vector2.new(0, 1)
			pips.Position = UDim2.new(0, 40, 1, -40)
		end
		if use3D then
			frame.BackgroundColor3 = Color3.new(0, 0, 0)
			frame.BackgroundTransparency = 0.45 -- 3D のカードが透けて見える暗さ
		end
		revealed.Visible = true
		revealed:ClearAllChildren() -- ピンを押したら作り直す
		local view = Session.view
		-- 見せるのは演出のもとになった品（D-317。なければ最初の品）
		local uid = res.fxUid or res.equipmentUids[1]
		local item = if uid then view.equipment[uid] else nil
		local actions = Screen.actionRow(revealed)
		-- 強くなる人がいて装備できるときは Equip が金・次が茶。それ以外は次が金（右下のメイン：D-219 ③）
		local equipable = false
		local item0 = item
		local best0 = if item0 then Upgrades.forItem(view, item0.uid, master, ChestCommon.deps)[1] else nil
		if best0 and not fromList and not ChestCommon.isBusy(view, best0.advUid) then
			equipable = true
		end
		local nextButton = Components.button({
			kind = if equipable then "brown" else "gold",
			width = if equipable then 160 else 320,
			height = if equipable then 66 else nil,
			icon = I.next,
			-- 残りの数は点を並べず「14 left」と語で（点だと多いときにボタンからあふれる：D-264）
			label = Words.next
				.. (if index < #batch.special then "  " .. Loc.fmt(Words.leftCount, #batch.special - index) else ""),
			name = "Next",
			glyph = if equipable then "X" else "A",
			onClick = goNext,
		})
		nextButton.LayoutOrder = 1
		if item == nil then
			-- 自動売却された・素材だけ・ゴールドだけの宝箱（D-167）
			local gold = (res.gold or 0) + (res.soldItemsGold or 0) + (res.autoSoldGold or 0)
			local chip = Components.chip(I.gold, "+" .. gold)
			chip.AnchorPoint = Vector2.new(0.5, 0.5)
			chip.Position = UDim2.new(0.5, 0, 0, band + 294)
			chip.Parent = revealed
			nextButton.Parent = actions
			return
		end
		local power = Power.item(view, item, master) -- 装備の戦力（D-505）
		local function onPin()
			Session.sendAndWait({ type = "SetLock", uid = item.uid, locked = not item.locked })
			showReveal()
		end
		nextButton.Parent = actions
		local best = if fromList then nil else Upgrades.forItem(view, item.uid, master, ChestCommon.deps)[1]
		if best == nil then
			-- 強くなる人がいない：品のカードだけ（真ん中）
			itemCard(revealed, item, 410, band, onPin, power)
			return
		end
		itemCard(revealed, item, 40, band, onPin, power)
		local adv = view.adventurers[best.advUid]
		local job = master.jobs[adv.jobId]
		local panel, content = Components.panel({
			size = UDim2.fromOffset(700, Screen.fitAboveActions(band + 44, 448)),
			position = UDim2.new(1, -40, 0, band + 44),
			anchor = Vector2.new(1, 0),
			title = adv.name,
		})
		panel.Name = "WhoGetsStronger"
		panel.Parent = revealed
		local bust = ChestCommon.bust(Vector2.new(230, 380), adv.appearanceId, true) -- 肖像の下地はくぼみの部品（D-395）
		bust.Position = UDim2.fromOffset(0, 6)
		bust.Parent = content
		local busy = ChestCommon.isBusy(view, adv.uid)
		if busy then
			local chip = Components.chip("▶", "", C.bronzeHi)
			chip.AnchorPoint = Vector2.new(0.5, 1)
			chip.Position = UDim2.new(0.5, 0, 1, -8)
			chip.ZIndex = 4
			chip.Parent = bust
		end
		-- 職業と Lv の札
		local tags = Components.chip(
			if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
			Loc.lv(adv.level),
			C.inkLight
		)
		tags.AnchorPoint = Vector2.new(1, 0.5)
		tags.Position = UDim2.new(1, -96, 0, 0) -- 右上の × を避ける
		tags.ZIndex = 8
		tags.Parent = panel
		local rows: Frame = new("Frame", {
			Name = "Rows",
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.fromScale(1, 0.5),
			Size = UDim2.new(1, -250, 0, 52),
			BackgroundTransparency = 1,
			Parent = content,
		})
		ChestCommon.compareRow(best.slot, best.value, best.current).Parent = rows
		local equip = Components.button({
			kind = if busy then "disabled" else "gold",
			width = 320,
			icon = "@slot_" .. (best.slot or "weapon"), -- 付ける枠のアイコン（D-256）
			label = Words.equip,
			name = "Equip",
			glyph = "A",
			reason = if busy then Words.reason.equipOut else nil,
			onClick = function()
				if busy then
					return
				end
				local r = Session.sendAndWait({ type = "Equip", adventurerUid = adv.uid, equipmentUid = item.uid })
				if r and r.ok then
					Guide.done("equip")
					goNext()
				end
			end,
		})
		equip.LayoutOrder = 2
		local equipFace = equip:FindFirstChild("Face")
		if equipFace and not busy then
			equipFace:SetAttribute("Sfx", "fx_equip") -- 装備を身に付ける音（押せないときは理由の吹き出しの音のまま）
		end
		equip.Parent = actions
		Guide.mark(equip, Guide.is("equip"), 18, true) -- 初回の誘導：Equip（最後の段）
	end

	-- 触ると速まる・長押しで飛ばす（溜めの間だけ）
	local speed, skip, holding = 1, false, false
	local unskippable = false -- 別の世界の演出の間は、速めることも飛ばすこともできない
	local tap: TextButton = new("TextButton", {
		Name = "SpeedUp",
		Text = "",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 20,
		Parent = buildUp,
	})
	tap.MouseButton1Down:Connect(function()
		if unskippable then
			return
		end
		speed = 4
		holding = true
		local started = os.clock()
		task.spawn(function()
			while holding and not skip do
				if os.clock() - started >= HOLD_SKIP then
					skip = true
				end
				task.wait()
			end
		end)
	end)
	tap.MouseButton1Up:Connect(function()
		holding = false
	end)
	local inputConn = UserInputService.InputBegan:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.ButtonX and buildUp.Visible and not unskippable then
			skip = true
		end
	end)
	close.ZIndex = 30

	-- 1拍目の中身は段ごとの演出の部品（D-318）。フルか短い版かは初回と設定 Chest opening（D-267 ④⑤）
	local view0 = Session.view
	local prefs = if view0 then Game.query.preferences(view0, master) else nil
	local fxUid = res.fxUid or res.equipmentUids[1]
	local full = batch.first == true
		or prefs == nil
		or prefs.chestAnimation ~= false
		or (res.fxScript ~= nil and res.fxScript.worldFirst == true) -- 初めて見る別の世界の演出
	-- 別の世界の演出は最後まで見せる。短い版（設定がオフの2回目から）は別の世界を流さないので、いつもどおり飛ばせる
	if use3D and full and res.fxScript ~= nil and res.fxScript.world ~= nil then
		unskippable = true
		close.Visible = false
		task.delay(WORLD_CLOSE_AFTER, function()
			if alive then
				allowClose()
			end
		end)
	end
	local stageCtx = {
		lineup = p.lineup ~= nil or p.lineupShown == true, -- 宝箱が並ぶ場面（D-470）の光から上げる
		holder = buildUp,
		band = band,
		res = res,
		item = if view0 and fxUid then view0.equipment[fxUid] else nil,
		level = res.fxLevel or ChestFx.SMALL,
		full = full,
		speed = function(): number
			return speed
		end,
		skipped = function(): boolean
			return skip
		end,
		alive = function(): boolean
			return alive
		end,
	}
	-- この回の最初の宝箱なら、先に明かす宝箱（最大5つ）が並ぶ場面を見せる（D-470）
	if p.lineup then
		pips.Visible = false
		FxStages.lineup({
			holder = buildUp,
			results = p.lineup,
			speed = stageCtx.speed,
			skipped = stageCtx.skipped,
			alive = stageCtx.alive,
		}, function()
			if alive then
				pips.Visible = true
				FxStages.play(stageCtx :: any, showReveal)
			end
		end)
	else
		FxStages.play(stageCtx :: any, showReveal)
	end

	built = {
		frame = frame,
		locked = if unskippable and buildUp.Visible then true else nil,
		scrim = 1,
		noGold = true, -- 3D の演出（D-365）
		destroy = function()
			alive = false
			worldDone()
			if showBelow then
				showBelow()
			end
			FxStages.release()
			holding = false
			inputConn:Disconnect()
		end,
	}
	return built
end

Nav.register("ChestReveal", build)

return {}
