--!strict
-- Guild UI の部品（D-218〜D-222、Guild UI README の部品の一覧）。
-- 絵の素材がそろうまでは、枠を塗り・縁・角丸で作る（D-227 ②）。アイコンも仮の文字で置き、
-- 素材ができたら画像に差し替える。寸法はすべて基準の単位（1280×720 基準。Root の UIScale で縮む）。

local Create = require("./Create")
local Input = require("./Input")
local Tokens = require("./Tokens")
local Fmt = require("./Fmt")

local C = Tokens.color
local new = Create.new
local CHILDREN = Create.Children

local Components = {}

-- 仮のアイコン（文字）。素材ができたら画像に差し替える（D-227 ②）
Components.icon = {
	-- Roblox の書体で出る記号だけを使う（↻・↶・✕ などは出ない：M8-1 の Studio で確認）
	close = "X", -- ✖ は絵文字で描かれ文字色が効かない
	check = "✓",
	reroll = "@reroll",
	undo = "@back",
	home = "@guild",
	party = "@party",
	ticket = "@ticket", -- ▭ は出ない
	coin = "@gold",
	plus = "@add",
	star = "@special",
	up = "@up",
	down = "@down",
	bell = "@call",
	search = "⊕",
	stamp = "◎",
}

-- 能力の色（アイコンだけに使う：D-222 ⑩）
local STAT_COLOR: { [string]: Color3 } = {
	str = C.statStr,
	mag = C.statMag,
	agi = C.statAgi,
	dex = C.statDex,
	hp = C.statHp,
}

---------------------------------------------------------------------------
-- 小さな道具

function Components.corner(radius: number): UICorner
	return new("UICorner", { CornerRadius = UDim.new(0, radius) })
end

