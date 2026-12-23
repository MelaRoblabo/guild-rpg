--!strict
-- 使わない Roblox 標準の機能を切る（D-509）。キャラクターを出さないので、キャラクターのための機能はどれも効かない。
--   - 部品：持ち物・エモート・体力・自分の映像（Self View）・アバター切り替え
--   - Roblox メニューの「リセット」（リスポーン）ボタン
--   - スマホの標準のスティックとジャンプボタン
--   チャット・プレイヤー一覧・ボイスは残す（D-353・D-509）。撮影（Captures）と標準のショップも切らない。
--   移動・視点・シフトロックの選択は、StarterPlayer の設定で閉じる（default.project.json）。

local GuiService = game:GetService("GuiService")
local StarterGui = game:GetService("StarterGui")

local OFF = {
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.EmotesMenu,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.SelfView,
	Enum.CoreGuiType.AvatarSwitcher,
}
-- 入った直後は Roblox 側の準備ができておらず失敗することがあるので、通るまでくり返す
local TRIES = 60
local WAIT = 0.5

local CoreUi = {}

local function untilOk(name: string, f: () -> ())
	task.spawn(function()
		local err: any
		for _ = 1, TRIES do
			local ok, e = pcall(f)
			if ok then
				return
			end
			err = e
			task.wait(WAIT)
		end
		warn(`[CoreUi] {name} を切れない: {err}`)
	end)
end

function CoreUi.close()
	for _, t in OFF do
		untilOk(t.Name, function()
			StarterGui:SetCoreGuiEnabled(t, false)
		end)
	end
	untilOk("ResetButton", function()
		StarterGui:SetCore("ResetButtonCallback", false)
	end)
	untilOk("TouchControls", function()
		GuiService.TouchControlsEnabled = false
	end)
end

return CoreUi
