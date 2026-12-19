local v1 = game:GetService("Players")
local v2 = game:GetService("ReplicatedStorage")
local v3 = game:GetService("TweenService")
local v4 = game:GetService("UserInputService")
local v5 = game:GetService("RunService")
local v6 = workspace and workspace.CurrentCamera and workspace.CurrentCamera.ViewportSize or Vector2.new(1280, 720)

local c1 = UDim2.new
local c2 = Color3.fromRGB
local c3 = Color3.fromHex
local c39 = UDim.new
local c40 = TweenInfo.new

local v7 = v1.LocalPlayer
local v8 = v2:FindFirstChild("_Net")
local v9 = (typeof(getgenv) == "function" and getgenv()) or _G
local v10 = "RemotePanelEnhanced"
local v19 = unpack or table.unpack

local v11 = {}
local v12 = {}
local v13 = {}

local v17 = {
  Aim = false,
  Esp = false,
  Fly = false,
  AimStrength = 0.5,
  AimRange = 200,
  AimMode = 1,
  FlySpeed = 60,
  FlyUp = false,
  FlyDown = false,
  Friend = nil,
  Stamps = {},
  EspObjects = {},
  EspDist = {},
  EspTick = 0,
  FlyBody = nil,
  FlyGui = nil,
  AimTarget = nil,
  Conn = nil,
  Running = true,
}

local v18 = nil
local c16 = nil

local v100 = v9[v10]
if type(v100) == "table" then
  if type(v100.State) == "table" then
    v100.State.Running = false
    local v102 = v100.State.Conn
    if v102 then pcall(function() v102:Disconnect() end) end
  end
  for r38, c50 in pairs(v100) do
    if type(c50) == "table" and c50.Destroy then
      pcall(function() c50:Destroy() end)
    end
  end
end
v9[v10] = { State = v17 }

local c4 = c2(223, 228, 236)
local c6 = c2(238, 242, 248)
local c7 = c2(241, 244, 249)
local c8 = c2(255, 255, 255)
local c9 = c2(150, 160, 177)
local c10 = c2(92, 107, 246)
local c11 = c2(238, 90, 90)
local c12 = c2(60, 175, 118)
local c13 = c2(232, 168, 64)
local c14 = c2(206, 214, 226)
local c15 = c2(214, 220, 231)

