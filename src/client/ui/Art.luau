--!strict
-- 絵のアセット（15章 §4）。装備・道具・宝箱・モンスター・ダンジョンの背景の画像を引き、枠に入れる。
-- 冒険者のバストアップは ui/Portrait。画像がないものは何もしないので、呼び出し側の仮の印が残る。

local EquipmentLook = require("@game/ReplicatedStorage/Core/EquipmentLook")
local Create = require("./Create")
local master = require("../Master")

local Art = {}

local images = master.images or {}

function Art.equip(item: any): string?
	if item == nil then
		return nil
	end
	return EquipmentLook.image(item, master)
end

function Art.item(itemId: string?): string?
	return if itemId and images.items then images.items[itemId] else nil
end

function Art.monster(monsterId: string?): string?
	return if monsterId and images.monsters then images.monsters[monsterId] else nil
end

-- モンスターの絵を左右反転して出す（ImageRect を逆向きに切り出す。絵の1辺は Images.monsterPx）
function Art.flipMonster(img: ImageLabel, on: boolean)
	local px = images.monsterPx
	if on and type(px) == "number" then
		img.ImageRectOffset = Vector2.new(px, 0)
		img.ImageRectSize = Vector2.new(-px, px)
	else
		img.ImageRectOffset = Vector2.zero
		img.ImageRectSize = Vector2.zero
	end
end

-- モンスターの顔のあたり（絵の上の真ん中）を切り出し、左右反転して出す（小さな丸の印用）
function Art.monsterFace(img: ImageLabel)
	local px = images.monsterPx
	if type(px) == "number" then
		img.ImageRectOffset = Vector2.new(px * 0.8, px * 0.06)
		img.ImageRectSize = Vector2.new(-px * 0.6, px * 0.6)
	end
end

function Art.background(dungeonId: string?): string?
	if dungeonId == nil or images.backgrounds == nil then
		return nil
	end
	-- 深層（D-407）は元のダンジョンの背景（色替えの絵ができるまで）
	local d = master.dungeons[dungeonId]
	if images.backgrounds[dungeonId] then
		return images.backgrounds[dungeonId]
	end
	-- 大型ダンジョン（D-441）は、専用の絵ができるまで解放の条件のダンジョンの絵（仮）
	local from = if d and d.deepOf then d.deepOf elseif d and d.layerFloors then d.unlockAfterClear else nil
	return if from then Art.background(from) else nil
end

-- レアダンジョンの中の背景（D-304）
function Art.rareDungeonBackground(): string?
	return if images.eventBackgrounds then images.eventBackgrounds.rareDungeon else nil
end

-- マップイベントの絵（kind：rareDungeon・raid・merchant。D-304・D-309）
function Art.eventBackground(kind: string): string?
	return if images.eventBackgrounds then images.eventBackgrounds[kind] else nil
end

-- 開封演出のエフェクトの絵（D-321）。上げていなければ Roblox の標準の絵で代わりに出す（代わりがないものは nil）
local FX_FALLBACK: { [string]: string } = {
	flare = "rbxasset://textures/particles/sparkles_main.dds",
	sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	orb = "rbxasset://textures/particles/sparkles_main.dds",
	feather = "rbxasset://textures/particles/sparkles_main.dds",
	smoke = "rbxasset://textures/particles/smoke_main.dds",
}
function Art.fx(key: string): string?
	local v = if images.fx then images.fx[key] else nil
	if v and v ~= "" then
		return v
	end
	return FX_FALLBACK[key]
end

-- 演出の模型（Images.meshes）：{ mesh, texture }。切り抜きの絵を使う模型は texture の代わりに look（worlds/looks の名前）。なければ nil
function Art.mesh(key: string): { mesh: string, texture: string?, look: string? }?
	return if images.meshes then images.meshes[key] else nil
end

-- ハンコの絵（Images.stamps）。語（"Clear!"・"HIRED" など）の英字だけを小文字にしてキーにする。なければ nil
function Art.stamp(word: string): string?
	local key = string.lower((string.gsub(word, "[^%a]", "")))
	return if images.stamps then images.stamps[key] else nil
end

-- 探索のイベントの絵（Images.events のキー：trap・fountain。D-336）
function Art.event(key: string): string?
	return if images.events then images.events[key] else nil
end

-- 報酬の絵（Images.rewards のキー。例 "gold"：ゴールドの山。D-335）
function Art.reward(key: string): string?
	return if images.rewards then images.rewards[key] else nil
end

-- 画面いっぱいの場面の背景（Images.scenes のキー。例 "guild_hall"）
function Art.scene(key: string): string?
	return if images.scenes then images.scenes[key] else nil
end

-- ショップの絵（Images.shop のキー。pass_speed2x・pass_vip・entry：D-459）
function Art.shop(key: string): string?
	return if images.shop then images.shop[key] else nil
end

function Art.npc(npcId: string): string?
	return if images.npcs then images.npcs[npcId] else nil
end

-- UIアイコン（白1色。色は ImageColor3 で塗る：D-149）。key は Images.ui のキー（例 "guild"）
-- 面の質感の部品（Images.skin のキー：frame・card・well・pill など。D-395）
function Art.skin(key: string): any?
	return if images.skin then images.skin[key] else nil
end

function Art.ui(key: string): string?
	return if images.ui then images.ui[key] else nil
end