function Components.stroke(color: Color3, thickness: number, transparency: number?): UIStroke
	return new("UIStroke", {
		Color = color,
		Thickness = thickness,
		Transparency = transparency or 0,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

function Components.gradient(top: Color3, bottom: Color3): UIGradient
	return new("UIGradient", {
		Color = ColorSequence.new(top, bottom),
		Rotation = 90,
	})
end

function Components.padding(top: number, right: number, bottom: number, left: number): UIPadding
	return new("UIPadding", {
		PaddingTop = UDim.new(0, top),
		PaddingRight = UDim.new(0, right),
		PaddingBottom = UDim.new(0, bottom),
		PaddingLeft = UDim.new(0, left),
	})
end

export type TextProps = {
	text: string,
	size: number?, -- 文字の大きさ（基準 px。最小 21：D-206）
	color: Color3?,
	font: Font?,
	stroke: boolean?, -- 暗い地・絵の上の文字の縁取り（Roblox の UIStroke 2px）
	xAlign: Enum.TextXAlignment?,
	autoSize: boolean?,
}

-- UIアイコン（Guild UI のアイコン一覧・D-149）。アイコンの表は「@キー」（例 "@guild"）で持ち、
-- Components.text に渡すと絵（白1色を文字の色で塗る）になる。文字の中に入れるときは Components.plain で記号に戻す
local ICON_FALLBACK: { [string]: string } = {
	guild = "⌂",
	map = "⌂",
	warehouse = "⌂",
	inbox = "▤",
	party = "♟",
	roster = "♟",
	friend = "♟",
	cart_waiting = "⌂",
	cart_moving = "▶",
	cart_exploring = "●",
	cart_returning = "◀",
	cart = "▶",
	auto_redispatch = "⇄",
	chest = "▣",
	chest_open = "▦",
	quest = "✔",
	login = "▦",
	time = "🕒",
	rare_dungeon = "◈",
	raid = "⚡",
	merchant = "🛒",
	anvil = "🔨", -- 伝説の鍛冶屋（D-484。絵は Images.ui.anvil）
	forge_stone = "◆", -- 強化石（絵は Images.items.itm_forge_stone。読めないときの印）
	job_physical = "⚔",
	job_magic = "◈",
	attack = "⚔",
	pdef = "🛡",
	mdef = "◈",
	stat_hp = "✚",
	stat_str = "●",
	stat_mag = "●",
	stat_agi = "●",
	stat_dex = "●",
	slot_weapon = "⚔",
	slot_armor = "🛡",
	slot_sub = "❖",
	up = "▲",
	down = "▼",
	train = "▲",
	rebirth = "★",
	inherit = "▼",
	reroll = "⇄",
	special = "★",
	look_change = "🎲",
	look_keep = "🧪",
	locked = "🔒",
	pin = "📌",
	gold = "G",
	ticket = "🎟",
	rest = "🌙",
	daily = "☀",
	shop = "G",
	settings = "⚙",
	pinch = "♥",
	vanish = "✕",
	unknown = "?",
	-- D-258 で足したアイコン（絵は Images.ui。ここは文字の中に入れるとき・絵が読めないときの記号）
	back = "⬅",
	auto_equip = "🛡★",
	check = "✓",
	next = "▶",
	close = "✕",
	warning = "⚠",
	add = "✚",
	sort = "▦",
	rename = "✎",
	dismiss = "🚪",
	call = "🔔",
	job_change = "🧪",
	modifier = "✦",
	gift = "🎁",
	expand = "🔨",
	candidates = "📜",
	dungeon = "◈",
	male = "♂",
	female = "♀",
	music = "♪",
	sound = "🔊",
	alert = "💬",
	flash = "⚡",
	pointer = "👆",
	battle = "⚔", -- 戦闘のフロア（D-394）
}

local function iconKey(s: string?): string?
	return if s then string.match(s, "^@([%w_]+)$") else nil
end

-- アイコンを文字にする（文字の中に入れるとき）。アイコンでなければそのまま
function Components.plain(s: string): string
	local key = iconKey(s)
	if key == nil then
		return s
	end
	return ICON_FALLBACK[key] or "?"
end

local iconImage: (key: string) -> string? -- 下で定義する

-- あとから文字を替える（アイコンの「@キー」なら絵に、文字なら文字に）
function Components.setText(label: any, s: string) -- TextLabel か TextButton
	local key = iconKey(s)
	local art = label:FindFirstChild("Art")
	if key == nil then
		if art then
			art:Destroy()
		end
		label.AutoLocalize = false
		label.Text = Fmt.src(s) -- 決まった語は表から（D-438）
		return
	end
	local img = iconImage(key)
	if img == nil then
		if art then
			art:Destroy()
		end
		label.Text = ICON_FALLBACK[key] or "?"
		return
	end
	label.Text = ""
	if label.AutomaticSize ~= Enum.AutomaticSize.None then
		label.AutomaticSize = Enum.AutomaticSize.None
		label.Size = UDim2.fromOffset(label.TextSize + 4, label.TextSize + 4)
	end
	if art == nil then
		-- 文字の大きさの絵を真ん中に（広いボタンでも大きくしない）
		art = new("ImageLabel", {
			Name = "Art",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(label.TextSize + 4, label.TextSize + 4),
			ScaleType = Enum.ScaleType.Fit,
			ZIndex = label.ZIndex,
			Parent = label,
		})
	end
	local a = art :: ImageLabel
	a.Image = img
	a.ImageColor3 = label.TextColor3
end

-- ボタン（Components.button）の費用の数字だけを書き換える。ボタンは作り直さない（長押し中に使う）
function Components.setCost(button: Instance, cost: string)
	local pill = button:FindFirstChild("Cost", true)
	local amount = pill and pill:FindFirstChild("Amount") :: TextLabel?
	if amount then
		amount.Text = cost
	end
end

-- 文字の札に、アイコンと語を横に並べて入れる（D-256：文字とつながった記号を絵にする）。
-- parts は「@キー」か文字の並び（例 { "@pin", "Lock" }）。札の文字の大きさ・字体・色・透明度に合わせ、
-- あとから札の色・透明度・重なり順を替えても中身がついてくる。絵が1つもないときは文字をつないで出す。
function Components.setParts(target: any, parts: { string }) -- TextLabel か TextButton
	local old = target:FindFirstChild("Parts")
	if old then
		old:Destroy()
	end
	local hasArt = false
	for _, s in parts do
		local k = iconKey(s)
		if k and iconImage(k) then
			hasArt = true
		end
	end
	if not hasArt then
		local t = {}
		for _, s in parts do
			table.insert(t, Fmt.src(Components.plain(s))) -- 決まった語は表から（D-438）
		end
		target.AutoLocalize = false
		target.Text = table.concat(t, " ")
		return
	end
	target.Text = ""
	local auto = target.AutomaticSize ~= Enum.AutomaticSize.None
	local align = target.TextXAlignment
	local row: Frame = new("Frame", {
		Name = "Parts",
		BackgroundTransparency = 1,
		-- 伸びる札でも高さが決まっていれば（題の札など）、その高さの中で縦の真ん中に並べる
		Size = if auto
			then UDim2.fromOffset(0, math.max(target.TextSize + 4, target.Size.Y.Offset))
			else UDim2.fromScale(1, 1),
		AutomaticSize = if auto then Enum.AutomaticSize.XY else Enum.AutomaticSize.None,
		-- 横にだけ伸びる札（高さは決まっている）では縦の真ん中に置く
		AnchorPoint = if target.AutomaticSize == Enum.AutomaticSize.X then Vector2.new(0, 0.5) else Vector2.zero,
		Position = if target.AutomaticSize == Enum.AutomaticSize.X then UDim2.fromScale(0, 0.5) else UDim2.new(),
		ZIndex = target.ZIndex,
		[CHILDREN] = {
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				HorizontalAlignment = if align == Enum.TextXAlignment.Left
					then Enum.HorizontalAlignment.Left
					elseif align == Enum.TextXAlignment.Right then Enum.HorizontalAlignment.Right
					else Enum.HorizontalAlignment.Center,
				Padding = UDim.new(0, 6),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = target,
	})
	local kids: { TextLabel } = {}
	for i, s in parts do
		local c: TextLabel
		if iconKey(s) then
			c = Components.text({ text = s, size = target.TextSize, color = target.TextColor3 })
		else
			c = new("TextLabel", {
				BackgroundTransparency = 1,
				Text = s,
				TextSize = target.TextSize,
				FontFace = target.FontFace,
				TextColor3 = target.TextColor3,
				AutomaticSize = Enum.AutomaticSize.XY,
				Size = UDim2.fromOffset(0, target.TextSize),
			})
		end
		c.LayoutOrder = i
		c.ZIndex = target.ZIndex
		c.TextTransparency = target.TextTransparency
		c.Parent = row
		table.insert(kids, c)
	end
	local function sync()
		row.ZIndex = target.ZIndex
		for _, c in kids do
			c.TextColor3 = target.TextColor3
			c.TextTransparency = target.TextTransparency
			c.ZIndex = target.ZIndex
		end
	end
	target:GetPropertyChangedSignal("TextColor3"):Connect(sync)
	target:GetPropertyChangedSignal("TextTransparency"):Connect(sync)
	target:GetPropertyChangedSignal("ZIndex"):Connect(sync)
end

function Components.isIcon(s: string?): boolean
	return iconKey(s) ~= nil
end

local artModule: any = nil
iconImage = function(key: string): string?
	if artModule == nil then
		-- 絵の表（Master）は Roblox の中でだけ読める。読めなければ記号のまま
		local ok, m = pcall(function()
			return require("./Art") :: any
		end)
		artModule = if ok then m else false
	end
	if artModule then
		return artModule.ui(key)
	end
	return nil
end

function Components.text(p: TextProps): TextLabel
	local size = math.max(p.size or Tokens.text.body, Tokens.text.caption)
	local key = iconKey(p.text)
	if key then
		-- アイコン：文字の枠の中に絵を置く（並べる枠では文字と同じ大きさで並ぶ）
		local img = iconImage(key)
		local holder: TextLabel = new("TextLabel", {
			Name = "Icon_" .. key,
			BackgroundTransparency = 1,
			Text = if img then "" else (ICON_FALLBACK[key] or "?"),
			TextSize = size,
			TextColor3 = p.color or C.inkDark,
			FontFace = Tokens.font.number,
			AutomaticSize = Enum.AutomaticSize.None,
			Size = UDim2.fromOffset(size + 4, size + 4),
		})
		if img then
			local art: ImageLabel = new("ImageLabel", {
				Name = "Art",
				Image = img,
				ImageColor3 = p.color or C.inkDark,
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				ScaleType = Enum.ScaleType.Fit,
				Parent = holder,
			})
			-- 枠の重なり順・色をあとから替えても絵がついてくるように
			holder:GetPropertyChangedSignal("ZIndex"):Connect(function()
				art.ZIndex = holder.ZIndex
			end)
			holder:GetPropertyChangedSignal("TextColor3"):Connect(function()
				art.ImageColor3 = holder.TextColor3
			end)
			holder:GetPropertyChangedSignal("TextTransparency"):Connect(function()
				art.ImageTransparency = holder.TextTransparency
			end)
		end
		return holder
	end
	local label: TextLabel = new("TextLabel", {
		BackgroundTransparency = 1,
		Text = p.text,
		TextSize = size,
		TextColor3 = p.color or C.inkDark,
		FontFace = p.font or Tokens.font.body,
		TextXAlignment = p.xAlign or Enum.TextXAlignment.Center,
		TextYAlignment = Enum.TextYAlignment.Center,
		AutomaticSize = if p.autoSize ~= false then Enum.AutomaticSize.XY else Enum.AutomaticSize.None,
		Size = UDim2.fromOffset(0, size),
	})
	if p.stroke then
		new("UIStroke", {
			Color = C.textStroke,
			Transparency = Tokens.transparency.textStroke,
			Thickness = 2,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Contextual,
			Parent = label,
		})
	end
	return label
end

-- ゲームパッドの印（A/B/X/Y）。ゲームパッドのときだけ見える（D-218 ①）
function Components.padGlyph(letter: string, parent: GuiObject)
	local colors = { A = C.padA, B = C.padB, X = C.padX, Y = C.padY }
	local glyph: Frame = new("Frame", {
		Name = "PadGlyph",
		Size = UDim2.fromOffset(30, 30),
		Position = UDim2.new(1, -20, 0, -10),
		BackgroundColor3 = colors[letter] or C.padA,
		Visible = Input.gamepad,
		ZIndex = 20,
		[CHILDREN] = {
			Components.corner(15),
			Components.stroke(C.ch05, 2),
			(function()
				local t = Components.text({ text = letter, size = 21, color = C.inkWhite, font = Tokens.font.number })
				t.AutomaticSize = Enum.AutomaticSize.None
				t.Size = UDim2.fromScale(1, 1)
				t.ZIndex = 21
				return t
			end)(),
		},
		Parent = parent,
	})
	Input.changed:connect(function(gamepad)
		glyph.Visible = gamepad
	end)
end

---------------------------------------------------------------------------
-- 面の質感の部品（D-395）。縁の絵（9スライス・真ん中は透明）と、その下に敷く面の色・明暗・木目。
-- frame＝窓／plate＝札／card＝カード／well＝溝（くぼみ）／pill＝丸札／tray＝丸札の台／round＝丸いボタン。
-- 光は上から：面は fill（上）→ fillLow（下）のグラデーション。中身は戻り値の外側の枠に ZIndex 3 以上で入れる。

-- 部品の下に敷く面の色（上 → 下）。画面ごとに色を決めず、ここから選ぶ（D-222：色相1つ・明るさで奥行き・彩度は押せるものだけ）
Components.material = {
	wood = { fill = C.ch16, fillLow = C.ch10 }, -- 窓の暗い木
	parchment = { fill = C.ch75, fillLow = C.ch68 }, -- 窓の羊皮紙
	card = { fill = C.ch17:Lerp(C.ch28, 0.4), fillLow = C.ch13 }, -- カード（窓より一段明るい木）
	well = { fill = C.ch05, fillLow = C.ch10 }, -- 溝（いちばん暗い）
	tag = { fill = C.ch16, fillLow = C.ch05 }, -- 丸札（職業・Lv など、押せない札）
	tab = { fill = C.ch28, fillLow = C.ch13 }, -- 押せる茶の丸札（タブ・並べ替え）
	on = { fill = C.ctaGold, fillLow = C.ctaGoldLow }, -- 選ばれている丸札（金）
}

local function skinOf(kind: string): any?
	if artModule == nil then
		local ok, m = pcall(function()
			return require("./Art") :: any
		end)
		artModule = if ok then m else false
	end
	return if artModule then artModule.skin(kind) else nil
end

export type SkinProps = {
	size: UDim2?,
	position: UDim2?,
	anchor: Vector2?,
	name: string?,
	material: string?, -- Components.material のキー（fill・fillLow の代わり）
	fill: Color3?, -- 面の色（上）。なしなら面を敷かない
	fillLow: Color3?, -- 面の色（下）。なしなら fill の1色
	fillTransparency: number?,
	grain: number?, -- 木目の透明度（0〜1。なしなら木目なし）
	height: number?, -- pill・tray の高さ（角の大きさを決める。既定は size の高さの px）
	button: boolean?, -- 外側を押せる TextButton にする
}

-- 部品を作る。戻り値：外側の枠（中身を入れる）と、下に敷いた面
function Components.skin(kind: string, p0: SkinProps): (GuiObject, Frame)
	local s = skinOf(kind)
	local p: any = p0
	if p0.material then
		local m = Components.material[p0.material]
		p = table.clone(p0)
		p.fill = m.fill
		p.fillLow = m.fillLow
	end
	local size = p.size or UDim2.fromScale(1, 1)
	local holder: GuiObject = new(if p.button then "TextButton" else "Frame", {
		Name = p.name or kind,
		Size = size,
		Position = p.position or UDim2.new(),
		AnchorPoint = p.anchor or Vector2.new(),
		BackgroundTransparency = 1,
	})
	holder:SetAttribute("Skin", true) -- 下地の部品の印（Components.zAll が中を触らない）
	if p.button then
		local b = holder :: TextButton
		b.Text = ""
		b.AutoButtonColor = false
	end
	-- pill・tray は高さに合わせて角・内側の幅を縮める
	local h = p.height or size.Y.Offset
	local k = if s and s.designH and h > 0 then h / s.designH else 1
	local inset = if s then (s.inset or 0) * k else 0
	local radius = if s
		then (if s.designH then math.max(0, h / 2 - inset) else (s.radius or 0))
		else Tokens.radius.radiusSm
	local fill: Frame = new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		BackgroundColor3 = p.fill or C.ch10,
		BackgroundTransparency = if p.fill then (p.fillTransparency or 0) else 1,
		ZIndex = 1,
		[CHILDREN] = {
			Components.corner(radius),
			if p.fill and p.fillLow then Components.gradient(Color3.new(1, 1, 1), Color3.new(1, 1, 1)) else nil,
		},
		Parent = holder,
	})
	if p.fill and p.fillLow then
		-- 白の面にグラデーションの色をかける（BackgroundColor3 は白）
		fill.BackgroundColor3 = Color3.new(1, 1, 1)
		local g = fill:FindFirstChildOfClass("UIGradient")
		if g then
			g.Color = ColorSequence.new(p.fill, p.fillLow)
		end
	end
	local grainSkin = if p.grain then skinOf("grain") else nil
	if grainSkin then
		new("ImageLabel", {
			Name = "Grain",
			Image = grainSkin.image,
			ImageTransparency = p.grain,
			ScaleType = Enum.ScaleType.Tile,
			TileSize = UDim2.fromOffset(grainSkin.tile, grainSkin.tile),
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 1,
			[CHILDREN] = { Components.corner(radius) },
			Parent = fill,
		})
	end
	if s then
		local rim: ImageLabel = new("ImageLabel", {
			Name = "Rim",
			Image = s.image,
			BackgroundTransparency = 1,
			Size = UDim2.fromScale(1, 1),
			ZIndex = 2,
			Parent = holder,
		})
		if s.slice then
			rim.ScaleType = Enum.ScaleType.Slice
			rim.SliceCenter = Rect.new(s.slice[1], s.slice[2], s.slice[3], s.slice[4])
			local sliceScale = s.scale * k
			-- 角のマスが枠より大きいとつぶれるので、低い・細い枠では角を縮める（高さ 26px の棒の溝など）
			if not s.designH then
				local needH = (s.slice[2] + s.size[2] - s.slice[4]) * s.scale
				local needW = (s.slice[1] + s.size[1] - s.slice[3]) * s.scale
				local hh = if size.Y.Scale == 0 then size.Y.Offset else (p.height or 0)
				local ww = if size.X.Scale == 0 then size.X.Offset else 0
				local f = 1
				if hh > 0 and hh < needH then
					f = math.min(f, hh / needH)
				end
				if ww > 0 and ww < needW then
					f = math.min(f, ww / needW)
				end
				sliceScale *= f
			end
			rim.SliceScale = sliceScale
		end
	else
		-- 絵が読めないとき（Lune・読み込み前）は線の縁で代わりに
		Components.stroke(C.bronze, 2).Parent = fill
	end
	return holder, fill
end

-- 今ある枠（札・ボタン）の下地を部品にする：枠の地を透明にして、枠いっぱいの部品を一番下に敷く。
-- 枠の大きさが中身で決まる（AutomaticSize）ものにも使える。height は pill・tray の高さ。
-- 並べる枠（UIListLayout・UIGridLayout がある枠）には使えない（下地も並べられてしまう）
function Components.backdrop(parent: GuiObject, kind: string, p: SkinProps?): GuiObject
	if parent:FindFirstChildWhichIsA("UIGridStyleLayout") then
		warn(`Components.backdrop：{parent:GetFullName()} は中身を並べる枠なので下地を敷けない`)
	end
	local q: any = table.clone(p or {})
	q.size = UDim2.fromScale(1, 1)
	q.name = q.name or "Skin"
	if q.height == nil then
		q.height = parent.Size.Y.Offset
	end
	local bg = Components.skin(kind, q)
	bg.ZIndex = 0
	if skinOf(kind) then
		parent.BackgroundTransparency = 1
		local c = parent:FindFirstChildOfClass("UICorner")
		if c then
			c:Destroy()
		end
		local st = parent:FindFirstChildOfClass("UIStroke")
		if st then
			st:Destroy()
		end
	end
	-- 余白（UIPadding）の内側に入らないよう、余白のぶん外へ広げる
	local pad = parent:FindFirstChildOfClass("UIPadding")
	if pad then
		bg.Position = UDim2.fromOffset(-pad.PaddingLeft.Offset, -pad.PaddingTop.Offset)
		bg.Size = UDim2.new(
			1,
			pad.PaddingLeft.Offset + pad.PaddingRight.Offset,
			1,
			pad.PaddingTop.Offset + pad.PaddingBottom.Offset
		)
	end
	bg.Parent = parent
	if parent.AutomaticSize == Enum.AutomaticSize.X then
		Components.fitWidth(parent, bg)
	end
	return bg
end

-- 中身の重なりの順をまとめて z にする。下地の部品（Skin の印）は z − 1 にして中は触らない
-- （部品の中の面・縁の順を保ち、文字や絵より下に置くため：D-395）
function Components.zAll(root: Instance, z: number)
	for _, d in root:GetChildren() do
		if d:IsA("GuiObject") then
			if d:GetAttribute("Skin") then
				d.ZIndex = z - 1
				continue
			end
			d.ZIndex = z
		end
		Components.zAll(d, z)
	end
end

-- 下地の部品の面の色を替える（選ばれた・受け取れるなどで金にする）。backdrop で敷いた枠か、skin の外側の枠を渡す
function Components.setMaterial(g: GuiObject, material: string)
	local m = Components.material[material]
	local holder = g:FindFirstChild("Skin") or g
	local fill = holder:FindFirstChild("Fill") :: Frame?
	if m == nil or fill == nil then
		return
	end
	fill.BackgroundColor3 = Color3.new(1, 1, 1)
	fill.BackgroundTransparency = 0
	local grad = fill:FindFirstChildOfClass("UIGradient")
	if grad == nil then
		grad = Components.gradient(m.fill, m.fillLow);
		(grad :: UIGradient).Parent = fill
	end
	(grad :: UIGradient).Color = ColorSequence.new(m.fill, m.fillLow)
end

-- 中身で幅が決まる枠（AutomaticSize X）を、中身の幅を測って決まった幅にする。
-- 枠いっぱいの下地（大きさが割合の子）があると AutomaticSize が伸び続けるため（D-395）。高さは決まっていること
function Components.fitWidth(parent: GuiObject, ignore: GuiObject?)
	parent.AutomaticSize = Enum.AutomaticSize.None
	local pad = parent:FindFirstChildOfClass("UIPadding")
	local padL = if pad then pad.PaddingLeft.Offset else 0
	local padR = if pad then pad.PaddingRight.Offset else 0
	local function update()
		local sy = parent.Size.Y.Offset
		if sy <= 0 or parent.AbsoluteSize.Y <= 0 then
			return
		end
		local k = parent.AbsoluteSize.Y / sy -- 画面の縮尺（UIScale）
		local w = 0
		for _, c in parent:GetChildren() do
			-- 親の幅に合わせて置く子（大きさか位置に割合がある：下地・誘導の輪と指など）は測らない。
			-- 測ると、親が伸びる → 子も伸びる、を繰り返して画面の端まで広がる（Guild のボタンの誘導）
			local follows = c:IsA("GuiObject") and (c.Size.X.Scale ~= 0 or c.Position.X.Scale ~= 0)
			if c:IsA("GuiObject") and c ~= ignore and c.Visible and not follows then
				local right = (c.AbsolutePosition.X + c.AbsoluteSize.X - parent.AbsolutePosition.X) / k
				w = math.max(w, right - padL)
			end
		end
		local x = math.ceil(w + padL + padR)
		if parent.Size.X.Offset ~= x then
			parent.Size = UDim2.new(parent.Size.X.Scale, x, parent.Size.Y.Scale, sy)
		end
	end
	local function hook(c: Instance)
		if c:IsA("GuiObject") and c ~= ignore then
			c:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
		end
	end
	for _, c in parent:GetChildren() do
		hook(c)
	end
	parent.ChildAdded:Connect(function(c)
		hook(c)
		task.defer(update)
	end)
	parent:GetPropertyChangedSignal("AbsoluteSize"):Connect(update)
	task.defer(update)
end

-- 決まった幅に入るまで target を縮める（scale は target の UIScale、room は使える幅＝画面の px）。
-- 縮める向きにしか動かさない。文字の幅は縮尺にきれいに比例しないので、戻す向きにも動かすと
-- 「縮める → 幅が変わる → 戻す」が終わらず、端末が固まった（本番の Script timeout。2026-12-29）
local SHRINK_STEP = 0.005 -- これより小さい差では動かさない
local SHRINK_MARGIN = 0.01 -- 少し余分に縮めて、縮め直しの回数を減らす
function Components.shrinkToFit(target: GuiObject, scale: UIScale, min: number, room: () -> number)
	local function fit()
		local width = target.AbsoluteSize.X
		if target.Parent == nil or width <= 0 then
			return
		end
		local space = room()
		if space <= 0 then
			return
		end
		local want = math.max(space * scale.Scale / width, min)
		if want < scale.Scale - SHRINK_STEP then
			scale.Scale = math.max(want - SHRINK_MARGIN, min)
		end
	end
	target:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit)
	task.defer(fit)
	return fit
