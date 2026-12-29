-- Tsb Auto-Fish | by legends_tsb (PC Only)
if type(_G.__TSBAutoFishFinalCleanup) == "function" then
	pcall(_G.__TSBAutoFishFinalCleanup)
end

local CollectionService = game:GetService("CollectionService")
local CoreGui = game:GetService("CoreGui")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LocalPlayer = Players.LocalPlayer
local PlayerGui = LocalPlayer:WaitForChild("PlayerGui")
local camera = workspace.CurrentCamera

local autoHookEnabled = true
local reelEnabled = true
local recastEnabled = true

local isHolding = false
local holdingPrompt = false
local lastPromptFire = 0
local lastMinigameClosedAt = 0
local lastHookClickAt = 0
local wasMinigameOpen = false

local prevHook, prevFish = nil, nil
local hookVel, fishVel = 0, 0
local LOOKAHEAD = 0.13
local DEADZONE = 0.006
local RECAST_DELAY = 1.2

local function getGuiParent()
	local ok, hui = pcall(function()
		if type(gethui) == "function" then
			return gethui()
		end
		return nil
	end)
	if ok and hui then return hui end
	local ok2 = pcall(function()
		return CoreGui.Name
	end)
	if ok2 then return CoreGui end
	return PlayerGui
end

local function getScreenCenter()
	if camera then
		local vs = camera.ViewportSize
		return math.floor(vs.X * 0.5), math.floor(vs.Y * 0.5)
	end
	return 500, 500
end

local function doHookClick()
	local now = os.clock()
	if now - lastHookClickAt < 1.0 then return end
	lastHookClickAt = now

	local x, y = getScreenCenter()
	task.spawn(function()
		pcall(function()
			VirtualInputManager:SendMouseButtonEvent(x, y, 0, true, game, 1)
			task.wait(0.08)
			VirtualInputManager:SendMouseButtonEvent(x, y, 0, false, game, 1)
		end)
		task.wait(0.05)
		pcall(function()
			if type(mouse1press) == "function" and type(mouse1release) == "function" then
				mouse1press()
				task.wait(0.06)
				mouse1release()
			end
		end)
	end)
end

local function setHold(pressed)
	if isHolding == pressed then return end
	isHolding = pressed
	local x, y = getScreenCenter()
	pcall(function()
		VirtualInputManager:SendMouseButtonEvent(x, y, 0, pressed, game, 1)
	end)
	pcall(function()
		if pressed and type(mouse1press) == "function" then
			mouse1press()
		elseif not pressed and type(mouse1release) == "function" then
			mouse1release()
		end
	end)
end

local function resetTracker()
	prevHook, prevFish = nil, nil
	hookVel, fishVel = 0, 0
	setHold(false)
end

local function findMinigame()
	for _, gui in ipairs(PlayerGui:GetChildren()) do
		if gui.Name == "FishingMinigame" and gui.Enabled then
			local root = gui:FindFirstChild("Root")
			local bar = root and root:FindFirstChild("Bar")
			local track = bar and bar:FindFirstChild("Track")
			local hook = track and track:FindFirstChild("Hook")
			local fish = track and track:FindFirstChild("Fish")
			if hook and fish then
				return hook, fish
			end
		end
	end
	return nil, nil
end

local function tryRecast()
	if not recastEnabled or holdingPrompt then return end
	local now = os.clock()
	if now - lastMinigameClosedAt < RECAST_DELAY then return end
	if now - lastPromptFire < 3.0 then return end

	local prompts = CollectionService:GetTagged("FishingPrompt")
	local char = LocalPlayer.Character
	local hrp = char and char:FindFirstChild("HumanoidRootPart")
	local bestPrompt, bestDist = nil, math.huge

	for _, p in ipairs(prompts) do
		if p:IsA("ProximityPrompt") and p.Enabled then
			if hrp and p.Parent and p.Parent:IsA("BasePart") then
				local d = (p.Parent.Position - hrp.Position).Magnitude
				if d < bestDist then
					bestDist = d
					bestPrompt = p
				end
			else
				bestPrompt = p
				break
			end
		end
	end

	if bestPrompt then
		lastPromptFire = now
		if type(fireproximityprompt) == "function" then
			pcall(fireproximityprompt, bestPrompt)
		end
		task.spawn(function()
			holdingPrompt = true
			pcall(function()
				bestPrompt:InputHoldBegin()
				task.wait((bestPrompt.HoldDuration or 0.375) + 0.05)
				bestPrompt:InputHoldEnd()
			end)
			holdingPrompt = false
		end)
	end
end

