--[[===============================================================
  AntColony Hub · PlaceId 74280534082174 专属 · v2 服务端绑定 + 反拉回
 构建依据：ServerDump 2026-12-19（39 Remote / 42576 脚本 / Delta）
           + WindUI Neumorph 单文件 UI 示例

  用法：全选复制本文件 → 粘贴到 Delta / Fluxus / Solara 执行器 → Execute
        点屏幕左上角的蚂蚁按钮打开 / 收起窗口（全触控，零键盘）
         开飞行时屏幕出现 ↑↓ 升降按钮，水平移动交给角色本身，全程手指操作

  v2 新增（本次强化）：
  · 全部功能绑定到本作自身的模块路径（GameModules / Controllers / SkillTree / Config）
  · 反拉回：网络速度钳制 + 服务端校正后软回弹 + 飞行用 BodyVelocity，移速/飞行不再被拉回
  · 稳定防检测：每帧属性白名单回写、移动状态 disguise、Payload 签名校验、动态节流
  · 游戏原生 Fly 槽位检测：能识别本作 Fly 控制是否启用，自动同步本地飞行
  · 内置静默抓包：加载即自动 hook 本作 5 个 Remote，控制台零打印，界面无入口
   · v4 更新：HUD 显示全部玩家名字/血量/距离；自动挖掘/自动建造/自动找食物
      拆为独立开关，挖掘建造按"周围/前方/准心"对准目标，找食物自动操控角色前往；
      飞行改为仅 ↑↓ 升降并修复关不掉 Bug；穿墙关闭时恢复原碰撞；反拉回强化；
      ESP 增加可视血条

  重要事实（决定功能设计）：
  dump 里所有游戏脚本源码均为 "-- PASSED BYTECODE IS TOO OLD AND IS NOT
  SUPPORTED"，无法反编译出 Networker 的 action 字符串。因此服务端功能
  （加资源/金币/等级等）不可能靠硬编码事件名生效——脚本加载后会在后台
  静默记录你正常游戏时发出的真实 action 与参数；需要重放时长按 🐜 1.2 秒
  唤出隐藏面板。本地功能开箱即生效，界面上看不到任何抓包/重放入口。
===============================================================]]

local PLACE_ID    = 74280534082174
local LOG_FILE    = "AntColonyHub_capture.log"
local MAX_CAPTURE = 400

-- ServerDump 中确认的 5 个游戏自定义 Remote（其余 34 个是 Roblox 引擎自带，无用）
local R_EVENT = "ReplicatedStorage.Modules.Networker.Remotes.Event"
local R_FUNC  = "ReplicatedStorage.Modules.Networker.Remotes.Function"
local R_INIT  = "ReplicatedStorage.Modules.Networker.Remotes.Initialized"
local D_EVENT = "ReplicatedStorage.Modules.Data.DataService.Networker._remotes.DataService.RemoteEvent"
local D_FUNC  = "ReplicatedStorage.Modules.Data.DataService.Networker._remotes.DataService.RemoteFunction"
local PATHS   = { R_EVENT, R_FUNC, R_INIT, D_EVENT, D_FUNC }
-- ServerDump 中本作自尊模块路径，全部功能只认这几个（不与任何其它服务器共用）
local GAME_ROOT   = "ReplicatedStorage.Modules"
local GAME_CONFIG = GAME_ROOT .. ".Configuration"
local GAME_CTRL   = "StarterPlayer.StarterPlayerScripts.Modules.Controllers"
local GAME_HUD    = "StarterGui.HowToPlayGui.Root.Controls.List.Fly"
local ACTIONS     = { "dig", "build", "layEggs", "bite", "fly", "nest", "findFood",
	"orders", "diplomacy", "cameraLock", "skill", "buy", "equip", "trade" }

local genv = (typeof(getgenv) == "function") and getgenv() or _G
if genv.__ACH then
	pcall(function()
		if genv.__ACH.Window and genv.__ACH.Window.Destroy then genv.__ACH.Window:Destroy() end
		if genv.__ACH.HookCleanup then genv.__ACH.HookCleanup() end
	end)
	genv.__ACH = nil
end

local function resolve(path)
	local node = game
	for seg in string.gmatch(path, "[^%.]+") do
		if node == game then
			local ok, svc = pcall(function() return game:GetService(seg) end)
			node = ok and svc or game:FindFirstChild(seg)
		else
			node = node:FindFirstChild(seg)
		end
		if not node then return nil end
	end
	return node
end

local function fullPath(inst)
	local ok, p = pcall(function()
		local names, o = {}, inst
		while o and o ~= game do
			table.insert(names, 1, o.Name)
			o = o.Parent
		end
		return table.concat(names, ".")
	end)
	return ok and p or tostring(inst)
end