end

-- 落とし影（窓の下に敷く。target と同じ親に、target のすぐ下の ZIndex で置く）
function Components.dropShadow(target: GuiObject, offsetY: number?): ImageLabel?
	local s = skinOf("shadow")
	if s == nil or target.Parent == nil then
		return nil
	end
	local pad = s.pad
	local img: ImageLabel = new("ImageLabel", {
		Name = target.Name .. "Shadow",
		Image = s.image,
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Slice,
		SliceCenter = Rect.new(s.slice[1], s.slice[2], s.slice[3], s.slice[4]),
		SliceScale = s.scale,
		AnchorPoint = target.AnchorPoint,
		-- 影は target より四方に pad 大きい。左上を pad だけ外へ出す（AnchorPoint に合わせて換算）
		Position = target.Position + UDim2.fromOffset(
			pad * (2 * target.AnchorPoint.X - 1),
			pad * (2 * target.AnchorPoint.Y - 1) + (offsetY or 10)
		),
		Size = target.Size + UDim2.fromOffset(pad * 2, pad * 2),
		ZIndex = math.max(0, target.ZIndex - 1),
		Parent = target.Parent,
	})
	return img
end

---------------------------------------------------------------------------
-- 面

-- 四隅の飾り（仮：青銅の鋲。9スライスの角のマス 32×32 の中に収める）
local function ornaments(parent: GuiObject)
	for _, a in { Vector2.new(0, 0), Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(1, 1) } do
		new("Frame", {
			Name = "Ornament",
			AnchorPoint = a,
			Position = UDim2.new(a.X, if a.X == 0 then 9 else -9, a.Y, if a.Y == 0 then 9 else -9),
			Size = UDim2.fromOffset(14, 14),
			BackgroundColor3 = C.bronze,
			ZIndex = 4,
			[CHILDREN] = { Components.corner(7), Components.stroke(C.ch13, 2) },
			Parent = parent,
		})
	end