-- === ПРОВЕРКА: СВОЙ ЛИ ЭТО ВОСКЛИЦАТЕЛЬНЫЙ ЗНАК (РАДИУС 4 СТАДА) ===
local function getObjPosition(obj)
	if not obj then return nil end
	if obj:IsA("BasePart") then return obj.Position end
	if obj:IsA("Attachment") then return obj.WorldPosition end
	if obj:IsA("BillboardGui") or obj:IsA("SurfaceGui") then
		if obj.Adornee then
			return getObjPosition(obj.Adornee)
		end
	end
	if obj.Parent then
		return getObjPosition(obj.Parent)
	end
	return nil
end

local function isMyExclamationMark(obj)
	local char = LocalPlayer.Character
	local myHrp = char and char:FindFirstChild("HumanoidRootPart")
	if not myHrp then return true end

	local pos = getObjPosition(obj)
	if not pos then return true end

	local myDist = (pos - myHrp.Position).Magnitude
	if myDist > 4 then return false end

	for _, p in ipairs(Players:GetPlayers()) do
		if p ~= LocalPlayer and p.Character then
			local otherHrp = p.Character:FindFirstChild("HumanoidRootPart")
			if otherHrp then
				local otherDist = (pos - otherHrp.Position).Magnitude
				if otherDist + 0.5 < myDist then
					return false
				end
			end
		end
	end

	return true
end

-- === МЕНЮ ===
local guiParent = getGuiParent()
local old = guiParent:FindFirstChild("TSBAutoFishFinalGui") or PlayerGui:FindFirstChild("TSBAutoFishFinalGui")
if old then old:Destroy() end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = "TSBAutoFishFinalGui"
screenGui.ResetOnSpawn = false
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
screenGui.DisplayOrder = 999
screenGui.Parent = guiParent

local frame = Instance.new("Frame", screenGui)
frame.Size = UDim2.new(0, 230, 0, 168)
frame.Position = UDim2.new(0.5, -115, 0.3, 0)
frame.BackgroundColor3 = Color3.fromRGB(22, 22, 28)
frame.BorderSizePixel = 0
frame.Active = true
frame.ClipsDescendants = true
Instance.new("UICorner", frame).CornerRadius = UDim.new(0, 10)
local stroke = Instance.new("UIStroke", frame)
stroke.Color = Color3.fromRGB(68, 68, 88)
stroke.Thickness = 1.5

local header = Instance.new("Frame", frame)
header.Size = UDim2.new(1, 0, 0, 34)
header.BackgroundColor3 = Color3.fromRGB(34, 34, 44)
header.BorderSizePixel = 0
header.Active = true
Instance.new("UICorner", header).CornerRadius = UDim.new(0, 10)

local title = Instance.new("TextLabel", header)
title.Size = UDim2.new(1, -76, 1, 0)
title.Position = UDim2.new(0, 10, 0, 0)
title.BackgroundTransparency = 1
title.Text = "legends_tsb"
title.TextColor3 = Color3.fromRGB(235, 235, 245)
title.TextSize = 13
title.Font = Enum.Font.GothamBold
title.TextXAlignment = Enum.TextXAlignment.Left

local minBtn = Instance.new("TextButton", header)
minBtn.Size = UDim2.new(0, 26, 0, 22)
minBtn.Position = UDim2.new(1, -58, 0.5, -11)
minBtn.BackgroundColor3 = Color3.fromRGB(65, 70, 90)
minBtn.Text = "-"
minBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
minBtn.TextSize = 14
minBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", minBtn).CornerRadius = UDim.new(0, 6)

local closeBtn = Instance.new("TextButton", header)
closeBtn.Size = UDim2.new(0, 26, 0, 22)
closeBtn.Position = UDim2.new(1, -29, 0.5, -11)
closeBtn.BackgroundColor3 = Color3.fromRGB(165, 50, 55)
closeBtn.Text = "X"
closeBtn.TextColor3 = Color3.fromRGB(255, 255, 255)
closeBtn.TextSize = 11
closeBtn.Font = Enum.Font.GothamBold
Instance.new("UICorner", closeBtn).CornerRadius = UDim.new(0, 6)

local isMinimized = false
local toggleButtons = {}

minBtn.Activated:Connect(function()
	isMinimized = not isMinimized
	minBtn.Text = isMinimized and "+" or "-"
	frame.Size = isMinimized and UDim2.new(0, 230, 0, 34) or UDim2.new(0, 230, 0, 168)
	for _, b in ipairs(toggleButtons) do
		b.Visible = not isMinimized
	end
end)

