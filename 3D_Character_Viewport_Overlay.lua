local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local TextChatService = game:GetService("TextChatService")
local CoreGui = game:GetService("CoreGui")

local GUI_NAME = "Pure3DSkinOverlay"
local TOGGLE_KEY = "__Pure3DSkinOverlay_ActiveState"
local MAX_DISPLAY_ORDER = 2147483647

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")

local function getEnvTable()
	if typeof(getgenv) == "function" then
		local ok, env = pcall(getgenv)
		if ok and typeof(env) == "table" then
			return env
		end
	end
	return shared
end

local function getTopGuiParent()
	if typeof(gethui) == "function" then
		local ok, hui = pcall(gethui)
		if ok and typeof(hui) == "Instance" then
			return hui
		end
	end

	local okCore = pcall(function()
		return CoreGui:GetChildren()
	end)
	if okCore then
		return CoreGui
	end

	return playerGui
end

local function destroyExistingOverlay()
	local env = getEnvTable()
	if typeof(env[TOGGLE_KEY]) == "table" and typeof(env[TOGGLE_KEY].cleanup) == "function" then
		pcall(env[TOGGLE_KEY].cleanup)
	end
	env[TOGGLE_KEY] = nil

	local topParent = getTopGuiParent()
	for _, container in ipairs({ topParent, CoreGui, playerGui }) do
		local ok, existing = pcall(function()
			return container and container:FindFirstChild(GUI_NAME)
		end)
		if ok and existing then
			existing:Destroy()
		end
	end
end

local envTable = getEnvTable()
local hasExistingGui = false
do
	local topParent = getTopGuiParent()
	for _, container in ipairs({ topParent, CoreGui, playerGui }) do
		local ok, found = pcall(function()
			return container and container:FindFirstChild(GUI_NAME)
		end)
		if ok and found then
			hasExistingGui = true
			break
		end
	end
end

if envTable[TOGGLE_KEY] or hasExistingGui then
	destroyExistingOverlay()
	return
end

local connections = {}
local isDestroyed = false

local function trackConnection(conn)
	if conn then
		table.insert(connections, conn)
	end
	return conn
end

local screenGui = Instance.new("ScreenGui")
screenGui.Name = GUI_NAME
screenGui.ResetOnSpawn = false
screenGui.IgnoreGuiInset = true
screenGui.DisplayOrder = MAX_DISPLAY_ORDER
screenGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

local guiParent = getTopGuiParent()
local attachedOk = pcall(function()
	screenGui.Parent = guiParent
end)
if not attachedOk or not screenGui.Parent then
	screenGui.Parent = playerGui
end

local viewport = Instance.new("ViewportFrame")
viewport.Name = "SkinOnlyViewport"
viewport.Size = UDim2.new(0, 270, 0, 320)
viewport.Position = UDim2.new(1, -290, 0.72, -160)
viewport.BackgroundTransparency = 1
viewport.BorderSizePixel = 0
viewport.Active = false
viewport.ZIndex = 1000
viewport.Ambient = Color3.fromRGB(220, 228, 240)
viewport.LightColor = Color3.fromRGB(255, 255, 255)
viewport.LightDirection = Vector3.new(-1, -1, -1)
viewport.Parent = screenGui

local dragHitbox = Instance.new("TextButton")
dragHitbox.Name = "DragHitbox"
dragHitbox.AnchorPoint = Vector2.new(0.5, 0.5)
dragHitbox.Position = UDim2.new(0.5, 0, 0.52, 0)
dragHitbox.Size = UDim2.new(0.45, 0, 0.56, 0)
dragHitbox.BackgroundTransparency = 1
dragHitbox.BorderSizePixel = 0
dragHitbox.Text = ""
dragHitbox.AutoButtonColor = false
dragHitbox.Active = true
dragHitbox.ZIndex = 1001
dragHitbox.Parent = viewport

local worldModel = Instance.new("WorldModel")
worldModel.Parent = viewport

local vpCamera = Instance.new("Camera")
vpCamera.FieldOfView = 38
viewport.CurrentCamera = vpCamera
vpCamera.Parent = viewport

