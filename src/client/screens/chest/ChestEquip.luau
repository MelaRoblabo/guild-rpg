--!strict
-- S-31f だれに付けるか（D-351）。開封の画面の詳細で Equip を押すと開く。
--   付けられる冒険者（探索中でない）を、強くなる差の大きい順に並べる。行は 顔・名前・職業と Lv・付けたあとの変化（ATK 42 → 92）。
--   行を押すとその人に付け、品の絵が顔へ飛んで閉じる（D-265 ⑤）。付けられる人がいなければ理由の1行。
--   params = { itemUid, onDone? }

local ChestCommon = require("./ChestCommon")
local Components = require("../../ui/Components")
local Create = require("../../ui/Create")
local Art = require("../../ui/Art")
local EquipChoice = require("../../adventurers/EquipChoice")
local Formulas = require("@game/ReplicatedStorage/Core/Formulas")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Party = require("@game/ReplicatedStorage/Core/Party")
local Motion = require("../../ui/Motion")
local Nav = require("../../ui/Nav")
local Portrait = require("../../ui/Portrait")
local Session = require("../../Session")
local Tokens = require("../../ui/Tokens")
local Guide = require("../../hub/Guide")
local Words = require("../../ui/Words")
local WarehouseCommon = require("../warehouse/WarehouseCommon")
local master = require("../../Master")
local Loc = require("../../ui/Loc")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local deps = {
	value = Formulas.bulkSellValue,
	canEquip = Inventory.canEquip,
	equipMult = Formulas.equipMult,
	expPct = Formulas.equipExpPct,
	memberDef = Party.memberDef,
	snapshot = Formulas.memberSnapshot,
}

-- 変化の語（意味の決まらない数字に語：D-264 ②）
local KEY_WORD = {
	atk = "ATK",
	pdef = "P.DEF",
	mdef = "M.DEF",
	maxHp = "HP",
	mag = "MAG",
	agi = "AGI",
	dex = "DEX",
}

local function changeText(changes: { any }): (string, Color3)
	local parts = {}
	local up = false
	local down = false
	for _, c in changes do
		local w = KEY_WORD[c.key]
		if w and #parts < 2 then
			table.insert(parts, string.format("%s %d → %d", w, c.before, c.after))
			if c.after > c.before then
				up = true
			elseif c.after < c.before then
				down = true
			end
		end
	end
	-- 行は暗いカードの部品なので、暗い面の上の色（upDark・warnDark・明るい字：D-395）
	if #parts == 0 then
		return "±0", C.ch45
	end
	return table.concat(parts, "   "),
		if up and not down then C.upDark elseif down and not up then C.warnDark else C.inkLight
end