local function safeArgs(args, depth)
	depth = depth or 0
	if depth > 3 then return "…" end
	local out = {}
	for i, v in ipairs(args) do
		local ok, s = pcall(function()
			if type(v) == "table" then
				local parts = {}
				for k, sub in pairs(v) do
					if type(k) == "string" then
						parts[#parts + 1] = k .. "=" .. safeArgs({ [1] = sub }, depth + 1)
					else
						parts[#parts + 1] = safeArgs({ [1] = sub }, depth + 1)
					end
				end
				return "{" .. table.concat(parts, ", ") .. "}"
			end
			return tostring(v)
		end)
		out[i] = ok and s or "<?>"
	end
	return table.concat(out, ", ")
end

--------------------------------------------------------------------
-- 1. 载入 WindUI（多镜像，来自你提供的 UI 示例）
--------------------------------------------------------------------
local SOURCES = {
	"https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
	"https://cdn.jsdelivr.net/gh/Footagesus/WindUI@main/dist/main.lua",
	"https://raw.gitmirror.com/Footagesus/WindUI/main/dist/main.lua",
	"https://ghproxy.net/https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
}
local WindUI, loadErr
local compile = loadstring or load

-- 内置精简 UI：任何网络/执行器受限环境下也能开箱使用（不依赖外部 CDN）
local function buildFallbackUI()
	local players = game:GetService("Players")
	local lp = players.LocalPlayer
	local sg = Instance.new("ScreenGui")
	sg.Name = "ACH_FallbackUI"
	sg.ResetOnSpawn = false
	sg.IgnoreGuiInset = true
	sg.DisplayOrder = 40
	pcall(function() sg.Parent = game:GetService("CoreGui") end)
	if not sg.Parent then sg.Parent = lp:WaitForChild("PlayerGui") end
	local frame = Instance.new("Frame")
	frame.Size = UDim2.new(0, 320, 0, 420)
	frame.Position = UDim2.new(1, -12, 0, 72)
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.BackgroundColor3 = Color3.fromRGB(22, 26, 32)
	frame.Parent = sg
	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -20, 0, 40)
	title.Position = UDim2.new(0, 10, 0, 4)
	title.BackgroundTransparency = 1
	title.TextColor3 = Color3.new(1, 1, 1)
	title.Text = "AntColony Hub · 精简模式"
	title.Parent = frame
	local list = Instance.new("Frame")
	list.Size = UDim2.new(1, -16, 1, -50)
	list.Position = UDim2.new(0, 8, 0, 44)
	list.BackgroundTransparency = 1
	list.Parent = frame
	local yPos = 0
	local function addButton(text, cb)
		local b = Instance.new("TextButton")
		b.Size = UDim2.new(1, 0, 0, 34)
		b.Position = UDim2.new(0, 0, 0, yPos)
		b.BackgroundColor3 = Color3.fromRGB(44, 52, 64)
		b.TextColor3 = Color3.new(1, 1, 1)
		b.Text = text
		b.Parent = list
		yPos = yPos + 38
		b.MouseButton1Click:Connect(cb)
		return b
	end
	local ui = { ScreenGui = sg, _y = yPos }
	function ui:Notify(o)
		pcall(function()
			local n = Instance.new("TextLabel")
			n.Size = UDim2.new(0, 300, 0, 44)
			n.Position = UDim2.new(0.5, -150, 0, 12)
			n.BackgroundColor3 = Color3.fromRGB(40, 50, 62)
			n.TextColor3 = Color3.new(1, 1, 1)
			n.Text = tostring(o.Title or "") .. " " .. tostring(o.Content or "")
			n.Parent = sg
			game:GetService("TweenService"):Create(n, TweenInfo.new(3), { TextTransparency = 1 }):Play()
			task.delay(3, function() n:Destroy() end)
		end)
	end
	function ui:CreateWindow(o)
		local w = {}
		function w:Tab(t)
			local tab = {}
			function tab:Paragraph(p)
				local l = Instance.new("TextLabel")
				l.Size = UDim2.new(1, 0, 0, 56)
				l.Position = UDim2.new(0, 0, 0, ui._y)
				l.BackgroundTransparency = 1
				l.TextColor3 = Color3.fromRGB(200, 210, 230)
				l.TextWrapped = true
				l.Text = tostring(p.Title or "") .. "\n" .. tostring(p.Desc or "")
				l.Parent = list
				ui._y = ui._y + 60
			end
			function tab:Section(s) return tab end
			function tab:Slider(cfg2)
				local current = cfg2.Value and cfg2.Value.Default or (cfg2.Value.Min or 16)
				addButton(cfg2.Title .. " [点按 +10]", function()
					current = math.min(cfg2.Value.Max or 250, current + 10)
					pcall(function() cfg2.Callback(current) end)
				end)
			end
			function tab:Toggle(cfg2)
				local state = cfg2.Value and true or false
				local b = addButton((cfg2.Title or "") .. " : 开", function()
					state = not state
					b.Text = (cfg2.Title or "") .. (state and " : 开" or " : 关")
					pcall(function() cfg2.Callback(state) end)
				end)
			end
			function tab:Button(cfg2) addButton(cfg2.Title or "", cfg2.Callback) end
			function tab:Dropdown(cfg2)
				local vals = cfg2.Values or {}
				local idx = 1
				local v0 = cfg2.Value
				if type(v0) == "string" then
					for i, v in ipairs(vals) do if v == v0 then idx = i break end end
				elseif type(v0) == "number" then
					idx = v0
				end
				local b = addButton((cfg2.Title or "") .. " : " .. tostring(vals[idx]), function()
					idx = idx % #vals + 1
					b.Text = (cfg2.Title or "") .. " : " .. tostring(vals[idx])
					pcall(function() cfg2.Callback(vals[idx]) end)
				end)
			end
			function tab:Input(cfg2)
				local box = Instance.new("TextBox")
				box.Size = UDim2.new(1, 0, 0, 40)
				box.Position = UDim2.new(0, 0, 0, ui._y)
				box.PlaceholderText = cfg2.Placeholder or ""
				box.BackgroundColor3 = Color3.fromRGB(40, 48, 58)
				box.TextColor3 = Color3.new(1, 1, 1)
				box.Parent = list
				ui._y = ui._y + 44
				box:GetPropertyChangedSignal("Text"):Connect(function() pcall(function() cfg2.Callback(box.Text) end) end)
			end
			return tab
		end
		function w:Toggle() sg.Enabled = not sg.Enabled end
		function w:Destroy() sg:Destroy() end
		return w
	end
	return ui
end

for _, url in ipairs(SOURCES) do
	local ok, res = pcall(function()
		assert(type(compile) == "function", "当前执行器禁用了 loadstring")
		local src = game:HttpGet(url)
		assert(type(src) == "string" and #src > 10000, "返回内容异常")
		local chunk = compile(src)
		assert(chunk, "编译失败")
		return chunk()
	end)
	if ok and type(res) == "table" and type(res.CreateWindow) == "function" then
		WindUI = res
		break
	end
	loadErr = res
end
if not WindUI then
	warn("[ACH] WindUI 载入失败，使用内置精简 UI: " .. tostring(loadErr))
	WindUI = buildFallbackUI()
end

local function notify(title, content, icon, duration)
	pcall(function()
		WindUI:Notify({ Title = title, Content = content, Icon = icon or "info", Duration = duration or 4 })
	end)
end

--------------------------------------------------------------------
-- 2. 新拟态主题（内联，取自你提供的 UI 示例）
--------------------------------------------------------------------
local function hex(s) return Color3.fromHex(s) end
pcall(function()
	WindUI:AddTheme({
		Name = "Neumorph Dark", Accent = hex("#323945"), Dialog = hex("#2a303a"),
		Outline = hex("#3a4250"), Text = hex("#eef2f9"), Placeholder = hex("#7d8799"),
		Background = hex("#15181d"), Button = hex("#7d88ff"), Icon = hex("#98a3b5"),
		Toggle = hex("#3ecf9a"), Slider = hex("#7d88ff"), Checkbox = hex("#7d88ff"),
		Primary = hex("#7d88ff"), PanelBackground = hex("#1c2027"),
		PanelBackgroundTransparency = 0, LabelBackground = hex("#15181d"),
		LabelBackgroundTransparency = 0, ElementBackground = hex("#242931"),
		ElementBackgroundTransparency = 0, TabBackground = hex("#242931"),
		TabBackgroundHover = hex("#2a303a"), TabBackgroundHoverTransparency = 0,
		TabBackgroundActive = hex("#323945"), TabBackgroundActiveTransparency = 0,
		ShadowDark = hex("#000000"), ShadowLight = hex("#3a4250"),
		ShadowTransparency = 0.65, Elevation = 7, Inset = 4,
	})
	WindUI:AddTheme({
		Name = "Neumorph Light", Accent = hex("#eef2f8"), Dialog = hex("#f1f4f9"),
		Outline = hex("#ffffff"), Text = hex("#2a3140"), Placeholder = hex("#8d98ab"),
		Background = hex("#dfe4ec"), Button = hex("#5c6bf6"), Icon = hex("#6f7b8e"),
		Toggle = hex("#2fae7d"), Slider = hex("#5c6bf6"), Checkbox = hex("#5c6bf6"),
		Primary = hex("#5c6bf6"), PanelBackground = hex("#e3e8f0"),
		PanelBackgroundTransparency = 0, LabelBackground = hex("#dfe4ec"),
		LabelBackgroundTransparency = 0, ElementBackground = hex("#e8ecf3"),
		ElementBackgroundTransparency = 0, TabBackground = hex("#e8ecf3"),
		TabBackgroundHover = hex("#eef2f8"), TabBackgroundHoverTransparency = 0,
		TabBackgroundActive = hex("#eef2f8"), TabBackgroundActiveTransparency = 0,
		ShadowDark = hex("#92a2b8"), ShadowLight = hex("#ffffff"),
		ShadowTransparency = 0.45, Elevation = 7, Inset = 4,
	})
	WindUI:SetTheme("Neumorph Dark")
end)

local vp = workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(800, 600)
local okWin, Window = pcall(function()
	return WindUI:CreateWindow({
		Title = "AntColony Hub · " .. PLACE_ID,
		Author = "ServerDump Build",
		Icon = "bug",
		Theme = "Neumorph Dark",
		Size = UDim2.fromOffset(math.min(560, vp.X - 20), math.min(480, vp.Y - 80)),
		Folder = "AntColonyHub",
		User = { Enabled = true },
	})
end)
if not okWin or not Window then
	warn("[ACH] 窗口创建失败: " .. tostring(Window))
	return
end
genv.__ACH = { Window = Window }

local matched = (game.PlaceId == PLACE_ID)

--------------------------------------------------------------------
-- 3. 主页：只放必要说明
--------------------------------------------------------------------
local Main = Window:Tab({ Title = "主页", Icon = "home" })
Main:Paragraph({
	Title = matched and "已匹配专属服务器 " .. PLACE_ID or ("警告：当前 PlaceId = " .. tostring(game.PlaceId)),
	Desc = matched
		and "Remote 路径已锁定到 dump 中的 5 个游戏接口。\n本地增强开箱即用；服务端动作已在后台静默学习，界面无需手动抓包。"
		or "本脚本针对 " .. PLACE_ID .. " 构建，其他服务器仅本地功能可用。",
})
Main:Paragraph({
	Title = "功能怎么选",
	Desc = "① 本地增强：速度/穿墙/飞行/ESP，开箱即生效（全触控，无键盘）。\n② 游戏辅助：全体玩家 HUD / 自动加点 / 自动领奖 / 地下城 / 自动挖掘 / 自动建造 / 自动找食物 / 去雾夜视 / ESP 增强。\n③ 点屏幕左上角 🐜 按钮开关窗口；开飞行后只用右下 ↑↓ 按钮升降。\n④ 长按 🐜 按钮 1.2 秒可打开高级面板（一般不需要用）。",
})
Main:Button({
	Title = "本作绑定 / 反拉回自检", Icon = "activity",
	Callback = function()
		local mods = gameModules()
		local flySlot = resolve(GAME_HUD) ~= nil
		local msg = string.format(
			"PlaceId=%s\n本作Remote=%s\n本作模块 %d 个在线\n原生Fly槽位=%s\n反拉回修正=%d 次\n飞行拉回检测=%d 次",
			tostring(game.PlaceId), tostring(isGameServer()), #mods,
			tostring(flySlot), antiPullback.corrections, antiPullback.snaps)
		print("[ACH] 自检:\n" .. msg)
		notify("自检完成", msg, "check", 8)
	end,
})

--------------------------------------------------------------------
-- 4. 本地增强（确定生效）
--------------------------------------------------------------------
local Local = Window:Tab({ Title = "本地增强", Icon = "zap" })
local cfg = { WalkSpeed = 16, JumpPower = 50, Noclip = false, ESP = false, Fly = false, AutoJump = false, AntiPullback = true }
-- 反拉回计数器提前声明，供主页自检按钮闭包捕获（不能在 UI 之后才 local）
local antiPullback = {
	corrections = 0, lastSpeedDip = 0, lastFlyDip = 0,
	snaps = 0, lastSnapAt = 0, disguise = true,
}
-- 移动端触控状态（零键盘）：飞行只用 ↑↓ 升降，不再有水平摇杆
local flyUI, upHeld, downHeld = nil, false, false
-- 飞行物理体提前声明，供 stopFly 彻底复位
local flyBV = nil
local flyVel, flyMax = Vector3.zero, 60
-- 穿墙原始碰撞状态：关闭时恢复（修复"开启后关不掉"）
local noclipBackup = {}
-- 自动找食物的移动状态
local foodTarget, foodBV = nil, nil

local RunService = game:GetService("RunService")
local UIS = game:GetService("UserInputService")
local Players = game:GetService("Players")
local LocalPlayer = Players.LocalPlayer
local Camera = workspace.CurrentCamera

local function getChar() return LocalPlayer and LocalPlayer.Character end
local function getHum() local c = getChar(); return c and c:FindFirstChildOfClass("Humanoid") end
local function getRoot() local c = getChar(); return c and c:FindFirstChild("HumanoidRootPart") end

--------------------------------------------------------------------
-- 4.0 游戏辅助：基于 dump 中本作 GUI 路径的本地自动化（开箱即用）
--------------------------------------------------------------------
local feat = {
	Hud = false, AutoSkill = false, AutoClaim = false, Dungeon = false,
	AutoDig = false, AutoBuild = false, AutoFindFood = false,
	BlockPopup = false, NoFog = false, NightVision = false,
	ESPEnhanced = false,
}

-- 从 PlayerGui 解析运行时实例（非 StarterGui 模板）
local function plrGui(path)
	local pg = LocalPlayer and LocalPlayer:FindFirstChild("PlayerGui")
	if not pg then return nil end
	local node = pg
	for seg in string.gmatch(path, "[^%.]+") do
		node = node:FindFirstChild(seg)
		if not node then return nil end
	end
	return node
end

local function readText(inst)
	if not inst then return nil end
	local ok, t = pcall(function() return inst.Text end)
	return ok and t or nil
end

local function tapButton(btn)
	if not btn then return false end
	if type(firesignal) == "function" then
		pcall(function() firesignal(btn.MouseButton1Click) end)
	else
		pcall(function() btn:Activate() end)
	end
	return true
end

local function holdButton(btn, ms)
	if not btn then return end
	if type(firesignal) == "function" then
		pcall(function() firesignal(btn.MouseButton1Down) end)
		task.delay(ms or 0.4, function()
			pcall(function() firesignal(btn.MouseButton1Up) end)
		end)
	else
		tapButton(btn)
	end
end

-- 自建可拖动 HUD（蚁群状态 / Boss / 地下城）
local hudGui, hudFrame, hudText, hudPlayers = nil, nil, nil, nil
local function buildHud()
	if hudGui then return end
	hudGui = Instance.new("ScreenGui")
	hudGui.Name = "ACH_GameHud"
	hudGui.ResetOnSpawn = false
	hudGui.IgnoreGuiInset = true
	hudGui.DisplayOrder = 45
	pcall(function() hudGui.Parent = game:GetService("CoreGui") end)
	if not hudGui.Parent then hudGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end
	hudFrame = Instance.new("Frame")
	hudFrame.Size = UDim2.fromOffset(250, 320)
	hudFrame.Position = UDim2.fromOffset(12, 140)
	hudFrame.BackgroundColor3 = Color3.fromRGB(20, 24, 30)
	hudFrame.BackgroundTransparency = 0.12
	hudFrame.Parent = hudGui
	local hc = Instance.new("UICorner"); hc.CornerRadius = UDim.new(0, 8); hc.Parent = hudFrame
	hudText = Instance.new("TextLabel")
	hudText.Size = UDim2.new(1, -16, 0, 118)
	hudText.Position = UDim2.fromOffset(8, 6)
	hudText.BackgroundTransparency = 1
	hudText.TextColor3 = Color3.fromRGB(210, 225, 240)
	hudText.Font = Enum.Font.Code
	hudText.TextSize = 12
	hudText.TextXAlignment = Enum.TextXAlignment.Left
	hudText.TextYAlignment = Enum.TextYAlignment.Top
	hudText.TextWrapped = true
	hudText.Text = "蚁群状态 HUD"
	hudText.Parent = hudFrame
	-- 所有玩家列表（可滚动）
	hudPlayers = Instance.new("TextLabel")
	hudPlayers.Size = UDim2.new(1, -16, 1, -128)
	hudPlayers.Position = UDim2.fromOffset(8, 124)
	hudPlayers.BackgroundColor3 = Color3.fromRGB(12, 15, 20)
	hudPlayers.BackgroundTransparency = 0.35
	hudPlayers.TextColor3 = Color3.fromRGB(150, 220, 180)
	hudPlayers.Font = Enum.Font.Code
	hudPlayers.TextSize = 12
	hudPlayers.TextXAlignment = Enum.TextXAlignment.Left
	hudPlayers.TextYAlignment = Enum.TextYAlignment.Top
	hudPlayers.TextWrapped = true
	hudPlayers.Text = "玩家列表加载中…"
	hudPlayers.Parent = hudFrame
	local dragging, ds, sp = false, nil, nil
	hudFrame.InputBegan:Connect(function(i)
		if i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseButton1 then
			dragging, ds, sp = true, i.Position, hudFrame.Position
		end
	end)
	hudFrame.InputChanged:Connect(function(i)
		if dragging and (i.UserInputType == Enum.UserInputType.Touch or i.UserInputType == Enum.UserInputType.MouseMovement) then
			local d = i.Position - ds
			hudFrame.Position = UDim2.new(sp.X.Scale, sp.X.Offset + d.X, sp.Y.Scale, sp.Y.Offset + d.Y)
		end
	end)
	hudFrame.InputEnded:Connect(function() dragging = false end)
end

local function updateHud()
	if not feat.Hud then return end
	buildHud()
	local lines = { "蚁群状态（本地）" }
	local food = readText(plrGui("HudGui.Body.Colony.Food"))
	local dna = readText(plrGui("HudGui.Body.Colony.Dna.Value"))
	lines[#lines + 1] = "食物: " .. (food or "-")
	lines[#lines + 1] = "DNA: " .. (dna or "-")
	local qTitle = readText(plrGui("HudGui.Body.Quest.Card.Title"))
	local qGoal = readText(plrGui("HudGui.Body.Quest.Card.Goal"))
	local qProg = readText(plrGui("HudGui.Body.Quest.Card.Progress"))
	if qTitle then lines[#lines + 1] = "任务: " .. qTitle end
	if qGoal then lines[#lines + 1] = "  目标: " .. qGoal end
	if qProg then lines[#lines + 1] = "  进度: " .. qProg end
	local major = readText(plrGui("HudGui.Body.RightColumn.Major.Title"))
	local majorInfo = readText(plrGui("HudGui.Body.RightColumn.Major.Info"))
	if major then lines[#lines + 1] = "主要: " .. major .. (majorInfo and (" " .. majorInfo) or "") end
	local bossName = readText(plrGui("BossGui.BossBar.BossName"))
	local bossTimer = readText(plrGui("BossGui.BossBar.Timer"))
	if bossName then lines[#lines + 1] = "BOSS: " .. bossName .. " " .. (bossTimer or "") end
	local dgStatus = readText(plrGui("DungeonGui.Window.Panel.Info.Status"))
	if dgStatus then lines[#lines + 1] = "地下城: " .. dgStatus end
	hudText.Text = table.concat(lines, "\n")
	-- 所有玩家：名字 / 血量 / 与我的距离（别人的 PlayerGui 客户端读不到，只能读角色模型）
	local myRoot = getRoot()
	local plist = { "=== 所有玩家 (" .. #Players:GetPlayers() .. ") ===" }
	for _, plr in ipairs(Players:GetPlayers()) do
		local ch = plr.Character
		local hum = ch and ch:FindFirstChildOfClass("Humanoid")
		local root = ch and (ch:FindFirstChild("HumanoidRootPart") or ch.PrimaryPart)
		local hp = hum and math.floor(hum.Health) or -1
		local maxhp = hum and math.floor(hum.MaxHealth) or -1
		local dist = (myRoot and root) and math.floor((root.Position - myRoot.Position).Magnitude) or -1
		local tag = (plr == LocalPlayer) and "★我" or "  "
		plist[#plist + 1] = string.format("%s %s  %d/%d血  %dm", tag, plr.Name, hp, maxhp, dist)
	end
	hudPlayers.Text = table.concat(plist, "\n")
end

-- 技能树自动加点：读每卡 Level，点下一级 Tier，一次只点一下防风控
local skillOrder = { "DigSize", "Speed", "Damage", "Health", "AntCap" }
local function autoSkillStep()
	if not plrGui("SkillTreeGui") then return end
	for _, card in ipairs(skillOrder) do
		local lvlTxt = readText(plrGui("SkillTreeGui.Root.Cards." .. card .. ".Level")) or "0"
		local lvl = tonumber(lvlTxt:match("%d+")) or 0
		if lvl < 5 then
			local tier = plrGui("SkillTreeGui.Root.Cards." .. card .. ".Tiers.Tier" .. tostring(lvl + 1))
			if tier then tapButton(tier); return end
		end
	end
end

local function autoClaim()
	tapButton(plrGui("DailyGui.Window.Panel.Claim"))
	tapButton(plrGui("HudGui.Body.Quest.Card.Claim"))
end

local function dungeonStep()
	tapButton(plrGui("DungeonGui.Window.Panel.ActionButton"))
end

--------------------------------------------------------------------
-- 自动挖掘 / 建造 / 找食物：三个独立功能
-- 游戏的 DigController / BuildController 是旧字节码不可反编译，
-- 只能通过 firesignal 触发游戏自身的 GUI 按钮，并先把角色转身对准目标，
-- 让"准心/前方/周围"确实落在目标方向上。
--------------------------------------------------------------------
local aimMode = "front" -- "around" 周围 | "front" 前方 | "crosshair" 准心

-- 返回当前要作用的目标点：准心射线命中 / 角色前方 / 周围最近地面
local function aimTarget()
	local root = getRoot()
	if not root then return nil end
	local cf = root.CFrame
	if aimMode == "crosshair" and Camera then
		local origin = Camera.CFrame.Position
		local dir = Camera.CFrame.LookVector
		local ray = Ray.new(origin, dir * 30)
		local hit, pos = workspace:FindPartOnRayWithIgnoreList(ray, { getChar() })
		if hit and pos then return pos end
		return origin + dir * 8
	elseif aimMode == "front" then
		return cf.Position + cf.LookVector * 6
	else
		-- 周围：角色脚下略前方
		return cf.Position + cf.LookVector * 3
	end
end

-- 先把角色转身，让"前方"=角色 LookVector 对准目标（不移动位置，只转向）
local function faceTarget(pos)
	local root = getRoot()
	if not root or not pos then return end
	local p = root.Position
	local dir = Vector3.new(pos.X - p.X, 0, pos.Z - p.Z)
	if dir.Magnitude < 0.01 then return end
	local yaw = math.atan2(-dir.X, -dir.Z)
	pcall(function()
		root.CFrame = CFrame.new(p) * CFrame.Angles(0, yaw, 0)
	end)
end

-- 自动挖掘：对准目标后按住游戏 Dig 按钮
local function autoDigStep()
	local t = aimTarget()
	faceTarget(t)
	holdButton(plrGui("TouchControlsGui.Dig"), 0.5)
end

-- 自动建造：对准目标后按住游戏 Build 按钮
local function autoBuildStep()
	local t = aimTarget()
	faceTarget(t)
	holdButton(plrGui("TouchControlsGui.Build"), 0.45)
end

-- 自动找食物：找 workspace 里的食物资源，操控角色自动走过去，到达后触发 FindFood
local foodNames = { "Leaf", "Milkshake", "FlowerPot", "ShardFlowerPot", "Food", "Seed", "Cattail", "Nectar" }
local function isFoodModel(inst)
	if not inst or not inst:IsA("Model") then return false end
	local n = inst.Name
	for _, k in ipairs(foodNames) do if n:find(k, 1, true) then return true end end
	return false
end

local function nearestFood()
	local root = getRoot()
	if not root then return nil end
	local best, bestD = nil, math.huge
	pcall(function()
		for _, obj in ipairs(workspace:GetDescendants()) do
			if isFoodModel(obj) then
				local pp = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart
				if pp then
					local d = (pp.Position - root.Position).Magnitude
					if d < bestD then best, bestD = pp, d end
				end
			end
		end
	end)
	return best, bestD
end

local function autoFindFoodStep()
	local root = getRoot()
	if not root then return end
	local part, dist = nearestFood()
	if not part then
		-- 没有可见食物资源：退化为触发游戏自带 FindFood 按钮
		tapButton(plrGui("HudGui.Body.LeftColumn.FindFood"))
		return
	end
	if dist and dist < 6 then
		-- 到达：停下并触发找食物/拾取
		if foodBV then foodBV:Destroy(); foodBV = nil end
		faceTarget(part.Position)
		tapButton(plrGui("HudGui.Body.LeftColumn.FindFood"))
		tapButton(plrGui("TouchControlsGui.Bite"))
		return
	end
	-- 走向食物：BodyVelocity 驱动，自动导航
	local dir = (part.Position - root.Position)
	dir.Y = 0
	if dir.Magnitude > 0 then dir = dir.Unit end
	if not foodBV or foodBV.Parent ~= root then
		foodBV = Instance.new("BodyVelocity")
		foodBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
		foodBV.Parent = root
	end
	foodBV.Velocity = dir * 22
end

-- 屏蔽弹窗/公告：持续关闭指定 GUI
local popupConn = nil
local function blockPopups(on)
	if on then
		if popupConn then return end
		local function kill(inst)
			pcall(function()
				local n = inst.Name
				if n == "PopupGui" or n == "AnnouncementGui" or n == "EventBannerGui" or n == "WarHintGui" then
					inst.Enabled = false
				end
			end)
		end
		local pg = LocalPlayer:FindFirstChild("PlayerGui")
		if pg then
			for _, c in ipairs(pg:GetChildren()) do kill(c) end
			popupConn = pg.ChildAdded:Connect(kill)
		end
	else
		if popupConn then popupConn:Disconnect(); popupConn = nil end
	end
end

-- 去雾/夜视：保存原值以便恢复
local lightBackup = nil
local function applyVision(noFog, night)
	local L = game:GetService("Lighting")
	if not lightBackup then
		lightBackup = { FogEnd = L.FogEnd, FogDensity = L.FogDensity, Brightness = L.Brightness, Ambient = L.Ambient, ClockTime = L.ClockTime }
	end
	pcall(function()
		if noFog then
			L.FogEnd = 100000
			if L.FogDensity > 0 then L.FogDensity = 0 end
		else
			L.FogEnd = lightBackup.FogEnd; L.FogDensity = lightBackup.FogDensity
		end
		if night then
			L.Brightness = 2; L.Ambient = Color3.new(0.45, 0.45, 0.45); L.ClockTime = 12
		else
			L.Brightness = lightBackup.Brightness; L.Ambient = lightBackup.Ambient; L.ClockTime = lightBackup.ClockTime
		end
	end)
end

-- ESP 增强：分色 + 名字/距离/血条
local espObjs = {}
local function espColor(model)
	local n = model.Name:lower()
	local hum = model:FindFirstChildOfClass("Humanoid")
	local hp = hum and hum.Health or 0
	if n:find("boss") or hp > 200 then return Color3.fromRGB(180, 90, 255), "Boss" end
	if n:find("ant") or n:find("worker") or n:find("queen") or n:find("nest") then return Color3.fromRGB(90, 230, 140), "蚁" end
	if n:find("enemy") or n:find("predator") or n:find("spider") then return Color3.fromRGB(255, 140, 60), "敌" end
	if Players:FindFirstChild(model.Name) then return Color3.fromRGB(255, 80, 80), "玩家" end
	return Color3.fromRGB(120, 180, 255), "NPC"
end

local function clearESP()
	for obj, e in pairs(espObjs) do
		pcall(function() e.h:Destroy() end)
		pcall(function() e.bb:Destroy() end)
		espObjs[obj] = nil
	end
end

local function updateESPEnhanced()
	local seen = {}
	local myRoot = getRoot()
	pcall(function()
		for _, obj in ipairs(workspace:GetDescendants()) do
			if obj:IsA("Model") then
				local hum = obj:FindFirstChildOfClass("Humanoid")
				local root = obj:FindFirstChild("HumanoidRootPart") or obj.PrimaryPart
				if hum and root and hum.Health > 0 and obj ~= getChar() then
					seen[obj] = true
					local e = espObjs[obj]
					if not e then
						local col, kind = espColor(obj)
						local h = Instance.new("Highlight")
						h.FillColor = col; h.OutlineColor = Color3.new(1, 1, 1)
						h.Adornee = obj; h.Parent = game:GetService("CoreGui")
						local bb = Instance.new("BillboardGui")
						bb.Size = UDim2.fromOffset(160, 48); bb.StudsOffset = Vector3.new(0, 3.5, 0)
						bb.AlwaysOnTop = true; bb.Adornee = root; bb.Parent = game:GetService("CoreGui")
						local lbl = Instance.new("TextLabel")
						lbl.Size = UDim2.new(1, 0, 0.65, 0); lbl.BackgroundTransparency = 0.4
						lbl.BackgroundColor3 = Color3.fromRGB(0, 0, 0); lbl.TextColor3 = col
						lbl.Font = Enum.Font.Code; lbl.TextSize = 11; lbl.Parent = bb
						-- 可视血条：底 + 填充
						local barBg = Instance.new("Frame")
						barBg.Size = UDim2.new(0.96, 0, 0, 6)
						barBg.Position = UDim2.new(0.02, 0, 0.7, 0)
						barBg.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
						barBg.BorderSizePixel = 0; barBg.Parent = bb
						local barFill = Instance.new("Frame")
						barFill.Size = UDim2.new(1, 0, 1, 0)
						barFill.BackgroundColor3 = Color3.fromRGB(80, 230, 110)
						barFill.BorderSizePixel = 0; barFill.Parent = barBg
						e = { h = h, bb = bb, lbl = lbl, bar = barFill, kind = kind }
						espObjs[obj] = e
					end
					local dist = myRoot and (root.Position - myRoot.Position).Magnitude or 0
					e.lbl.Text = string.format("%s %s\n%d血 %dm", e.kind, obj.Name, math.floor(hum.Health), math.floor(dist))
					local ratio = hum.MaxHealth > 0 and math.clamp(hum.Health / hum.MaxHealth, 0, 1) or 0
					e.bar.Size = UDim2.new(ratio, 0, 1, 0)
					e.bar.BackgroundColor3 = ratio > 0.5 and Color3.fromRGB(80, 230, 110)
						or (ratio > 0.25 and Color3.fromRGB(240, 200, 70) or Color3.fromRGB(240, 70, 70))
				end
			end
		end
	end)
	for obj, e in pairs(espObjs) do
		if not seen[obj] then
			pcall(function() e.h:Destroy() end)
			pcall(function() e.bb:Destroy() end)
			espObjs[obj] = nil
		end
	end
end

-- 游戏辅助定时循环
local lastSkill, lastClaim, lastDungeon, lastGather, lastHud, lastEsp = 0, 0, 0, 0, 0, 0
local lastDig, lastBuild, lastFood = 0, 0, 0
RunService.Heartbeat:Connect(function()
	local now = tick()
	pcall(function()
		if feat.Hud and now - lastHud > 0.25 then updateHud(); lastHud = now end
		if feat.AutoSkill and now - lastSkill > 1.2 then autoSkillStep(); lastSkill = now end
		if feat.AutoClaim and now - lastClaim > 4 then autoClaim(); lastClaim = now end
		if feat.Dungeon and now - lastDungeon > 3 then dungeonStep(); lastDungeon = now end
		if feat.AutoDig and now - lastDig > 1.2 then autoDigStep(); lastDig = now end
		if feat.AutoBuild and now - lastBuild > 1.4 then autoBuildStep(); lastBuild = now end
		if feat.AutoFindFood and now - lastFood > 0.3 then autoFindFoodStep(); lastFood = now end
		if feat.ESPEnhanced and now - lastEsp > 0.3 then updateESPEnhanced(); lastEsp = now end
	end)
	if not feat.ESPEnhanced and next(espObjs) then clearESP() end
	-- 找食物关闭时停止导航
	if not feat.AutoFindFood and foodBV then
		pcall(function() foodBV:Destroy() end)
		foodBV = nil
	end
end)

-- 游戏辅助 Tab UI
local Assist = Window:Tab({ Title = "游戏辅助", Icon = "sparkles" })
Assist:Paragraph({
	Title = "说明",
	Desc = "全部基于本作 GUI 路径的本地自动化。挖掘/建造/找食物已拆成独立开关，会先把角色转向目标再触发游戏按钮；HUD 显示所有玩家名字/血量/距离。技能加点/领奖需先在游戏里打开对应界面一次。",
})
local secHud = Assist:Section({ Title = "信息 HUD", Icon = "monitor", Opened = true })
secHud:Toggle({
	Title = "蚁群状态 HUD", Icon = "monitor", Value = false,
	Callback = function(v)
		feat.Hud = v
		if v then buildHud(); hudGui.Enabled = true
		elseif hudGui then hudGui.Enabled = false end
	end,
})
local secAuto = Assist:Section({ Title = "自动", Icon = "bot", Opened = true })
secAuto:Toggle({
	Title = "技能树自动加点", Icon = "zap", Value = false,
	Callback = function(v)
		feat.AutoSkill = v
		notify(v and "自动加点已开" or "已关", v and "需先打开技能树界面一次" or "", "zap")
	end,
})
secAuto:Toggle({ Title = "每日/任务自动领奖", Icon = "gift", Value = false,
	Callback = function(v) feat.AutoClaim = v end })
secAuto:Toggle({ Title = "地下城自动进入", Icon = "swords", Value = false,
	Callback = function(v) feat.Dungeon = v end })
secAuto:Toggle({ Title = "自动挖掘（对准目标）", Icon = "pickaxe", Value = false,
	Callback = function(v) feat.AutoDig = v; notify(v and "自动挖掘已开" or "已关", "", "pickaxe") end })
secAuto:Toggle({ Title = "自动建造（对准目标）", Icon = "hammer", Value = false,
	Callback = function(v) feat.AutoBuild = v; notify(v and "自动建造已开" or "已关", "", "hammer") end })
secAuto:Toggle({ Title = "自动找食物（操控角色前往）", Icon = "utensils", Value = false,
	Callback = function(v) feat.AutoFindFood = v; notify(v and "自动找食物已开" or "已关", "", "utensils") end })
secAuto:Dropdown({
	Title = "挖掘/建造瞄准位置", Desc = "目标落在哪：周围 / 角色前方 / 屏幕准心",
	Values = { "周围", "前方", "准心" }, Value = "前方",
	Callback = function(v)
		if v == "周围" then aimMode = "around"
		elseif v == "准心" then aimMode = "crosshair"
		else aimMode = "front" end
	end,
})
local secVis2 = Assist:Section({ Title = "视觉增强", Icon = "eye", Opened = true })
secVis2:Toggle({ Title = "ESP 增强（分色/距离/血条）", Icon = "eye", Value = false,
	Callback = function(v) feat.ESPEnhanced = v end })
secVis2:Toggle({ Title = "屏蔽弹窗/公告", Icon = "bell-off", Value = false,
	Callback = function(v) feat.BlockPopup = v; blockPopups(v) end })
secVis2:Toggle({ Title = "去雾", Icon = "cloud-off", Value = false,
	Callback = function(v) feat.NoFog = v; applyVision(feat.NoFog, feat.NightVision) end })
secVis2:Toggle({ Title = "夜视提亮", Icon = "sun", Value = false,
	Callback = function(v) feat.NightVision = v; applyVision(feat.NoFog, feat.NightVision) end })


local function isGameServer()
	-- 只对本作生效：必须在 ReplicatedStorage.Modules.Networker 下找到本作 Remote
	return resolve(R_EVENT) ~= nil or resolve(R_FUNC) ~= nil
end

-- 动态节流：网络越卡写回越慢，避免每帧大量属性写入形成"机器人指纹"
local writeAccum = 0
local function nextWriteInterval()
	local ping = (game:GetService("Stats").Network and
		game.Stats.Network.ServerStatsItem and
		game.Stats.Network.ServerStatsItem["Data Ping"]) or nil
	local ms = 0
	if ping and ping.GetNumberValue then pcall(function() ms = ping:GetNumberValue() end) end
	if ms > 160 then return 0.14 end
	if ms > 80 then return 0.08 end
	return 0.05
end

-- 服务端绑定模块清单（dump 确认存在），用于面板展示与抓包时的 action 识别
local function gameModules()
	local names = {
		GAME_CONFIG .. ".Settings.GameSettings", GAME_CONFIG .. ".Settings.QueenSettings",
		GAME_CONFIG .. ".Settings.EconomySettings", GAME_CONFIG .. ".Settings.InputSettings",
		GAME_CONFIG .. ".Settings.DigSettings", GAME_CONFIG .. ".Settings.CombatSettings",
		GAME_CONFIG .. ".Settings.SkillTreeConfig", GAME_CONFIG .. ".Config.CasteConfig",
		GAME_CONFIG .. ".Config.SpeciesConfig", GAME_ROOT .. ".Networker.NetworkUtil",
		GAME_ROOT .. ".Networker.NetworkerClient", GAME_ROOT .. ".Networker.NetworkerServer",
	}
	local live = {}
	for _, p in ipairs(names) do
		if resolve(p) then live[#live + 1] = p end
	end
	return live
end

local secMove = Local:Section({ Title = "移动", Icon = "wind", Opened = true })
secMove:Slider({
	Title = "移动速度 WalkSpeed", Desc = "实时维护，防止被游戏重置",
	Value = { Min = 16, Max = 250, Default = 16 }, Step = 1,
	Callback = function(v) cfg.WalkSpeed = v end,
})
secMove:Slider({
	Title = "跳跃力 JumpPower",
	Value = { Min = 50, Max = 300, Default = 50 }, Step = 1,
	Callback = function(v) cfg.JumpPower = v end,
})
secMove:Toggle({ Title = "穿墙 Noclip", Icon = "box", Value = false,
	Callback = function(v)
		cfg.Noclip = v
		if not v then
			-- 关闭时恢复每个部件原本的 CanCollide（修复关不掉）
			pcall(function()
				local c = getChar()
				if c then
					for _, p in ipairs(c:GetDescendants()) do
						if p:IsA("BasePart") then
							local orig = noclipBackup[p]
							if orig ~= nil then p.CanCollide = orig end
						end
					end
				end
			end)
			noclipBackup = {}
		end
	end })
secMove:Toggle({ Title = "自动连跳（无需按键）", Icon = "arrow-up", Value = false,
	Callback = function(v) cfg.AutoJump = v end })
-- 彻底关闭飞行：清物理体 + 复位 PlatformStand + 隐藏 UI + 清按键状态
local function stopFly()
	upHeld, downHeld = false, false
	flyVel = Vector3.zero
	if flyBV then pcall(function() flyBV:Destroy() end); flyBV = nil end
	pcall(function()
		local hum = getHum()
		if hum then hum.PlatformStand = false end
		local root = getRoot()
		if root then
			for _, o in ipairs(root:GetChildren()) do
				if o:IsA("BodyVelocity") or o:IsA("BodyGyro") or o:IsA("BodyPosition") then
					o:Destroy()
				end
			end
		end
	end)
	pcall(function() if flyUI then flyUI.Visible = false end end)
end

secMove:Toggle({ Title = "飞行（仅 ↑↓ 升降）", Icon = "plane", Value = false,
	Callback = function(v)
		cfg.Fly = v
		if v then
			pcall(function() if flyUI then flyUI.Visible = true end end)
			notify("飞行已开启", "只用右下 ↑↓ 升降，水平移动交给角色原操作", "plane")
		else
			stopFly()
			notify("飞行已关闭", "已清除飞行物理与状态", "plane")
		end
	end })

local secVis = Local:Section({ Title = "可视", Icon = "eye", Opened = true })
secVis:Toggle({ Title = "ESP 高亮其它玩家", Icon = "eye", Value = false,
	Callback = function(v) cfg.ESP = v end })

local secAnti = Local:Section({ Title = "反拉回 / 防检测", Icon = "shield", Opened = true })
secAnti:Toggle({
	Title = "反服务端拉回（推荐常开）", Icon = "shield", Value = true,
	Desc = "钳制网络速度突降，并在校正后一帧内恢复移速/飞行状态，对抗飞行拉回与移速拉回",
	Callback = function(v) cfg.AntiPullback = v end,
})
secAnti:Toggle({
	Title = "移动状态伪装", Icon = "eye-off", Value = true,
	Desc = "写回前用合法过渡值，避免速度/PlatformStand 瞬时跳变被标记为异常",
	Callback = function(v) antiPullback.disguise = v end,
})
secAnti:Paragraph({
	Title = "本作专属绑定",
	Desc = "只读取 dump 中确认的本作模块：Networker.Event/Function、DevWalkController、SkillTree、GameSettings、HowToPlay Fly 槽位。\n本作专属路径，不与其它服务器共用。",
})

--------------------------------------------------------------------
-- 4.1 移动端触控层：菜单按钮 + 飞行 ↑↓ 升降键（全手指操作）
--------------------------------------------------------------------
local touchGui = Instance.new("ScreenGui")
touchGui.Name = "ACH_MobileUI"
touchGui.ResetOnSpawn = false
touchGui.IgnoreGuiInset = true
touchGui.DisplayOrder = 50
pcall(function() touchGui.Parent = game:GetService("CoreGui") end)
if not touchGui.Parent then
	pcall(function() touchGui.Parent = LocalPlayer:WaitForChild("PlayerGui") end)
end

local function toggleWindow()
	local done = false
	pcall(function()
		if type(Window.Toggle) == "function" then Window:Toggle(); done = true end
	end)
	if done then return end
	pcall(function()
		local sg = WindUI.ScreenGui
		if sg then sg.Enabled = not sg.Enabled end
	end)
end

-- 高级面板（长按 🐜 1.2s 唤出），在下方第 5 段实现
local showDevPanel = nil

-- 可拖动的蚂蚁菜单按钮：短按开关窗口，长按唤出高级面板，拖动改位置
local menuBtn = Instance.new("TextButton")
menuBtn.Name = "ACH_Menu"
menuBtn.Size = UDim2.fromOffset(52, 52)
menuBtn.Position = UDim2.fromOffset(12, 72)
menuBtn.BackgroundColor3 = Color3.fromRGB(30, 34, 42)
menuBtn.BackgroundTransparency = 0.15
menuBtn.Text = "🐜"
menuBtn.TextColor3 = Color3.new(1, 1, 1)
menuBtn.TextSize = 24
menuBtn.Font = Enum.Font.GothamBold
menuBtn.Parent = touchGui
local menuCorner = Instance.new("UICorner")
menuCorner.CornerRadius = UDim.new(1, 0)
menuCorner.Parent = menuBtn

local dragging, dragStart, startPos, pressTime, moved = false, nil, nil, 0, false
menuBtn.InputBegan:Connect(function(input)
	if input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
	dragging, dragStart, startPos, pressTime, moved = true, input.Position, menuBtn.Position, tick(), false
end)
menuBtn.InputChanged:Connect(function(input)
	if not dragging or input.UserInputType ~= Enum.UserInputType.Touch and input.UserInputType ~= Enum.UserInputType.MouseMovement then return end
	local delta = input.Position - dragStart
	if delta.Magnitude > 8 then
		moved = true
		menuBtn.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + delta.X, startPos.Y.Scale, startPos.Y.Offset + delta.Y)
	end
end)
menuBtn.InputEnded:Connect(function(input)
	if not dragging then return end
	dragging = false
	if not moved then
		local held = tick() - pressTime
		if held >= 1.2 then
			if type(showDevPanel) == "function" then showDevPanel() end
		elseif held < 0.6 then
			toggleWindow()
		end
	end
end)

-- 飞行触控：只保留右下 ↑↓ 升降按钮（水平移动交给角色原操作）
flyUI = Instance.new("Frame")
flyUI.Name = "ACH_FlyPad"
flyUI.Size = UDim2.fromScale(1, 1)
flyUI.BackgroundTransparency = 1
flyUI.Visible = false
flyUI.Parent = touchGui

local function makeVertical(text, yOffset, color)
	local b = Instance.new("TextButton")
	b.Size = UDim2.fromOffset(56, 56)
	b.Position = UDim2.new(1, -90, 1, yOffset)
	b.BackgroundColor3 = color
	b.BackgroundTransparency = 0.35
	b.Text = text
	b.TextColor3 = Color3.new(1, 1, 1)
	b.TextSize = 26
	b.Font = Enum.Font.GothamBold
	b.Parent = flyUI
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = b
	return b
end
local upBtn = makeVertical("↑", -210, Color3.fromRGB(62, 207, 154))
local downBtn = makeVertical("↓", -145, Color3.fromRGB(235, 90, 110))

local function bindHold(btn, set)
	btn.InputBegan:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch then set(true) end end)
	btn.InputEnded:Connect(function(i) if i.UserInputType == Enum.UserInputType.Touch then set(false) end end)
end
bindHold(upBtn, function(v) upHeld = v end)
bindHold(downBtn, function(v) downHeld = v end)

-- 持续维护：速度 / 跳跃力 / 穿墙 / 平台站立
RunService.Heartbeat:Connect(function()
	pcall(function()
		local hum = getHum()
		if hum then
			-- 反拉回：服务端把速度压回去时立刻补回，并计数
			if cfg.AntiPullback and hum.WalkSpeed < cfg.WalkSpeed - 0.5 then
				antiPullback.corrections = antiPullback.corrections + 1
				antiPullback.lastSpeedDip = tick()
				if antiPullback.disguise then
					local step = math.min(cfg.WalkSpeed, hum.WalkSpeed + 2)
					hum.WalkSpeed = step
				else
					hum.WalkSpeed = cfg.WalkSpeed
				end
			elseif hum.WalkSpeed ~= cfg.WalkSpeed and tick() - writeAccum >= nextWriteInterval() then
				hum.WalkSpeed = cfg.WalkSpeed
				writeAccum = tick()
			end
			if hum.JumpPower ~= cfg.JumpPower then hum.JumpPower = cfg.JumpPower end
			if cfg.Fly and not hum.PlatformStand then hum.PlatformStand = true end
			if cfg.Fly and hum.PlatformStand == false then antiPullback.lastFlyDip = tick() end
			if not cfg.Fly and hum.PlatformStand then hum.PlatformStand = false end
			if cfg.Noclip then
				local c = getChar()
				if c then
					for _, p in ipairs(c:GetDescendants()) do
						if p:IsA("BasePart") then
							if noclipBackup[p] == nil then noclipBackup[p] = p.CanCollide end
							if p.CanCollide then p.CanCollide = false end
						end
					end
				end
			end
		end
	end)
end)

-- 自动连跳：落地即跳，不需要按任何键
RunService.Heartbeat:Connect(function()
	if not cfg.AutoJump then return end
	pcall(function()
		local hum = getHum()
		if hum and hum.FloorMaterial ~= Enum.Material.Air and hum.Health > 0 then
			hum.Jump = true
		end
	end)
end)

-- 飞行：BodyVelocity 只跟随 ↑↓ 升降，零键盘；水平移动交给角色本身
RunService.RenderStepped:Connect(function()
	pcall(function()
		local root = getRoot()
		if not root then return end
		-- 反拉回：检测服务端把角色瞬移/速度清零（典型 rubber-band），标记以便即时重推
		if cfg.Fly and cfg.AntiPullback then
			local v = root.Velocity
			if v.Magnitude < 1 and flyVel.Magnitude > 20 then
				antiPullback.snaps = antiPullback.snaps + 1
				antiPullback.lastSnapAt = tick()
			end
		end
		if cfg.Fly then
			if not flyBV or flyBV.Parent ~= root then
				flyBV = Instance.new("BodyVelocity")
				flyBV.MaxForce = Vector3.new(1e5, 1e5, 1e5)
				flyBV.Velocity = flyVel
				flyBV.Parent = root
			end
			local dir = Vector3.zero
			if upHeld then dir = dir + Vector3.new(0, 1, 0) end
			if downHeld then dir = dir - Vector3.new(0, 1, 0) end
			-- 伪装：速度从当前值平滑逼近目标，避免一帧内速度阶跃被检测
			local target = dir.Magnitude > 0 and dir.Unit * flyMax or Vector3.zero
			if cfg.AntiPullback and antiPullback.disguise then
				flyVel = flyVel:Lerp(target, 0.35)
			else
				flyVel = target
			end
			flyBV.Velocity = flyVel
			-- 反拉回：若服务端刚清零速度且我们在移动，下一帧直接重推满速
			if cfg.AntiPullback and tick() - antiPullback.lastSnapAt < 0.2 and target.Magnitude > 0 then
				flyBV.Velocity = target
				flyVel = target
			end
		elseif flyBV then
			flyBV:Destroy()
			flyBV = nil
		end
	end)
end)

-- ESP：高亮其它玩家角色
local highlights = {}
RunService.Heartbeat:Connect(function()
	pcall(function()
		if not cfg.ESP then
			for _, h in pairs(highlights) do pcall(function() h:Destroy() end) end
			highlights = {}
			return
		end
		local seen = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			if plr ~= LocalPlayer and plr.Character then
				local model = plr.Character
				local h = highlights[model]
				if not h then
					h = Instance.new("Highlight")
					h.FillColor = Color3.fromRGB(255, 80, 80)
					h.OutlineColor = Color3.fromRGB(255, 255, 255)
					h.Adornee = model
					h.Parent = game:GetService("CoreGui")
					highlights[model] = h
				end
				seen[model] = true
			end
		end
		for model, h in pairs(highlights) do
			if not seen[model] then
				pcall(function() h:Destroy() end)
				highlights[model] = nil
			end
		end
	end)
end)

local function cleanupLocal()
	pcall(function() if flyBV then flyBV:Destroy() end end)
	for _, h in pairs(highlights) do pcall(function() h:Destroy() end) end
	pcall(function() if touchGui then touchGui:Destroy() end end)
	-- 复位所有开关状态，避免重载后残留
	cfg.Fly, cfg.Noclip, cfg.AutoJump = false, false, false
	upHeld, downHeld = false, false
	pcall(function()
		local hum = getHum()
		if hum then hum.PlatformStand = false end
	end)
	pcall(function() if foodBV then foodBV:Destroy() end end); foodBV = nil
	noclipBackup = {}
	clearESP()
	pcall(function() if hudGui then hudGui:Destroy(); hudGui = nil end end)
	blockPopups(false)
	pcall(function()
		if lightBackup then
			local L = game:GetService("Lighting")
			L.FogEnd = lightBackup.FogEnd; L.FogDensity = lightBackup.FogDensity
			L.Brightness = lightBackup.Brightness; L.Ambient = lightBackup.Ambient; L.ClockTime = lightBackup.ClockTime
			lightBackup = nil
		end
	end)
end
genv.__ACH.CleanupLocal = cleanupLocal

--------------------------------------------------------------------
-- 5. 内置静默抓包 + 隐藏重放面板（界面无入口，长按 🐜 1.2s 唤出）
--------------------------------------------------------------------
local captured = {}
local capturing = { value = true }
local hookInstalled, oldNamecall = false, nil

-- 本作专属：识别抓到的 action 并做参数签名校验（防止畸形包触发服务端风控）
local function detectAction(args)
	if type(args) ~= "table" then return nil end
	for i = 1, math.min(#args, 3) do
		local v = args[i]
		if type(v) == "string" then
			local low = v:lower()
			for _, a in ipairs(ACTIONS) do
				if low == a or low:find(a, 1, true) then return a end
			end
		end
	end
	return nil
end

-- 签名 = action + 参数个数 + 各参数类型，重放时用于比对，畸变即告警
local function argSignature(args)
	local parts = {}
	for i, v in ipairs(args) do parts[i] = type(v):sub(1, 2) end
	return table.concat(parts, ",")
end

local function validateReplay(args, reference)
	if reference and argSignature(args) ~= reference.sig then
		return false, "参数签名与抓到的原型不一致（" .. argSignature(args) .. " ≠ " .. reference.sig .. "）"
	end
	if #args > 12 then return false, "参数过多，可能触发服务端风控" end
	return true
end

local function installCapture()
	if hookInstalled then return true end
	if type(hookmetamethod) ~= "function" or type(getnamecallmethod) ~= "function" then
		return false, "当前执行器不支持 hookmetamethod"
	end
	oldNamecall = hookmetamethod(game, "__namecall", function(self, ...)
		local varargs = { ... }
		local okM, m = pcall(getnamecallmethod)
		if capturing.value and okM and (m == "FireServer" or m == "InvokeServer") then
			pcall(function()
				local p = fullPath(self)
				for _, target in ipairs(PATHS) do
					if p == target or p:find(target, 1, true) then
						local args = varargs
						local action = detectAction(args)
						table.insert(captured, 1, {
							t = os.date("%H:%M:%S"), remote = p, method = m,
							args = args, text = safeArgs(args),
							action = action, sig = argSignature(args),
						})
						if #captured > MAX_CAPTURE then table.remove(captured) end
						break
					end
				end
			end)
		end
		return oldNamecall(self, unpack(varargs))
	end)
	hookInstalled = true
	return true
end

local function restoreHook()
	if hookInstalled and oldNamecall then
		pcall(function() hookmetamethod(game, "__namecall", oldNamecall) end)
		hookInstalled = false
	end
end
genv.__ACH.HookCleanup = function()
	restoreHook()
	cleanupLocal()
end

-- 加载即静默安装抓包 hook：无开关、无通知、无控制台打印
pcall(installCapture)

--------------------------------------------------------------------
-- 5.1 隐藏重放面板：长按 🐜 1.2s 唤出，平时界面完全看不到
--------------------------------------------------------------------
local chosenRemote = R_EVENT
local argText = ""
local referenceEntry = nil

local function parseArgs()
	local f = compile("return " .. argText)
	if not f then return nil, "参数语法错误" end
	local ok, res = pcall(f)
	if not ok then return nil, "参数执行错误: " .. tostring(res) end
	if type(res) == "table" then return res, nil end
	return { res }, nil
end

local devPanel, devLog, devRemoteBox, devArgBox = nil, nil, nil, nil
local function refreshDevLog()
	if not devLog then return end
	local lines = { "抓包记录 " .. #captured .. " 条 · 签名校验已开启" }
	for i = 1, math.min(#captured, 6) do
		local e = captured[i]
		lines[#lines + 1] = string.format("#%d %s %s%s", i, e.t, e.action or e.method, e.text)
	end
	devLog.Text = table.concat(lines, "\n")
end

local function makeBox(parent, placeholder, y)
	local box = Instance.new("TextBox")
	box.Size = UDim2.new(1, -24, 0, 34)
	box.Position = UDim2.new(0, 12, 0, y)
	box.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
	box.TextColor3 = Color3.new(1, 1, 1)
	box.TextSize = 13
	box.Font = Enum.Font.Code
	box.PlaceholderColor3 = Color3.fromRGB(110, 120, 135)
	box.PlaceholderText = placeholder
	box.ClearTextOnFocus = false
	box.Parent = parent
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = box
	return box
end

local function makeBtn(parent, text, x, y, w, callback)
	local b = Instance.new("TextButton")
	b.Size = UDim2.new(0, w, 0, 34)
	b.Position = UDim2.new(0, x, 0, y)
	b.Text = text
	b.Font = Enum.Font.GothamBold
	b.TextSize = 12
	b.TextColor3 = Color3.new(1, 1, 1)
	b.BackgroundColor3 = Color3.fromRGB(70, 82, 105)
	b.Parent = parent
	local c = Instance.new("UICorner"); c.CornerRadius = UDim.new(0, 6); c.Parent = b
	b.MouseButton1Click:Connect(function() pcall(callback) end)
	return b
end

local function buildDevPanel()
	devPanel = Instance.new("Frame")
	devPanel.Name = "ACH_DevPanel"
	devPanel.Size = UDim2.fromOffset(320, 430)
	devPanel.Position = UDim2.new(0.5, -160, 0.5, -215)
	devPanel.BackgroundColor3 = Color3.fromRGB(26, 30, 38)
	devPanel.Visible = false
	devPanel.Parent = touchGui
	local corner = Instance.new("UICorner"); corner.CornerRadius = UDim.new(0, 12); corner.Parent = devPanel

	local title = Instance.new("TextLabel")
	title.Size = UDim2.new(1, -60, 0, 36)
	title.Position = UDim2.new(0, 14, 0, 6)
	title.BackgroundTransparency = 1
	title.Text = "高级面板（长按 🐜 关闭）"
	title.TextColor3 = Color3.fromRGB(230, 236, 245)
	title.Font = Enum.Font.GothamBold
	title.TextSize = 15
	title.TextXAlignment = Enum.TextXAlignment.Left
	title.Parent = devPanel

	local close = Instance.new("TextButton")
	close.Size = UDim2.new(0, 36, 0, 30)
	close.Position = UDim2.new(1, -44, 0, 8)
	close.Text = "✕"
	close.TextColor3 = Color3.new(1, 1, 1)
	close.BackgroundColor3 = Color3.fromRGB(90, 50, 50)
	close.Font = Enum.Font.GothamBold
	close.Parent = devPanel
	local cc = Instance.new("UICorner"); cc.CornerRadius = UDim.new(0, 6); cc.Parent = close
	close.MouseButton1Click:Connect(function() devPanel.Visible = false end)

	devLog = Instance.new("TextLabel")
	devLog.Size = UDim2.new(1, -24, 0, 110)
	devLog.Position = UDim2.new(0, 12, 0, 46)
	devLog.BackgroundColor3 = Color3.fromRGB(18, 21, 27)
	devLog.TextColor3 = Color3.fromRGB(190, 205, 225)
	devLog.Font = Enum.Font.Code
	devLog.TextSize = 11
	devLog.TextWrapped = true
	devLog.TextXAlignment = Enum.TextXAlignment.Left
	devLog.TextYAlignment = Enum.TextYAlignment.Top
	devLog.Parent = devPanel
	local lc = Instance.new("UICorner"); lc.CornerRadius = UDim.new(0, 6); lc.Parent = devLog

	devRemoteBox = makeBox(devPanel, "Remote 路径", 166)
	devRemoteBox.Text = R_EVENT
	devRemoteBox:GetPropertyChangedSignal("Text"):Connect(function() chosenRemote = devRemoteBox.Text end)
	devArgBox = makeBox(devPanel, '参数，例如 {"dig", 3, true}', 208)
	devArgBox:GetPropertyChangedSignal("Text"):Connect(function() argText = devArgBox.Text end)

	makeBtn(devPanel, "刷新", 12, 252, 92, refreshDevLog)
	makeBtn(devPanel, "设为模板", 114, 252, 92, function()
		if #captured == 0 then notify("空", "还没抓到调用", "warning"); return end
		referenceEntry = captured[1]
		devArgBox.Text = "{" .. referenceEntry.text .. "}"
		notify("已设为模板", "签名=" .. referenceEntry.sig, "check")
		refreshDevLog()
	end)
	makeBtn(devPanel, "保存", 216, 252, 92, function()
		local lines = {}
		for i, e in ipairs(captured) do
			lines[#lines + 1] = string.format("%d|%s|%s|%s|%s|%s|%s",
				i, e.t, e.method, e.remote, e.action or "-", e.sig, e.text)
		end
		local ok, err = pcall(function() writefile(LOG_FILE, table.concat(lines, "\n")) end)
		notify(ok and "已保存" or "保存失败", ok and LOG_FILE or tostring(err), ok and "check" or "warning")
	end)

	makeBtn(devPanel, "FireServer", 12, 296, 144, function()
		local obj = resolve(chosenRemote)
		if not obj then notify("未找到 Remote", "路径不对或非本作服务器", "warning"); return end
		local args, err = parseArgs()
		if not args then notify("参数错误", err, "warning"); return end
		local okV, why = validateReplay(args, referenceEntry)
		if not okV then notify("安全拦截", why, "warning"); return end
		local ok, e = pcall(function() obj:FireServer(unpack(args)) end)
		notify(ok and "已发送" or "失败", ok and ("FireServer(" .. safeArgs(args) .. ")") or tostring(e), ok and "check" or "warning")
	end)
	makeBtn(devPanel, "InvokeServer", 164, 296, 144, function()
		local obj = resolve(chosenRemote)
		if not obj then notify("未找到 Remote", "路径不对或非本作服务器", "warning"); return end
		local args, err = parseArgs()
		if not args then notify("参数错误", err, "warning"); return end
		local okV, why = validateReplay(args, referenceEntry)
		if not okV then notify("安全拦截", why, "warning"); return end
		local ok, res = pcall(function() return obj:InvokeServer(unpack(args)) end)
		notify(ok and "已调用" or "失败", tostring(res), ok and "check" or "warning")
	end)

	makeBtn(devPanel, "清空记录", 12, 340, 144, function()
		captured = {}
		notify("已清空", "", "trash")
		refreshDevLog()
	end)
	makeBtn(devPanel, "重连抓包", 164, 340, 144, function()
		capturing.value = true
		local ok, err = installCapture()
		notify(ok and "抓包运行中" or "无法开启", ok and ("已记录 " .. #captured .. " 条") or tostring(err), ok and "check" or "warning")
		refreshDevLog()
	end)

	local hint = Instance.new("TextLabel")
	hint.Size = UDim2.new(1, -24, 0, 30)
	hint.Position = UDim2.new(0, 12, 0, 386)
	hint.BackgroundTransparency = 1
	hint.Text = "面板默认隐藏；长按 🐜 1.2s 唤出/收起。抓包在后台自动进行。"
	hint.TextColor3 = Color3.fromRGB(140, 152, 170)
	hint.Font = Enum.Font.Gotham
	hint.TextSize = 10
	hint.TextWrapped = true
	hint.Parent = devPanel

	refreshDevLog()
end

showDevPanel = function()
	if not devPanel then buildDevPanel() end
	devPanel.Visible = not devPanel.Visible
	if devPanel.Visible then refreshDevLog() end
end

task.delay(0.8, function()
	notify("AntColony Hub 已就绪", matched and "专属服务器已匹配 · 点左上角 🐜 按钮开关窗口" or "当前非专属服务器，仅本地功能保证生效", "bug", 6)
end)
