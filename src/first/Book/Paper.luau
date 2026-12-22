--!strict
-- 紙の切り絵を作る道具（読み込み画面「写本」）。
--   輪郭（点の並び）を三角形に分け、三角形1つをくさび形のパーツ2つで組む。画像もメッシュも読み込まないので、すぐ出せる。
--   1枚の紙（Sheet）は、付け根（ちょうつがい）からの相対の位置でパーツを覚え、付け根を動かすと全部が付いてくる。

local Workspace = game:GetService("Workspace")

local Paper = {}

export type Sheet = {
	parts: { BasePart },
	rels: { CFrame },
	parent: Instance,
}

function Paper.sheet(parent: Instance): Sheet
	return { parts = {}, rels = {}, parent = parent }
end

local function add(s: Sheet, p: BasePart, rel: CFrame, color: Color3, material: Enum.Material?)
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Material = material or Enum.Material.SmoothPlastic
	p.Color = color
	p.CastShadow = material ~= Enum.Material.Neon
	p.CFrame = rel
	p.Parent = s.parent
	table.insert(s.parts, p)
	table.insert(s.rels, rel)
end

-- 四角（左下 x, y と幅・高さ）
function Paper.rect(
	s: Sheet,
	x: number,
	y: number,
	w: number,
	h: number,
	z: number,
	t: number,
	color: Color3,
	m: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Size = Vector3.new(w, h, t)
	add(s, p, CFrame.new(x + w / 2, y + h / 2, z), color, m)
	return p
end

-- 丸（中心 x, y）
function Paper.disc(
	s: Sheet,
	x: number,
	y: number,
	r: number,
	z: number,
	t: number,
	color: Color3,
	m: Enum.Material?
): Part
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(t, r * 2, r * 2)
	add(s, p, CFrame.new(x, y, z) * CFrame.Angles(0, math.pi / 2, 0), color, m)
	return p
end

function Paper.block(s: Sheet, size: Vector3, rel: CFrame, color: Color3, m: Enum.Material?): Part
	local p = Instance.new("Part")
	p.Size = size
	add(s, p, rel, color, m)
	return p
end

-- 三角形（XY の面。厚み t）
local function tri(
	s: Sheet,
	a2: Vector2,
	b2: Vector2,
	c2: Vector2,
	z: number,
	t: number,
	col: Color3,
	m: Enum.Material?
)
	local a, b, c = Vector3.new(a2.X, a2.Y, z), Vector3.new(b2.X, b2.Y, z), Vector3.new(c2.X, c2.Y, z)
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local cross = ac:Cross(ab)
	if cross.Magnitude < 1e-4 then
		return
	end
	local right = cross.Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	local l1, l2 = math.abs(ab:Dot(back)), math.abs(ac:Dot(back))
	if l1 > 0.02 then
		local w = Instance.new("WedgePart")
		w.Size = Vector3.new(t, height, l1)
		add(s, w, CFrame.fromMatrix((a + b) / 2, right, up, back), col, m)
	end
	if l2 > 0.02 then
		local w = Instance.new("WedgePart")
		w.Size = Vector3.new(t, height, l2)
		add(s, w, CFrame.fromMatrix((a + c) / 2, -right, up, -back), col, m)
	end
end

local function cross2(o: Vector2, a: Vector2, b: Vector2): number
	return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
end

-- 多角形（へこんだ形もよい）。pts は { x1, y1, x2, y2, ... }
function Paper.poly(s: Sheet, pts: { number }, z: number, t: number, color: Color3, m: Enum.Material?)
	local v: { Vector2 } = {}
	for i = 1, #pts, 2 do
		table.insert(v, Vector2.new(pts[i], pts[i + 1]))
	end
	local area = 0
	for i = 1, #v do
		local a, b = v[i], v[i % #v + 1]
		area += a.X * b.Y - b.X * a.Y
	end
	if area < 0 then -- 反時計回りにそろえる
		local r = {}
		for i = #v, 1, -1 do
			table.insert(r, v[i])
		end
		v = r
	end
	local guard = 0
	while #v > 3 and guard < 400 do
		guard += 1
		local cut = false
		for i = 1, #v do
			local a, b, c = v[(i - 2) % #v + 1], v[i], v[i % #v + 1]
			if cross2(a, b, c) > 1e-6 then
				local clean = true
				for _, p in v do
					if
						p ~= a
						and p ~= b
						and p ~= c
						and cross2(a, b, p) >= 0
						and cross2(b, c, p) >= 0
						and cross2(c, a, p) >= 0
					then
						clean = false
						break
					end
				end
				if clean then
					tri(s, a, b, c, z, t, color, m)
					table.remove(v, i)
					cut = true
					break
				end
			end
		end
		if not cut then
			break
		end
	end
	if #v == 3 then
		tri(s, v[1], v[2], v[3], z, t, color, m)
	end
end

-- 帯（中心線の点と、その点での半分の幅）。竜の胴など
function Paper.ribbon(s: Sheet, pts: { { number } }, z: number, t: number, color: Color3, m: Enum.Material?)
	local l, r = {}, {}
	for i, p in pts do
		local a, b = pts[math.max(1, i - 1)], pts[math.min(#pts, i + 1)]
		local d = Vector2.new(b[1] - a[1], b[2] - a[2]).Unit
		local n = Vector2.new(-d.Y, d.X) * p[3]
		table.insert(l, Vector2.new(p[1], p[2]) + n)
		table.insert(r, Vector2.new(p[1], p[2]) - n)
	end
	for i = 1, #pts - 1 do
		tri(s, l[i], r[i], r[i + 1], z, t, color, m)
		tri(s, l[i], r[i + 1], l[i + 1], z, t, color, m)
	end
end

-- 付け根を base に置く
function Paper.place(s: Sheet, base: CFrame)
	local cfs = table.create(#s.parts)
	for i, r in s.rels do
		cfs[i] = base * r
	end
	Workspace:BulkMoveTo(s.parts, cfs, Enum.BulkMoveMode.FireCFrameChanged)
end

return Paper
