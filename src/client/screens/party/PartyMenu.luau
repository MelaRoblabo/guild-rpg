--!strict
-- S-12 編成の面（タイトル Edit Party：D-265 ④⑥。D-005・D-120・D-130・D-216・D-231 ⑦⑨⑩・D-232 ⑧・D-266・D-269）。
--   開き方：待機中のパーティの面の Edit Party、採用の後の Add to Party、冒険者の詳細の Add to Party。× は右上。
--   - 上：羊皮紙のパネルに隊列1〜4のカード（左が1番）。題の札＝リーダーの顔のアイコン＋Edit Party（D-288）。右上にパーティの戦力。
--     カード：肖像＋名前＋職業の札＋★転生＋Lv／ATK・DEF・MDEF の凹み（語つき：D-269 ④）／最大HP の棒／装備の枠3つ（押すと S-42）。
--     被弾の ⚠＋棒は出さない（D-269 ①）。代わりにカードの下の縁に的の印（D-284）：よく狙われる隊列ほど大きく明るい。
--     率は D-005 の hitWeights（マスターデータ）を入っている人だけで按分する（HitMark）。一番狙われる・狙われない隊列に語を添える（D-502）。
--     戦力（D-500）は肖像の下と右上（パーティの合計）。装備の枠の右に、その人だけの自動装備（D-501）。
--   - パーティの中の並び替え（D-284）：隊列のカードを持ち上げてほかの隊列へ落とすと入れ替わる（空きなら移る）。
--     SetPartySlot 1回で入れ替わる（同じパーティの人なら入れ替え）。2人の顔が互いの隊列へ飛ぶ。
--   - パーティが2つ以上あるとき（D-524）：パネルの上の縁に、リーダーの顔のタブを並べる（題の札の右）。押すとそのパーティの編成に替わる。
--     今のパーティは金。冒険中のパーティは沈めて状態の印を付け、押すと理由。差を見せている間（自動装備・おまかせ編成）は出さない。
--   - 左下：控えの列（Reserve）を常に出す。カードは顔の絵・名前・Lv・職業のアイコン。新しく来た人は先頭に NEW で脈打つ。
--     ほかのパーティの人はそのパーティのリーダーの顔のアイコンつきで沈める（入れられない：D-288）。
--   - 入れ替え（D-265 ④）：
--       ドラッグ：控えのカードを持ち上げると隊列のカードが脈打ち、落とした隊列と入れ替わる。
--       タップ：控えのカードを押す → 隊列のカードが脈打つ → 隊列を押す。隊列を先に押すと控えのカードが脈打つ。
--     初めて雇った人がいるときは、控えの列の上に1行の案内（Drag a reserve onto a member：D-264 ④）。
--   - 控えから入った人は、その人の分だけ Auto Equip を確認なしで行う。装備が枠へ飛び、数字がカウントアップする（D-266 ②）。
--     Undo で入れ替えと自動装備をまとめて戻す（D-266 ③）。
--   - 右下：茶＝Undo（入れ替えた直後だけ）・Auto Equip（付け替えがなくても押せて理由を出す：D-266 ④）、金＝▶ Go（行けるダンジョンの一覧の窓 DungeonPick：D-282）。
--     Auto Equip は押すとすぐ決めず、変わるカードの差（▲▼）を見せる。金の Equip で決め、茶の Cancel でやめる（D-231 ⑨・D-235 ③）。
--   - ほかのパーティの人（D-463 ①）：そのパーティが待機中なら控えと同じくドラッグ・タップで入れられる。押し出された人はその人の元の隊列へ
--     （SwapPartyMember）。冒険中のパーティの人は沈めたまま、押すと理由。Undo で戻せる。
--   - Best Party（D-463 ②）：このパーティと控えの人から強い順に4人（Formation.preview）。押すと入れ替わった並びと差（▲▼）を見せ、
--     入れ替わる隊列が脈打つ。金の Form で決め、茶の Cancel でやめる。Undo が出ている間は Undo を優先して出さない（右下の幅）。