-- ワールドマップの絵（左から順の1024×720）とマップのギルド
function Art.mapTiles(): { string }
	return if images.map and images.map.tiles then images.map.tiles else {}
end

function Art.mapGuild(): string?
	return if images.map then images.map.guild else nil
end

-- 並べる枠（UIListLayout）の中に置く小さな絵（アイコン・メダル）。color を渡すと白1色の絵をその色で塗る
function Art.icon(image: string?, size: number, order: number?, color: Color3?, zIndex: number?): ImageLabel?
	if image == nil then
		return nil
	end
	return Create.new("ImageLabel", {
		Name = "Icon",
		Image = image,
		ImageColor3 = color or Color3.new(1, 1, 1),
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(size, size),
		ScaleType = Enum.ScaleType.Fit,
		LayoutOrder = order or 0,
		ZIndex = zIndex or 1,
	})
end

-- 宝箱（レアリティの rank。open＝開いた箱）
function Art.chest(rank: number?, open: boolean?): string?
	-- 絵のないレアリティ（7・8段目：D-407。絵ができるまで）は一番上の絵を使う
	local c = if rank and images.chests then images.chests[math.min(rank, #images.chests)] else nil
	if c == nil then
		return nil
	end
	return if open then c.open else c.closed
end

-- 模型の表面（SurfaceAppearance）は、一度画面に描かれるまで作られない（それまで白い）。
-- 点ほどの大きさの写しをカメラの前に少しの間置いて、作らせておく
local WARM_SECONDS = 6
local WARM_SCALE = 0.004
local function warmModel(template: Model)
	local RunService = game:GetService("RunService")
	local copy = template:Clone()
	copy.Name = "ChestWarm"
	for _, d in copy:GetDescendants() do
		if d:IsA("BasePart") then
			d.CastShadow = false
		end
	end
	copy:ScaleTo(copy:GetScale() * WARM_SCALE)
	copy.Parent = workspace
	local started = os.clock()
	while os.clock() - started < WARM_SECONDS do
		local camera = workspace.CurrentCamera
		if camera then
			copy:PivotTo(camera.CFrame * CFrame.new(0, 0, -3))
		end
		RunService.PreRender:Wait()
	end
	copy:Destroy()
end

-- 開封の演出で使う宝箱の絵（閉じた・開いた）を先に読み込む（初めて使うときに間に合わず、何も映らないため：D-267）
function Art.preloadChests()
	local list: { any } = {}
	for _, c in (images.chests or {}) :: { any } do
		table.insert(list, c.closed)
		table.insert(list, c.open)
	end
	-- 3D の宝箱（ReplicatedStorage.FxAssets.Chest）の形と表面。表面の絵は番号で頼まないと読まれず、初めて出たとき白い箱になる
	-- （模型の SurfaceAppearance の番号はスクリプトから読めないので、同じ番号を Images の fx に置く）
	for _, key in { "chest_color", "chest_normal", "chest_rough" } do
		table.insert(list, images.fx[key])
	end
	local assets = game:GetService("ReplicatedStorage"):FindFirstChild("FxAssets")
	local chest = assets and assets:FindFirstChild("Chest")
	for _, d in if chest then chest:GetChildren() else {} do
		if d:IsA("MeshPart") then
			table.insert(list, d)
		end
	end
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(list)
		end)
		if chest and chest:IsA("Model") then
			warmModel(chest)
		end
	end)
end

-- 絵を先に読み込む（使う前に。読み込みが間に合わずに何も映らないのを防ぐ）
function Art.preload(list: { string })
	if #list == 0 then
		return
	end
	task.spawn(function()
		pcall(function()
			game:GetService("ContentProvider"):PreloadAsync(list)
		end)
	end)
end

-- 持っている装備の絵を先に読み込む（倉庫・開封で初めて出すときに待たないため：D-426）。一度頼んだ絵はもう頼まない
local requestedEquip: { [string]: boolean } = {}
function Art.preloadEquipment(equipment: { [string]: any }?)
	local list = {}
	for _, item in equipment or {} do
		local img = Art.equip(item)
		if img and not requestedEquip[img] then
			requestedEquip[img] = true
			table.insert(list, img)
		end
	end
	Art.preload(list)
end

export type PutOptions = {
	inset: number?, -- 枠の内側の余白（px）
	scaleType: Enum.ScaleType?, -- 既定は Fit（背景は Crop）
	zIndex: number?,
	transparency: number?,
}

-- frame に画像を入れる。入れたら作った ImageLabel を返す（呼び出し側は仮の印を隠す）
function Art.put(frame: GuiObject, image: string?, opts: PutOptions?): ImageLabel?
	if image == nil then
		return nil
	end
	local o: PutOptions = opts or {}
	local old = frame:FindFirstChild("Art")
	if old then
		old:Destroy()
	end
	local inset = o.inset or 0
	local img: ImageLabel = Create.new("ImageLabel", {
		Name = "Art",
		Image = image,
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -inset * 2, 1, -inset * 2),
		ScaleType = o.scaleType or Enum.ScaleType.Fit,
		ImageTransparency = o.transparency or 0,
		ZIndex = o.zIndex or (frame.ZIndex + 1),
		Parent = frame,
	})
	local corner = frame:FindFirstChildOfClass("UICorner")
	if corner then
		corner:Clone().Parent = img
	end
	return img
end

return Art