local v15 = {
  {
    "战斗",
    {
      { "Ability", false },
      { "AbilityFx", false },
      { "Perk", false },
      { "Equip", false },
      { "Reload", false },
      { "Shots", false },
      { "Rocket", false },
      { "RocketStick", false },
      { "RocketHome", false },
      { "Special", false },
      { "GunStar", false },
      { "SonicFx", false },
      { "ShotFx", false },
      { "ShotFar", false },
      { "Dealt", false },
      { "Aim", false },
      { "AimAll", false },
      { "ShotBy", false },
      { "Flashed", false },
      { "Hurt", false },
      { "Fling", false },
      { "RunOver", false },
      { "Feed", false },
      { "WallJump", false },
      { "Scream", false },
      { "Super", false },
      { "SuperFx", false },
      { "PickSkin", false },
      { "NewClass", false },
      { "PickSub", false },
      { "PickGun", false },
      { "Light", false },
      { "TouchMode", false },
      { "Landed", false },
      { "Gear", false },
      { "GearHold", false },
      { "GearFx", false },
      { "Setting", false },
      { "Home", false },
      { "CitizenFx", false },
      { "Reveal", false },
      { "RocketFx", false },
    },
  },
  {
    "警报",
    {
      { "SirenInput", false },
      { "SirenAct", false },
      { "SirenFix", false },
      { "SirenHp", false },
      { "SirenMove", false },
      { "SirenStruck", false },
      { "SirenThrow", false },
      { "SirenFling", false },
      { "SirenOffer", false },
      { "SirenAnswer", false },
      { "SirenQueueLeave", false },
      { "Smash", false },
      { "Boom", false },
      { "Rammed", false },
      { "Takedown", false },
      { "Tether", false },
      { "TetherEnd", false },
    },
  },
  {
    "载具",
    {
      { "CallVehicle", true },
      { "ShowVehicle", true },
      { "Deploy", true },
      { "VehicleLean", false },
      { "VehicleAim", false },
      { "VehicleSeat", false },
      { "VehicleCrash", false },
      { "VehiclePush", false },
      { "VehicleLeave", false },
      { "SupplyDrop", false },
      { "SantaSleigh", false },
    },
  },
  {
    "合约",
    {
      { "ContractBook", false },
      { "ContractFx", false },
      { "ContractInviteIn", false },
      { "ContractInviteOut", false },
      { "ContractLoud", false },
      { "ContractPing", false },
      { "ContractResult", false },
      { "ContractSay", false },
      { "ContractState", false },
      { "ContractTransition", false },
      { "Watch", false },
      { "Peek", false },
      { "MenuStep", false },
      { "FavPrompt", false },
      { "RsvpPrompt", false },
      { "Toast", false },
      { "Event", false },
      { "UseEvent", true },
    },
  },
  {
    "奖励",
    {
      { "ClaimDaily", true },
      { "ClaimGroup", true },
      { "ClaimMission", true },
      { "OpenCrate", true },
      { "RedeemCode", true },
      { "CrateWon", false },
      { "Earned", false },
      { "MissionStep", false },
      { "MissionDone", false },
      { "MissionReady", false },
      { "ProductRequest", false },
      { "PromptGamepassPurchase", false },
      { "Buy", false },
      { "Gift", false },
    },
  },
  {
    "系统",
    {
      { "AdminShow", false },
      { "AfkBack", false },
      { "AfkHop", false },
      { "LevelUp", false },
      { "PerfMem", false },
      { "Dev", true },
      { "_NetRegister", false },
      { "_NetReady", false },
      { "IntroStarted", false },
      { "IntroFinished", false },
      { "IntroPlay", false },
      { "Friended", false },
      { "FriendPins", false },
    },
  },
}