local function makeToggle(y, label, initial, callback)
	local btn = Instance.new("TextButton", frame)
	btn.Size = UDim2.new(1, -16, 0, 36)
	btn.Position = UDim2.new(0, 8, 0, y)
	btn.BackgroundColor3 = initial and Color3.fromRGB(46, 145, 86) or Color3.fromRGB(48, 48, 62)
	btn.Text = label .. (initial and ": ON" or ": OFF")
	btn.TextColor3 = Color3.fromRGB(240, 240, 245)
	btn.TextSize = 12
	btn.Font = Enum.Font.GothamBold
	Instance.new("UICorner", btn).CornerRadius = UDim.new(0, 8)

	local val = initial
	btn.Activated:Connect(function()
		val = not val
		btn.Text = label .. (val and ": ON" or ": OFF")
		btn.BackgroundColor3 = val and Color3.fromRGB(46, 145, 86) or Color3.fromRGB(48, 48, 62)
		callback(val)
	end)
	table.insert(toggleButtons, btn)
	return btn
end

makeToggle(42, "Auto-Hook (!)", autoHookEnabled, function(v) autoHookEnabled = v end)
makeToggle(84, "Auto-Reel (Мини-игра)", reelEnabled, function(v)
	reelEnabled = v
	if not v then resetTracker() end
end)
makeToggle(126, "Auto-Recast (Заброс)", recastEnabled, function(v)
	recastEnabled = v
	if v then lastMinigameClosedAt = 0 end
end)

-- Перетаскивание меню
local dragging, dragInput, dragStart, startPos
header.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch then
		dragging = true
		dragStart = input.Position
		startPos = frame.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then dragging = false end
		end)
	end
end)
header.InputChanged:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch then
		dragInput = input
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if input == dragInput and dragging then
		local d = input.Position - dragStart
		frame.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
	end
end)

-- === СЛУШАТЕЛЬ workspace.Thrown.DescendantAdded ===
local connections = {}
local thrownFolder = workspace:WaitForChild("Thrown", 10)
if thrownFolder then
	local c = thrownFolder.DescendantAdded:Connect(function(obj)
		if not autoHookEnabled then return end
		if obj.Name == "ExclamationMark" or obj.Name == "exclamation_mark" then
			task.defer(function()
				if not autoHookEnabled then return end
				if isMyExclamationMark(obj) then
					doHookClick()
				end
			end)
		end
	end)
	table.insert(connections, c)
end

-- === ОСНОВНОЙ ЦИКЛ (Auto-Reel + Auto-Recast) ===
local renderConn = RunService.RenderStepped:Connect(function(dt)
	local hookObj, fishObj = findMinigame()
	if hookObj and fishObj then
		wasMinigameOpen = true
		if reelEnabled then
			local hookSize = hookObj.Size.Y.Scale
			local hookBottom = 1 - hookObj.Position.Y.Scale
			local hookCenter = hookBottom + hookSize * 0.5
			local fishCenter = 1 - fishObj.Position.Y.Scale

			local safeDt = math.max(dt, 1 / 240)
			if prevHook ~= nil and prevFish ~= nil then
				local rawHookVel = (hookCenter - prevHook) / safeDt
				local rawFishVel = (fishCenter - prevFish) / safeDt
				local alpha = 1 - math.exp(-18 * safeDt)
				hookVel += (rawHookVel - hookVel) * alpha
				fishVel += (rawFishVel - fishVel) * alpha
			end
			prevHook = hookCenter
			prevFish = fishCenter

			local predictedFish = math.clamp(fishCenter + fishVel * LOOKAHEAD, 0.04, 0.96)
			local predictedHook = hookCenter + hookVel * LOOKAHEAD
			local err = predictedFish - predictedHook

			if hookBottom <= 0.005 and fishCenter > hookCenter then
				setHold(true)
			elseif (hookBottom + hookSize) >= 0.995 and fishCenter < hookCenter then
				setHold(false)
			elseif err > DEADZONE then
				setHold(true)
			elseif err < -DEADZONE then
				setHold(false)
			end
		end
	else
		if wasMinigameOpen then
			wasMinigameOpen = false
			lastMinigameClosedAt = os.clock()
		end
		if prevHook ~= nil then resetTracker() end
		tryRecast()
	end
end)
table.insert(connections, renderConn)

local function cleanup()
	for _, c in ipairs(connections) do
		c:Disconnect()
	end
	table.clear(connections)
	resetTracker()
	if screenGui then screenGui:Destroy() end
	_G.__TSBAutoFishFinalCleanup = nil
end

closeBtn.Activated:Connect(cleanup)
_G.__TSBAutoFishFinalCleanup = cleanup