--   質感と動き（D-528。部品は ui/Rich）：肖像は小さなカード。枠は全員同じ真鍮（段の色は詳細だけ。並ぶとうるさい）。
--     開く・タブを替える・おまかせの並びを見せると、人が替わった隊列のカードがめくれる。隊列の上に指を乗せるとカードが傾く。
--     持ち上げたカードは動かす向きに傾き、落とすと打ち込まれる。戦力が上がった隊列は縁を光が走り、数字が数え上がる。

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local AutoEquip = require("@game/ReplicatedStorage/Core/AutoEquip")
local Formation = require("@game/ReplicatedStorage/Core/Formation")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Power = require("@game/ReplicatedStorage/Core/Power")
local AdvCommon = require("../adventurers/AdvCommon")
local ChestCommon = require("../chest/ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local HitMark = require("./HitMark")
local JobChangeCommon = require("../jobchange/JobChangeCommon")
local Guide = require("../../hub/Guide")
local HubState = require("../../hub/HubState")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local PartyIcon = require("../../ui/PartyIcon")
require("./DungeonPick") -- 行き先の一覧の窓を登録する（D-282）
local PowerUp = require("../../ui/PowerUp")
local Rich = require("../../ui/Rich")
local Root = require("../../ui/Root")
local Screen = require("../Screen")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local I = AdvCommon.icon
local new = Create.new
local CHILDREN = Create.Children

local AUTO_ICON = "@auto_equip" -- 自動装備（D-258 の ui_auto_equip。絵がなければ記号）
local PANEL_H = 408 -- 隊列のパネルの高さ（被弾の帯をやめた分だけ低い）
local RESERVE_W = 530 -- 控えの列の幅（右下のボタン3つと重ならない幅：D-463 で Best Party を足した）
local TAB_W, TAB_H = 84, 56 -- パーティのタブ（上は Roblox の帯の下から、下はパネルの縁に重なる）
local TAB_SINK = 12 -- タブの下をパネルの縁に重ねる量（縁の太さ 14 の内側）
local DRAG_START = 12 -- これだけ動いたらドラッグ（基準の単位ではなく画面の画素）

local FACE_W, FACE_H = 100, 134 -- 肖像のカードの窓
local FLY = 0.4 -- カードが隊列へ飛ぶ時間（秒）

-- カードの地の色：職の系統の色（転職・詳細と同じ）
local function tintOf(adv: any): Color3
	local job = master.jobs[adv.jobId]
	local c = JobChangeCommon.LINE_COLORS[if job then job.line else "warrior"]
	return if c then c.tint else C.bronzeHi
end

local STAT_WORD = { atk = "ATK", pdef = "DEF", mdef = "MDEF" } -- 意味の決まらない数字に語（D-264 ②・D-269 ④）

-- 自動装備の提案を当てたときの、その人の実効値
local function snapAfter(view: any, adv: any, slot: number, plan: { any }): any
	local def = Party.memberDef(view, adv, slot)
	local eq = table.clone(def.equipment)
	for _, c in plan do
		if c.advUid == adv.uid then
			local e = view.equipment[c.to]
			eq[c.slot] = {
				baseId = e.baseId,
				rarity = e.rarity,
				grade = e.grade,
				itemLevel = e.itemLevel,
				modifierIds = e.modifierIds,
				signatureId = e.signatureId,
				relicId = e.relicId, -- レリック（D-444）
			}
		end
	end
	def.equipment = eq
	return Formulas.memberSnapshot(def, master)
end

-- 品の絵（飛ばす物）。絵がなければ枠の記号
local function itemVisual(item: any, slot: string): GuiObject
	local f: Frame = new("Frame", {
		Name = "FlyingItem",
		BackgroundColor3 = C.secondary,
		[CHILDREN] = {
			Components.corner(14),
			Components.stroke(ChestCommon.rarityColor(item.rarity), 3),
		},
	})
	if not Art.put(f, Art.equip(item), { inset = 6 }) then
		local t = Components.text({ text = I[slot], size = 28, color = C.inkLight, font = Tokens.font.number })
		t.AutomaticSize = Enum.AutomaticSize.None
		t.Size = UDim2.fromScale(1, 1)
		t.Parent = f
	end
	return f
end

-- other：ほかのパーティから入れたときの元のパーティと隊列（戻すときはそこへ戻し、押し出された人がここへ戻る：D-463 ①）
-- leaders：入れ替える前に選んであったリーダー（パーティ番号 → 人）
type Undo = {
	slot: number,
	prevUid: string,
	uid: string,
	prevEquip: { [string]: string? },
	other: { number }?,
	leaders: { [number]: string },
}

local function build(params: any?, api: Nav.Api): Nav.Built
	local partyIndex = (params :: any).partyIndex :: number
	local band = Root.bandBottom()
	local frame = Screen.scene("PartyMenu")
	Screen.closeTopRight(frame, api.close)
	local body: Frame = new("Frame", {
		Name = "Body",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = frame,
	})
	local pickSlot: number? = nil -- タップで先に選んだ隊列
	local pickAdv: string? = nil -- タップで先に選んだ控えの人（次に押した隊列へ入れる）
	-- 雇ったばかりの人（採用の画面・帰還後の誘導から開いたとき）。控えの先頭で NEW・脈打つ
	local newcomer: string? = (params :: any).newcomer
	local equipMode = false -- 自動装備の差を見せている
	local bestMode = false -- おまかせ編成の並びと差を見せている（D-463 ②）
	local function previewing(): boolean
		return equipMode or bestMode
	end
	local undo: Undo? = nil
	local busy = false
	local stops: { () -> () } = {} -- 脈打つ動きを止める
	local cards: { [number]: Frame } = {} -- 隊列のカード（ドラッグの落とし先・飛ぶ先）
	local statLabels: { [number]: { [string]: TextLabel } } = {}
	local reserveCards: { [string]: GuiObject } = {}
	local faces: { [number]: Frame } = {} -- 隊列の肖像のカード（置き場の中の、動く方）
	local closed = false -- この画面を閉じた（destroy のあと）
	local actors: { [string]: Rich.Actor } = {} -- 人ごとのカード（画面を作り直しても使い続ける）
	local shownUid: { [number]: string } = {} -- 前に描いた並び（人が替わった隊列だけ、めくって見せる）
	local shownMember: { [string]: number } = {} -- 前に描いた人ごとの戦力（上がったら光らせる）
	local shownGear: { [string]: string } = {} -- 前に描いた装備（人＋枠 → 品）
	local landing: { [number]: boolean } = {} -- カードが飛んで来る隊列（めくらず、着いたときに打ち込む）
	local entered = false -- 開く動きは1回だけ
	local stale = false -- 装備を選ぶ画面が上に開いている間に変わった（戻ったら描き直す）
	local shownPower: number? = nil -- 前に描いたパーティの戦力（変わったら増えた分を浮かべる：D-500）
	local markSize: { [number]: number } = {} -- 前に描いた的の直径（変わったら育つ・縮む）
	local render: () -> ()
	-- 「ここに入れられる・ここが替わる」：隊列の縁を琥珀にして、肖像のカードだけを脈打たせる
	-- （隊列ごと膨らませると、窓からはみ出して隣の隊列を押す）
	local function beckon(slot: number)
		local card = cards[slot]
		if card == nil then
			return
		end
		if card:FindFirstChildOfClass("UIStroke") == nil then
			Components.corner(6).Parent = card
			Components.stroke(C.selAmber, 3).Parent = card
		end
		local target = faces[slot] or card:FindFirstChild("Face")
		if target then
			table.insert(stops, Motion.pulse(target :: GuiObject))
		end
	end
	local tabIcons: { [number]: Frame } = {} -- 冒険中のパーティのタブの顔（状態の印を動かす）

	-- タブで別のパーティの編成に替える（選びかけ・Undo・差は前のパーティの物なので捨てる）
	local function switchParty(index: number)
		partyIndex = index
		pickSlot, pickAdv, undo = nil, nil, nil
		equipMode, bestMode = false, false
		shownPower = nil
		markSize = {}
		shownUid = {}
		render()
	end

	local function send(cmd: any): any?
		busy = true
		local r = Session.sendAndWait(cmd)
		busy = false
		return r
	end

	-- 自動装備のコマンドを送り、パーティの戦力が上がったら強くなった音を鳴らす
	local function sendEquip(cmd: any)
		local before = Power.party(Session.view, partyIndex, master)
		local r = send(cmd)
		if r and r.ok then
			PowerUp.sound(Power.party(Session.view, partyIndex, master) - before)
		end
	end

	-- 飛ばすカード
	local function faceVisual(adv: any): Frame
		return Rich.flatCard(adv.appearanceId, tintOf(adv))
	end

	-- 控えの人（uid）を隊列（slot）へ入れる。入った人の分だけ自動装備し、動きで見せる（D-266 ②）
	local function swapIn(slot: number, uid: string)
		local view = Session.view
		if view == nil or busy then
			return
		end
		local party = view.parties[partyIndex]
		local prevUid = party.slots[slot]
		local adv = view.adventurers[uid]
		if adv == nil or prevUid == uid then
			return
		end
		local from = reserveCards[uid]
		local fromAt = if from then Motion.center(from) else nil
		local prevEquip = table.clone(adv.equipment)
		local leaders = Party.chosenLeaders(view)
		local otherIndex, otherSlot = Party.find(view, uid)
		local fromOther = otherIndex ~= nil and otherIndex ~= partyIndex
		local outAt = if fromOther
				and cards[slot]
				and view.adventurers[prevUid]
			then Motion.center(cards[slot])
			else nil
		local r = if fromOther
			then send({ type = "SwapPartyMember", partyIndex = partyIndex, slot = slot, adventurerUid = uid })
			else send({ type = "SetPartySlot", partyIndex = partyIndex, slot = slot, adventurerUid = uid })
		if not (r and r.ok) then
			render()
			return
		end
		HubState.newcomers[uid] = nil
		if newcomer == uid then
			newcomer = nil
		end
		-- 入った直後の値（自動装備の前）
		local v2 = Session.view
		local before = Formulas.memberSnapshot(Party.memberDef(v2, v2.adventurers[uid], slot), master)
		local plan = AutoEquip.plan(v2, partyIndex, master, uid)
		if #plan > 0 then
			sendEquip({ type = "AutoEquip", partyIndex = partyIndex, adventurerUid = uid })
		end
		undo = {
			slot = slot,
			prevUid = prevUid,
			uid = uid,
			prevEquip = prevEquip,
			other = if fromOther then { otherIndex :: number, otherSlot :: number } else nil,
			leaders = leaders,
		}
		landing[slot] = fromAt ~= nil
		render()
		landing = {}
		-- ほかのパーティから入れたとき：押し出された人の顔が、控えの列のその人（元のパーティの札つき）へ飛ぶ（D-463 ①）
		local outCard = reserveCards[prevUid]
		if outAt and outCard and view.adventurers[prevUid] then
			Motion.fly({
				from = outAt,
				to = outCard,
				visual = faceVisual(view.adventurers[prevUid]),
				size = 134,
				endSize = 72,
				duration = FLY,
			})
		end
		-- 入った人のカードが弾み、控えから顔が飛んで来る
		local card = cards[slot]
		if card and fromAt then
			Motion.fly({
				from = fromAt,
				to = faces[slot] or card,
				visual = faceVisual(adv),
				size = 110,
				endSize = 150,
				duration = FLY,
			})
		end
		-- 自動装備：倉庫（右下の Auto Equip の辺り）から品が枠へ飛び、数字がカウントアップする
		local v3 = Session.view
		local after = Formulas.memberSnapshot(Party.memberDef(v3, v3.adventurers[uid], slot), master)
		for i, c in plan do
			local item = v3.equipment[c.to]
			local target = card and card:FindFirstChild("Slot_" .. c.slot, true)
			if item and target then
				Motion.fly({
					from = Vector2.new(980, 640),
					to = target :: GuiObject,
					visual = itemVisual(item, c.slot),
					size = 80,
					endSize = 66,
					delay = 0.35 + (i - 1) * 0.15,
				})
			end
		end
		local labels = statLabels[slot]
		if labels and #plan > 0 then
			task.delay(0.35 + #plan * 0.15 + 0.4, function()
				if card and card.Parent and faces[slot] and cards[slot] == card then
					Rich.surge(card, faces[slot], 1, true) -- 装備が付いて強くなった
				end
				for key, label in labels do
					if label.Parent and before[key] ~= after[key] then
						Motion.countUp(label, before[key], after[key])
					end
				end
			end)
		end
	end

	-- 入れ替えと自動装備をまとめて戻す（D-266 ③）。外れて消えたリーダーの記録も戻す
	local function doUndo()
		local u = undo
		local view = Session.view
		if u == nil or view == nil or busy then
			return
		end
		undo = nil
		local adv = view.adventurers[u.uid]
		if adv then
			for _, s in { "weapon", "armor", "sub" } do
				local want = u.prevEquip[s]
				if adv.equipment[s] ~= want then
					if want and view.equipment[want] and view.equipment[want].equippedBy == nil then
						send({ type = "Equip", adventurerUid = u.uid, equipmentUid = want })
					elseif want == nil then
						send({ type = "Unequip", adventurerUid = u.uid, slot = s })
					end
				end
			end
		end
		local o = u.other
		if o then
			-- 元のパーティの隊列へ戻すと、押し出された人がこの隊列へ戻る（D-463 ①）
			send({ type = "SwapPartyMember", partyIndex = o[1], slot = o[2], adventurerUid = u.uid })
		else
			send({ type = "SetPartySlot", partyIndex = partyIndex, slot = u.slot, adventurerUid = u.prevUid })
		end
		for i, uid in Party.leadersToRestore(Session.view, u.leaders) do
			send({ type = "SetPartyLeader", partyIndex = i, adventurerUid = uid })
		end
		render()
	end

	-- パーティの中で隊列 from の人を隊列 to へ（to に人がいれば入れ替え、空きなら移る：D-284）。
	--   SetPartySlot は同じパーティの人なら1回で入れ替えるので、途中の状態はできない。
	--   from が空きで to に人がいるときは、to の人を from へ移す（タップで空きを先に選んだとき）。
	--   fromAt：持ち上げた顔が飛び立つ所（ドラッグなら落とした所）
	local function moveWithin(from: number, to: number, fromAt: Vector2?)
		local view = Session.view
		if view == nil or busy or from == to then
			render()
			return
		end
		local party = view.parties[partyIndex]
		local a, b = party.slots[from], party.slots[to]
		local advA, advB = view.adventurers[a], view.adventurers[b]
		if advA == nil and advB == nil then
			render()
			return
		end
		local atFrom = if cards[from] then Motion.center(cards[from]) else nil
		local atTo = if cards[to] then Motion.center(cards[to]) else nil
		pickSlot, pickAdv = nil, nil
		undo = nil -- Undo は控えから入れた直後だけ（D-266 ③）
		local r = if advA
			then send({ type = "SetPartySlot", partyIndex = partyIndex, slot = to, adventurerUid = a })
			else send({ type = "SetPartySlot", partyIndex = partyIndex, slot = from, adventurerUid = b })
		local ok = r ~= nil and r.ok
		landing[to] = ok and advA ~= nil
		landing[from] = ok and advB ~= nil
		render()
		landing = {}
		if not ok then
			return
		end
		-- 2人の顔が互いの隊列へ飛ぶ（D-269 ⑤ の Fly）
		if advA and cards[to] and (fromAt or atFrom) then
			Motion.fly({
				from = (fromAt or atFrom) :: Vector2,
				to = faces[to] or cards[to],
				visual = faceVisual(advA),
				size = 150,
				endSize = 150,
				duration = FLY,
			})
		end
		if advB and cards[from] and atTo then
			Motion.fly({
				from = atTo,
				to = faces[from] or cards[from],
				visual = faceVisual(advB),
				size = 150,
				endSize = 150,
				duration = FLY,
			})
		end
	end

	-- ドラッグ（控えのカードを隊列へ落とす。隊列のカードをほかの隊列へ落とす：D-265 ④・D-284）
	--   from：隊列から持ち上げたときのその隊列（控えからなら nil）
	--   input：押した入力（指は1本ごとに別の入力。指の終わりは UserInputService.InputEnded に来ないことがあるので、
	--   入力そのものの状態 UserInputState の変化で終わりを受け取る）
	type Drag = {
		uid: string,
		from: number?,
		start: Vector2,
		ghost: GuiObject?,
		moved: boolean,
		input: InputObject,
		conn: RBXScriptConnection?,
	}
	local drag: Drag? = nil
	local justDragged = false
	-- ドラッグ中か、ドラッグを終えた直後か（指を離した所のボタンの Activated を無視する）
	local function dragging(): boolean
		local d = drag
		return justDragged or (d ~= nil and d.moved)
	end
	local function dropSlotAt(pos: Vector2): number?
		local pg = (game:GetService("Players").LocalPlayer :: Player):FindFirstChildOfClass("PlayerGui")
		if pg == nil then
			return nil
		end
		for _, g in pg:GetGuiObjectsAtPosition(pos.X, pos.Y) do
			for slot, card in cards do
				if g == card or g:IsDescendantOf(card) then
					return slot
				end
			end
		end
		return nil
	end
	local function toCanvas(pos: Vector2): Vector2
		local scale = math.max(Root.frame.scale, 0.01)
		return (pos - Root.canvas.AbsolutePosition) / scale
	end
	local dragConns: { RBXScriptConnection } = {}
	table.insert(
		dragConns,
		UserInputService.InputChanged:Connect(function(input)
			local d = drag
			if d == nil then
				return
			end
			local t = input.UserInputType
			if t == Enum.UserInputType.Touch then
				if input ~= d.input then
					return -- ほかの指
				end
			elseif t ~= Enum.UserInputType.MouseMovement then
				return
			end
			local pos = Vector2.new(input.Position.X, input.Position.Y)
			if not d.moved and (pos - d.start).Magnitude >= DRAG_START then
				d.moved = true
				local adv = Session.view and Session.view.adventurers[d.uid]
				-- 持ち上げたカード：影を落とし、動かす向きに傾く
				local ghost: Frame = new("Frame", {
					Name = "DragGhost",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Size = UDim2.fromOffset(160, 160),
					BackgroundTransparency = 1,
					ZIndex = 905,
					Parent = Motion.layer(),
				})
				new("ImageLabel", {
					Name = "Shade",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.new(0.5, 10, 0.5, 22),
					Size = UDim2.fromScale(1.15, 1.3),
					BackgroundTransparency = 1,
					Image = Art.fx("orb") or "",
					ImageColor3 = Color3.new(0, 0, 0),
					ImageTransparency = 0.35,
					Parent = ghost,
				})
				if adv then
					local v = faceVisual(adv)
					v.ZIndex = 2
					v.Parent = ghost
				end
				local at = toCanvas(pos)
				ghost.Position = UDim2.fromOffset(at.X, at.Y)
				Motion.bump(ghost, 0.12)
				if not Motion.reduced() then
					local lastX, lean = at.X, 0
					local conn: RBXScriptConnection
					conn = RunService.RenderStepped:Connect(function(dt)
						if ghost.Parent == nil then
							conn:Disconnect()
							return
						end
						local x = ghost.Position.X.Offset
						local speed = (x - lastX) / math.max(dt, 1 / 240)
						lastX = x
						lean += (math.clamp(speed / 60, -16, 16) - lean) * (1 - math.exp(-12 * dt))
						ghost.Rotation = lean
					end)
				end
				d.ghost = ghost
				-- 隊列のカードが脈打って「ここに落とせる」を示す（持ち上げた隊列は除く）
				for slot in cards do
					if slot ~= d.from then
						beckon(slot)
					end
				end
				-- 持ち上げた隊列は、カードの置き場（溝）だけが残る
				local src = if d.from then faces[d.from] else nil
				if src then
					src.Visible = false
				end
			end
			if d.ghost then
				local c = toCanvas(pos)
				d.ghost.Position = UDim2.fromOffset(c.X, c.Y)
			end
		end)
	)
	-- ドラッグを終える。cancelled（指がスクロールなどに取られた）ときは落とさずに元へ戻す
	local function endDrag(d: Drag?, pos: Vector2?, cancelled: boolean?)
		if d == nil or drag ~= d then
			return -- もう終えた
		end
		drag = nil
		if d.conn then
			d.conn:Disconnect()
		end
		if d.ghost then
			d.ghost:Destroy()
		end
		if not d.moved then
			return
		end
		justDragged = true
		task.defer(function()
			justDragged = false
		end)
		pickAdv, pickSlot = nil, nil
		local slot = if pos and not cancelled then dropSlotAt(pos) else nil
		if slot and d.from then
			moveWithin(d.from, slot, toCanvas(pos :: Vector2)) -- パーティの中の入れ替え（D-284）
		elseif slot then
			swapIn(slot, d.uid)
		else
			render() -- 落とす所がない：脈打ち・薄くした顔を元に戻す
		end
	end
	-- ドラッグを始める（隊列のカード・控えのカードの InputBegan から）
	local function beginDrag(input: InputObject, uid: string, from: number?)
		endDrag(drag, nil, true) -- 前のドラッグが残っていたら片付ける
		local d: Drag = {
			uid = uid,
			from = from,
			start = Vector2.new(input.Position.X, input.Position.Y),
			moved = false,
			input = input,
			ghost = nil,
			conn = nil,
		}
		drag = d
		d.conn = input:GetPropertyChangedSignal("UserInputState"):Connect(function()
			local st = input.UserInputState
			if st == Enum.UserInputState.End then
				endDrag(d, Vector2.new(input.Position.X, input.Position.Y))
			elseif st == Enum.UserInputState.Cancel then
				endDrag(d, nil, true)
			end
		end)
	end
	-- マウスは UserInputService.InputEnded でも受け取る（入力の状態の変化と同じ終わり。二度目は endDrag が無視する）
	table.insert(
		dragConns,
		UserInputService.InputEnded:Connect(function(input)
			local d = drag
			if d == nil then
				return
			end
			local t = input.UserInputType
			if t == Enum.UserInputType.Touch and input ~= d.input then
				return -- ほかの指
			end
			if t ~= Enum.UserInputType.MouseButton1 and t ~= Enum.UserInputType.Touch then
				return
			end
			endDrag(d, Vector2.new(input.Position.X, input.Position.Y))
		end)
	)

	render = function()
		if closed then
			return -- 返事を待つ間に閉じられた（捨てたカードを付け直さない）
		end
		for _, stop in stops do
			stop()
		end
		stops = {}
		cards = {}
		statLabels = {}
		reserveCards = {}
		tabIcons = {}
		faces = {}
		for _, a in actors do
			a.detach() -- カードは作り直さず、新しい置き場へ付け替える
		end
		body:ClearAllChildren()
		local view = Session.view
		if view == nil then
			return
		end
		local party = view.parties[partyIndex]
		if party == nil or Party.isBusy(view, partyIndex) then
			api.close()
			return
		end
		local plan = AutoEquip.plan(view, partyIndex, master)
		if equipMode and #plan == 0 then
			equipMode = false
		end
		-- おまかせ編成（D-463 ②）：見せている間は、入れ替えた並びの見かけの状態でカードと控えの列を描く
		local bestSlots, bestPlan = Formation.preview(view, partyIndex, master)
		if bestMode and bestSlots == nil then
			bestMode = false
		end
		local realSlots = party.slots
		if bestMode and bestSlots then
			local parties = table.clone(view.parties)
			parties[partyIndex] = table.clone(party)
			parties[partyIndex].slots = bestSlots
			view = setmetatable({ parties = parties }, { __index = view }) :: any
			party = parties[partyIndex]
			plan = bestPlan
		end
		if newcomer ~= nil and (view.adventurers[newcomer] == nil or Party.find(view, newcomer) ~= nil) then
			newcomer = nil
		end

		-- 隊列のパネル（題の札＝リーダーの顔のアイコン＋画面のタイトル：D-264 ②・D-288。番号ではなく顔で見分ける）
		local panel, content = Components.panel({
			size = UDim2.new(1, -80, 0, PANEL_H),
			position = UDim2.fromOffset(40, band + 44),
			title = Words.title.editParty,
		})
		panel.Name = "Formation"
		panel.Parent = body
		local plaque = panel:FindFirstChild("TitlePlaque") :: Frame?
		-- パーティのタブがあるときは、タブの顔が今のパーティを示すので、題の札には顔を付けない（D-524）
		local showTabs = #view.parties >= 2 and not previewing()
		if plaque and showTabs then
			local tabs: Frame = new("Frame", {
				Name = "PartyTabs",
				AnchorPoint = Vector2.new(0, 1),
				Size = UDim2.fromOffset(0, TAB_H),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				ZIndex = 6,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						Padding = UDim.new(0, 8),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
				Parent = panel,
			})
			-- 題の札の右隣（札の幅は語の長さで変わる）
			local function place()
				local w = plaque.AbsoluteSize.X / math.max(Root.frame.scale, 0.01)
				tabs.Position = UDim2.fromOffset(plaque.Position.X.Offset + w + 16, TAB_SINK)
			end
			plaque:GetPropertyChangedSignal("AbsoluteSize"):Connect(place)
			place()
			for i = 1, #view.parties do
				local on = i == partyIndex
				local away = Party.isBusy(view, i)
				local tab = Components.skin("plate", {
					name = "Tab_Party" .. i,
					size = UDim2.fromOffset(TAB_W, TAB_H),
					button = true,
					material = if on then "on" elseif away then "well" else "tab",
				}) :: TextButton
				tab.LayoutOrder = i
				tab.ZIndex = 6
				tab.Parent = tabs
				local icon = PartyIcon.make(44)
				icon.AnchorPoint = Vector2.new(0.5, 0.5)
				icon.Position = UDim2.fromScale(0.5, 0.5)
				icon.ZIndex = 7
				icon.Parent = tab
				PartyIcon.set(icon, view, i, if away then PartyIcon.stateOf(HubState.status(view, i)) else nil)
				if away then
					tabIcons[i] = icon
				end
				tab.Activated:Connect(function()
					if busy or dragging() or i == partyIndex then
						return
					end
					if Party.isBusy(Session.view, i) then
						Motion.reason(tab, Words.reason.editOut)
						return
					end
					switchParty(i)
				end)
			end
		end
		if plaque then
			-- 札の中を横に並べる：顔のアイコン → タイトル（D-288）。
			-- 札には下地の部品があるので、並べるのは中の列（D-395：並べる枠に下地を置かない）
			local plaqueRow: Frame = new("Frame", {
				Name = "Row",
				Size = UDim2.fromOffset(0, plaque.Size.Y.Offset),
				AutomaticSize = Enum.AutomaticSize.X,
				BackgroundTransparency = 1,
				ZIndex = 9,
				[CHILDREN] = {
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
				},
			})
			for _, c in plaque:GetChildren() do
				if c:IsA("TextLabel") then
					c.LayoutOrder = 2
					c.Parent = plaqueRow
				end
			end
			plaqueRow.Parent = plaque
			if not showTabs then
				local icon = PartyIcon.make(40)
				icon.LayoutOrder = 1
				icon.ZIndex = 9
				icon.Parent = plaqueRow
				PartyIcon.set(icon, view, partyIndex)
			end
		end
		-- 右上：パーティの戦力（4人の合計：D-500）。差を見せている間は、決めたあとの値と増える分
		local snaps: { [number]: { before: any, after: any } } = {}
		local partyBefore, partyAfter = 0, 0
		for slot = 1, Party.SIZE do
			local a = view.adventurers[party.slots[slot]]
			if a then
				local before = Formulas.memberSnapshot(Party.memberDef(view, a, slot), master)
				local after = if previewing() then snapAfter(view, a, slot, plan) else before
				snaps[slot] = { before = before, after = after }
				partyAfter += Power.member(after, master.K)
			end
		end
		partyBefore = Power.party(Session.view, partyIndex, master)
		local powerPill, powerText = WarehouseCommon.powerPill(
			partyAfter,
			25,
			Words.partyPower,
			if previewing() then partyAfter - partyBefore else nil
		)
		powerPill.AnchorPoint = Vector2.new(1, 0.5)
		powerPill.Position = UDim2.new(1, -120, 0, 0) -- 右上の × （画面の右上の段）に重ねない
		powerPill.ZIndex = 6
		powerPill.Parent = panel
		if not previewing() then
			local from = shownPower
			shownPower = partyAfter
			if from and from ~= partyAfter then
				task.defer(function()
					if powerText.Parent then
						PowerUp.float(powerText, partyAfter - from)
						if partyAfter > from then
							Rich.embers(powerPill, 10)
						end
					end
				end)
			end
		end
		new("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			Padding = UDim.new(0, 16), -- カードどうしがくっついて見えないよう 10 → 16
			SortOrder = Enum.SortOrder.LayoutOrder,
			Parent = content,
		})
		-- 最大HP の棒の尺度：パーティで一番高い人が 3/4（宝箱 v3 と同じ表示用の倍率。Q6）
		local hpTop = 1
		for _, u in party.slots do
			local a = view.adventurers[u]
			if a then
				hpTop = math.max(hpTop, Formulas.memberSnapshot(Party.memberDef(view, a, 1), master).maxHp / 0.75)
			end
		end
		-- 被弾の割合（D-005 を入っている人だけで按分）。的の大きさと明るさにする（D-284）
		local shares = HitMark.shares(party.slots, master.K.hitWeights, Party.EMPTY)
		local topShare = HitMark.top(shares)
		local lowShare = topShare
		for _, v in shares do
			lowShare = math.min(lowShare, v)
		end
		local stock = AutoEquip.stock(view, master)
		local sizes: { [number]: number } = {}
		local bars: { GuiObject } = {} -- 開くときに伸びる棒
		local gears: { GuiObject } = {} -- 開くときにはまる装備
		local dealt: { GuiObject } = {} -- めくって見せるカード
		local used: { [string]: Rich.Actor } = {}
		for slot = 1, Party.SIZE do
			local uid = party.slots[slot]
			local adv = view.adventurers[uid]
			local selected = pickSlot == slot
			local card: TextButton = new("TextButton", {
				Name = "Card" .. slot,
				LayoutOrder = slot,
				Text = "",
				AutoButtonColor = false,
				Size = UDim2.new(0.25, -12, 1, 0),
				BackgroundTransparency = 1,
				[CHILDREN] = {
					Components.padding(10, 12, 10, 12),
				},
				Parent = content,
			})
			-- カード：細い真鍮の縁と一段明るい木（D-395）
			Components.backdrop(card, "card", { material = "card", grain = 0.55 })
			if selected or pickAdv ~= nil then
				-- 選んだ・入れられる隊列は琥珀の縁（部品の縁の上に重ねる）
				Components.corner(6).Parent = card
				Components.stroke(C.selAmber, if selected then 4 else 2).Parent = card
			end
			cards[slot] = card
			-- 職の色の光が、肖像のカードの後ろから木の面ににじむ
			if adv then
				new("ImageLabel", {
					Name = "Glow",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(FACE_W / 2, FACE_H / 2),
					Size = UDim2.fromOffset(250, 270),
					BackgroundTransparency = 1,
					Image = Art.fx("orb") or "",
					ImageColor3 = tintOf(adv),
					ImageTransparency = 0.72,
					ZIndex = 0,
					Parent = card,
				})
			end
			-- 肖像のカードと、その置き場（溝：D-395）。持ち上げると溝だけが残る
			local faceHolder = Components.skin("well", {
				name = "Face",
				anchor = Vector2.new(0.5, 0.5),
				position = UDim2.fromOffset(FACE_W / 2, FACE_H / 2),
				size = UDim2.fromOffset(FACE_W - 8, FACE_H - 10),
				material = "well",
			})
			faceHolder.Parent = card
			if adv then
				local face: Frame = new("Frame", {
					Name = "CardFace",
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(FACE_W / 2, FACE_H / 2),
					Size = UDim2.fromOffset(FACE_W, FACE_H),
					BackgroundTransparency = 1,
					ZIndex = 3,
					Parent = card,
				})
				faces[slot] = face
				local actor =
					Rich.card(face, adv.appearanceId, tintOf(adv), { common = true }, actors[uid], card :: GuiObject)
				if actor then
					actors[uid] = actor
					used[uid] = actor
				end
				if landing[slot] then
					Rich.slam(face, FLY)
				elseif shownUid[slot] ~= uid then
					table.insert(dealt, face)
				end
			else
				local t = Components.text({ text = "✚", size = 44, color = C.inkMid, font = Tokens.font.number })
				t.AutomaticSize = Enum.AutomaticSize.None
				t.Size = UDim2.fromScale(1, 1)
				t.ZIndex = 3
				t.Parent = faceHolder
			end
			shownUid[slot] = uid
			-- 控えを選んでいる：入れられる隊列が脈打つ。おまかせ編成では人が替わる隊列が脈打つ（D-463 ②）
			if pickAdv ~= nil or (bestMode and party.slots[slot] ~= realSlots[slot]) then
				beckon(slot)
			end
			-- 被弾の的（カードの下の縁。空いている隊列には出さない：D-284）
			local share = shares[slot]
			if adv and share then
				local d = HitMark.diameter(share, topShare)
				local mark = HitMark.make(d, if topShare > 0 then share / topShare else 0, markSize[slot])
				mark.Position = UDim2.new(0, 24, 1, -12) -- カードの縁にかからない高さ
				mark.Parent = card
				-- 一番狙われる・一番狙われない隊列には語を添える。押すと並べ方の1行（D-502）
				local word = if share == topShare and lowShare < topShare
					then Words.hitMost
					elseif share == lowShare and lowShare < topShare then Words.hitLeast
					else nil
				if word then
					local wt =
						Components.text({ text = word, size = 21, color = C.inkLight, font = Tokens.font.bodyStrong })
					wt.AnchorPoint = Vector2.new(0, 0.5)
					wt.Position = UDim2.new(0, 54, 1, -12)
					wt.ZIndex = 4
					wt.Parent = card
				end
				local tip: TextButton = new("TextButton", {
					Name = "HitTip",
					Text = "",
					AnchorPoint = Vector2.new(0, 0.5),
					Position = UDim2.new(0, 0, 1, -12),
					Size = UDim2.new(1, 0, 0, 44),
					BackgroundTransparency = 1,
					ZIndex = 6,
					Parent = card,
				})
				tip.Activated:Connect(function()
					Motion.reason(mark, Words.hint.highHpLeft)
				end)
				sizes[slot] = d
			end
			-- 隊列のカードを持ち上げて、ほかの隊列へ落とす（D-284。マウスと指）
			if adv then
				card.InputBegan:Connect(function(input)
					local t = input.UserInputType
					if
						(t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch)
						and not busy
						and not previewing()
					then
						beginDrag(input, adv.uid, slot)
					end
				end)
			end
			card.Activated:Connect(function()
				if previewing() or busy or dragging() then
					return
				end
				if pickAdv ~= nil then
					local a = pickAdv
					pickAdv = nil
					swapIn(slot, a)
					return
				end
				if pickSlot == nil then
					pickSlot = slot
					render()
				elseif pickSlot == slot then
					pickSlot = nil
					render()
				else
					-- 同じパーティ内の入れ替え（ドラッグと同じ。SetPartySlot は同じパーティの人なら入れ替える）
					moveWithin(pickSlot :: number, slot)
				end
			end)
			if adv then
				local job = master.jobs[adv.jobId]
				local info: Frame = new("Frame", {
					Name = "Info",
					Position = UDim2.fromOffset(FACE_W + 10, 0),
					Size = UDim2.new(1, -FACE_W - 10, 0, 96),
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", { Padding = UDim.new(0, 1), SortOrder = Enum.SortOrder.LayoutOrder }),
					},
					Parent = card,
				})
				local nm = Components.text({
					text = adv.name,
					size = 23,
					color = C.inkLight, -- 暗い木のカードの上（D-395）
					font = Tokens.font.display,
					xAlign = Enum.TextXAlignment.Left,
				})
				nm.LayoutOrder = 1
				nm.AutomaticSize = Enum.AutomaticSize.None
				nm.Size = UDim2.new(1, 0, 0, 28)
				nm.TextTruncate = Enum.TextTruncate.AtEnd
				nm.Parent = info
				local jt = WarehouseCommon.pill(
					if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
					if job then Loc.jobName(job) else adv.jobId,
					21,
					C.inkLight
				)
				jt.LayoutOrder = 2
				jt.Parent = info
				local lv = Components.text({
					text = "",
					size = 21,
					color = C.inkLight,
					font = Tokens.font.number,
					xAlign = Enum.TextXAlignment.Left,
				})
				-- Lv と転生の回数。転生していなければ Lv だけ。回数には語を添える（「⟳ 0」では分からない：D-264 ②）
				local rebirths = adv.rebirthCount or 0
				Components.setParts(
					lv,
					if rebirths > 0
						then { Loc.lv(adv.level), I.rebirth, Loc.fmt(Words.rebirthCount, rebirths) }
						else { Loc.lv(adv.level) }
				)
				lv.LayoutOrder = 3
				lv.Parent = info
				-- ATK・DEF・MDEF（語つき。自動装備の差は ▲▼）
				local before, after = snaps[slot].before, snaps[slot].after
				-- 戦力（D-500）：肖像のカードの右、名前の並びの下。差を見せている間は増える分も
				local pw = Power.member(after, master.K)
				local pp, pt = WarehouseCommon.powerPill(
					pw,
					23,
					nil,
					if previewing() then pw - Power.member(before, master.K) else nil
				)
				pp.Position = UDim2.fromOffset(FACE_W + 10, 96)
				pp.Parent = card
				-- 戦力が前より上がった隊列：縁を光が走り、数字が数え上がる
				if not previewing() then
					local was = shownMember[uid]
					shownMember[uid] = pw
					if was and pw > was and not landing[slot] then
						task.defer(function()
							if pt.Parent and faces[slot] then
								Rich.surge(card, faces[slot], 1, true)
								local goal = HubState.formatNumber(pw)
								for _, d in pp:GetDescendants() do
									if d:IsA("TextLabel") and d.Text == goal then
										Motion.countUp(d, was, pw, { float = false, format = HubState.formatNumber })
										break
									end
								end
							end
						end)
					end
				end
				local stats: Frame = new("Frame", {
					Name = "Stats",
					Position = UDim2.fromOffset(0, 140),
					Size = UDim2.new(1, 0, 0, 52),
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							Padding = UDim.new(0, 6), -- 札どうしの間（4 ではくっついて見えた）
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = card,
				})
				statLabels[slot] = {}
				-- 3つの暗い凹み。上に語（ATK・DEF・MDEF）、下に数字（数字は暗い凹み：Guild UI 配色の決まり ⑦）
				local function stat(order: number, key: string)
					local b, a = before[key], after[key]
					local mark = if a > b then "▲" elseif a < b then "▼" else ""
					local well = Components.skin("well", {
						name = "Stat_" .. key,
						size = UDim2.new(1 / 3, -4, 1, 0),
						material = "well",
					}) -- 数字の下地は溝（D-395）
					well.LayoutOrder = order
					well.Parent = stats
					local w = Components.text({
						text = STAT_WORD[key],
						size = 21,
						color = C.bronzeHi,
						font = Tokens.font.number,
					})
					w.AutomaticSize = Enum.AutomaticSize.None
					w.Position = UDim2.fromOffset(0, 2)
					w.Size = UDim2.new(1, 0, 0, 24)
					w.ZIndex = 3
					w.Parent = well
					local n = Components.text({
						text = tostring(a) .. mark,
						size = 21,
						color = if a > b then C.upDark elseif a < b then C.warnDark else C.inkLight,
						font = Tokens.font.number,
					})
					n.AutomaticSize = Enum.AutomaticSize.None
					n.Position = UDim2.fromOffset(0, 26)
					n.Size = UDim2.new(1, 0, 0, 26)
					n.ZIndex = 3
					n.Parent = well
					statLabels[slot][key] = n
				end
				stat(1, "atk")
				stat(2, "pdef")
				stat(3, "mdef")
				-- 最大HP の棒（語と数字は棒の中）。棒の溝は溝の部品（D-395）
				local hpTrack = Components.skin("well", {
					name = "HP",
					position = UDim2.fromOffset(30, 196),
					size = UDim2.new(1, -30, 0, 30),
					material = "well",
				})
				hpTrack.Parent = card
				local ht = Components.text({ text = I.hp, size = 21, color = C.statHp, font = Tokens.font.number })
				ht.Position = UDim2.fromOffset(0, 198)
				ht.Parent = card
				local value: Frame = new("Frame", {
					Name = "Value", -- 部品の面（Fill）と名前を分ける
					Position = UDim2.fromOffset(2, 2),
					Size = UDim2.new(math.clamp(after.maxHp / hpTop, 0, 1), -4, 1, -4),
					BackgroundColor3 = C.barFill,
					ZIndex = 3,
					[CHILDREN] = {
						Components.corner(6),
						-- 上が明るい金属の棒
						new("UIGradient", {
							Rotation = 90,
							Color = ColorSequence.new({
								ColorSequenceKeypoint.new(0, Color3.new(1, 1, 1)),
								ColorSequenceKeypoint.new(0.45, Color3.fromRGB(236, 224, 206)),
								ColorSequenceKeypoint.new(1, Color3.fromRGB(176, 150, 122)),
							}),
						}),
					},
					Parent = hpTrack,
				})
				table.insert(bars, value)
				local hn = Components.text({
					text = Loc.key("UI.PartyMenu.hpValue", "HP {1}", { tostring(after.maxHp) }),
					size = 23,
					color = C.inkWhite,
					font = Tokens.font.number,
					stroke = true,
				})
				hn.AnchorPoint = Vector2.new(0.5, 0.5)
				hn.Position = UDim2.fromScale(0.5, 0.5)
				hn.ZIndex = 4
				hn.Parent = hpTrack
				-- 装備の枠3つ（押すと S-42）
				local eqRow: Frame = new("Frame", {
					Name = "Equipment",
					Position = UDim2.fromOffset(0, 230),
					Size = UDim2.new(1, 0, 0, 60),
					BackgroundTransparency = 1,
					[CHILDREN] = {
						new("UIListLayout", {
							FillDirection = Enum.FillDirection.Horizontal,
							Padding = UDim.new(0, 4), -- 自動装備のボタンも入れて4つ並ぶ（D-501）
							SortOrder = Enum.SortOrder.LayoutOrder,
						}),
					},
					Parent = card,
				})
				for k, s in { "weapon", "armor", "sub" } do
					local itemUid = adv.equipment[s]
					local item = if itemUid then view.equipment[itemUid] else nil
					local changing = false
					if previewing() then
						for _, c in plan do
							if c.advUid == adv.uid and c.slot == s then
								changing = true
							end
						end
					end
					-- 品のマスはカード、空きのマスは溝（D-395）。枠の記号は子の文字に置く（下地の部品より上に出すため）
					local b = Components.skin(if item then "card" else "well", {
						name = "Slot_" .. s,
						size = UDim2.fromOffset(60, 60),
						button = true,
						material = if item then "card" else "well",
						grain = if item then 0.55 else nil,
					}) :: TextButton
					b.LayoutOrder = k
					if changing or item then
						-- レアリティ（付け替わる枠は緑）の縁は部品の縁の上に重ねる
						Components.corner(10).Parent = b
						local edge =
							Components.stroke(if changing then C.okGreen else ChestCommon.rarityColor(item.rarity), 3)
						Rich.metal(edge)
						edge.Parent = b
					end
					b.Parent = eqRow
					local pic = Art.put(b, Art.equip(item), { inset = 6, zIndex = 3 })
					if pic then
						table.insert(gears, pic)
						-- 付け替わった品は、枠に打ち込まれる
						local gearKey = uid .. s
						if not previewing() then
							local was = shownGear[gearKey]
							shownGear[gearKey] = itemUid
							if was and was ~= itemUid and entered then
								Rich.seat(pic, 0.05 * k, true)
							end
						end
					end
					if not pic then
						local g = Components.text({
							text = Components.plain(I[s]),
							size = 28,
							color = if item then C.inkLight else C.ch45,
							font = Tokens.font.number,
						})
						g.AutomaticSize = Enum.AutomaticSize.None
						g.Size = UDim2.fromScale(1, 1)
						g.ZIndex = 3
						g.Parent = b
					end
					b.Activated:Connect(function()
						if not previewing() and pickSlot == nil and pickAdv == nil and not dragging() then
							api.open("EquipSelect", { uid = adv.uid, slot = s })
						end
					end)
				end
				-- その人だけの自動装備（D-501）。上がる品がなくても押せて理由を出す
				if not previewing() then
					local can = next((AutoEquip.choose(view, adv, stock, {}, master))) ~= nil
					local ab = Components.skin("pill", {
						name = "AutoOne",
						size = UDim2.fromOffset(60, 60),
						button = true,
						material = if can then "on" else "tag",
						height = 60,
					}) :: TextButton
					ab.LayoutOrder = 4
					ab.Parent = eqRow
					local ink = if can then C.inkDark else C.ch45
					local ai = Components.text({ text = AUTO_ICON, size = 23, color = ink, font = Tokens.font.number })
					ai.AnchorPoint = Vector2.new(0.5, 0)
					ai.Position = UDim2.new(0.5, 0, 0, 4)
					ai.ZIndex = 3
					ai.Parent = ab
					local aw =
						Components.text({ text = Words.auto, size = 21, color = ink, font = Tokens.font.bodyStrong })
					aw.AnchorPoint = Vector2.new(0.5, 1)
					aw.Position = UDim2.new(0.5, 0, 1, -9) -- 丸の下の細い所にかからないよう
					aw.ZIndex = 3
					aw.Parent = ab
					ab.Activated:Connect(function()
						if busy or dragging() then
							return
						end
						if not can then
							Motion.reason(ab, Words.reason.noBetterGear)
							return
						end
						undo, pickSlot, pickAdv = nil, nil, nil
						sendEquip({ type = "AutoEquip", partyIndex = partyIndex, adventurerUid = adv.uid })
						render()
					end)
				end
			end
		end

		markSize = sizes
		for uid, a in actors do
			if used[uid] == nil then
				a.destroy() -- このパーティから外れた人
			end
		end
		actors = used

		-- 控えの列（常に出す：D-265 ④）
		local reserve: Frame = new("Frame", {
			Name = "Reserve",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 40, 1, -12),
			Size = UDim2.fromOffset(RESERVE_W, 118),
			BackgroundColor3 = C.ch10,
			[CHILDREN] = { Components.corner(12), Components.padding(17, 18, 17, 18) }, -- 窓の縁（14）の内側に上下そろえて収める
			Parent = body,
		})
		Components.backdrop(reserve, "frame", { material = "wood", grain = 0.45 }) -- 暗い木の窓（D-395）
		-- 題は窓の上の外へ（窓の縁は太いので、内側の余白に置くと縁に重なる：D-395）
		local ribbon = Components.text({
			text = "Reserve",
			size = 21,
			color = C.bronzeHi,
			font = Tokens.font.display,
			stroke = true,
		})
		ribbon.AnchorPoint = Vector2.new(0, 1)
		ribbon.Position = UDim2.fromOffset(4, -21) -- 余白の上が 30 → 17 になったぶん下げて、窓の上の外の同じ位置に
		ribbon.Parent = reserve
		if newcomer ~= nil then
			-- 初めての人がいるときだけ1行の案内（D-264 ④）
			local hint = Components.text({
				text = Words.hint.dragReserve,
				size = 21,
				color = C.inkWhite,
				font = Tokens.font.body,
				stroke = true,
			})
			hint.AnchorPoint = Vector2.new(0, 1)
			hint.Position = UDim2.fromOffset(110, -21)
			hint.Parent = reserve
		end
		local scroll: ScrollingFrame = new("ScrollingFrame", {
			Name = "List",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			BorderSizePixel = 0,
			ScrollBarThickness = 4,
			CanvasSize = UDim2.new(),
			AutomaticCanvasSize = Enum.AutomaticSize.X,
			ScrollingDirection = Enum.ScrollingDirection.X,
			[CHILDREN] = {
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 8),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
			Parent = reserve,
		})
		-- 隊列を先に選んでいるときだけ、左端に「外す」
		if pickSlot ~= nil then
			-- 空きにする所は溝（D-395）。記号は子の文字に置く
			local empty = Components.skin("well", {
				name = "LeaveEmpty",
				size = UDim2.fromOffset(66, 66),
				button = true,
				material = "well",
			}) :: TextButton
			empty.LayoutOrder = 0
			local ring = Components.text({ text = "○", size = 28, color = C.inkLight, font = Tokens.font.number })
			ring.AutomaticSize = Enum.AutomaticSize.None
			ring.Size = UDim2.fromScale(1, 1)
			ring.ZIndex = 3
			ring.Parent = empty
			empty.Parent = scroll
			empty.Activated:Connect(function()
				if not busy and pickSlot then
					local s = pickSlot
					pickSlot = nil
					undo = nil
					send({ type = "SetPartySlot", partyIndex = partyIndex, slot = s, adventurerUid = Party.EMPTY })
					render()
				end
			end)
		end
		local others = {}
		for uid, a in view.adventurers do
			local p = Party.find(view, uid)
			if p ~= partyIndex then
				table.insert(others, { uid = uid, adv = a, p = p })
			end
		end
		table.sort(others, function(x, y)
			if (x.uid == newcomer) ~= (y.uid == newcomer) then
				return x.uid == newcomer -- 新しく来た人は先頭
			end
			if (x.p == nil) ~= (y.p == nil) then
				return x.p == nil
			end
			if x.adv.level ~= y.adv.level then
				return x.adv.level > y.adv.level
			end
			return x.uid < y.uid
		end)
		-- タブで替えるとすぐ見えるので、ほかのパーティの人から
		local ids = {}
		for _, away in { true, false } do
			for _, o in others do
				if (o.p ~= nil) == away then
					table.insert(ids, o.adv.appearanceId)
				end
			end
		end
		Rich.warmCards(ids) -- 隊列へ入れたときのカードの絵を先に読む
		for i, o in others do
			local free = o.p == nil
			-- 入れられる人：控えの人と、待機中のほかのパーティの人（D-463 ①）。冒険中のパーティの人は沈めたまま
			local usable = free or not Party.isBusy(view, o.p :: number)
			local lit = o.uid == newcomer or o.uid == pickAdv
			local rc: TextButton = new("TextButton", {
				Name = "Adv_" .. o.uid,
				LayoutOrder = i,
				Text = "",
				AutoButtonColor = false,
				Active = true,
				Size = UDim2.fromOffset(176, 76),
				BackgroundTransparency = 1,
				Parent = scroll,
			})
			-- 入れられる人はカード、ほかのパーティの人は沈めた溝（D-395）
			Components.backdrop(
				rc,
				"card",
				{ material = if usable then "card" else "well", grain = if usable then 0.55 else nil }
			)
			if lit then
				-- 新しく来た人・選んだ人は琥珀の縁（部品の縁の上に重ねる）
				Components.corner(12).Parent = rc
				Components.stroke(C.selAmber, 4).Parent = rc
			end
			reserveCards[o.uid] = rc
			-- 肖像は小さなカード（枠は共通の真鍮）。入れられない人は暗く沈める
			local mini = Rich.flatCard(o.adv.appearanceId, tintOf(o.adv))
			mini.Name = "Face"
			mini.Position = UDim2.fromOffset(1, 0)
			mini.Size = UDim2.fromOffset(76, 76)
			mini.ZIndex = 2
			mini.Parent = rc
			if not usable then
				for _, d in mini:GetDescendants() do
					if d:IsA("ImageLabel") then
						d.ImageColor3 = d.ImageColor3:Lerp(Color3.new(0, 0, 0), 0.55)
					elseif d:IsA("Frame") and d.Name == "Plate" then
						d.BackgroundColor3 = Color3.fromRGB(110, 110, 110)
					end
				end
			end
			local job = master.jobs[o.adv.jobId]
			local nm = Components.text({
				text = o.adv.name,
				size = 21,
				color = C.inkLight,
				font = Tokens.font.display,
				xAlign = Enum.TextXAlignment.Left,
			})
			nm.AutomaticSize = Enum.AutomaticSize.None
			nm.Position = UDim2.fromOffset(78, 8)
			nm.Size = UDim2.fromOffset(94, 26)
			nm.TextTruncate = Enum.TextTruncate.AtEnd
			nm.TextTransparency = if usable then 0 else 0.5
			nm.Parent = rc
			local sub = Components.text({
				text = "",
				size = 21,
				color = C.inkLight,
				font = Tokens.font.number,
				xAlign = Enum.TextXAlignment.Left,
			})
			sub.Position = UDim2.fromOffset(78, 40)
			Components.setParts(
				sub,
				if free
					then {
						if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
						Loc.lv(o.adv.level, "tight"),
					}
					else {} -- ほかのパーティの人はそのパーティのリーダーの顔（下：D-288）
			)
			sub.TextTransparency = if free then 0 else 0.5
			sub.Parent = rc
			if not free then
				local pi = PartyIcon.make(30)
				pi.Name = "OtherParty"
				pi.Position = UDim2.fromOffset(78, 38)
				pi.BackgroundTransparency = if usable then 0 else 0.3
				pi.Parent = rc
				PartyIcon.set(pi, view, o.p :: number)
			end
			if o.uid == newcomer then
				new("TextLabel", {
					Name = "New",
					Text = "NEW",
					TextSize = 21,
					FontFace = Tokens.font.number,
					TextColor3 = C.inkDark,
					BackgroundColor3 = C.okGreen,
					Position = UDim2.fromOffset(-6, -8),
					Size = UDim2.fromOffset(60, 28),
					ZIndex = 5,
					[CHILDREN] = { Components.corner(12) },
					Parent = rc,
				})
				if pickAdv == nil then
					table.insert(stops, Motion.pulse(rc))
				end
			elseif usable and pickSlot ~= nil then
				table.insert(stops, Motion.pulse(rc)) -- 隊列を選んでいる：入れられる控えが脈打つ
			end
			if not usable then
				rc.Activated:Connect(function()
					Motion.reason(rc, Words.reason.editOut) -- 冒険中のパーティの人は入れられない（D-463 ①）
				end)
			else
				rc.InputBegan:Connect(function(input)
					local t = input.UserInputType
					if
						(t == Enum.UserInputType.MouseButton1 or t == Enum.UserInputType.Touch)
						and not busy
						and not previewing()
					then
						beginDrag(input, o.uid, nil)
					end
				end)
				rc.Activated:Connect(function()
					if busy or previewing() or dragging() then
						return
					end
					if pickSlot ~= nil then
						local s = pickSlot
						pickSlot = nil
						swapIn(s, o.uid)
						return
					end
					-- 空きがあればそこへ入れ、なければこの人を選んで隊列を待つ
					local emptySlot = table.find(party.slots, Party.EMPTY)
					if emptySlot then
						swapIn(emptySlot, o.uid)
					else
						pickAdv = if pickAdv == o.uid then nil else o.uid
						render()
					end
				end)
			end
		end

		-- 右下：Undo（茶）・自動装備（茶）・行き先（金）。自動装備の差を見せている間は Cancel（茶）と Equip（金）
		local actions = Screen.actionRow(body)
		local main: GuiObject? = nil
		if previewing() then
			local cancel = Components.button({
				kind = "brown",
				width = 180,
				height = 66,
				label = Words.cancel,
				name = "Cancel",
				glyph = "Y",
				onClick = function()
					equipMode, bestMode = false, false
					render()
				end,
			})
			cancel.LayoutOrder = 1
			cancel.Parent = actions
			local forming = bestMode
			local equip = Components.button({
				kind = "gold",
				width = 260,
				icon = if forming then "@party" else "@slot_weapon", -- Equip＝武器の枠（D-256）・Form＝パーティ（D-463 ②）
				label = if forming then Words.form else Words.equip,
				name = if forming then "Form" else "Equip",
				glyph = "A",
				onClick = function()
					if busy then
						return
					end
					undo = nil
					if forming then
						sendEquip({ type = "FormBestParty", partyIndex = partyIndex })
					else
						sendEquip({ type = "AutoEquip", partyIndex = partyIndex })
					end
					equipMode, bestMode = false, false
					render()
				end,
			})
			equip.LayoutOrder = 2
			equip.Parent = actions
		else
			if undo ~= nil then
				local u = Components.button({
					kind = "brown",
					width = 140,
					height = 66,
					icon = "@back",
					label = Words.undo,
					name = "Undo",
					glyph = "Y",
					onClick = doUndo,
				})
				u.LayoutOrder = 0
				u.Parent = actions
			end
			if undo == nil then
				-- おまかせ編成（D-463 ②）。変わらなくても押せて理由を出す。Undo が出ている間は出さない（右下の幅）
				local bestBtn = Components.button({
					kind = if bestSlots then "brown" else "disabled",
					width = 200,
					height = 66,
					icon = "@party",
					label = Words.bestParty,
					name = "BestParty",
					glyph = "Y",
					reason = Words.reason.alreadyBest,
					onClick = function()
						if bestSlots and not busy then
							pickSlot, pickAdv = nil, nil
							bestMode = true
							render()
						end
					end,
				})
				bestBtn.LayoutOrder = 0
				bestBtn.Parent = actions
			end
			local auto = Components.button({
				kind = if #plan > 0 then "brown" else "disabled",
				width = 200,
				height = 66,
				icon = AUTO_ICON,
				label = Words.autoEquip,
				name = "AutoEquip",
				glyph = "X",
				reason = Words.reason.noBetterGear, -- 付け替えがなくても押せて理由を出す（D-266 ④）
				onClick = function()
					if #plan > 0 then
						equipMode = true
						render()
					end
				end,
			})
			auto.LayoutOrder = 1
			auto.Parent = actions
			if #plan > 0 then
				-- より良い装備があるときは緑の ▲（D-216）
				new("TextLabel", {
					Name = "Better",
					Text = "▲",
					TextSize = 18,
					FontFace = Tokens.font.number,
					TextColor3 = C.inkDark,
					BackgroundColor3 = C.okGreen,
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = UDim2.fromOffset(4, 4),
					Size = UDim2.fromOffset(30, 30),
					ZIndex = 5,
					[CHILDREN] = { Components.corner(15) },
					Parent = auto,
				})
			end
			local dest = Components.button({
				kind = "gold",
				width = 220,
				icon = "▶",
				label = Words.go,
				name = "Go",
				glyph = "A",
				onClick = function()
					-- 行けるダンジョンの一覧の窓（パーティの面の Go と同じ：D-282）。選ぶとこのパーティで出発する
					api.open("DungeonPick", { partyIndex = partyIndex })
				end,
			})
			dest.LayoutOrder = 2
			dest.Parent = actions
			main = dest
			Guide.mark(dest, Guide.is("go"), 18, true) -- チュートリアルの再挑戦の章：4人そろった編成の Go（D-372 ②）
		end

		-- 開く動き（最初の1回）。そのあとは、人が替わった隊列のカードだけをめくる
		if not entered then
			entered = true
			Rich.enter({
				right = panel,
				rows = { reserve, actions },
				bars = bars,
				wells = gears,
				cards = dealt,
				main = main,
			})
		else
			for i, face in dealt do
				Rich.deal(face, (i - 1) * 0.07)
			end
		end
	end

	render()
	-- 冒険中のパーティの印（移動中 → 探索中 → 帰り道）は時刻で変わるので、開いている間は毎秒そろえる
	local ticking = task.spawn(function()
		while true do
			task.wait(1)
			local view = Session.view
			if view then
				for i, icon in tabIcons do
					if Party.isBusy(view, i) then
						PartyIcon.set(icon, view, i, PartyIcon.stateOf(HubState.status(view, i)))
					end
				end
			end
		end
	end)
	local conn = Session.changed:connect(function()
		if not busy and drag == nil then
			-- 装備を選ぶ画面が上にある間は描かず、戻ったときに描く（強くなった瞬間を、見えないうちに終わらせない）
			if Nav.topId() == "EquipSelect" then
				stale = true
			else
				render()
			end
		end
	end)
	local back = Nav.changed:connect(function(id)
		if id == "PartyMenu" and stale and not busy then
			stale = false
			render()
		end
	end)
	return {
		frame = frame,
		scrim = 1,
		destroy = function()
			closed = true
			conn.disconnect()
			back.disconnect()
			task.cancel(ticking)
			for _, a in actors do
				a.destroy()
			end
			local d = drag
			if d then
				drag = nil
				if d.conn then
					d.conn:Disconnect()
				end
				if d.ghost then
					d.ghost:Destroy()
				end
			end
			for _, c in dragConns do
				c:Disconnect()
			end
			for _, stop in stops do
				stop()
			end
		end,
	}
end

Nav.register("PartyMenu", build)

return {}