local v16 = {
  { Name = "Neumorph Light", Accent = c3("#eef2f8"), Dialog = c3("#f1f4f9"), Outline = c3("#ffffff"), Text = c3("#2a3140"), Placeholder = c3("#8d98ab"), Background = c3("#dfe4ec"), Button = c3("#5c6bf6"), Icon = c3("#6f7b8e"), Toggle = c3("#2fae7d"), Slider = c3("#5c6bf6"), Checkbox = c3("#5c6bf6"), Primary = c3("#5c6bf6"), PanelBackground = c3("#e3e8f0"), PanelBackgroundTransparency = 0, LabelBackground = c3("#dfe4ec"), LabelBackgroundTransparency = 0, ElementBackground = c3("#e8ecf3"), ElementBackgroundTransparency = 0, TabBackground = c3("#e8ecf3"), TabBackgroundHover = c3("#eef2f8"), TabBackgroundHoverTransparency = 0, TabBackgroundActive = c3("#eef2f8"), TabBackgroundActiveTransparency = 0, ShadowDark = c3("#92a2b8"), ShadowLight = c3("#ffffff"), ShadowTransparency = 0.45, Elevation = 7, Inset = 4 },
  { Name = "Neumorph Dark", Accent = c3("#323945"), Dialog = c3("#2a303a"), Outline = c3("#3a4250"), Text = c3("#eef2f9"), Placeholder = c3("#7d8799"), Background = c3("#15181d"), Button = c3("#7d88ff"), Icon = c3("#98a3b5"), Toggle = c3("#3ecf9a"), Slider = c3("#7d88ff"), Checkbox = c3("#7d88ff"), Primary = c3("#7d88ff"), PanelBackground = c3("#1c2027"), PanelBackgroundTransparency = 0, LabelBackground = c3("#15181d"), LabelBackgroundTransparency = 0, ElementBackground = c3("#242931"), ElementBackgroundTransparency = 0, TabBackground = c3("#242931"), TabBackgroundHover = c3("#2a303a"), TabBackgroundHoverTransparency = 0, TabBackgroundActive = c3("#323945"), TabBackgroundActiveTransparency = 0, ShadowDark = c3("#000000"), ShadowLight = c3("#3a4250"), ShadowTransparency = 0.65, Elevation = 7, Inset = 4 },
  { Name = "Neumorph Clay", Accent = c3("#f4eee5"), Dialog = c3("#f2ece2"), Outline = c3("#fffaf2"), Text = c3("#3a3128"), Placeholder = c3("#a5957f"), Background = c3("#ded6ca"), Button = c3("#d1704f"), Icon = c3("#8a7a68"), Toggle = c3("#6f9b5f"), Slider = c3("#d1704f"), Checkbox = c3("#d1704f"), Primary = c3("#d1704f"), PanelBackground = c3("#e2d9cc"), PanelBackgroundTransparency = 0, LabelBackground = c3("#ded6ca"), LabelBackgroundTransparency = 0, ElementBackground = c3("#e8e0d4"), ElementBackgroundTransparency = 0, TabBackground = c3("#e8e0d4"), TabBackgroundHover = c3("#f0e9de"), TabBackgroundHoverTransparency = 0, TabBackgroundActive = c3("#f0e9de"), TabBackgroundActiveTransparency = 0, ShadowDark = c3("#9e886c"), ShadowLight = c3("#fffdf7"), ShadowTransparency = 0.42, Elevation = 7, Inset = 4 },
  { Name = "Neumorph Mint", Accent = c3("#f1f8f5"), Dialog = c3("#eef6f2"), Outline = c3("#ffffff"), Text = c3("#23342f"), Placeholder = c3("#8fa69c"), Background = c3("#d9e5e2"), Button = c3("#2f9c7c"), Icon = c3("#6f877e"), Toggle = c3("#2f9c7c"), Slider = c3("#2f9c7c"), Checkbox = c3("#2f9c7c"), Primary = c3("#2f9c7c"), PanelBackground = c3("#dde9e4"), PanelBackgroundTransparency = 0, LabelBackground = c3("#d9e5e2"), LabelBackgroundTransparency = 0, ElementBackground = c3("#e3eee9"), ElementBackgroundTransparency = 0, TabBackground = c3("#e3eee9"), TabBackgroundHover = c3("#edf6f2"), TabBackgroundHoverTransparency = 0, TabBackgroundActive = c3("#edf6f2"), TabBackgroundActiveTransparency = 0, ShadowDark = c3("#7a988c"), ShadowLight = c3("#ffffff"), ShadowTransparency = 0.38, Elevation = 7, Inset = 4 },
  { Name = "Neumorph Lavender", Accent = c3("#f6f3fb"), Dialog = c3("#f2eef9"), Outline = c3("#ffffff"), Text = c3("#302a3f"), Placeholder = c3("#9e95b3"), Background = c3("#e2ddec"), Button = c3("#8265e8"), Icon = c3("#7f7696"), Toggle = c3("#4ea88b"), Slider = c3("#8265e8"), Checkbox = c3("#8265e8"), Primary = c3("#8265e8"), PanelBackground = c3("#e4dff0"), PanelBackgroundTransparency = 0, LabelBackground = c3("#e2ddec"), LabelBackgroundTransparency = 0, ElementBackground = c3("#eae5f4"), ElementBackgroundTransparency = 0, TabBackground = c3("#eae5f4"), TabBackgroundHover = c3("#f3effa"), TabBackgroundHoverTransparency = 0, TabBackgroundActive = c3("#f3effa"), TabBackgroundActiveTransparency = 0, ShadowDark = c3("#8e80a8"), ShadowLight = c3("#ffffff"), ShadowTransparency = 0.38, Elevation = 7, Inset = 4 },
}

local r1, r2, r3, r4, r5, r6, r7, r8, r9, r10, r11, r12
local r13, r14, r15, r16, r17, r18, r19, r20, r21, r22, r23
local r24, r25, r26, r27, r28, r29, r30, r31, r32, r33, r34, r35, r36, r38

