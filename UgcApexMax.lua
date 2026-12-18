--[[
  UgcApex Max · 全自动无界面版 v2.0
  PlaceId 100439867534934 | JobId 7ea95179-5a55-4e8c-9ce9-38de3358f7d3
  执行即全部开启:
    自瞄 / 静默自瞄 / 弹道改写(魔术子弹+散射+预测) / 穿墙射线(Raycast劫持) /
    鼠标Hit劫持 / 屏幕射线劫持 / 透视ESP / 自动开火 / Hitbox扩大 /
    无敌(锁血+免伤钩子+死亡拦截) / 穿墙(X按住) / 飞行(F) / 传送(G/H) / 反检测(常开)
  按键: X 按住穿墙 | F 飞行开关 | G 传送到鼠标光标点 | H 传送到最近敌人 | RightCtrl 一键卸载恢复
  需执行器支持: hookfunction / hookmetamethod / newcclosure / Drawing / mousemoverel
]]

local GENV = (type(getgenv) == "function") and getgenv() or nil
if GENV and GENV.__UgcApexMax and GENV.__UgcApexMax.destroy then
	pcall(GENV.__UgcApexMax.destroy)
end

local PLACE_ID = 100439867534934
local JOB_ID = "7ea95179-5a55-4e8c-9ce9-38de3358f7d3"
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TeleportService = game:GetService("TeleportService")
local VirtualUser = game:GetService("VirtualUser")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local LocalPlayer = Players.LocalPlayer
local Net = ReplicatedStorage:WaitForChild("_Net", 20)
if not Net then
	warn("[ApexMax] 未找到 ReplicatedStorage._Net，停止。")
	return
end

local RNG = Random.new(math.floor(os.clock() * 100000) % 2147483646 + 1)
local function rand(a, b) return a + RNG:NextNumber() * (b - a) end
local function gauss()
	local u1 = math.max(RNG:NextNumber(), 1e-9)
	local u2 = RNG:NextNumber()
	return math.sqrt(-2 * math.log(u1)) * math.cos(2 * math.pi * u2)
end

-- ============================================================
-- 状态（全部常开，无界面开关）
-- ============================================================
local state = {
	running = true,
	combat = true,
	silent = true,
	wallbang = true,
	silentRay = true,
	mouseHook = true,
	godMode = true,
	esp = true,
	hitbox = true,
	fly = false,
	noclipHold = false,
	teleporting = false,
	adminLock = false,
	cooldownUntil = 0,
	autoRejoin = true,
	antiAfk = true,
	callTimes = {},
}
local aim = {
	fov = 300,
	ignoreFov = true,
	part = "Head",
	teamCheck = true,
	wallCheck = false,
	prediction = 1,
	maxDistance = 2500,
	rewriteMode = "智能",
	magicBullet = true,
	fanShots = 2,
	fanSpread = 0.55,
	jitter = 0.05,
	fireRate = 0.12,
	smoothness = 0.6,
	targetPos = nil,
	targetPart = nil,
	targetData = nil,
	targetPlr = nil,
}
local BYPASS_RAY = false
local function isPaused()
	return (not state.running) or state.adminLock or os.clock() < state.cooldownUntil
end

-- ============================================================
-- 目标选择
-- ============================================================
local rayExcludeType
pcall(function()
	rayExcludeType = Enum.RaycastFilterType.Exclude or Enum.RaycastFilterType.Blacklist
end)
local function getPing()
	local ok, p = pcall(function() return LocalPlayer:GetNetworkPing() end)
	if ok and type(p) == "number" and p >= 0 then
		if p > 1 then p = p / 1000 end
		return math.clamp(p, 0, 0.35)
	end
	ok, p = pcall(function()
		local item = game:GetService("Stats").Network.ServerStatsItem["Data Ping"]
		return item and item:GetValue()
	end)
	if ok and type(p) == "number" and p >= 0 then
		return math.clamp(p / 1000, 0, 0.35)
	end
	return 0.08
end
local function getTargetPart(plr)
	local char = plr.Character
	if not char then return nil end
	local hum = char:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then return nil end
	local root = char:FindFirstChild("HumanoidRootPart")
	local part
	if aim.part == "Head" then
		part = char:FindFirstChild("Head")
	else
		part = char:FindFirstChild("UpperTorso") or char:FindFirstChild("Torso") or root
	end
	return part or root, root, hum, char
end
local function isVisible(fromPos, targetChar)
	if not aim.wallCheck then return true end
	if not rayExcludeType then return true end
	BYPASS_RAY = true
	local ok, res = pcall(function()
		local params = RaycastParams.new()
		params.FilterType = rayExcludeType
		params.FilterDescendantsInstances = { targetChar, LocalPlayer.Character }
		local head = targetChar:FindFirstChild("Head") or targetChar:FindFirstChild("HumanoidRootPart")
		if not head then return true end
		local hit = workspace:Raycast(fromPos, head.Position - fromPos, params)
		return hit == nil
	end)
	BYPASS_RAY = false
	return ok and res == true
