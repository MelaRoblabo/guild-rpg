--!strict
-- 管理者モードの道具（D-306）。左上の Roblox のメニューの横に ⚙ のボタンを出し、押すと Admin の面を開く。
--   - ボタンを出すのは、サーバーが管理者と答えたときだけ（Remotes.Admin の hello）。判定はサーバーだけで行い、
--     ここでは何も決めない（ボタンを無理に出しても、サーバーが毎回拒む）。
--   - 面：所持金の編集・マップイベント（レイドボス・レアダンジョン）を出す・転生と転職の確かめ・開封演出の確認・自分のデータの初期化（2回押し）。
--   - 開封演出の確認（D-321・D-147 ④）：段を選んで、倉庫の品1つで演出を再生する。この端末だけで動き、サーバーには何も送らない。
--     FX List は、開封の画面の宝箱のマスと同じ形の見本を真ん中に出し、一覧の段（D-363）の動きを再生する。
--     FX Back は、見本の報酬でログインのまとめ（S-01「Welcome Back!」）を再生する。
--   - 開発の道具なので、ゲームの画面（Guild UI）とは別の小さな面にする。語は英語。
--   - 地図の生き物（Wild の行）：押した種類を今すぐ出し、カメラで寄って追う（プロモーションの撮影用。この端末だけ・サーバーに送らない）。
--     押すと面を閉じる（画面に面が映らないように）。道・ギルドの近くでないと出せない種類は、出せなかったと出す。
--   操作を足すときは、サーバーの Admin の ops と、ここの行を1つずつ足す。

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ChestFx = require("@game/ReplicatedStorage/Core/ChestFx")
local Inventory = require("@game/ReplicatedStorage/Core/Inventory")
local Rng = require("@game/ReplicatedStorage/Core/Rng")
local Create = require("../ui/Create")
local Nav = require("../ui/Nav")
local Session = require("../Session")
local MapCamera = require("../hub/MapCamera")
local Wildlife = require("../hub/Wildlife")
local master = require("../Master")
local Tokens = require("../ui/Tokens")
local Components = require("../ui/Components")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local AdminTool = {}

local BTN = 44 -- Roblox の上の帯のボタンと同じくらいの大きさ
local PANEL_W = 530
local RESET_CONFIRM_SECONDS = 3

local remote: RemoteFunction? = nil

local function call(req: any): any
	local r = remote
	if r == nil then
		return nil
	end
	local ok, res = pcall(r.InvokeServer, r, req)
	return if ok then res else nil
end

-- 開発の道具は英語のまま出す。Create.new は Text を訳に通すので（表にない語は Roblox の翻訳器で一部だけ置き換わり、
-- 「Manuals」が「Manual秒」になった）、作ったあとで Text を入れ直す
local function label(text: string, size: number, parent: Instance, order: number): TextLabel
	local l: TextLabel = new("TextLabel", {
		Text = text,
		TextSize = size,
		FontFace = Tokens.font.bodyStrong,
		TextColor3 = C.inkLight,
		TextXAlignment = Enum.TextXAlignment.Left,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, size + 8),
		LayoutOrder = order,
		Parent = parent,
	})
	l.Text = text
	return l
end

local function plainButton(text: string, color: Color3, width: number, onClick: () -> ()): TextButton
	local b: TextButton = new("TextButton", {
		Text = text,
		TextSize = 18,
		FontFace = Tokens.font.bodyStrong,
		TextColor3 = C.inkWhite,
		AutoButtonColor = true,
		BackgroundColor3 = color,
		Size = UDim2.fromOffset(width, 40),
		[CHILDREN] = { Components.corner(10) },
	})
	b.Text = text
	b.Activated:Connect(onClick)
	return b
end