end

export type PanelProps = {
	size: UDim2,
	position: UDim2?,
	anchor: Vector2?,
	title: (string | { string })?, -- 題の札（固有名など）。アイコンと語の並びも可（Components.setParts）
	dark: boolean?, -- 暗い木の面（一覧・情報）。既定は羊皮紙（D-222 ⑨）
	skinned: boolean?, -- false で古い単色の窓（D-395 の前の形）。既定は質感の部品の窓（真鍮の二重の縁・鋲・木目・落とし影）
}

-- 題の札（固有名など）。窓の上の縁にまたがって置く
local function titlePlaque(p: PanelProps, outer: Frame)
	local skinned = p.skinned ~= false and skinOf("plate") ~= nil
	local plaque: Frame = new("Frame", {
		Name = "TitlePlaque",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromOffset(20, 0),
		Size = UDim2.fromOffset(0, Tokens.size.plaqueH),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = if p.dark then C.ch16 else C.ch45,
		BackgroundTransparency = if skinned then 1 else 0,
		ZIndex = 6,
		[CHILDREN] = {
			if skinned then nil else Components.corner(6),
			if skinned then nil else Components.stroke(C.bronze, 2),
			Components.padding(0, 30, 0, 30),
			(function()
				local parts = if type(p.title) == "table" then p.title else nil
				local t = Components.text({
					text = if parts then "" else p.title :: string,
					size = Tokens.text.title,
					color = C.inkLight,
					font = Tokens.font.display,
					stroke = true,
				})
				if parts or not Components.isIcon(p.title :: string) then
					t.Size = UDim2.fromOffset(0, Tokens.size.plaqueH)
				end
				if parts then
					Components.setParts(t, parts)
				end
				t.ZIndex = 9
				return t
			end)(),
		},
		Parent = outer,
	})
	if skinned then
		-- 札の地と縁は文字の幅に合わせて伸びる部品（D-395）
		-- 題の文字は明るいので、札はどちらの窓でも暗い茶（羊皮紙にすると読めない）
		local bg = Components.backdrop(plaque, "plate", { material = "tab" })
		bg.ZIndex = 7
	end