end
local function getBestTarget()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local vp = cam.ViewportSize
	local center = Vector2.new(vp.X / 2, vp.Y / 2)
	local lpChar = LocalPlayer.Character
	local lpRoot = lpChar and lpChar:FindFirstChild("HumanoidRootPart")
	local myPos = lpRoot and lpRoot.Position or cam.CFrame.Position
	local ping = getPing()
	local bestPlr, bestScore, bestData
	local lpTeam = LocalPlayer.Team
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local skip = aim.teamCheck and lpTeam ~= nil and plr.Team ~= nil and plr.Team == lpTeam
			if not skip then
				local part, root, hum, char = getTargetPart(plr)
				if part and root then
					local basePos = part.Position
					local vel = Vector3.zero
					pcall(function()
						vel = root.AssemblyLinearVelocity or part.AssemblyLinearVelocity or Vector3.zero
					end)
					local aimPoint = basePos + vel * (ping * aim.prediction)
					local dist = (basePos - myPos).Magnitude
					if dist <= aim.maxDistance then
						local sp, onScreen = cam:WorldToViewportPoint(aimPoint)
						local score
						if onScreen and sp.Z > 0 then
							score = (Vector2.new(sp.X, sp.Y) - center).Magnitude
						elseif aim.ignoreFov then
							score = 1000000 + (basePos - myPos).Magnitude
						end
						if score and (aim.ignoreFov or score <= aim.fov) and score < (bestScore or math.huge) then
							if isVisible(cam.CFrame.Position, char) then
								bestPlr, bestScore = plr, score
								bestData = {
									part = part, root = root, hum = hum, char = char,
									pos = aimPoint, basePos = basePos, dist = dist,
								}
							end
						end
					end
				end
			end
		end
	end
	return bestPlr, bestData
end

-- ============================================================
-- 弹道改写（静默自瞄 / 魔术子弹 / 散射）
-- ============================================================
local DIR_KEYS = {
	dir = true, direction = true, velocity = true, vel = true, normal = true, unit = true,
	look = true, lookdir = true, aimdir = true, ray = true, offsetdir = true,
}
local function jitterVec(scale)
	local j = scale or aim.jitter
	if j <= 0 then return Vector3.zero end
	return Vector3.new(
		(RNG:NextNumber() - 0.5) * 2 * j,
		(RNG:NextNumber() - 0.5) * 2 * j,
		(RNG:NextNumber() - 0.5) * 2 * j
	)
end
local function rewriteArgs(args, aimPoint, replaceOriginExplicit)
	local cam = workspace.CurrentCamera
	local cameraPos = cam and cam.CFrame.Position or Vector3.zero
	local lpRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	local localPos = lpRoot and lpRoot.Position or cameraPos
	local delta = aimPoint - localPos
	local unitDir = delta.Magnitude > 0.01 and delta.Unit or Vector3.new(0, 0, -1)
	local forceAll = (aim.rewriteMode == "暴力")
	local baseReplaceOrigin = replaceOriginExplicit or aim.magicBullet or forceAll

	local function build(forceOrigin)
		local originTaken, sawOrigin, changed = false, false, false
		local replaceOrigin = forceOrigin or baseReplaceOrigin
		local function walk(v, keyHint, depth)
			local tv = typeof(v)
			if tv == "Vector3" then
				local kl = type(keyHint) == "string" and string.lower(keyHint) or ""
				local mag = v.Magnitude
				local nearLocal = (v - localPos).Magnitude <= 14 or (v - cameraPos).Magnitude <= 14
				local isDir = DIR_KEYS[kl] or (mag > 0.001 and mag <= 3.5 and not nearLocal)
				if isDir then
					changed = true
					return (unitDir * mag) + jitterVec(aim.jitter * 0.5)
				end
				if nearLocal and not originTaken then
					originTaken = true
					sawOrigin = true
					if replaceOrigin then
						changed = true
						return aimPoint - unitDir * 1.4 + jitterVec()
					end
					return v
				end
				changed = true
				return aimPoint + jitterVec()
			elseif tv == "CFrame" then
				local p = v.Position
				local nearLocal = (p - localPos).Magnitude <= 14 or (p - cameraPos).Magnitude <= 14
				if nearLocal and not originTaken then
					originTaken = true
					sawOrigin = true
					if replaceOrigin then
						changed = true
						return v.Rotation + (aimPoint - unitDir * 1.4 + jitterVec())
					end
					return v
				end
				changed = true
				return CFrame.lookAt(unitDir * 2, aimPoint) + jitterVec()
			elseif tv == "table" and depth < 4 then
				local out = {}
				for k, val in pairs(v) do
					local kh = type(k) == "string" and k or keyHint
					out[k] = walk(val, kh, depth + 1)
				end
				return out
			end
			return v
		end
		local n = args.n or #args
		local packed = { n = n }
		for i = 1, n do
			packed[i] = walk(args[i], nil, 0)
		end
		packed.n = n
		return packed, changed, sawOrigin
	end

	local first, changed, sawOrigin = build(false)
	if changed then return first end
	if sawOrigin then
		local second = build(true)
		return second
	end
	return nil
end
local function transformFire(remoteName, args)
	if not (state.running and state.combat and state.silent and aim.targetPos) then return nil end
	if isPaused() then return nil end
	if remoteName == "Shots" then
		local aimPoint = aim.targetPos + jitterVec()
		return rewriteArgs(args, aimPoint)
	elseif remoteName == "Aim" or remoteName == "AimAll" then
		local aimPoint = aim.targetPos + jitterVec(aim.jitter * 0.5)
		return rewriteArgs(args, aimPoint)
	end
	return nil
end