function AdminTool.mount()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	remote = remotes:WaitForChild("Admin", 10) :: RemoteFunction?
	local hello = call({ op = "hello" })
	if type(hello) ~= "table" or not hello.ok then
		return -- 管理者でない：何も作らない
	end
	local playerGui = (Players.LocalPlayer :: Player):WaitForChild("PlayerGui")
	local gui: ScreenGui = new("ScreenGui", {
		Name = "AdminTool",
		ResetOnSpawn = false,
		IgnoreGuiInset = true,
		ScreenInsets = Enum.ScreenInsets.None,
		DisplayOrder = 200,
		Parent = playerGui,
	})
	-- ⚙ のボタン：Roblox の上の帯の左のボタンのすぐ右（TopbarInset の左端）
	local open: TextButton = new("TextButton", {
		Name = "AdminButton",
		Text = "⚙",
		TextSize = 24,
		FontFace = Tokens.font.number,
		TextColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = true,
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.3,
		Size = UDim2.fromOffset(BTN, BTN),
		[CHILDREN] = { Components.corner(BTN / 2) },
		Parent = gui,
	})
	local function place()
		local inset = GuiService.TopbarInset
		local y = math.max(0, (inset.Height - BTN) / 2)
		open.Position = UDim2.fromOffset(inset.Min.X + 6, if inset.Height > 0 then inset.Min.Y + y else 8)
	end
	place()
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(place)

	-- Admin の面
	local panel: Frame = new("Frame", {
		Name = "AdminPanel",
		Visible = false,
		BackgroundColor3 = C.ch13,
		Size = UDim2.fromOffset(PANEL_W, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		[CHILDREN] = {
			Components.corner(16),
			Components.stroke(C.warnDark, 3),
			new("UIPadding", {
				PaddingLeft = UDim.new(0, 18),
				PaddingRight = UDim.new(0, 18),
				PaddingTop = UDim.new(0, 14),
				PaddingBottom = UDim.new(0, 14),
			}),
			new("UIListLayout", { Padding = UDim.new(0, 10), SortOrder = Enum.SortOrder.LayoutOrder }),
		},
		Parent = gui,
	})
	local function placePanel()
		local p = open.Position
		panel.Position = UDim2.fromOffset(p.X.Offset, p.Y.Offset + BTN + 8)
	end
	placePanel()
	GuiService:GetPropertyChangedSignal("TopbarInset"):Connect(placePanel)

	local title = label("Admin", 24, panel, 1)
	title.FontFace = Tokens.font.display
	local status = label("", 16, panel, 99)
	status.TextColor3 = C.inkMid
	status.TextWrapped = true
	status.Size = UDim2.new(1, 0, 0, 40)
	local function say(text: string, good: boolean?)
		status.Text = text
		status.TextColor3 = if good == false then C.warn elseif good then C.okGreen else C.inkMid
	end
	local function report(r: any, okText: string)
		if type(r) ~= "table" then
			say("No response", false)
		elseif r.ok then
			say(okText, true)
		else
			say("Failed: " .. tostring(r.error), false)
		end
	end

	-- 所持金
	local goldRow: Frame = new("Frame", {
		LayoutOrder = 2,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = panel,
	})
	local goldLabel = label("Gold", 18, goldRow, 1)
	goldLabel.Size = UDim2.fromOffset(60, 40)
	local box: TextBox = new("TextBox", {
		LayoutOrder = 2,
		Text = tostring(hello.result and hello.result.gold or ""),
		PlaceholderText = "0",
		ClearTextOnFocus = false,
		TextSize = 18,
		FontFace = Tokens.font.number,
		TextColor3 = C.inkDark,
		BackgroundColor3 = C.inkLight,
		Size = UDim2.fromOffset(200, 40),
		[CHILDREN] = { Components.corner(8) },
		Parent = goldRow,
	})
	local setGold = plainButton("Set", C.bronze, 110, function()
		local n = tonumber(box.Text)
		if n == nil or n < 0 or n ~= math.floor(n) then
			say("Enter a whole number", false)
			return
		end
		local r = call({ op = "setGold", gold = n })
		report(r, "Gold set to " .. tostring(n))
	end)
	setGold.LayoutOrder = 3
	setGold.Parent = goldRow

	-- マップイベント
	local eventRow: Frame = new("Frame", {
		LayoutOrder = 3,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = panel,
	})
	local raid = plainButton("Force Raid", C.warnDark, 120, function()
		report(call({ op = "forceEvent", kind = "raid" }), "Raid Boss appeared (3:00)")
	end)
	raid.LayoutOrder = 1
	raid.Parent = eventRow
	local rare = plainButton("Rare Dungeon", C.specialPurple, 120, function()
		report(call({ op = "forceEvent", kind = "rareDungeon" }), "Rare Dungeon appeared (3:00)")
	end)
	rare.LayoutOrder = 2
	rare.Parent = eventRow
	-- 転生の確かめ（D-322）：パーティ1の先頭を上限レベルにし、顔のポーションを足す
	local ready = plainButton("Ready Rebirth", C.ctaGoldLow, 120, function()
		report(call({ op = "readyRebirth" }), "Party 1 leader is at max level")
	end)
	ready.LayoutOrder = 3
	ready.Parent = eventRow
	-- 転職の確かめ（D-449・D-450）：職業の指南書を全職1冊ずつ足す
	local manuals = plainButton("Manuals", C.bronze, 100, function()
		local r = call({ op = "addManuals" })
		report(r, "Added 1 of each manual (" .. tostring(type(r) == "table" and r.result and r.result.count) .. ")")
	end)
	manuals.LayoutOrder = 4
	manuals.Parent = eventRow

	-- 伝説の鍛冶屋の確かめ（D-484）：公開の設定がオフでも、今の時間帯に鍛冶屋を出して強化石を足す
	local smith = plainButton("Force Smith (+20 stones)", C.warnDark, PANEL_W - 36, function()
		report(call({ op = "forceSmith" }), "Legendary Smith appeared (3:00)")
	end)
	smith.LayoutOrder = 4
	smith.Parent = panel

	-- 自分のデータの初期化（2回押す）
	local armedUntil = 0
	local reset: TextButton
	reset = plainButton("Reset My Data", C.warn, PANEL_W - 36, function()
		if os.clock() > armedUntil then
			armedUntil = os.clock() + RESET_CONFIRM_SECONDS
			reset.Text = "Tap again to reset"
			task.delay(RESET_CONFIRM_SECONDS, function()
				if os.clock() >= armedUntil then
					reset.Text = "Reset My Data"
				end
			end)
			return
		end
		armedUntil = 0
		reset.Text = "Reset My Data"
		local r = call({ op = "resetData" })
		report(r, "Data reset")
		if type(r) == "table" and r.ok and r.result then
			box.Text = tostring(r.result.gold)
		end
	end)
	reset.LayoutOrder = 5
	reset.Parent = panel

	-- 開封演出の確認：段（List・Small・Medium・Big・Max）を選んで再生する（結果は保存しない）
	local fxRow: Frame = new("Frame", {
		LayoutOrder = 4,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = panel,
	})
	for i, name in
		{ "FX S", "FX M", "FX L", "FX Max", "Meadow", "Tree", "Ocean", "Clock", "Pillar", "Forge", "Dragon", "Warp" }
	do
		local lv = math.min(ChestFx.SMALL + i - 1, ChestFx.maxLevel(master.K)) -- 3D の段（一覧の段の分だけ番号が1つ上：D-363）
		local world = if name == "Meadow"
			then "meadow"
			elseif name == "Tree" then "worldtree"
			elseif name == "Ocean" then "ocean"
			elseif name == "Clock" then "clockwork"
			elseif name == "Pillar" then "pillar"
			elseif name == "Forge" then "starforge"
			elseif name == "Dragon" then "dragon"
			elseif name == "Warp" then "warp"
			else nil -- 別の世界の演出（まだ本物の開封では出ない）
		local b = plainButton(name, C.bronze, 41, function()
			local view = Session.view
			local item = nil
			if view then
				for _, e in view.equipment do
					if item == nil or e.rarity > item.rarity then
						item = e
					end
				end
			end
			if item == nil then
				say("No equipment to show", false)
				return
			end
			local mod = Inventory.topModifier(item, master)
			local res = {
				rank = item.rarity,
				equipmentUids = { item.uid },
				fxUid = item.uid,
				fxLevel = lv,
				fxMargin = 0,
				fxScript = ChestFx.script(
					lv,
					item.rarity,
					if mod then mod.tier else 0,
					Rng.new(math.floor(os.clock() * 1000)),
					master
				),
				gold = 0,
				items = {},
				soldItems = {},
				soldItemsGold = 0,
				order = 1,
			}
			local batch = {
				piles = {},
				all = false,
				normal = {},
				special = { res },
				opened = 1,
				gold = 0,
				autoSold = 0,
				itemUids = {},
				plan = {},
				upgradeItems = 0,
				first = true, -- 設定にかかわらずフル
			}
			local script: any = res.fxScript
			script.world = world
			panel.Visible = false
			Nav.open("ChestReveal", { batch = batch, index = 1 })
		end)
		b.LayoutOrder = ChestFx.SMALL + i - 1
		b.Parent = fxRow
	end
	-- 一覧の段（D-363）：開封の画面の宝箱のマスと同じ形の見本を画面の真ん中に出し、光って開く動きを再生する（開封はしない）
	local listBtn = plainButton("FX List", C.bronze, 60, function()
		panel.Visible = false
		local Art = require("../ui/Art") :: any
		local ListGlint = require("../chest/ListGlint") :: any
		local Root = require("../ui/Root") :: any
		local cell: Frame = new("Frame", {
			Name = "GlintPreview",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(76, 76), -- 開封の画面のマスの大きさ（ChestOpening の CELL）
			BackgroundColor3 = C.ch16,
			ZIndex = 900,
			[CHILDREN] = { Components.corner(10), Components.stroke(C.ch28, 2) },
			Parent = Root.canvas,
		})
		local function put(opened: boolean)
			for _, d in cell:GetChildren() do
				if d:IsA("ImageLabel") then
					d:Destroy()
				end
			end
			local img = Art.put(cell, Art.chest(1, opened), { inset = 4 })
			if img then
				img.ZIndex = 901
			end
		end
		put(false)
		task.spawn(function()
			task.wait(0.4)
			ListGlint.play(cell, function()
				put(true)
			end, Root.canvas)
			task.wait(0.4)
			cell:Destroy()
		end)
	end)
	listBtn.LayoutOrder = ChestFx.LIST
	listBtn.Parent = fxRow
	-- ログインのまとめ（S-01）：見本の報酬で「Welcome Back!」の獲得の演出を再生する（何も受け取らない）
	local welcomeBtn = plainButton("FX Back", C.bronze, 66, function()
		panel.Visible = false
		local LoginSummary = require("../screens/login/LoginSummary") :: any
		LoginSummary.play({
			show = true,
			gold = 3420,
			chests = 24,
			chestsByRank = { { rank = nil, n = 24 } },
			inbox = { { kind = "item", id = "itm_slot_ticket", n = 1 } },
			inboxCount = 1,
			returned = {},
			unlocked = {},
		}, function() end, function() end)
	end)
	welcomeBtn.LayoutOrder = 100
	welcomeBtn.Parent = fxRow
	-- 開封の画面の見本（D-469・D-470）：作り物の束で、宝箱がゴールドのマスに変わる流れと、レア演出の前に宝箱が並ぶ場面を再生する。
	-- 倉庫の品を見せるだけで、サーバーへは何も送らない（ChestOpening の preview）
	local fxRow2: Frame = new("Frame", {
		LayoutOrder = 5,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				Padding = UDim.new(0, 8),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = panel,
	})
	local function sampleOpen(rares: number)
		local view = Session.view
		local items = {}
		if view then
			for _, e in view.equipment do
				table.insert(items, e)
			end
		end
		table.sort(items, function(a, b)
			return a.rarity > b.rarity
		end)
		local item = items[1]
		if item == nil and rares > 0 then
			say("No equipment to show", false)
			return
		end
		local rng = Rng.new(math.floor(os.clock() * 1000))
		local normal = {}
		local entries = {}
		for i = 1, 12 do
			local r: any = {
				rank = 1 + (i - 1) // 5,
				order = i,
				gold = 20 + i * 3,
				soldItemsGold = 0,
				autoSoldGold = 0,
				autoSold = {},
				equipmentUids = {},
				items = {},
				effect = false,
				fxLevel = 0,
			}
			if i % 2 == 0 and item then
				local copy = table.clone(item)
				copy.uid, copy.rarity, copy.grade, copy.equippedBy = "preview" .. i, r.rank, 0, nil
				r.autoSold = { { uid = copy.uid, baseId = item.baseId, rarity = r.rank, grade = 0 } }
				r.autoSoldGold = 40 + i * 5
				entries[copy.uid] = { uid = copy.uid, item = copy, price = r.autoSoldGold, sold = true }
			end
			table.insert(normal, r)
		end
		local special = {}
		for i = 1, rares do
			local lv = ChestFx.SMALL + (i * 3) % (ChestFx.maxLevel(master.K) - 1)
			local sc = ChestFx.script(lv, item.rarity, 0, rng, master) :: any
			if i == 2 and sc and sc.hold > 1 then
				sc.lineup = 1 -- 確変の見本：並ぶ場面では弱い光
			end
			if i == rares and rares >= 3 and sc then
				-- 強さ4の見本：並ぶ場面で光の柱まで出す（明かす舞台も同じ強さの光で始める）
				sc.hold, sc.holdFrom, sc.lineup = 4, 4, 4
			end
			table.insert(special, {
				rank = math.min(6, 2 + i // 2),
				order = 100 + i,
				equipmentUids = { item.uid },
				fxUid = item.uid,
				fxLevel = lv,
				fxMargin = 0,
				fxScript = sc,
				effect = true,
				gold = 0,
				items = {},
				soldItemsGold = 0,
				autoSoldGold = 0,
				autoSold = {},
			})
		end
		panel.Visible = false
		Nav.open("ChestOpening", {
			preview = true,
			previewEntries = entries,
			batch = {
				piles = {},
				all = false,
				normal = normal,
				special = special,
				opened = #normal + #special,
				gold = 0,
				autoSold = 6,
				itemUids = {},
				plan = {},
				upgradeItems = 0,
				haulGold = 250,
				haulItems = {},
			},
		})
	end
	for i, n in { 0, 5 } do -- FX Row は並ぶ場面の最大の5つ（画角の確かめ）
		local b = plainButton(if n == 0 then "FX Open" else "FX Row", C.bronze, 90, function()
			sampleOpen(n)
		end)
		b.LayoutOrder = i
		b.Parent = fxRow2
	end

	-- 地図の生き物を今すぐ出して、カメラで追う（プロモーションの撮影用）
	local wildRow: Frame = new("Frame", {
		LayoutOrder = 6,
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 40),
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = panel,
	})
	local wildLabel = label("Wild", 18, wildRow, 0)
	wildLabel.Size = UDim2.fromOffset(44, 40)
	-- 種類・ボタンの語・寄る距離（小さな生き物ほど近く）
	local WILD = {
		{ "hawk", "Hawk", 24 },
		{ "sparrows", "Birds", 16 },
		{ "deer", "Deer", 20 },
		{ "rabbit", "Rabbit", 16 },
		{ "fox", "Fox", 18 },
		{ "geese", "Geese", 28 },
	}
	for i, w in WILD do
		local kind, word, d = w[1], w[2], w[3]
		local b = plainButton(word, C.bronze, 68, function()
			local getPos = Wildlife.spawnNow(kind)
			local pos = if getPos then getPos() else nil
			if getPos == nil or pos == nil then
				say(if kind == "rabbit" then "No spot. Look near the guild." else "No spot. Look near a road.", false)
				return
			end
			MapCamera.focus(pos, getPos, d)
			panel.Visible = false
		end)
		b.LayoutOrder = i
		b.Parent = wildRow
	end

	open.Activated:Connect(function()
		panel.Visible = not panel.Visible
		if panel.Visible then
			local r = call({ op = "hello" })
			if type(r) == "table" and r.ok and r.result and r.result.gold then
				box.Text = tostring(r.result.gold)
			end
			say("")
		end
	end)
end

return AdminTool
