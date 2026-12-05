--!strict
-- A/B テストの値の上書き（D-389。MA-4。設計 docs/reports/Analytics_design.md §5）
-- 上書きできるのは src/data/Analytics.luau の overrides に載せた値だけ（範囲つき）。一覧にない値・範囲の外の値・型の違う値は使わない。
-- Roblox API は使わない：値を読む関数（サーバーが ConfigService の GetValue を渡す）を受け取る。
--
--   Overrides.resolve(list, get)         一覧の値を読み、使える値だけを { [config] = 数 } で返す
--   Overrides.master(raw, values, list)  元のデータを写して値を書き、マスターデータを作り直す（検証も通す）。失敗なら nil と理由
--   Overrides.sync(old, new)             作り直したマスターデータを、今のマスターデータの表に書き写す（表の同一性を保つ。端末用）
--
-- 一覧の1行：{ config = "hire_cost", path = "Constants.hireCost", min = 300, max = 1200, integer = true }
--   config＝ConfigService のキー。path＝src/data の中の場所（「.」区切り、数は配列の番号）。

local MasterData = require("./MasterData")

local Overrides = {}

export type Entry = { config: string, path: string, min: number, max: number, integer: boolean? }

local function segments(path: string): { string | number }
	local out: { string | number } = {}
	for part in string.gmatch(path, "[^%.]+") do
		local n = tonumber(part)
		table.insert(out, if n then n else part)
	end
	return out
end

-- path の値（なければ nil）
function Overrides.read(data: any, path: string): any
	local cur = data
	for _, k in segments(path) do
		if type(cur) ~= "table" then
			return nil
		end
		cur = cur[k]
	end
	return cur
end

-- 値が一覧の行に合うか（数・範囲の中・整数の指定）
function Overrides.accepts(e: Entry, v: any): boolean
	if type(v) ~= "number" or v ~= v then
		return false
	end
	if v < e.min or v > e.max then
		return false
	end
	if e.integer and v ~= math.floor(v) then
		return false
	end
	return true
end

-- get(config) が返した値のうち、使えるものだけ。get が nil を返したキー（テストなし）は入れない
function Overrides.resolve(list: { Entry }, get: (string) -> any): { [string]: number }
	local out = {}
	for _, e in list do
		local v = get(e.config)
		if v ~= nil and Overrides.accepts(e, v) then
			out[e.config] = v
		end
	end
	return out
end

local function deepClone(v: any, seen: { [any]: any }): any
	if type(v) ~= "table" then
		return v
	end
	if seen[v] then
		return seen[v]
	end
	local out = {}
	seen[v] = out
	for k, x in v do
		out[deepClone(k, seen)] = deepClone(x, seen)
	end
	return out
end

-- 元のデータ（master.raw）を写して値を書き、マスターデータを作り直す。値が1つもなければ nil（元のままでよい）
function Overrides.master(raw: any, values: { [string]: number }, list: { Entry }): (any?, string?)
	if next(values) == nil then
		return nil, nil
	end
	local data = deepClone(raw, {})
	for _, e in list do
		local v = values[e.config]
		if v ~= nil then
			local segs = segments(e.path)
			local cur = data
			for i = 1, #segs - 1 do
				cur = cur[segs[i]]
				if type(cur) ~= "table" then
					return nil, `場所がない: {e.path}`
				end
			end
			cur[segs[#segs]] = v
		end
	end
	local ok, masterOrErr = pcall(MasterData.load, data)
	if not ok then
		return nil, tostring(masterOrErr)
	end
	return masterOrErr, nil
end

-- new の中身を old に書き写す（old の表をそのまま使い続けている所にも新しい値が届く）。構造は同じ前提（値だけが違う）
function Overrides.sync(old: any, new: any)
	local seen: { [any]: boolean } = {}
	local function walk(o: any, n: any)
		if seen[o] then
			return
		end
		seen[o] = true
		-- 凍らせた表（マスターデータのいちばん外側）は書き換えられないので、中の表だけをたどる
		local frozen = table.isfrozen(o)
		for k, nv in n do
			local ov = o[k]
			if type(nv) == "table" and type(ov) == "table" then
				walk(ov, nv)
			elseif not frozen then
				o[k] = nv
			end
		end
	end
	walk(old, new)
end

return Overrides