end

-- 質感の部品の窓（D-395）。外の枠・落とし影・真鍮の縁と木目の面・中身の枠
local function skinnedPanel(p: PanelProps): (Frame, Frame)
	local outer: Frame = new("Frame", {
		Name = "Panel",
		Size = p.size,
		Position = p.position or UDim2.new(),
		AnchorPoint = p.anchor or Vector2.new(),
		BackgroundTransparency = 1,
	})
	local s = skinOf("shadow")
	if s then
		new("ImageLabel", {
			Name = "Shadow",
			Image = s.image,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Slice,
			SliceCenter = Rect.new(s.slice[1], s.slice[2], s.slice[3], s.slice[4]),
			SliceScale = s.scale,
			Position = UDim2.fromOffset(-s.pad, -s.pad + 10),
			Size = UDim2.new(1, s.pad * 2, 1, s.pad * 2),
			ZIndex = 0,
			Parent = outer,
		})
	end
	local frame, fill = Components.skin("frame", {
		name = "Frame",
		fill = if p.dark then C.ch16 else C.ch75,
		fillLow = if p.dark then C.ch10 else C.ch68,
		grain = if p.dark then 0.45 else 0.85,
	})
	frame.ZIndex = 2
	frame.Parent = outer
	fill.Name = "Fill"
	-- 縁の真鍮に当たる光：右上が明るく、左下が暗い（D-526）
	local rim = frame:FindFirstChild("Rim")
	if rim then
		new("UIGradient", {
			Rotation = 115,
			Color = ColorSequence.new({
				ColorSequenceKeypoint.new(0, Color3.fromRGB(255, 246, 226)),
				ColorSequenceKeypoint.new(0.35, Color3.fromRGB(255, 226, 188)),
				ColorSequenceKeypoint.new(1, Color3.fromRGB(150, 116, 92)),
			}),
			Parent = rim,
		})
	end
	local inset = (skinOf("frame") or { inset = Tokens.spacing.frame }).inset
	local padTop = if p.title then Tokens.spacing.panelPadPlaque else Tokens.spacing.panelPad
	local content: Frame = new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		-- 縁と中身の間は 10 あける（スマホの縮小で縁に中身がくっついて見えないよう）
		[CHILDREN] = { Components.padding(inset + padTop - 10, inset + 10, inset + 10, inset + 10) },
		Parent = frame,
	})
	if p.title then
		titlePlaque(p, outer)
	end
	return outer, content
end

-- 面を作る。戻り値：面全体と、中身を入れる枠
function Components.panel(p: PanelProps): (Frame, Frame)
	if p.skinned ~= false and skinOf("frame") then
		return skinnedPanel(p)
	end
	local outer: Frame = new("Frame", {
		Name = "Panel",
		Size = p.size,
		Position = p.position or UDim2.new(),
		AnchorPoint = p.anchor or Vector2.new(),
		BackgroundColor3 = C.ch16,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusPanel) },
	})
	-- 落とし影
	new("Frame", {
		Name = "Shadow",
		Size = UDim2.fromScale(1, 1),
		Position = UDim2.fromOffset(0, 8),
		BackgroundColor3 = Color3.new(0, 0, 0),
		BackgroundTransparency = 0.6,
		ZIndex = 0,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusPanel) },
		Parent = outer,
	})
	local inset = Tokens.spacing.frame
	local fill: Frame = new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(inset, inset),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		BackgroundColor3 = if p.dark then C.ch10 else C.ch68,
		ZIndex = 2,
		[CHILDREN] = {
			Components.corner(6),
			if p.dark then nil else Components.gradient(C.ch75, C.ch68),
			if p.dark then nil else Components.stroke(C.ch75, 2),
		},
		Parent = outer,
	})
	ornaments(outer)
	local padTop = if p.title then Tokens.spacing.panelPadPlaque else Tokens.spacing.panelPad
	local content: Frame = new("Frame", {
		Name = "Content",
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = 3,
		[CHILDREN] = { Components.padding(padTop, 14, 14, 14) },
		Parent = fill,
	})
	if p.title then
		titlePlaque(p, outer)
	end
	return outer, content
end

---------------------------------------------------------------------------
-- ボタン

export type ButtonKind = "gold" | "blue" | "brown" | "disabled"

export type ButtonProps = {
	kind: ButtonKind,
	width: number,
	height: number?, -- 既定 80（メイン）。サブは 66（D-219・Guild UI）
	icon: string?,
	image: string?, -- 語の前に置く品の絵（rbxassetid。ショップの入口：D-459 ①）
	label: string?, -- ボタンの語（D-245。ui/Words の語を使う）
	cost: string?, -- 費用（ボタンの中のコインと数字）
	costIcon: string?, -- 費用の札のアイコン（既定はコイン。"" で出さない。rbxassetid なら品の絵）
	name: string?, -- インスタンスの名前（確かめ用）
	glyph: string?, -- ゲームパッドの印
	onClick: (() -> ())?,
	reason: string?, -- 押せない色のときに押すと出す理由（1行の吹き出し2秒：D-264 ②）
	rich: boolean?, -- 手応え（ui/Rich の press。D-526）。false で前の小さい沈み方
	blocked: { reason: string, target: string }?, -- 押せない色で押したとき計測に知らせる種類（D-390 Blocked。Track）
}

-- rimHi・rim：縁の金属の光（上）と影（下）。縁の線にグラデーションをかけて光沢を出す（D-395）
local KIND = {
	gold = {
		top = C.ctaGold,
		bottom = C.ctaGoldLow,
		rim = C.ctaGoldRim,
		rimHi = C.ctaGold,
		ink = C.inkDark,
		lip = C.ctaGoldRim,
	},
	blue = {
		top = C.ctaBlue,
		bottom = C.ctaBlueLow,
		rim = C.ctaBlueRim,
		rimHi = C.ctaBlue,
		ink = C.inkWhite,
		lip = C.ctaBlueRim,
	},
	brown = { top = C.ch28, bottom = C.ch13, rim = C.ch13, rimHi = C.bronzeHi, ink = C.inkLight, lip = C.ch05 },
	disabled = { top = C.ch16, bottom = C.ch16, rim = C.ch17, rimHi = C.ch17, ink = C.inkLight, lip = C.ch16 },
}