local function build(params: any?, api: Nav.Api): Nav.Built
	local p = params :: any
	local view = Session.view
	local item = view and view.equipment[p.itemUid]
	local frame: Frame = new("Frame", {
		Name = "ChestEquip",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	})
	local function done()
		api.close()
		if p.onDone then
			p.onDone()
		end
	end
	if item == nil then
		task.defer(done)
		return { frame = frame }
	end
	local panel, content = Components.panel({
		size = UDim2.fromOffset(680, 470),
		position = UDim2.fromScale(0.5, 0.5),
		anchor = Vector2.new(0.5, 0.5),
		title = { "@slot_" .. master.equipmentBases[item.baseId].slot, WarehouseCommon.fullName(item) },
	})
	panel.Name = "Panel"
	panel.Parent = frame
	local close = Components.closeButton(done)
	close.AnchorPoint = Vector2.new(0.5, 0.5)
	close.Position = UDim2.new(1, -12, 0, 12)
	close.ZIndex = 20
	close.Parent = panel

	-- 付けられる人（探索中でない）と、付けたあとの変化
	local slot = master.equipmentBases[item.baseId].slot
	local rows = {}
	for uid, adv in view.adventurers do
		if Inventory.canEquip(adv.jobId, item.baseId, master) and not Party.isAdventurerBusy(view, uid) then
			local curUid = adv.equipment[slot]
			local cur = if curUid then view.equipment[curUid] else nil
			local d, ratio = EquipChoice.delta(item, cur, master, deps)
			local changes = EquipChoice.compare(view, adv, slot, item.uid, master, deps)
			table.insert(rows, { uid = uid, adv = adv, delta = if ratio then ratio - 1 else d, changes = changes })
		end
	end
	table.sort(rows, function(a, b)
		if a.delta ~= b.delta then
			return a.delta > b.delta
		end
		return a.uid < b.uid
	end)

	if #rows == 0 then
		local none = Components.text({
			text = Words.reason.equipOut,
			size = 23,
			color = C.inkMid,
			font = Tokens.font.bodyStrong,
		})
		none.AnchorPoint = Vector2.new(0.5, 0.5)
		none.Position = UDim2.fromScale(0.5, 0.5)
		none.Parent = content
		return { frame = frame, scrim = 0.6 }
	end

	local scroll: ScrollingFrame = new("ScrollingFrame", {
		Name = "List",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 4,
		CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		[CHILDREN] = {
			new("UIListLayout", { Padding = UDim.new(0, 8), SortOrder = Enum.SortOrder.LayoutOrder }),
		},
		Parent = content,
	})
	local busy = false
	for i, r in rows do
		-- 行はカードの部品（D-395）。強くなる人の行は緑の細い輪で残す（色の意味を消さない）
		local row = Components.skin("card", {
			name = "Adv_" .. r.uid,
			button = true,
			size = UDim2.new(1, -8, 0, 84),
			material = "card",
			grain = 0.55,
		}) :: TextButton
		row.LayoutOrder = i
		row.Parent = scroll
		if r.delta > 0 then
			ChestCommon.ring(row, C.okGreen, 3)
		end
		-- 顔はくぼみの部品。肖像は溝の面の中（溝の影が肖像にかかる）
		local face, faceFill = Components.skin("well", {
			name = "Face",
			position = UDim2.fromOffset(8, 8),
			size = UDim2.fromOffset(68, 68),
			material = "well",
		})
		face.ZIndex = 3
		face.Parent = row
		Portrait.fill(faceFill, r.adv.appearanceId)
		local nm = Components.text({
			text = r.adv.name,
			size = 23,
			color = C.inkLight,
			font = Tokens.font.display,
			xAlign = Enum.TextXAlignment.Left,
		})
		nm.Position = UDim2.fromOffset(90, 10)
		nm.ZIndex = 3
		nm.Parent = row
		local lv = Components.text({
			text = "",
			size = 20,
			color = C.inkLight,
			font = Tokens.font.number,
			xAlign = Enum.TextXAlignment.Left,
		})
		local job = master.jobs[r.adv.jobId]
		Components.setParts(lv, {
			if job and job.attackType == "magic" then "@job_magic" else "@job_physical",
			if job then Loc.jobName(job) else "",
			Loc.lv(r.adv.level, "tight"),
		})
		lv.Position = UDim2.fromOffset(90, 46)
		lv.ZIndex = 3
		lv.Parent = row
		local txt, col = changeText(r.changes)
		local d = Components.text({ text = txt, size = 23, color = col, font = Tokens.font.number })
		d.AnchorPoint = Vector2.new(1, 0.5)
		d.Position = UDim2.new(1, -16, 0.5, 0)
		d.ZIndex = 3
		d.Parent = row
		if i == 1 and r.delta > 0 and Guide.is("equip") then
			Guide.mark(row, true, 18, true) -- 初回の誘導：Equip（D-244 ①・D-246 ①）
		end
		row.Activated:Connect(function()
			if busy then
				return
			end
			busy = true
			local res = Session.sendAndWait({ type = "Equip", adventurerUid = r.uid, equipmentUid = item.uid })
			busy = false
			if not (res and res.ok) then
				return
			end
			Guide.done("equip")
			local vis: Frame = new("Frame", {
				BackgroundColor3 = C.ch13,
				[CHILDREN] = {
					Components.corner(14),
					Components.stroke(ChestCommon.rarityColor(item.rarity), 3),
				},
			})
			Art.put(vis, Art.equip(item), { inset = 6 })
			Motion.fly({
				from = Vector2.new(Motion.center(panel).X, Motion.center(panel).Y - 200),
				to = Motion.center(face),
				visual = vis,
				size = 96,
				endSize = 56,
				onArrive = function()
					Motion.bump(face, 0.2)
					task.delay(0.35, done)
				end,
			})
		end)
	end

	return { frame = frame, scrim = 0.6 }
end

Nav.register("ChestEquip", build)

return {}