local clonedModel = nil
local clonedHumanoid = nil
local currentTrack = nil
local isDancingActive = true
local cameraDistance = 13.0
local cameraTargetOffset = Vector3.new(0, 0.4, 0)
local rng = Random.new()
local lastEmoteId = nil

local targetUserId = nil
local targetDisplayName = nil
local preferredRigType = nil

-- Góc mục tiêu và trạng thái lò xo (spring) giúp chuyển động mượt & đẹp hơn khi kéo
local currentYawDeg = 0
local velYawDeg = 0
local targetYawDeg = 0

local currentPitchDeg = 0
local velPitchDeg = 0
local targetPitchDeg = 0

local currentRollDeg = 0
local velRollDeg = 0
local targetRollDeg = 0

local currentLift = 0
local targetLift = 0

local MIN_ANGLE_DEG = 5
local MAX_ANGLE_DEG = 15

local activePointerInput = nil
local isDraggingUI = false
local hasMovedDuringDrag = false
local dragStartPos = Vector2.zero
local startGuiPos = UDim2.new()
local CLICK_THRESHOLD_PX = 6

local function cleanupAll()
	if isDestroyed then
		return
	end
	isDestroyed = true

	for _, conn in ipairs(connections) do
		pcall(function()
			conn:Disconnect()
		end)
	end
	table.clear(connections)

	if currentTrack then
		pcall(function()
			currentTrack:Stop()
			currentTrack:Destroy()
		end)
		currentTrack = nil
	end

	if clonedModel then
		pcall(function()
			clonedModel:Destroy()
		end)
		clonedModel = nil
	end

	if screenGui then
		pcall(function()
			screenGui:Destroy()
		end)
	end
end

envTable[TOGGLE_KEY] = {
	cleanup = cleanupAll,
}

local R15_EMOTE_IDS = {
	"rbxassetid://507771019",
	"rbxassetid://507776043",
	"rbxassetid://507777268",
	"rbxassetid://507770239",
	"rbxassetid://507770453",
	"rbxassetid://507770818",
	"rbxassetid://507770677",
}

local R6_EMOTE_IDS = {
	"rbxassetid://182435998",
	"rbxassetid://182436842",
	"rbxassetid://182436935",
	"rbxassetid://128777973",
	"rbxassetid://128853357",
	"rbxassetid://129423131",
	"rbxassetid://129423030",
}

local function getRigType(rigModel, humanoid)
	if humanoid and humanoid.RigType == Enum.HumanoidRigType.R6 then
		return Enum.HumanoidRigType.R6
	end
	if rigModel:FindFirstChild("Torso") and not rigModel:FindFirstChild("UpperTorso") then
		return Enum.HumanoidRigType.R6
	end
	return Enum.HumanoidRigType.R15
end

local function stopDanceAnimation()
	if currentTrack then
		currentTrack:Stop(0.15)
		currentTrack:Destroy()
		currentTrack = nil
	end
	if clonedHumanoid then
		for _, track in ipairs(clonedHumanoid:GetPlayingAnimationTracks()) do
			track:Stop(0.15)
		end
	end
end

local function collectEmoteList(rigType, sourceChar)
	local list = {}
	local animateScript = sourceChar and sourceChar:FindFirstChild("Animate")

	if animateScript then
		local folderNames = { "dance", "dance2", "dance3", "wave", "point", "laugh", "cheer" }
		for _, name in ipairs(folderNames) do
			local folder = animateScript:FindFirstChild(name)
			if folder then
				for _, child in ipairs(folder:GetChildren()) do
					if child:IsA("Animation") and child.AnimationId ~= "" then
						table.insert(list, child.AnimationId)
					end
				end
			end
		end
	end

	if #list > 0 then
		return list
	end

	if rigType == Enum.HumanoidRigType.R6 then
		return R6_EMOTE_IDS
	end
	return R15_EMOTE_IDS
end