-- 縁の線の金属の光：上が明るく下が暗いグラデーション（線の色は白にしてグラデーションで色を付ける）
local function rimGradient(stroke: UIStroke, hi: Color3, lo: Color3)
	stroke.Color = Color3.new(1, 1, 1)
	local g = stroke:FindFirstChildOfClass("UIGradient")
	if g == nil then
		g = new("UIGradient", { Rotation = 90, Parent = stroke })
	end
	(g :: UIGradient).Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, hi),
		ColorSequenceKeypoint.new(0.45, hi:Lerp(lo, 0.45)),
		ColorSequenceKeypoint.new(1, lo),
	})
end

-- 面の明暗：上の縁ほど明るく、真ん中で一段落ちる（光沢の帯）→ 下へ暗く（D-395）
local function faceSequence(top: Color3, bottom: Color3, shine: boolean): ColorSequence
	if not shine then
		return ColorSequence.new(top, bottom)
	end
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, top:Lerp(Color3.new(1, 1, 1), 0.28)),
		ColorSequenceKeypoint.new(0.46, top:Lerp(Color3.new(1, 1, 1), 0.06)),
		ColorSequenceKeypoint.new(0.54, top:Lerp(bottom, 0.45)),
		ColorSequenceKeypoint.new(1, bottom),
	})
end

-- 押したときの効果音の鍵（D-393。Sfx がボタンの属性 Sfx を読む）。押せない色は Motion.reason が鳴らすので none
local function sfxOf(kind: string): string
	return if kind == "gold" then "ui_tap_main" elseif kind == "disabled" then "none" else "ui_tap"
end

-- 作ったボタンの色の種類だけを替える（金⇔茶・押せない色など：D-250 ②⑥）。厚みは作ったときのまま。
-- 押せない色（disabled）にすると押しても反応せず、厚みを隠して語を薄くする
function Components.setButtonKind(holder: Frame, kind: string)
	local k = KIND[kind]
	local face = holder:FindFirstChild("Face") :: TextButton?
	if k == nil or face == nil then
		return
	end
	local g = face:FindFirstChildOfClass("UIGradient")
	if g then
		g.Color = faceSequence(k.top, k.bottom, kind ~= "disabled")
	end
	local stroke = face:FindFirstChildOfClass("UIStroke")
	if stroke then
		rimGradient(stroke, k.rimHi, k.rim)
	end
	local enabled = kind ~= "disabled"
	face.Active = enabled
	face:SetAttribute("Sfx", sfxOf(kind))
	local lip = holder:FindFirstChild("Lip") :: Frame?
	if lip then
		lip.BackgroundColor3 = k.lip
		lip.Visible = enabled
	end
	for _, t in face:GetChildren() do
		if t:IsA("TextLabel") then
			t.TextColor3 = k.ink
			t.TextTransparency = if enabled then 0 else Tokens.transparency.disabledInk
		end
	end
end

-- 押せるボタン。戻り値は外側の枠（大きさ = 幅 × (高さ + 厚み)）
function Components.button(p: ButtonProps): Frame
	local h = math.max(p.height or Tokens.size.btnPrimaryH, Tokens.size.tapMin)
	local w = math.max(p.width, Tokens.size.tapMin)
	local k = KIND[p.kind]
	local lip = if p.kind == "gold" or p.kind == "blue" then Tokens.spacing.lip else Tokens.spacing.lipSecondary
	local radius = math.min(Tokens.radius.radiusBtn, h / 2)
	local enabled = p.kind ~= "disabled"
	local holder: Frame = new("Frame", {
		Name = p.name or "Button",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(w, h + lip),
	})
	if p.kind ~= "disabled" then
		new("Frame", {
			Name = "Lip",
			Position = UDim2.fromOffset(0, lip),
			Size = UDim2.fromOffset(w, h),
			BackgroundColor3 = k.lip,
			[CHILDREN] = { Components.corner(radius) },
			Parent = holder,
		})
	end
	local face: TextButton = new("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		Active = enabled or p.reason ~= nil,
		Size = UDim2.fromOffset(w, h),
		BackgroundColor3 = Color3.new(1, 1, 1),
		ZIndex = 2,
		[CHILDREN] = {
			Components.corner(radius),
			new("UIGradient", { Rotation = 90, Color = faceSequence(k.top, k.bottom, enabled) }),
			Components.stroke(k.rim, Tokens.spacing.rim),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 10),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
		Parent = holder,
	})
	rimGradient(face:FindFirstChildOfClass("UIStroke") :: UIStroke, k.rimHi, k.rim)
	face:SetAttribute("Sfx", sfxOf(p.kind))
	local ink = k.ink
	local inkTransparency = if enabled then 0 else Tokens.transparency.disabledInk
	local order = 0
	local function add(inst: GuiObject)
		order += 1
		inst.LayoutOrder = order
		inst.ZIndex = 3
		inst.Parent = face
	end
	if p.icon then
		local t = Components.text({ text = p.icon, size = 30, color = ink, font = Tokens.font.number })
		t.TextTransparency = inkTransparency
		add(t)
	end
	if p.image then
		local pic: ImageLabel = new("ImageLabel", {
			Name = "Image",
			Image = p.image,
			BackgroundTransparency = 1,
			ScaleType = Enum.ScaleType.Fit,
			Size = UDim2.fromOffset(h - 14, h - 14),
			ImageTransparency = if enabled then 0 else 0.35,
		})
		add(pic)
	end
	if p.label then
		-- 小さいボタン（高さ66のサブ・幅の狭いもの）は語を一段小さく（D-245。21px が下限：D-206）
		local small = h < Tokens.size.btnPrimaryH or w < 180
		local t = Components.text({
			text = p.label,
			size = if small then Tokens.text.caption else Tokens.text.button,
			color = ink,
			font = Tokens.font.display,
			stroke = p.kind == "blue",
		})
		t.TextTransparency = inkTransparency
		add(t)
	end
	if p.cost then
		local pill: Frame = new("Frame", {
			Name = "Cost",
			Size = UDim2.fromOffset(0, 40),
			AutomaticSize = Enum.AutomaticSize.X,
			BackgroundColor3 = C.ch13,
			[CHILDREN] = {
				Components.corner(20),
				Components.padding(0, 12, 0, 8),
				new("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					Padding = UDim.new(0, 6),
					SortOrder = Enum.SortOrder.LayoutOrder,
				}),
			},
		})
		if p.costIcon and string.sub(p.costIcon, 1, 13) == "rbxassetid://" then
			local pic: ImageLabel = new("ImageLabel", {
				Name = "CostImage",
				Image = p.costIcon,
				BackgroundTransparency = 1,
				ScaleType = Enum.ScaleType.Fit,
				Size = UDim2.fromOffset(34, 34),
				LayoutOrder = 1,
				Parent = pill,
			})
			pic.ZIndex = 3
		elseif p.costIcon ~= "" then
			local coin = Components.text({
				text = p.costIcon or Components.icon.coin,
				size = 21,
				color = C.coinGold,
				font = Tokens.font.number,
			})
			coin.LayoutOrder = 1
			coin.Parent = pill
		end
		local amount = Components.text({ text = p.cost, size = 23, color = C.inkLight, font = Tokens.font.number })
		amount.Name = "Amount" -- 長押し中に書き換える（Components.setCost）
		amount.LayoutOrder = 2
		amount.Parent = pill
		add(pill)
	end
	if enabled then
		if p.rich ~= false then
			-- Rich は Components を使うので、ここで読み込む
			local Rich = require("./Rich") :: any
			Rich.press(holder, face, lip)
		else
			face.MouseButton1Down:Connect(function()
				face.Position = UDim2.fromOffset(0, lip - 1)
			end)
			local function up()
				face.Position = UDim2.fromOffset(0, 0)
			end
			face.MouseButton1Up:Connect(up)
			face.MouseLeave:Connect(up)
		end
		if p.onClick then
			face.Activated:Connect(p.onClick)
		end
	elseif p.reason then
		-- 灰色のボタンも押せて、押すと理由を出す（D-264 ②）。Motion は Components を使うので、ここで読み込む
		local reason = p.reason
		local blocked = p.blocked
		face.Activated:Connect(function()
			local Motion = require("./Motion") :: any
			Motion.reason(face, reason)
			if blocked then
				local Track = require("../Track") :: any
				Track.blocked(blocked.reason, blocked.target)
			end
		end)
	end
	if p.glyph then
		Components.padGlyph(p.glyph, face)
	end
	return holder