local hookedSet = {}
local hookedEntries = {}
local function hookOneRemote(remote, remoteName)
	if hookedSet[remote] then return true end
	local origMethod = remote.FireServer
	if type(origMethod) ~= "function" then return false end
	local handler = function(self, ...)
		if self ~= remote then
			return origMethod(self, ...)
		end
		local args = table.pack(...)
		local newArgs = transformFire(remoteName, args)
		if newArgs then
			if remoteName == "Shots" and aim.fanShots > 1 then
				for i = 2, aim.fanShots do
					local off = Vector3.new(
						(RNG:NextNumber() - 0.5) * 2 * aim.fanSpread,
						(RNG:NextNumber() - 0.5) * 2 * aim.fanSpread,
						(RNG:NextNumber() - 0.5) * 2 * aim.fanSpread
					)
					local extra = rewriteArgs(args, aim.targetPos + off, aim.magicBullet)
					if extra then
						local delay = rand(0.012, 0.04) * (i - 1)
						task.delay(delay, function()
							pcall(function()
								origMethod(remote, table.unpack(extra, 1, extra.n or #extra))
							end)
						end)
					end
				end
			end
			return origMethod(self, table.unpack(newArgs, 1, newArgs.n or #newArgs))
		end
		return origMethod(self, ...)
	end
	local wrapped = handler
	if type(newcclosure) == "function" then
		local okC, c = pcall(newcclosure, handler)
		if okC and type(c) == "function" then wrapped = c end
	end
	if type(hookfunction) == "function" then
		local ok, old = pcall(hookfunction, origMethod, wrapped)
		if ok then
			hookedSet[remote] = true
			hookedEntries[#hookedEntries + 1] = { remote = remote, name = remoteName, method = "hookfunction", orig = old or origMethod }
			return true
		end
	end
	local okSet = pcall(function() remote.FireServer = wrapped end)
	if okSet then
		hookedSet[remote] = true
		hookedEntries[#hookedEntries + 1] = { remote = remote, name = remoteName, method = "assign", orig = origMethod }
		return true
	end
	return false
end
for _, name in ipairs({ "Shots", "Aim", "AimAll" }) do
	local r = Net:FindFirstChild(name)
	if r and (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then
		hookOneRemote(r, name)
	end
end

-- ============================================================
-- 射线 / 鼠标 / 屏幕射线 拦截（常开）
-- ============================================================
local function wrapC(fn)
	if type(newcclosure) == "function" then
		local ok, c = pcall(newcclosure, fn)
		if ok and type(c) == "function" then return c end
	end
	return fn
end

local function installRaycastHooks()
	if type(hookfunction) ~= "function" then return end
	local includeType
	pcall(function() includeType = Enum.RaycastFilterType.Include end)
	if not includeType then pcall(function() includeType = Enum.RaycastFilterType.Whitelist end) end
	local ok1, origRay = pcall(function() return workspace.Raycast end)
	if ok1 and type(origRay) == "function" then
		local handler = function(self, origin, direction, params)
			if not BYPASS_RAY and includeType and state.running and state.combat and state.wallbang and not isPaused() and aim.targetPos and aim.targetData then
				local dir = aim.targetPos - origin
				if dir.Magnitude > 0.001 then
					local newParams = RaycastParams.new()
					newParams.FilterType = includeType
					newParams.FilterDescendantsInstances = { aim.targetData.char }
					local okR, res = pcall(origRay, self, origin, dir, newParams)
					if okR and res then return res end
				end
			end
			return origRay(self, origin, direction, params)
		end
		pcall(hookfunction, origRay, wrapC(handler))
	end
	for _, meth in ipairs({ "FindPartOnRayWithWhitelist", "FindPartOnRayWithIgnoreList", "FindPartOnRay" }) do
		local okG, origFn = pcall(function() return workspace[meth] end)
		if okG and type(origFn) == "function" then
			local function redirectedRay(fallbackRay)
				local cam = workspace.CurrentCamera
				local base = cam and cam.CFrame.Position or fallbackRay.Origin
				local dir = aim.targetPos - base
				if dir.Magnitude > 0.001 then return Ray.new(base, dir * 1.5) end
				return nil
			end
			local handler
			if meth == "FindPartOnRayWithWhitelist" then
				handler = function(self, ray, whitelist, ignoreWater)
					if not BYPASS_RAY and state.running and state.combat and state.wallbang and not isPaused() and aim.targetPos and aim.targetData then
						local nr = redirectedRay(ray)
						if nr then
							local okR, p, pos, norm, mat = pcall(origFn, self, nr, { aim.targetData.char }, ignoreWater)
							if okR then return p, pos, norm, mat end
						end
					end
					return origFn(self, ray, whitelist, ignoreWater)
				end
			else
				handler = function(self, ray, ignoreList, ignoreWater)
					if not BYPASS_RAY and state.running and state.combat and state.wallbang and not isPaused() and aim.targetPos and aim.targetData then
						local nr = redirectedRay(ray)
						if nr then
							local wlFn = workspace.FindPartOnRayWithWhitelist
							if type(wlFn) == "function" then
								local okR, p, pos, norm, mat = pcall(wlFn, self, nr, { aim.targetData.char }, ignoreWater)
								if okR then return p, pos, norm, mat end
							end
						end
					end
					return origFn(self, ray, ignoreList, ignoreWater)
				end
			end
			pcall(hookfunction, origFn, wrapC(handler))
		end
	end
end

local function installMouseIndexHook()
	if type(hookmetamethod) ~= "function" then return end
	local oldIndex
	local ok = pcall(function()
		oldIndex = hookmetamethod(game, "__index", function(self, key)
			if (key == "Hit" or key == "Target") and state.running and state.combat and state.mouseHook and not isPaused() and aim.targetPos then
				local mouseObj = LocalPlayer:GetMouse()
				if self == mouseObj then
					if key == "Hit" then
						return CFrame.new(aim.targetPos)
					elseif key == "Target" then
						return aim.targetPart or (aim.targetData and aim.targetData.part)
					end
				end
			end
			if type(oldIndex) == "function" then
				return oldIndex(self, key)
			end
			return nil
		end)
	end)
	if not ok then
		oldIndex = nil
	end
end

local function installViewportHooks()
	local cam = workspace.CurrentCamera
	if not cam or type(hookfunction) ~= "function" then return end
	for _, meth in ipairs({ "ViewportPointToRay", "ScreenPointToRay" }) do
		local okG, origFn = pcall(function() return cam[meth] end)
		if okG and type(origFn) == "function" then
			local handler = function(self, ...)
				if not BYPASS_RAY and state.running and state.combat and state.silentRay and not isPaused() and aim.targetPos then
					local camPos = self.CFrame.Position
					local dir = aim.targetPos - camPos
					if dir.Magnitude > 0.001 then
						return Ray.new(camPos, dir.Unit * 2000)
					end
				end
				return origFn(self, ...)
			end
			pcall(hookfunction, origFn, wrapC(handler))
		end
	end
end

installRaycastHooks()
installMouseIndexHook()
installViewportHooks()

-- ============================================================
-- Hitbox 扩大（常开 1.8x）
-- ============================================================
local hitboxSaved = {}
local function applyHitbox(plr, enable)
	local char = plr.Character
	if not char then return end
	local saved = hitboxSaved[plr]
	if enable then
		if not saved or saved.char ~= char then
			saved = { char = char, sizes = {} }
			hitboxSaved[plr] = saved
		end
		for _, nm in ipairs({ "Head", "HumanoidRootPart" }) do
			local part = char:FindFirstChild(nm)
			if part and part:IsA("BasePart") then
				if not saved.sizes[nm] then saved.sizes[nm] = part.Size end
				local base = saved.sizes[nm]
				pcall(function()
					part.Size = base * 1.8
					part.CanCollide = false
					part.Massless = true
				end)
			end
		end
	elseif saved then
		for nm, sz in pairs(saved.sizes) do
			local part = saved.char and saved.char:FindFirstChild(nm)
			if part and part:IsA("BasePart") then pcall(function() part.Size = sz end) end
		end
		hitboxSaved[plr] = nil
	end
end
task.spawn(function()
	while state.running do
		task.wait(0.4)
		if state.hitbox then
			for _, plr in ipairs(Players:GetPlayers()) do
				if plr ~= LocalPlayer then pcall(applyHitbox, plr, true) end
			end
		end
	end
end)

-- ============================================================
-- 无敌（锁血 + TakeDamage 钩子 + 死亡拦截 + Health 写入拦截）
-- ============================================================
local function hookChar(char)
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not hum then return end
	pcall(function() hum.BreakJointsOnDeath = false end)
	pcall(function() hum:SetStateEnabled(Enum.HumanoidStateType.Dead, false) end)
	if type(hookfunction) == "function" then
		local okT, origTake = pcall(function() return hum.TakeDamage end)
		if okT and type(origTake) == "function" then
			local wrapped = function(self, amount)
				if state.godMode and state.running then return end
				return origTake(self, amount)
			end
			pcall(hookfunction, origTake, wrapC(wrapped))
		end
		local okC, origChange = pcall(function() return hum.ChangeState end)
		if okC and type(origChange) == "function" then
			local wrapped = function(self, newState, ...)
				if state.godMode and state.running and newState == Enum.HumanoidStateType.Dead then return end
				return origChange(self, newState, ...)
			end
			pcall(hookfunction, origChange, wrapC(wrapped))
		end
	end
end
LocalPlayer.CharacterAdded:Connect(hookChar)
if LocalPlayer.Character then hookChar(LocalPlayer.Character) end
task.spawn(function()
	while state.running do
		task.wait(0.08)
		if state.godMode then
			local char = LocalPlayer.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			if hum then
				if hum.Health < hum.MaxHealth then
					pcall(function() hum.Health = hum.MaxHealth end)
				end
				local st = hum:GetState()
				if st == Enum.HumanoidStateType.Dead then
					pcall(function() hum:ChangeState(Enum.HumanoidStateType.Running) end)
				end
			end
		end
	end
end)
if type(hookmetamethod) == "function" then
	local oldNewIndex
	local okNI = pcall(function()
		oldNewIndex = hookmetamethod(game, "__newindex", function(self, key, value)
			if state.godMode and state.running and key == "Health" then
				local okI, isHum = pcall(function()
					return typeof(self) == "Instance" and self:IsA("Humanoid")
				end)
				if okI and isHum and self.Parent == LocalPlayer.Character then
					local okHP, cur = pcall(function() return self.Health end)
					if okHP and type(cur) == "number" and type(value) == "number" and value < cur then
						return
					end
				end
			end
			if type(oldNewIndex) == "function" then
				return oldNewIndex(self, key, value)
			end
		end)
	end)
	if not okNI then oldNewIndex = nil end
end

-- ============================================================
-- 穿墙 / 飞行 / 传送
-- ============================================================
local noclipSaved = {}
local noclipActive = false
RunService.Heartbeat:Connect(function()
	if not state.running then return end
	local char = LocalPlayer.Character
	if not char then return end
	local want = state.fly or state.noclipHold or state.teleporting
	if want then
		if not noclipActive then
			noclipActive = true
			noclipSaved = {}
		end
		for _, d in ipairs(char:GetDescendants()) do
			if d:IsA("BasePart") then
				local skip = false
				local p = d.Parent
				while p and p ~= char do
					if p:IsA("Accessory") then skip = true break end
					p = p.Parent
				end
				if not skip then
					if noclipSaved[d] == nil then noclipSaved[d] = d.CanCollide end
					pcall(function() d.CanCollide = false end)
				end
			end
		end
	elseif noclipActive then
		for d, saved in pairs(noclipSaved) do
			if d and d.Parent then
				pcall(function() d.CanCollide = saved end)
			end
		end
		noclipSaved = {}
		noclipActive = false
	end
end)

local function flyStep(dt)
	if not state.fly then return end
	local char = LocalPlayer.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	local hum = char and char:FindFirstChildOfClass("Humanoid")
	if not root or not hum then return end
	local cam = workspace.CurrentCamera
	if not cam then return end
	local dir = Vector3.zero
	local cf = cam.CFrame
	if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cf.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cf.LookVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cf.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cf.RightVector end
	if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.new(0, 1, 0) end
	if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.new(0, 1, 0) end
	local speed = 70
	pcall(function()
		hum.PlatformStand = true
		root.AssemblyLinearVelocity = Vector3.zero
		if dir.Magnitude > 0 then
			root.CFrame = root.CFrame + dir.Unit * speed * dt
		end
	end)
end

local function teleportTo(pos)
	if not pos or not state.running then return end
	task.spawn(function()
		local char = LocalPlayer.Character
		local root = char and char:FindFirstChild("HumanoidRootPart")
		if not root then return end
		state.teleporting = true
		local startPos = root.Position
		local dest = pos + Vector3.new(0, 3, 0)
		local delta = dest - startPos
		local dist = delta.Magnitude
		local steps = math.max(1, math.ceil(dist / 55))
		for i = 1, steps do
			if not state.running then break end
			local p = startPos + delta * (i / steps)
			pcall(function() root.CFrame = CFrame.new(p) end)
			if steps > 1 then task.wait(0.02) end
		end
		pcall(function() root.AssemblyLinearVelocity = Vector3.zero end)
		task.wait(0.12)
		state.teleporting = false
	end)
end

local function getCursorPoint()
	local cam = workspace.CurrentCamera
	if not cam then return nil end
	local mouse = LocalPlayer:GetMouse()
	BYPASS_RAY = true
	local ok, ray = pcall(function() return cam:ScreenPointToRay(mouse.X, mouse.Y) end)
	if not ok or not ray then
		BYPASS_RAY = false
		return nil
	end
	local dest
	local okR, hit = pcall(function()
		if not rayExcludeType then return nil end
		local params = RaycastParams.new()
		params.FilterType = rayExcludeType
		params.FilterDescendantsInstances = { LocalPlayer.Character }
		return workspace:Raycast(ray.Origin, ray.Direction * 4000, params)
	end)
	BYPASS_RAY = false
	if okR and hit then
		dest = hit.Position
	else
		dest = ray.Origin + ray.Direction * 300
	end
	return dest
end

local function nearestEnemyPos()
	local myRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
	local myPos = myRoot and myRoot.Position or Vector3.zero
	local bestPos, bestDist = nil, math.huge
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			local char = plr.Character
			local hum = char and char:FindFirstChildOfClass("Humanoid")
			local root = char and char:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and root then
				local d = (root.Position - myPos).Magnitude
				if d < bestDist then
					bestDist = d
					bestPos = root.Position
				end
			end
		end
	end
	return bestPos
end

-- ============================================================
-- 透视 ESP（常开）
-- ============================================================
local DrawingLib = (type(Drawing) == "table" and type(Drawing.new) == "function") and Drawing or nil
local espEntries = {}
local function createEsp(plr)
	local e = {}
	if DrawingLib then
		pcall(function()
			e.box = DrawingLib.new("Square"); e.box.Thickness = 1; e.box.Filled = false; e.box.Transparency = 1
			e.box.Color = Color3.fromRGB(255, 255, 255); e.box.Visible = false
			e.hpBg = DrawingLib.new("Square"); e.hpBg.Filled = true; e.hpBg.Color = Color3.fromRGB(20, 20, 20)
			e.hpBg.Transparency = 0.4; e.hpBg.Visible = false
			e.hp = DrawingLib.new("Square"); e.hp.Filled = true; e.hp.Color = Color3.fromRGB(80, 230, 120); e.hp.Visible = false
			e.name = DrawingLib.new("Text"); e.name.Size = 13; e.name.Center = true; e.name.Outline = true
			e.name.OutlineColor = Color3.new(0, 0, 0); e.name.Color = Color3.fromRGB(255, 255, 255); e.name.Visible = false
			e.dist = DrawingLib.new("Text"); e.dist.Size = 12; e.dist.Center = true; e.dist.Outline = true
			e.dist.OutlineColor = Color3.new(0, 0, 0); e.dist.Color = Color3.fromRGB(200, 200, 200); e.dist.Visible = false
			e.tracer = DrawingLib.new("Line"); e.tracer.Thickness = 1; e.tracer.Transparency = 0.35
			e.tracer.Color = Color3.fromRGB(255, 255, 255); e.tracer.Visible = false
		end)
	end
	pcall(function()
		local char = plr.Character
		if char then
			local h = char:FindFirstChild("__espHL")
			if not h then
				h = Instance.new("Highlight")
				h.Name = "__espHL"
				h.FillTransparency = 0.75
				h.OutlineTransparency = 0.1
				pcall(function() h.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop end)
				h.Parent = char
			end
			e.highlight = h
		end
	end)
	return e
end
local function setEspVisible(e, vis)
	if not e then return end
	pcall(function()
		for _, k in ipairs({ "box", "hpBg", "hp", "name", "dist", "tracer" }) do
			if e[k] then e[k].Visible = vis end
		end
		if e.highlight then e.highlight.Enabled = vis end
	end)
end
local function destroyEsp(plr)
	local e = espEntries[plr]
	if e then
		pcall(function()
			for _, k in ipairs({ "box", "hpBg", "hp", "name", "dist", "tracer" }) do
				if e[k] and e[k].Remove then e[k]:Remove() end
			end
			if e.highlight then e.highlight:Destroy() end
		end)
		espEntries[plr] = nil
	end
end
local function updateEsp()
	local cam = workspace.CurrentCamera
	if not cam then return end
	local vp = cam.ViewportSize
	local valid = {}
	for _, plr in ipairs(Players:GetPlayers()) do
		if plr ~= LocalPlayer then
			valid[plr] = true
			pcall(function()
				if not state.esp then
					if espEntries[plr] then setEspVisible(espEntries[plr], false) end
					return
				end
				local char = plr.Character
				local hum = char and char:FindFirstChildOfClass("Humanoid")
				if not char or not hum or hum.Health <= 0 then
					if espEntries[plr] then setEspVisible(espEntries[plr], false) end
					return
				end
				local head = char:FindFirstChild("Head")
				local root = char:FindFirstChild("HumanoidRootPart")
				if not head or not root then return end
				local e = espEntries[plr]
				if not e then
					e = createEsp(plr)
					espEntries[plr] = e
				end
				local spHead, onScreen1 = cam:WorldToViewportPoint(head.Position + Vector3.new(0, 0.6, 0))
				local spFeet, onScreen2 = cam:WorldToViewportPoint(root.Position - Vector3.new(0, root.Size.Y / 2 + 1.5, 0))
				if not onScreen1 or not onScreen2 or spHead.Z <= 0 then
					setEspVisible(e, false)
					return
				end
				local h = math.max(math.abs(spFeet.Y - spHead.Y), 12)
				local w = h * 0.55
				local x = math.min(spHead.X, spFeet.X) - w / 2
				local y = math.min(spHead.Y, spFeet.Y)
				local isTarget = (aim.targetPlr == plr)
				local col = isTarget and Color3.fromRGB(255, 90, 80) or Color3.fromRGB(235, 235, 235)
				if e.box then
					e.box.Visible = true
					e.box.Position = Vector2.new(x, y)
					e.box.Size = Vector2.new(w, h)
					e.box.Color = col
				end
				local lpRoot = LocalPlayer.Character and LocalPlayer.Character:FindFirstChild("HumanoidRootPart")
				local dist = lpRoot and (root.Position - lpRoot.Position).Magnitude or 0
				if e.hp and e.hpBg then
					local ratio = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
					local barW = 4
					local barX = x - barW - 3
					e.hpBg.Visible = true
					e.hpBg.Position = Vector2.new(barX, y)
					e.hpBg.Size = Vector2.new(barW, h)
					e.hp.Visible = true
					e.hp.Size = Vector2.new(barW, h * ratio)
					e.hp.Position = Vector2.new(barX, y + h * (1 - ratio))
					e.hp.Color = Color3.fromRGB(255, 70, 70):Lerp(Color3.fromRGB(80, 230, 120), ratio)
				end
				if e.name then
					e.name.Visible = true
					e.name.Position = Vector2.new(x + w / 2, y - 16)
					e.name.Text = plr.Name
					e.name.Color = col
				end
				if e.dist then
					e.dist.Visible = true
					e.dist.Position = Vector2.new(x + w / 2, y + h + 2)
					e.dist.Text = string.format("%dm", math.floor(dist + 0.5))
				end
				if e.tracer then
					e.tracer.Visible = true
					e.tracer.From = Vector2.new(vp.X / 2, vp.Y)
					e.tracer.To = Vector2.new(x + w / 2, y + h)
					e.tracer.Color = col
				end
				if e.highlight then
					e.highlight.Enabled = true
					e.highlight.FillColor = isTarget and Color3.fromRGB(255, 60, 60) or Color3.fromRGB(80, 160, 255)
					e.highlight.OutlineColor = col
				end
			end)
		end
	end
	for plr, e in pairs(espEntries) do
		if not valid[plr] then destroyEsp(plr) end
	end
end

-- ============================================================
-- 自动开火 / 主循环
-- ============================================================
local mouseMoveRel = (type(mousemoverel) == "function") and mousemoverel or nil
local mouse1clickFn = (type(mouse1click) == "function") and mouse1click or nil
local function fireClientOnce()
	if mouse1clickFn then
		pcall(mouse1clickFn)
		return
	end
	local ok = pcall(function()
		VirtualUser:CaptureController()
		VirtualUser:ClickButton1(Vector2.new(0, 0))
	end)
	if ok then return end
	pcall(function()
		local gui = LocalPlayer:FindFirstChild("PlayerGui")
		local hud = gui and gui:FindFirstChild("HUD")
		local touch = hud and hud:FindFirstChild("Touch")
		local btn = touch and touch:FindFirstChild("Fire")
		if btn and btn.Activate then btn:Activate() end
	end)
end

local lastFire = 0
local lastCam = nil
RunService.RenderStepped:Connect(function(dt)
	if not state.running then return end
	local cam = workspace.CurrentCamera
	if cam and cam ~= lastCam then
		lastCam = cam
		pcall(installViewportHooks)
	end
	flyStep(dt)
	if state.combat and not isPaused() then
		local bestPlr, bestData = getBestTarget()
		aim.targetPlr, aim.targetData = bestPlr, bestData
		if bestPlr and bestData then
			aim.targetPos = bestData.pos
			aim.targetPart = bestData.part
		else
			aim.targetPos, aim.targetPart = nil, nil
		end
	else
		aim.targetPlr, aim.targetData, aim.targetPos, aim.targetPart = nil, nil, nil, nil
	end
	if aim.targetData and cam and state.combat and not isPaused() then
		local sp, onScreen = cam:WorldToViewportPoint(aim.targetData.pos)
		local vp = cam.ViewportSize
		local center = Vector2.new(vp.X / 2, vp.Y / 2)
		if mouseMoveRel and onScreen and sp.Z > 0 then
			local alpha = math.clamp(aim.smoothness * 18 * dt, 0, 1)
			pcall(mouseMoveRel, (sp.X - center.X) * alpha, (sp.Y - center.Y) * alpha)
		end
		local now = os.clock()
		if now - lastFire >= aim.fireRate then
			lastFire = now
			fireClientOnce()
		end
	end
	if state.esp then updateEsp() end
end)

-- ============================================================
-- 按键（仅保留必要：穿墙/飞行/传送/紧急卸载）
-- ============================================================
UserInputService.InputBegan:Connect(function(input, gpe)
	if gpe then return end
	local k = input.KeyCode
	if k == Enum.KeyCode.X then
		state.noclipHold = true
	elseif k == Enum.KeyCode.F then
		state.fly = not state.fly
		if not state.fly then
			local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
			if hum then pcall(function() hum.PlatformStand = false end) end
		end
		print("[ApexMax] 飞行: " .. (state.fly and "开" or "关"))
	elseif k == Enum.KeyCode.G then
		local p = getCursorPoint()
		if p then
			teleportTo(p)
			print("[ApexMax] 已传送到鼠标点")
		end
	elseif k == Enum.KeyCode.H then
		local p = nearestEnemyPos()
		if p then
			teleportTo(p)
			print("[ApexMax] 已传送到最近敌人")
		end
	elseif k == Enum.KeyCode.RightControl then
		if GENV and GENV.__UgcApexMax and GENV.__UgcApexMax.destroy then
			GENV.__UgcApexMax.destroy()
		end
	end
end)
UserInputService.InputEnded:Connect(function(input, gpe)
	if input.KeyCode == Enum.KeyCode.X then
		state.noclipHold = false
	end
end)

-- ============================================================
-- 反检测（常开）
-- ============================================================
local function safeFireRemote(name, ...)
	local r = Net:FindFirstChild(name)
	if not r then return end
	local args = table.pack(...)
	local now = os.clock()
	local list = state.callTimes[name] or {}
	local kept = {}
	for _, t in ipairs(list) do
		if now - t <= 60 then kept[#kept + 1] = t end
	end
	if #kept >= 15 then
		state.callTimes[name] = kept
		return
	end
	kept[#kept + 1] = now
	state.callTimes[name] = kept
	pcall(function()
		if r:IsA("RemoteFunction") then
			r:InvokeServer(table.unpack(args, 1, args.n))
		else
			r:FireServer(table.unpack(args, 1, args.n))
		end
	end)
end

task.spawn(function()
	task.wait(3)
	while state.running do
		for _, n in ipairs({ "ClaimDaily", "ClaimGroup", "ClaimMission" }) do
			if not isPaused() then safeFireRemote(n) end
			task.wait(rand(0.4, 1.1))
		end
		task.wait(rand(240, 320))
	end
end)

local WARN_KEYS = {
	"检测", "作弊", "异常", "警告", "封禁", "封号", "踢出", "管理员", "核查", "风险",
	"verify", "exploit", "cheat", "kick", "ban", "warn", "suspect", "detect", "hack",
	"anomaly", "flagged",
}
local function joinArgs(...)
	local parts = {}
	for i = 1, select("#", ...) do
		parts[#parts + 1] = tostring(select(i, ...))
	end
	return table.concat(parts, " ")
end
local function containsWarn(text)
	local low = string.lower(text)
	for _, kw in ipairs(WARN_KEYS) do
		if string.find(low, kw, 1, true) then return kw end
	end
	return nil
end
for _, name in ipairs({ "Toast", "AdminShow" }) do
	local r = Net:FindFirstChild(name)
	if r and (r:IsA("RemoteEvent") or r:IsA("UnreliableRemoteEvent")) then
		r.OnClientEvent:Connect(function(...)
			local txt = joinArgs(...)
			local hit = containsWarn(txt)
			if hit then
				local secs = math.floor(rand(25, 60))
				state.cooldownUntil = math.max(state.cooldownUntil, os.clock() + secs)
				print("[ApexMax] 敏感提示[" .. hit .. "]，暂停攻击 " .. secs .. " 秒")
			end
		end)
	end
end

local function isAdminLike(plr)
	if plr == LocalPlayer then return false end
	local nm = string.lower(plr.Name)
	local dn = ""
	pcall(function() dn = string.lower(plr.DisplayName or "") end)
	for _, kw in ipairs({ "admin", "owner", "staff", "moder", "develop", "creator", "official", "gm_" }) do
		if string.find(nm, kw, 1, true) or string.find(dn, kw, 1, true) then
			return true, "名称:" .. kw
		end
	end
	for _, k in ipairs({ "Admin", "IsAdmin", "Staff", "Owner", "Rank", "Role", "Permission", "Moderator" }) do
		local ok, v = pcall(function() return plr:GetAttribute(k) end)
		if ok and v ~= nil and v ~= false and v ~= 0 and v ~= "" then
			return true, "属性:" .. k
		end
	end
	local ok, tm = pcall(function() return plr.Team and plr.Team.Name end)
	if ok and type(tm) == "string" then
		local lt = string.lower(tm)
		for _, kw in ipairs({ "admin", "staff", "mod", "owner", "dev" }) do
			if string.find(lt, kw, 1, true) then return true, "队伍:" .. kw end
		end
	end
	return false
end
task.spawn(function()
	while state.running do
		task.wait(2.5)
		local list = {}
		for _, plr in ipairs(Players:GetPlayers()) do
			local ok, hit, why = pcall(isAdminLike, plr)
			if ok and hit then list[#list + 1] = plr.Name .. "(" .. tostring(why) .. ")" end
		end
		local wantLock = #list > 0
		if wantLock ~= state.adminLock then
			state.adminLock = wantLock
			if wantLock then
				print("[ApexMax] 疑似管理员在线，暂停攻击: " .. table.concat(list, ", "))
			else
				print("[ApexMax] 疑似管理员离开，恢复")
			end
		end
	end
end)

local rejoining = false
local function rejoin()
	if rejoining or not state.autoRejoin or not state.running then return end
	rejoining = true
	print("[ApexMax] 尝试重连当前服务器…")
	task.spawn(function()
		task.wait(1.5)
		local ok = pcall(function()
			TeleportService:TeleportToPlaceInstance(PLACE_ID, JOB_ID, LocalPlayer)
		end)
		if not ok then pcall(function() TeleportService:Teleport(PLACE_ID, LocalPlayer) end) end
		task.wait(10)
		rejoining = false
	end)
end
pcall(function()
	local origKick = LocalPlayer.Kick
	LocalPlayer.Kick = function(self, msg)
		print("[ApexMax] 捕获 Kick: " .. tostring(msg))
		if state.autoRejoin then
			task.delay(1, rejoin)
		elseif type(origKick) == "function" then
			return origKick(self, msg)
		end
	end
end)
LocalPlayer.AncestryChanged:Connect(function(_, parent)
	if not parent and state.running and state.autoRejoin then rejoin() end
end)
task.spawn(function()
	while state.running do
		task.wait(rand(45, 75))
		if state.antiAfk and not isPaused() then
			pcall(function()
				VirtualUser:CaptureController()
				VirtualUser:ClickButton1(Vector2.new(0, 0))
			end)
		end
	end
end)

-- ============================================================
-- 清理 / 卸载
-- ============================================================
local destroyed = false
local function destroy()
	if destroyed then return end
	destroyed = true
	state.running = false
	state.combat, state.silent, state.wallbang, state.silentRay, state.mouseHook = false, false, false, false, false
	state.godMode, state.esp, state.hitbox, state.fly, state.noclipHold, state.teleporting = false, false, false, false, false, false
	pcall(function()
		local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
		if hum then hum.PlatformStand = false end
	end)
	for d, saved in pairs(noclipSaved) do
		if d and d.Parent then pcall(function() d.CanCollide = saved end) end
	end
	noclipSaved = {}
	local hbList = {}
	for plr in pairs(hitboxSaved) do hbList[#hbList + 1] = plr end
	for _, plr in ipairs(hbList) do pcall(applyHitbox, plr, false) end
	local espList = {}
	for plr in pairs(espEntries) do espList[#espList + 1] = plr end
	for _, plr in ipairs(espList) do destroyEsp(plr) end
	for _, entry in ipairs(hookedEntries) do
		if entry.method == "assign" then
			pcall(function() entry.remote.FireServer = entry.orig end)
		end
	end
	print("[ApexMax] 已卸载并恢复本地状态")
end
if GENV then
	GENV.__UgcApexMax = { destroy = destroy, state = state, aim = aim }
end
print("[ApexMax] 已启动：无界面，所有功能常开（自瞄/静默/穿墙射线/无敌/透视/自动开火/穿墙/飞行/传送/反检测）")
print("[ApexMax] 按键: X 按住穿墙 | F 飞行 | G 传送鼠标点 | H 传送最近敌人 | RightCtrl 卸载")