local function pickRandomEmoteId(emoteList)
	if #emoteList == 0 then
		return nil
	end
	if #emoteList == 1 then
		return emoteList[1]
	end

	local chosen = emoteList[rng:NextInteger(1, #emoteList)]
	if chosen == lastEmoteId then
		local altIndex = rng:NextInteger(1, #emoteList - 1)
		local filtered = {}
		for _, id in ipairs(emoteList) do
			if id ~= lastEmoteId then
				table.insert(filtered, id)
			end
		end
		if #filtered > 0 then
			chosen = filtered[math.clamp(altIndex, 1, #filtered)]
		end
	end

	lastEmoteId = chosen
	return chosen
end

local function playRandomEmote(rigModel, humanoid, sourceChar)
	if isDestroyed or not rigModel or not humanoid then
		return
	end

	stopDanceAnimation()

	for _, part in ipairs(rigModel:GetDescendants()) do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.Massless = true
		end
	end

	local root = rigModel:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		root.Anchored = true
	end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then
		animator = Instance.new("Animator")
		animator.Parent = humanoid
	end

	local rigType = getRigType(rigModel, humanoid)
	local emoteList = collectEmoteList(rigType, sourceChar)
	local selectedId = pickRandomEmoteId(emoteList)
	if not selectedId then
		return
	end

	local anim = Instance.new("Animation")
	anim.AnimationId = selectedId

	local ok, track = pcall(function()
		return animator:LoadAnimation(anim)
	end)

	if ok and track then
		track.Looped = true
		track.Priority = Enum.AnimationPriority.Action
		track:Play(0.15)
		currentTrack = track
	end
end

local function toggleDanceState()
	if isDestroyed or not clonedModel or not clonedHumanoid then
		return
	end

	if isDancingActive then
		isDancingActive = false
		stopDanceAnimation()
	else
		isDancingActive = true
		playRandomEmote(clonedModel, clonedHumanoid, player.Character)
	end
end

local function updateCamera()
	if isDestroyed or not clonedModel then
		return
	end

	local pivot = clonedModel:GetPivot()
	-- Nâng tâm nhìn nhẹ theo currentLift để nhân vật có cảm giác nổi bồng bềnh khi kéo
	local targetPos = pivot.Position + cameraTargetOffset - Vector3.new(0, currentLift, 0)
	local frontOffset = (pivot.LookVector * cameraDistance) + Vector3.new(0, 0.5, 0)
	local camPos = targetPos + frontOffset

	local yawRot = CFrame.Angles(0, math.rad(-currentYawDeg), 0)
	local offsetAfterYaw = yawRot * (camPos - targetPos)
	local rightAxis = offsetAfterYaw:Cross(Vector3.yAxis)
	if rightAxis.Magnitude < 1e-4 then
		rightAxis = Vector3.xAxis
	else
		rightAxis = rightAxis.Unit
	end

	local pitchRot = CFrame.fromAxisAngle(rightAxis, math.rad(-currentPitchDeg))
	local rotatedCamPos = targetPos + (pitchRot * offsetAfterYaw)

	local lookCf = CFrame.lookAt(rotatedCamPos, targetPos)
	vpCamera.CFrame = lookCf * CFrame.Angles(0, 0, math.rad(currentRollDeg))
end

local function sanitizeRigClone(rigModel)
	for _, desc in ipairs(rigModel:GetDescendants()) do
		if desc:IsA("LuaSourceContainer")
			or desc:IsA("Sound")
			or desc:IsA("ParticleEmitter")
			or desc:IsA("Trail")
			or desc:IsA("Beam")
			or desc:IsA("BillboardGui")
			or desc:IsA("SurfaceGui")
		then
			desc:Destroy()
		elseif desc:IsA("BasePart") then
			desc.CanCollide = false
			desc.Massless = true
		end
	end

	local hum = rigModel:FindFirstChildOfClass("Humanoid")
	if hum then
		hum.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		hum.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
	end
end

local function buildCharacterModel(userId, fallbackName, forcedRigType)
	if isDestroyed then
		return
	end

	if clonedModel then
		clonedModel:Destroy()
		clonedModel = nil
		clonedHumanoid = nil
	end
	currentTrack = nil

	local rigToUse = nil
	local animSourceChar = player.Character
	local activeUserId = userId or player.UserId

	local descOk, desc = pcall(function()
		return Players:GetHumanoidDescriptionFromUserId(activeUserId)
	end)

	local targetPlayer = userId and Players:GetPlayerByUserId(userId) or player
	if targetPlayer and targetPlayer.Character then
		animSourceChar = targetPlayer.Character
	end

	if forcedRigType and descOk and desc then
		local rigOk, createdRig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, forcedRigType)
		end)
		if rigOk and createdRig then
			rigToUse = createdRig
		end
	end

	if not rigToUse then
		if targetPlayer and targetPlayer.Character then
			local srcHum = targetPlayer.Character:FindFirstChildOfClass("Humanoid")
			local srcRig = getRigType(targetPlayer.Character, srcHum)
			if not forcedRigType or forcedRigType == srcRig then
				targetPlayer.Character.Archivable = true
				rigToUse = targetPlayer.Character:Clone()
				targetPlayer.Character.Archivable = false
			end
		end
	end

	if not rigToUse and descOk and desc then
		local rigOk, createdRig = pcall(function()
			return Players:CreateHumanoidModelFromDescription(desc, forcedRigType or Enum.HumanoidRigType.R15)
		end)
		if rigOk and createdRig then
			rigToUse = createdRig
		end
	end

	if isDestroyed or not rigToUse then
		if rigToUse then
			rigToUse:Destroy()
		end
		return
	end

	rigToUse.Name = fallbackName or "FloatingSkin3D"
	sanitizeRigClone(rigToUse)

	local hum = rigToUse:FindFirstChildOfClass("Humanoid")
	rigToUse:PivotTo(CFrame.new(0, 0, 0) * CFrame.Angles(0, math.rad(180), 0))
	rigToUse.Parent = worldModel
	clonedModel = rigToUse
	clonedHumanoid = hum

	local cfBox, extSize = rigToUse:GetBoundingBox()
	local boxCenterLocal = cfBox.Position - rigToUse:GetPivot().Position
	cameraTargetOffset = Vector3.new(0, boxCenterLocal.Y, 0)

	local fovRad = math.rad(vpCamera.FieldOfView)
	local halfTan = math.tan(fovRad * 0.5)
	local requiredDistY = (extSize.Y * 0.78) / halfTan
	local requiredDistX = (extSize.X * 0.78) / (halfTan * (270 / 320))
	cameraDistance = math.clamp(math.max(requiredDistY, requiredDistX, extSize.Z * 1.6) + 2.8, 9.5, 28)

	updateCamera()
	if isDancingActive then
		playRandomEmote(rigToUse, hum, animSourceChar)
	end
end

local function resolveUserIdByUsername(rawName)
	local cleaned = string.gsub(rawName, "^@", "")
	cleaned = string.match(cleaned, "^%s*(.-)%s*$") or ""
	if cleaned == "" then
		return nil, nil
	end

	local lowerName = string.lower(cleaned)
	for _, plr in ipairs(Players:GetPlayers()) do
		if string.lower(plr.Name) == lowerName or string.lower(plr.DisplayName) == lowerName then
			return plr.UserId, plr.Name
		end
	end

	local ok, uid = pcall(function()
		return Players:GetUserIdFromNameAsync(cleaned)
	end)
	if ok and uid then
		return uid, cleaned
	end
	return nil, nil
end

local function parseRigToken(token)
	if not token then
		return nil
	end
	local lower = string.lower(token)
	if lower == "r6" then
		return Enum.HumanoidRigType.R6
	elseif lower == "r15" or lower == "15" then
		return Enum.HumanoidRigType.R15
	end
	return nil
end

local function handleChatCommand(messageText)
	if isDestroyed or typeof(messageText) ~= "string" then
		return
	end

	local trimmedMsg = string.match(messageText, "^%s*(.-)%s*$") or ""
	local lowerMsg = string.lower(trimmedMsg)

	local standaloneRig = string.match(lowerMsg, "^/?e?%s*(r6)%s*$")
		or string.match(lowerMsg, "^/?e?%s*(r15)%s*$")
		or string.match(lowerMsg, "^/?e?%s*(15)%s*$")

	if standaloneRig then
		local newRig = parseRigToken(standaloneRig)
		if newRig then
			preferredRigType = newRig
			task.spawn(function()
				buildCharacterModel(targetUserId, targetDisplayName or "FloatingSkin3D", preferredRigType)
			end)
		end
		return
	end

	local restArg = string.match(trimmedMsg, "^/e%s+player%s+(.+)$")
	if not restArg then
		return
	end

	local usernamePart = restArg
	local rigPart = nil

	local maybeUser, maybeRig = string.match(restArg, "^(.-)%s+(r6)%s*$")
	if not maybeUser then
		maybeUser, maybeRig = string.match(restArg, "^(.-)%s+(r15)%s*$")
	end
	if not maybeUser then
		maybeUser, maybeRig = string.match(restArg, "^(.-)%s+(15)%s*$")
	end

	if maybeUser and maybeRig then
		usernamePart = maybeUser
		rigPart = parseRigToken(maybeRig)
	end

	local cleanUser = string.match(usernamePart, "^%s*(.-)%s*$") or ""
	local lowerUser = string.lower(cleanUser)

	if rigPart then
		preferredRigType = rigPart
	end

	if lowerUser == "me" or lowerUser == "self" or lowerUser == "reset" then
		targetUserId = nil
		targetDisplayName = nil
		task.spawn(function()
			buildCharacterModel(nil, "FloatingSkin3D", preferredRigType)
		end)
		return
	end

	task.spawn(function()
		local uid, resolvedName = resolveUserIdByUsername(cleanUser)
		if uid and not isDestroyed then
			targetUserId = uid
			targetDisplayName = resolvedName
			buildCharacterModel(uid, "MorphedSkin_" .. tostring(uid), preferredRigType)
		end
	end)
end

if TextChatService.ChatVersion == Enum.ChatVersion.TextChatService then
	trackConnection(TextChatService.SendingMessage:Connect(function(textChatMessage)
		if textChatMessage and textChatMessage.Text then
			handleChatCommand(textChatMessage.Text)
		end
	end))
else
	local okLegacy, legacyEvents = pcall(function()
		return game:GetService("ReplicatedStorage"):WaitForChild("DefaultChatSystemChatEvents", 3)
	end)
	if okLegacy and legacyEvents then
		local sayMsg = legacyEvents:FindFirstChild("SayMessageRequest")
		if sayMsg and sayMsg:IsA("RemoteEvent") then
			trackConnection(sayMsg.OnClientEvent:Connect(function(plr, msg)
				if plr == player then
					handleChatCommand(msg)
				end
			end))
		end
	end
end

trackConnection(player.Chatted:Connect(function(msg)
	handleChatCommand(msg)
end))

local function isPointerInput(input)
	return input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
end

local function isMoveInput(input)
	return input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch
end

trackConnection(dragHitbox.InputBegan:Connect(function(input)
	if isDestroyed or activePointerInput ~= nil or not isPointerInput(input) then
		return
	end

	activePointerInput = input
	isDraggingUI = true
	hasMovedDuringDrag = false
	dragStartPos = Vector2.new(input.Position.X, input.Position.Y)
	startGuiPos = viewport.Position
	targetYawDeg = MIN_ANGLE_DEG * 0.6
	targetLift = 0.12
end))

trackConnection(UserInputService.InputChanged:Connect(function(input)
	if isDestroyed or not isDraggingUI or activePointerInput == nil then
		return
	end
	if input ~= activePointerInput and not isMoveInput(input) then
		return
	end
	if input.UserInputType == Enum.UserInputType.Touch and input ~= activePointerInput then
		return
	end

	local currentPos = Vector2.new(input.Position.X, input.Position.Y)
	local delta = currentPos - dragStartPos

	if delta.Magnitude >= CLICK_THRESHOLD_PX then
		hasMovedDuringDrag = true
	end

	if not hasMovedDuringDrag then
		return
	end

	viewport.Position = UDim2.new(
		startGuiPos.X.Scale,
		startGuiPos.X.Offset + delta.X,
		startGuiPos.Y.Scale,
		startGuiPos.Y.Offset + delta.Y
	)

	local absX = math.abs(delta.X)
	local absY = math.abs(delta.Y)

	local pullRatioX = math.clamp(absX / 95, 0, 1)
	local easedX = 1 - (1 - pullRatioX) ^ 2
	local magYaw = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * easedX
	if absX < 4 then
		targetYawDeg = MIN_ANGLE_DEG * 0.75
	else
		local signX = (delta.X >= 0) and 1 or -1
		targetYawDeg = signX * magYaw
	end

	if absY < 4 then
		targetPitchDeg = 0
	else
		local pullRatioY = math.clamp(absY / 95, 0, 1)
		local easedY = 1 - (1 - pullRatioY) ^ 2
		local magPitch = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * easedY
		local signY = (delta.Y >= 0) and 1 or -1
		targetPitchDeg = signY * magPitch
	end

	local diagMagnitude = math.sqrt(delta.X * delta.X + delta.Y * delta.Y)
	local isDiagonal = (absX >= 8) and (absY >= 8)
	if isDiagonal then
		local diagRatio = math.clamp((diagMagnitude - 12) / 100, 0, 1)
		local easedDiag = 1 - (1 - diagRatio) ^ 2
		local magRoll = MIN_ANGLE_DEG + (MAX_ANGLE_DEG - MIN_ANGLE_DEG) * easedDiag
		local crossSign = (delta.X * delta.Y >= 0) and -1 or 1
		targetRollDeg = crossSign * magRoll
	else
		targetRollDeg = 0
	end

	targetLift = math.clamp(0.12 + (diagMagnitude / 180) * 0.22, 0.12, 0.34)
end))

trackConnection(UserInputService.InputEnded:Connect(function(input)
	if isDestroyed or not isDraggingUI or input ~= activePointerInput then
		return
	end

	local wasClick = not hasMovedDuringDrag
	activePointerInput = nil
	isDraggingUI = false
	hasMovedDuringDrag = false
	targetYawDeg = 0
	targetPitchDeg = 0
	targetRollDeg = 0
	targetLift = 0

	if wasClick then
		toggleDanceState()
	end
end))

local function stepSpring(current, velocity, target, stiffness, damping, dt)
	local clampedDt = math.min(dt, 0.05)
	local force = (target - current) * stiffness
	local newVel = (velocity + force * clampedDt) * math.exp(-damping * clampedDt)
	local newVal = current + newVel * clampedDt
	return newVal, newVel
end

trackConnection(RunService.RenderStepped:Connect(function(dt)
	if isDestroyed then
		return
	end

	local stiffness = isDraggingUI and 165 or 125
	local damping = isDraggingUI and 19 or 14

	currentYawDeg, velYawDeg = stepSpring(currentYawDeg, velYawDeg, targetYawDeg, stiffness, damping, dt)
	currentPitchDeg, velPitchDeg = stepSpring(currentPitchDeg, velPitchDeg, targetPitchDeg, stiffness, damping, dt)
	currentRollDeg, velRollDeg = stepSpring(currentRollDeg, velRollDeg, targetRollDeg, stiffness, damping, dt)

	local liftAlpha = math.clamp(dt * (isDraggingUI and 14 or 10), 0, 1)
	currentLift = currentLift + (targetLift - currentLift) * liftAlpha

	updateCamera()
end))

trackConnection(player.CharacterAdded:Connect(function(newChar)
	if isDestroyed then
		return
	end
	newChar:WaitForChild("HumanoidRootPart")
	task.wait(0.3)
	if not isDestroyed then
		buildCharacterModel(targetUserId, targetDisplayName or "FloatingSkin3D", preferredRigType)
	end
end))

buildCharacterModel(nil, "FloatingSkin3D", preferredRigType)