end

export type SwitchProps = {
	on: boolean,
	width: number,
	label: string,
	name: string?,
	onClick: (() -> ())?,
	height: number?, -- 見た目の高さ（小さいスイッチ：D-336）。押せる範囲は tapMin のまま（D-210）
}

-- オン／オフのスイッチ（形で分かる：D-269 ②）。茶のボタンの中に語と、つまみが左右に動く溝。
-- オンは溝が緑でつまみが右、オフは暗い溝でつまみが左
function Components.switchButton(p: SwitchProps): Frame
	local h = p.height or Tokens.size.tapMin
	local k = h / Tokens.size.tapMin -- 溝とつまみの縮め方
	local holder: Frame = new("Frame", {
		Name = p.name or "Switch",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(p.width, h + Tokens.spacing.lipSecondary),
	})
	new("Frame", {
		Name = "Lip",
		Position = UDim2.fromOffset(0, Tokens.spacing.lipSecondary),
		Size = UDim2.fromOffset(p.width, h),
		BackgroundColor3 = C.ch13,
		[CHILDREN] = { Components.corner(h / 2) },
		Parent = holder,
	})
	local face: TextButton = new("TextButton", {
		Name = "Face",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(p.width, h),
		BackgroundColor3 = C.ch28,
		ZIndex = 2,
		[CHILDREN] = { Components.corner(h / 2), Components.stroke(C.bronze, Tokens.spacing.rim) },
		Parent = holder,
	})
	face:SetAttribute("Sfx", "ui_toggle")
	local word =
		Components.text({ text = p.label, size = Tokens.text.caption, color = C.inkLight, font = Tokens.font.display })
	word.AnchorPoint = Vector2.new(0, 0.5)
	word.Position = UDim2.new(0, 20, 0.5, 0)
	word.ZIndex = 3
	word.Parent = face
	local track: Frame = new("Frame", {
		Name = "Track",
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -16, 0.5, 0),
		Size = UDim2.fromOffset(math.floor(56 * k), math.floor(30 * k)),
		BackgroundColor3 = if p.on then C.okGreen else C.ch13,
		ZIndex = 3,
		[CHILDREN] = { Components.corner(15 * k), Components.stroke(C.ch16, 2) },
		Parent = face,
	})
	new("Frame", {
		Name = "Knob",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(if p.on then 1 else 0, if p.on then -15 * k else 15 * k, 0.5, 0),
		Size = UDim2.fromOffset(math.floor(24 * k), math.floor(24 * k)),
		BackgroundColor3 = C.inkWhite,
		ZIndex = 4,
		[CHILDREN] = { Components.corner(12 * k) },
		Parent = track,
	})
	face.MouseButton1Down:Connect(function()
		face.Position = UDim2.fromOffset(0, Tokens.spacing.lipSecondary - 1)
	end)
	local function up()
		face.Position = UDim2.fromOffset(0, 0)
	end
	face.MouseButton1Up:Connect(up)
	face.MouseLeave:Connect(up)
	if p.onClick then
		face.Activated:Connect(p.onClick)
	end
	if h < Tokens.size.tapMin then
		-- 見た目は小さくても、押せる範囲は tapMin の高さ（D-210）
		local hit: TextButton = new("TextButton", {
			Name = "Hit",
			Text = "",
			BackgroundTransparency = 1,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.fromScale(0, 0.5),
			Size = UDim2.new(1, 0, 0, Tokens.size.tapMin),
			ZIndex = 6,
			Parent = holder,
		})
		hit:SetAttribute("Sfx", "ui_toggle")
		if p.onClick then
			hit.Activated:Connect(p.onClick)
		end
	end
	return holder
end

-- 閉じる ×（右上。重ねた面なら面の右上の角、画面いっぱいなら帯のすぐ下：D-222）
function Components.closeButton(onClick: () -> ()): TextButton
	local size = Tokens.size.closeSize
	local round = skinOf("round") -- 二重の真鍮の輪（D-395）。読めなければ線の縁
	local b: TextButton = new("TextButton", {
		Name = "Close",
		Text = "",
		AutoButtonColor = false,
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = C.closeFill,
		BackgroundTransparency = if round then 1 else 0,
		ZIndex = 30,
		[CHILDREN] = {
			Components.corner(size / 2),
			if round then nil else Components.stroke(C.bronze, 3),
			if round
				then new("Frame", {
					Name = "Fill",
					Position = UDim2.fromOffset(round.inset, round.inset),
					Size = UDim2.new(1, -round.inset * 2, 1, -round.inset * 2),
					BackgroundColor3 = Color3.new(1, 1, 1),
					ZIndex = 30,
					[CHILDREN] = {
						Components.corner(size / 2),
						Components.gradient(C.closeFill:Lerp(C.selOrangeLow, 0.35), C.closeFill:Lerp(C.ch05, 0.3)),
					},
				})
				else nil,
			if round
				then new("ImageLabel", {
					Name = "Rim",
					Image = round.image,
					BackgroundTransparency = 1,
					Size = UDim2.fromScale(1, 1),
					ZIndex = 30,
				})
				else nil,
			(function()
				local t = Components.text({
					text = Components.icon.close,
					size = 30,
					color = C.inkLight,
					font = Tokens.font.number,
				})
				t.AutomaticSize = Enum.AutomaticSize.None
				t.Size = UDim2.fromScale(1, 1)
				t.ZIndex = 31
				return t
			end)(),
		},
	})
	b:SetAttribute("Sfx", "ui_back")
	b.Activated:Connect(onClick)
	Components.padGlyph("B", b)
	return b
end

---------------------------------------------------------------------------
-- 能力の行（D-220：アイコン＋表記＋棒＋数字。棒は暗い溝に暖色1つ：D-222 ⑩）

export type StatRowProps = {
	stat: string, -- "str" | "mag" | "agi" | "dex" | "hp"
	label: string, -- STR など（D-220 の例外）
	value: number,
	min: number,
	max: number,
	big: boolean?, -- 攻撃に使う能力と HP は太く
	marks: number?, -- 伸びやすさの ▲ の数（上位2つだけ）
	prev: number?, -- 前回の値（引き直しの画面：目盛り＋差）
}