r1 = function(v20)
  local v21 = {}
  for v22 in v20:gmatch("([^,]*)") do
    local v23 = v22:match("^%s*(.-)%s*$")
    if v23 ~= "" then
      v21[#v21 + 1] = v23
    end
  end
  return v21
end

r2 = function(v24)
  if v24 == "true" then return true end
  if v24 == "false" then return false end
  if v24 == "nil" then return nil end

  local v25 = tonumber(v24)
  if v25 then return v25 end
  return v24
end

r3 = function(v20)
  local v21 = r1(v20)
  local v26 = {}

  for v27 = 1, #v21 do
    v26[v27] = r2(v21[v27])
  end

  return v26, #v21
end

r4 = function(v28, v29)
  return typeof(v28) == "Instance" and v28:IsA(v29)
end

r5 = function(v30)
  local v31 = typeof(v30)

  if v31 == "boolean" then return v30 and "成功" or "未通过", c12 end
  if v31 == "number" then
    if v30 > 0 then return "成功", c12 end
    if v30 < 0 then return "失败", c11 end

    return "无变化", c13
  end

  if v31 == "string" then return v30 == "" and "空返回" or "成功: " .. v30, c12 end
  if v31 == "table" then return next(v30) and "成功" or "空结果", c12 end

  return "无返回", c13
end

r6 = function(v32, v33, v34)
  pcall(function()
    v18:Notify({ Title = "RemotePanel", Content = v32, Icon = v33 or "info", Duration = v34 or 3 })
  end)
end

r13 = function(v35)
  v11[v35] = nil
end

r7 = function(v35, v36, v37, v38, v39)
  if not v36 then return end
  v37:Disconnect()

  if not v38 then
    r6("调用失败: " .. v35, "wrong", 3)
    r13(v35)
    return
  end

  local v40, v41 = r5(v39)
  r6(v35 .. " " .. v40, "info", 3)
  r13(v35)
end

r8 = function(v35, v42, v43, v44)
  local v36, v37, v45 = true, nil, nil
  v37 = v5.Heartbeat:connect(function()
    if v36 and tick() >= v45 then
      v36 = false
      v37:Disconnect()
      r6("超时: " .. v35, "clock", 4)
      r13(v35)
    end
  end)
  v45 = tick() + 4

  local v46, v47 = pcall(function()
    return v44:InvokeServer(v19(v42, 1, v43))
  end)
  r7(v35, v36, v37, v46, v47)
end

r9 = function(v35, v42, v43, v44)
  local v48 = pcall(function()
    v44:FireServer(v19(v42, 1, v43))
  end)

  if v48 then
    r6(v35 .. " 已发送", "check", 2)
  else
    r6("调用失败: " .. v35, "wrong", 3)
  end
  r13(v35)
end

r10 = function(v35, v42, v43, v44)
  if r4(v44, "RemoteFunction") then
    r8(v35, v42, v43, v44)
    return
  end
  if r4(v44, "RemoteEvent") or r4(v44, "UnreliableRemoteEvent") then
    r9(v35, v42, v43, v44)
    return
  end

  r6("类型不符: " .. v35, "wrong", 3)
  r13(v35)
end

r11 = function(v35, v42, v43, v44)
  local v49, v50 = pcall(r10, v35, v42, v43, v44)
  if not v49 then
    r6("调用异常: " .. v35, "wrong", 3)
    r13(v35)
  end
end

r12 = function(v35, v42, v43)
  if not v8 then
    r6("远程缺失: " .. v35, "wrong", 3)
    r13(v35)
    return
  end

  local v51 = v8:FindFirstChild(v35)
  if not v51 then
    r6("远程缺失: " .. v35, "wrong", 3)
    r13(v35)
    return
  end
  r11(v35, v42, v43, v51)
end

r14 = function(v35)
  if v11[v35] then return false end

  local v52 = tick()
  if v12[v35] and v52 - v12[v35] < 0.8 then return false end

  local v53 = v17.Stamps
  local v54 = 1
  while v54 <= #v53 and v52 - v53[v54] > 60 do
    table.remove(v53, 1)
  end

  if #v53 >= 90 then return false end
  v53[#v53 + 1] = v52
  v11[v35] = true
  v12[v35] = v52

  return true
end

r15 = function(v35, c51)
  if not r14(v35) then return end

  local v55 = 0.2 + math.random() * 0.4
  delay(v55, function()
    local v56 = c51.Value or ""
    local v57, v42, v43 = pcall(r3, v56)
    if not v57 then v42, v43 = {}, 0 end

    r12(v35, v42, v43)
  end)
end

r16 = function(v58, v59)
  local v60, v61 = pcall(v59)
  if not v60 then
    warn("RemotePanel " .. v58 .. " failed: " .. tostring(v61))
  end
end

r17 = function()
  local v62 = {
    "https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
    "https://cdn.jsdelivr.net/gh/Footagesus/WindUI@main/dist/main.lua",
    "https://raw.gitmirror.com/Footagesus/WindUI/main/dist/main.lua",
    "https://ghproxy.net/https://raw.githubusercontent.com/Footagesus/WindUI/refs/heads/main/dist/main.lua",
  }
  local v63 = nil

  for r39 = 1, #v62 do
    local v64, v65 = pcall(function()
      local v66 = game:HttpGet(v62[r39])
      assert(type(v66) == "string" and #v66 > 10000)

      local v67 = (loadstring or load)(v66)
      assert(v67)
      return v67()
    end)
    if v64 and type(v65) == "table" and type(v65.CreateWindow) == "function" then
      v63 = v65
      break
    end
  end

  if not v63 then
    warn("WindUI load failed")
    return nil
  end
  return v63
end

r18 = function()
  for r39 = 1, #v16 do
    local v68 = v16[r39]
    r16("theme " .. v68.Name, function()
      v18:AddTheme(v68)
    end)
  end
  r16("settheme", function()
    v18:SetTheme("Neumorph Light")
  end)
end

r19 = function()
  local v69 = v6.X < 760
  local v70 = v69 and 480 or 720
  local v71 = v69 and 560 or 596
  local v72 = v18:CreateWindow({
    Title = "RemotePanel",
    Theme = "Neumorph Light",
    Size = c1(0, v70, 0, v71),
    Radius = 26,
    ElementsRadius = 16,
    ToggleKey = "RightShift",
    Folder = "RemotePanelEnhancedFolder",
    Resizable = true,
    HideSearchBar = false,
    SideBarWidth = v69 and 132 or 196,
  })

  return v72
end

r22 = function(c52, v73, c53)
  local v74 = v73[1]
  local v75 = v73[2]
  local v76 = v74 .. (v75 and " [F]" or " [E]")
  local c54 = c52:Button({
    Title = v76,
    Desc = v75 and "RemoteFunction" or "RemoteEvent",
    Callback = function()
      r15(v74, c53)
    end,
  })

  v13[v74] = c54
end

r21 = function(c55, v77, v78)
  local c56 = c55:Section({
    Title = "远程调用",
    Icon = "bolt",
    Opened = v78 == 1,
  })
  local c53 = c56:Input({
    Title = "参数",
    Desc = "逗号分隔，留空无参",
    Placeholder = "true, 12, hello",
    Default = "",
    Callback = function() end,
  })

  for r40 = 1, #v77 do
    r22(c56, v77[r40], c53)
  end
end

r20 = function(c57)
  for r39 = 1, #v15 do
    local v79 = v15[r39]
    r16("tab " .. v79[1], function()
      local c58 = c57:Tab({ Title = v79[1], Icon = "list" })
      r21(c58, v79[2], r39)
    end)
  end
end

r24 = function(v80)
  v17.Aim = v80
  if v80 then
    r6("自瞄已开启", "check", 3)
  else
    v17.AimTarget = nil
    r6("自瞄已关闭", "info", 3)
  end
end

r38 = function(v81)
  if v81 == v7 then return true end

  local v82 = v81.TeamColor
  local v83 = v7.TeamColor
  if v82 and v83 and v82 == v83 then return true end

  local v84 = v81.Character
  if not v84 then return true end
  local v85 = v84:FindFirstChild("Humanoid")
  if not v85 or v85.Health <= 0 then return true end

  return false
end

r25 = function()
  if not v7.Character then return nil end
  local v86 = v7.Character:FindFirstChild("HumanoidRootPart")
  if not v86 then return nil end

  local v87 = nil
  local v88 = v17.AimRange
  local v89 = v1:GetPlayers()

  for r39 = 1, #v89 do
    local v90 = v89[r39]
    if not r38(v90) then
      local v91 = v90.Character and v90.Character:FindFirstChild("HumanoidRootPart")
      if v91 then
        local v92 = (v91.Position - v86.Position).Magnitude
        if v92 < v88 then
          v88 = v92
          v87 = v91
        end
      end
    end
  end
  return v87
end

r26 = function()
  if not v17.Aim or not v17.Running then return end

  local v93 = r25()
  if not v93 then return end

  local v94 = workspace and workspace.CurrentCamera
  if not v94 then return end

  local v95 = v94:Raycast(v94.CFrame.Position, v93.Position - v94.CFrame.Position)
  if v95 then return end

  local v96 = CFrame.lookAt(v94.CFrame.Position, v93.Position + Vector3.new(0, 1.5, 0))
  v94.CFrame = v94.CFrame:Lerp(v96, v17.AimStrength)
  v17.AimTarget = v93
end

r29 = function()
  for r39 = 1, #v17.EspObjects do
    local c59 = v17.EspObjects[r39]
    if c59 then pcall(function() c59:Destroy() end) end
  end
  v17.EspObjects = {}
  v17.EspDist = {}
end

r27 = function(v97)
  v17.Esp = v97
  if not v97 then
    r29()
    r6("透视已关闭", "info", 3)
    return
  end

  local v98 = v1:GetPlayers()
  for r39 = 1, #v98 do
    local v99 = v98[r39]
    if not r38(v99) and v99.Character then
      local c60 = v99.Character
      local c61 = Instance.new("Highlight")
      c61.Adornee = c60
      c61.FillColor = c13
      c61.Parent = c60
      v17.EspObjects[#v17.EspObjects + 1] = c61
    end
  end
  r6("透视已开启", "check", 3)
end

r28 = function()
  if not v17.Esp then return end

  local v103 = tick()
  if v103 - v17.EspTick < 0.1 then return end
  v17.EspTick = v103

  local v104 = v1:GetPlayers()
  for r39 = 1, #v104 do
    local v105 = v104[r39]
    if not r38(v105) and v105.Character then
      local v106 = v105.Character:FindFirstChild("HumanoidRootPart")
      local v107 = v7.Character and v7.Character:FindFirstChild("HumanoidRootPart")
      if v106 and v107 then
        local v108 = (v106.Position - v107.Position).Magnitude
        v17.EspDist[v105.Name] = math.floor(v108)
      end
    end
  end
end

r30 = function()
  local v109 = v17.Friend
  if not v109 then
    r6("未选择好友", "warn", 3)
    return
  end

  local v110 = v1:FindFirstChild(v109)
  if not v110 then
    r6("好友不在线", "warn", 3)
    return
  end

  local v111 = v110.Character
  if not v111 then return end
  local v112 = v111:FindFirstChild("HumanoidRootPart")
  if not v112 then return end

  if v7.Character then
    local v113 = v7.Character:FindFirstChild("HumanoidRootPart")
    if v113 then
      v7.Character:SetPrimaryPartCFrame(CFrame.new(v112.Position + Vector3.new(3, 0, 3)))
      r6("已传送到 " .. v109, "check", 3)
    end
  end
end

r34 = function()
  if v17.FlyBody then
    pcall(function() v17.FlyBody:Destroy() end)
    v17.FlyBody = nil
  end
  if v17.FlyGui then
    pcall(function() v17.FlyGui:Destroy() end)
    v17.FlyGui = nil
  end

  v17.FlyUp = false
  v17.FlyDown = false
  v17.Fly = false

  if v7.Character then
    local v114 = v7.Character:FindFirstChild("Humanoid")
    if v114 then v114.PlatformStand = false end
  end
end

r32 = function()
  if v17.FlyGui then return end

  local c62 = v7:WaitForChild("PlayerGui")
  local c63 = Instance.new("ScreenGui")
  c63.Name = "RemoteFlyPad"
  c63.ResetOnSpawn = false
  c63.Parent = c62

  local c64 = Instance.new("TextButton")
  c64.Name = "FlyUp"
  c64.Size = c1(0, 96, 0, 72)
  c64.Position = c1(0, 12, 0, 90)
  c64.Text = "UP"
  c64.Parent = c63

  local c65 = Instance.new("TextButton")
  c65.Name = "FlyDown"
  c65.Size = c1(0, 96, 0, 72)
  c65.Position = c1(1, -108, 0, 90)
  c65.Text = "DOWN"
  c65.Parent = c63

  c64.TouchStarted:connect(function() v17.FlyUp = true end)
  c64.TouchEnded:connect(function() v17.FlyUp = false end)
  c65.TouchStarted:connect(function() v17.FlyDown = true end)
  c65.TouchEnded:connect(function() v17.FlyDown = false end)

  v17.FlyGui = c63
  v9[v10].FlyGui = c63
end

r31 = function(v115)
  v17.Fly = v115
  if not v115 then
    r34()
    r6("飞天已关闭", "info", 3)
    return
  end

  local v116 = v7.Character
  if not v116 then return end
  local v117 = v116:FindFirstChild("HumanoidRootPart")
  if not v117 then return end

  local v118 = Instance.new("BodyVelocity")
  v118.MaxForce = Vector3.new(100000, 100000, 100000)
  v118.Velocity = Vector3.new(0, 0, 0)
  v118.Parent = v117
  v17.FlyBody = v118
  v9[v10].FlyBody = v118

  local v119 = v116:FindFirstChild("Humanoid")
  if v119 then v119.PlatformStand = true end
  r32()
  r6("飞天已开启", "check", 3)
end

r33 = function()
  if not v17.Fly or not v17.FlyBody then return end

  local v120 = 0
  if v17.FlyUp then v120 = v17.FlySpeed end
  if v17.FlyDown then v120 = -v17.FlySpeed end

  v17.FlyBody.Velocity = Vector3.new(0, v120, 0)
end

r35 = function()
  v17.Running = true
  v17.Conn = v5.RenderStepped:connect(function()
    if not v17.Running then return end

    local v121, v122 = pcall(r26)
    if not v121 then v17.Aim = false end

    local v123, v124 = pcall(r28)
    if not v123 then r29() end

    pcall(r33)
  end)
end

r23 = function(c66)
  local v125 = v1:GetPlayers()
  local v126 = {}
  for r39 = 1, #v125 do
    if v125[r39] ~= v7 then
      v126[#v126 + 1] = v125[r39].Name
    end
  end

  local c67 = c66:Tab({ Title = "增强", Icon = "star" })
  r16("enhanced", function()
    local c68 = c67:Section({ Title = "自瞄", Icon = "crosshair", Opened = true })
    c68:Toggle({ Title = "自瞄开关", Default = false, Callback = function(v127) r24(v127) end })
    c68:Slider({ Title = "自瞄强度", Min = 0.1, Max = 1, Default = 0.5, Callback = function(v128) v17.AimStrength = v128 end })
    c68:Slider({ Title = "最大距离", Min = 50, Max = 500, Default = 200, Callback = function(v129) v17.AimRange = v129 end })

    local c69 = c67:Section({ Title = "透视", Icon = "eye" })
    c69:Toggle({ Title = "透视开关", Default = false, Callback = function(v130) r27(v130) end })

    local c70 = c67:Section({ Title = "传送", Icon = "navigation" })
    c70:Dropdown({ Title = "选择好友", Options = v126, Callback = function(v131) v17.Friend = v131 end })
    c70:Button({ Title = "传送好友", Callback = function() r30() end })

    local c71 = c67:Section({ Title = "飞天", Icon = "plane" })
    c71:Toggle({ Title = "飞天开关", Default = false, Callback = function(v132) r31(v132) end })
    c71:Slider({ Title = "飞行速度", Min = 10, Max = 200, Default = 60, Callback = function(v133) v17.FlySpeed = v133 end })
  end)
end

r36 = function()
  local v134 = r17()
  if not v134 then return end
  v18 = v134

  r18()
  c16 = r19()
  if not c16 then return end
  v9[v10].Window = c16

  r20(c16)
  r23(c16)
  r35()
end

r16("init", r36)