function Components.statRow(p: StatRowProps): Frame
	local row: Frame = new("Frame", {
		Name = "Stat_" .. p.stat,
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundColor3 = C.ch75,
		[CHILDREN] = {
			Components.corner(6),
			Components.padding(0, 12, 0, 12),
			new("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, 12),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
		},
	})
	local function put(inst: GuiObject, order: number)
		inst.LayoutOrder = order
		inst.Parent = row
	end
	-- アイコン：能力の形（拳・星・羽・的・ハート）を能力の色で（D-149・D-222 ⑩）
	local statIcon = Components.text({ text = "@stat_" .. p.stat, size = 28, color = STAT_COLOR[p.stat] or C.inkMid })
	statIcon.Name = "Icon"
	put(statIcon, 1)
	local label = Components.text({
		text = p.label,
		size = Tokens.text.body,
		color = C.inkDark,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	label.AutomaticSize = Enum.AutomaticSize.None
	label.Size = UDim2.fromOffset(64, 30)
	put(label, 2)
	local marks = Components.text({
		text = string.rep(Components.plain(Components.icon.up), p.marks or 0),
		size = 21,
		color = C.inkMid,
		font = Tokens.font.number,
		xAlign = Enum.TextXAlignment.Left,
	})
	marks.AutomaticSize = Enum.AutomaticSize.None
	marks.Size = UDim2.fromOffset(48, 30)
	put(marks, 3)
	-- 棒
	local barH = if p.big then Tokens.size.barHLg else Tokens.size.barH
	local deltaW = if p.prev then 76 else 0
	local track: Frame = new("Frame", {
		Name = "Bar",
		Size = UDim2.new(1, -(30 + 64 + 48 + 12 * 4 + deltaW), 0, barH),
		BackgroundColor3 = C.barTrack,
		ClipsDescendants = true,
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar) },
	})
	put(track, 4)
	local range = math.max(1, p.max - p.min)
	local frac = math.clamp((p.value - p.min) / range, 0, 1)
	new("Frame", {
		Name = "Fill",
		Position = UDim2.fromOffset(2, 2),
		Size = UDim2.new(frac, -4, 1, -4),
		BackgroundColor3 = Color3.new(1, 1, 1),
		[CHILDREN] = { Components.corner(Tokens.radius.radiusBar), Components.gradient(C.barFill, C.barFillLow) },
		Parent = track,
	})
	if p.prev then
		local pf = math.clamp((p.prev - p.min) / range, 0, 1)
		new("Frame", {
			Name = "PrevTick",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.fromScale(pf, 0),
			Size = UDim2.new(0, 4, 1, 0),
			BackgroundColor3 = C.inkLight,
			ZIndex = 3,
			Parent = track,
		})
	end
	-- 溝の内側の影を棒の上に重ねる（くぼんで見せる：D-395。面は敷かない）
	local groove = Components.skin("well", { name = "Groove", height = barH })
	groove.ZIndex = 3
	groove.Parent = track
	local num = Components.text({
		text = tostring(p.value),
		size = 23,
		color = C.inkWhite,
		font = Tokens.font.number,
		stroke = true,
	})
	num.AutomaticSize = Enum.AutomaticSize.None
	num.Size = UDim2.fromScale(1, 1)
	num.ZIndex = 4
	num.Parent = track
	if p.prev then
		local d = p.value - p.prev
		local txt = if d > 0
			then Components.plain(Components.icon.up) .. d
			elseif d < 0 then Components.plain(Components.icon.down) .. -d
			else ""
		local delta = Components.text({
			text = txt,
			size = Tokens.text.body,
			color = if d >= 0 then C.up else C.warn,
			font = Tokens.font.number,
			xAlign = Enum.TextXAlignment.Left,
		})
		delta.AutomaticSize = Enum.AutomaticSize.None
		delta.Size = UDim2.fromOffset(deltaW - 12, 30)
		put(delta, 5)
	end
	return row
end

-- 能力の行の上に置く見出しの段（D-288）：statRow の ▲ の列の真上に語（Growth）を出す。
--   ▲ だけでは何の印か分からなかった（13歳のプレイテスト）。列の位置は statRow と同じ並び（余白12＋アイコン32＋間12＋語64＋間12）
Components.STAT_HEADER_H = 22
function Components.statHeader(word: string): Frame
	local row: Frame = new("Frame", {
		Name = "StatHeader",
		Size = UDim2.new(1, 0, 0, Components.STAT_HEADER_H),
		BackgroundTransparency = 1,
	})
	local t = Components.text({
		text = word,
		size = Tokens.text.caption,
		color = C.inkMid,
		font = Tokens.font.bodyStrong,
		xAlign = Enum.TextXAlignment.Left,
	})
	t.Name = "Growth"
	t.AutomaticSize = Enum.AutomaticSize.None
	t.Position = UDim2.fromOffset(12 + 32 + 12 + 64 + 12, 0)
	t.Size = UDim2.fromOffset(120, Components.STAT_HEADER_H)
	t.Parent = row
	return row
end

---------------------------------------------------------------------------
-- 札・吹き出し

-- 一時的な札（ゴールドなどが増減する瞬間だけ出す：D-218 ⑥）
-- text は文字か、アイコンと語の並び（{ "Warrior", "@rebirth", "1" }：Components.setParts）
function Components.chip(icon: string, text: string | { string }, iconColor: Color3?): Frame
	local word = Components.text({
		text = if type(text) == "string" then text else "",
		size = Tokens.text.body,
		color = C.inkLight,
		font = Tokens.font.number,
	})
	if type(text) == "table" then
		Components.setParts(word, text)
	end
	-- 外の枠に丸札の下地（D-395）、中の列にアイコンと語を並べる（並べる枠には下地を敷けないため）
	local chip: Frame = new("Frame", {
		Name = "Chip",
		Size = UDim2.fromOffset(0, Tokens.size.chipH),
		AutomaticSize = Enum.AutomaticSize.X,
		BackgroundColor3 = C.ch10,
		[CHILDREN] = {
			Components.corner(Tokens.size.chipH / 2),
			Components.stroke(C.ch16, 2),
			new("Frame", {
				Name = "Row",
				BackgroundTransparency = 1,
				Size = UDim2.fromOffset(0, Tokens.size.chipH),
				AutomaticSize = Enum.AutomaticSize.X,
				ZIndex = 2,
				[CHILDREN] = {
					Components.padding(0, 18, 0, 14),
					new("UIListLayout", {
						FillDirection = Enum.FillDirection.Horizontal,
						VerticalAlignment = Enum.VerticalAlignment.Center,
						Padding = UDim.new(0, 10),
						SortOrder = Enum.SortOrder.LayoutOrder,
					}),
					Components.text({
						text = icon,
						size = 25,
						color = iconColor or C.coinGold,
						font = Tokens.font.number,
					}),
					word,
				},
			}),
		},
	})
	Components.backdrop(chip, "pill", { material = "tag" })
	return chip
end

-- NPC の吹き出し（D-220：NPC の台詞は文字で出してよい）
function Components.speechBubble(text: string, width: number): Frame
	local bubble: Frame = new("Frame", {
		Name = "SpeechBubble",
		Size = UDim2.fromOffset(width, 0),
		AutomaticSize = Enum.AutomaticSize.Y,
		BackgroundColor3 = C.ch75,
		[CHILDREN] = {
			Components.corner(Tokens.radius.radiusLg),
			Components.stroke(C.ch16, 2),
			Components.padding(18, 24, 18, 24),
		},
	})
	local t = Components.text({ text = text, size = 28, color = C.inkDark, font = Tokens.font.bodyStrong })
	t.AutomaticSize = Enum.AutomaticSize.Y
	t.Size = UDim2.fromScale(1, 0)
	t.TextWrapped = true
	t.Parent = bubble
	return bubble
end

return Components
