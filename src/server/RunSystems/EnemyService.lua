local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyAttackConfig = require(ReplicatedStorage.ModuleScripts.EnemyAttackConfig)
local EnemyConfig = require(ReplicatedStorage.ModuleScripts.EnemyConfig)

local EnemyService = {}

local waveService
local runService
local combatUpdatedRemote

local enemiesByModel = {}
local enemiesByRunId = {}
local aiAccumulator = 0

local function getEncounterStats(encounterId)
	if encounterId == "Elite" then
		return EnemyConfig.Health * 1.5, EnemyConfig.Damage * 1.5, "Bright violet"
	elseif encounterId == "Boss" then
		return EnemyConfig.Health * 4, EnemyConfig.Damage * 2, "Really black"
	end

	return EnemyConfig.Health, EnemyConfig.Damage, "Really red"
end

local function getEnemiesFolder()
	local enemiesFolder = Workspace:FindFirstChild("Enemies")

	if not enemiesFolder then
		enemiesFolder = Instance.new("Folder")
		enemiesFolder.Name = "Enemies"
		enemiesFolder.Parent = Workspace
		print("[EnemyService] Created missing Workspace.Enemies folder.")
	end

	return enemiesFolder
end

local function getTelegraphsFolder()
	local telegraphsFolder = Workspace:FindFirstChild("CombatTelegraphs")

	if not telegraphsFolder then
		telegraphsFolder = Instance.new("Folder")
		telegraphsFolder.Name = "CombatTelegraphs"
		telegraphsFolder.Parent = Workspace
	end

	return telegraphsFolder
end

local function getLivingCharacterParts(player)
	local character = player.Character
	if not character then
		return nil, nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 or not rootPart then
		return nil, nil
	end

	return humanoid, rootPart
end

local function createEnemyModel(enemyId, spawnCFrame, encounterId)
	local maxHealth, _, brickColorName = getEncounterStats(encounterId)

	local model = Instance.new("Model")
	model.Name = encounterId == "Boss" and "ForestBoss" or ("%sEnemy_%03d"):format(encounterId, enemyId)

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Anchored = false
	root.CanCollide = true
	root.Size = EnemyConfig.BodySize
	root.CFrame = spawnCFrame
	root.BrickColor = BrickColor.new(brickColorName)
	root.Parent = model

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Anchored = false
	head.CanCollide = true
	head.Size = Vector3.new(3, 2, 3)
	head.CFrame = root.CFrame * CFrame.new(0, 4, 0)
	head.BrickColor = BrickColor.new("Persimmon")
	head.Parent = model

	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = head
	weld.Parent = root

	local humanoid = Instance.new("Humanoid")
	humanoid.MaxHealth = maxHealth
	humanoid.Health = maxHealth
	humanoid.WalkSpeed = EnemyConfig.MoveSpeed
	humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOn
	humanoid.HealthDisplayDistance = 100
	humanoid.NameDisplayDistance = 100
	humanoid.Parent = model

	model.PrimaryPart = root
	model.Parent = getEnemiesFolder()

	return model, humanoid, root
end

local function findClosestAlivePlayer(enemyState)
	local closestPlayer = nil
	local closestRoot = nil
	local closestDistance = math.huge

	for _, player in ipairs(enemyState.run.players) do
		local _, rootPart = getLivingCharacterParts(player)

		if rootPart then
			local distance = (rootPart.Position - enemyState.rootPart.Position).Magnitude

			if distance < closestDistance then
				closestPlayer = player
				closestRoot = rootPart
				closestDistance = distance
			end
		end
	end

	return closestPlayer, closestRoot, closestDistance
end

local function destroyTelegraph(enemyState)
	if enemyState.telegraph and enemyState.telegraph.Parent then
		enemyState.telegraph:Destroy()
	end

	enemyState.telegraph = nil
	enemyState.telegraphData = nil
end

local function clearRunTelegraphs(runId)
	local telegraphsFolder = Workspace:FindFirstChild("CombatTelegraphs")
	if not telegraphsFolder then
		return
	end

	for _, telegraph in ipairs(telegraphsFolder:GetChildren()) do
		if telegraph:GetAttribute("RunId") == runId then
			telegraph:Destroy()
		end
	end
end

local function removeEnemyState(enemyState)
	destroyTelegraph(enemyState)
	enemiesByModel[enemyState.model] = nil

	local runEnemies = enemiesByRunId[enemyState.runId]
	if runEnemies then
		runEnemies[enemyState.model] = nil
	end
end

local function handleEnemyDeath(enemyState)
	if enemyState.dead then
		return
	end

	enemyState.dead = true
	removeEnemyState(enemyState)
	print(("[EnemyService] %s died in run %d."):format(enemyState.model.Name, enemyState.runId))
	waveService.NotifyEnemyDied(enemyState.runId, enemyState.model)

	task.delay(0.15, function()
		if enemyState.model.Parent then
			enemyState.model:Destroy()
		end
	end)
end

local function makeFlatDirection(fromPosition, toPosition)
	local offset = Vector3.new(toPosition.X - fromPosition.X, 0, toPosition.Z - fromPosition.Z)
	if offset.Magnitude < 0.001 then
		return Vector3.new(0, 0, -1)
	end

	return offset.Unit
end

local function createRectangleTelegraph(enemyState, pattern, targetRoot)
	local direction = makeFlatDirection(enemyState.rootPart.Position, targetRoot.Position)
	local groundY = enemyState.rootPart.Position.Y - (enemyState.rootPart.Size.Y / 2) + (EnemyAttackConfig.IndicatorHeight / 2)
	local startPosition = Vector3.new(enemyState.rootPart.Position.X, groundY, enemyState.rootPart.Position.Z)
	local center = startPosition + direction * (pattern.Length / 2)
	local zoneCFrame = CFrame.lookAt(center, center + direction)

	local indicator = Instance.new("Part")
	indicator.Name = "MeleeStrikeTelegraph"
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanQuery = false
	indicator.CanTouch = false
	indicator.CastShadow = false
	indicator.Material = Enum.Material.Neon
	indicator.Color = EnemyAttackConfig.IndicatorColor
	indicator.Transparency = EnemyAttackConfig.IndicatorTransparency
	indicator.Size = Vector3.new(pattern.Width, EnemyAttackConfig.IndicatorHeight, pattern.Length)
	indicator.CFrame = zoneCFrame
	indicator:SetAttribute("RunId", enemyState.runId)
	indicator.Parent = getTelegraphsFolder()

	return indicator, {
		Shape = pattern.Shape,
		CFrame = zoneCFrame,
		Width = pattern.Width,
		Length = pattern.Length,
	}
end

local function createCircleTelegraph(enemyState, pattern, targetRoot)
	local groundY = targetRoot.Position.Y - 3 + (EnemyAttackConfig.IndicatorHeight / 2)
	local center = Vector3.new(targetRoot.Position.X, groundY, targetRoot.Position.Z)

	local indicator = Instance.new("Part")
	indicator.Name = "BossSlamTelegraph"
	indicator.Shape = Enum.PartType.Cylinder
	indicator.Anchored = true
	indicator.CanCollide = false
	indicator.CanQuery = false
	indicator.CanTouch = false
	indicator.CastShadow = false
	indicator.Material = Enum.Material.Neon
	indicator.Color = EnemyAttackConfig.IndicatorColor
	indicator.Transparency = EnemyAttackConfig.IndicatorTransparency
	indicator.Size = Vector3.new(EnemyAttackConfig.IndicatorHeight, pattern.Radius * 2, pattern.Radius * 2)
	indicator.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	indicator:SetAttribute("RunId", enemyState.runId)
	indicator.Parent = getTelegraphsFolder()

	return indicator, {
		Shape = pattern.Shape,
		Center = center,
		Radius = pattern.Radius,
	}
end

local function isPointInTelegraph(position, telegraphData)
	if telegraphData.Shape == "Rectangle" then
		local localPosition = telegraphData.CFrame:PointToObjectSpace(position)
		return math.abs(localPosition.X) <= telegraphData.Width / 2
			and math.abs(localPosition.Z) <= telegraphData.Length / 2
	end

	if telegraphData.Shape == "Circle" then
		local offset = Vector3.new(
			position.X - telegraphData.Center.X,
			0,
			position.Z - telegraphData.Center.Z
		)
		return offset.Magnitude <= telegraphData.Radius
	end

	return false
end

local function beginTelegraph(enemyState, targetPlayer, targetRoot)
	local pattern = enemyState.attackPattern
	local indicator
	local telegraphData

	if pattern.Shape == "Circle" then
		indicator, telegraphData = createCircleTelegraph(enemyState, pattern, targetRoot)
	else
		indicator, telegraphData = createRectangleTelegraph(enemyState, pattern, targetRoot)
	end

	enemyState.attackState = "Telegraphing"
	enemyState.targetPlayer = targetPlayer
	enemyState.telegraph = indicator
	enemyState.telegraphData = telegraphData
	enemyState.resolveAt = os.clock() + pattern.Windup
	enemyState.humanoid.WalkSpeed = 0
	enemyState.humanoid:MoveTo(enemyState.rootPart.Position)

	print(("[EnemyService] %s telegraphed %s for %.1f seconds."):format(
		enemyState.model.Name,
		pattern.Id,
		pattern.Windup
	))
end

local function resolveTelegraph(enemyState)
	local pattern = enemyState.attackPattern
	local telegraphData = enemyState.telegraphData
	local damage = enemyState.damage * pattern.DamageMultiplier
	local hitCount = 0

	if telegraphData and enemyState.run.runActive then
		for _, player in ipairs(enemyState.run.players) do
			local humanoid, rootPart = getLivingCharacterParts(player)

			if humanoid and rootPart and isPointInTelegraph(rootPart.Position, telegraphData) then
				humanoid:TakeDamage(damage)
				hitCount += 1

				if combatUpdatedRemote then
					combatUpdatedRemote:FireClient(player, {
						type = "EnemyHit",
						damage = damage,
						enemyName = enemyState.model.Name,
						attackId = pattern.Id,
					})
				end

				print(("[EnemyService] %s hit %s with %s for %.0f damage."):format(
					enemyState.model.Name,
					player.Name,
					pattern.Id,
					damage
				))
			end
		end
	end

	destroyTelegraph(enemyState)
	enemyState.humanoid.WalkSpeed = EnemyConfig.MoveSpeed
	enemyState.attackState = "Cooldown"
	enemyState.attackReadyAt = os.clock() + pattern.Cooldown

	print(("[EnemyService] %s resolved %s and hit %d player(s)."):format(
		enemyState.model.Name,
		pattern.Id,
		hitCount
	))

	runService.CheckPartyWipe(enemyState.run.id)
end

local function updateEnemy(enemyState)
	if enemyState.dead or not enemyState.model.Parent or enemyState.humanoid.Health <= 0 then
		handleEnemyDeath(enemyState)
		return
	end

	if not enemyState.run.runActive then
		destroyTelegraph(enemyState)
		return
	end

	local now = os.clock()

	if enemyState.attackState == "Telegraphing" then
		enemyState.humanoid:MoveTo(enemyState.rootPart.Position)

		if now >= enemyState.resolveAt then
			resolveTelegraph(enemyState)
		end

		return
	end

	local targetPlayer, targetRoot, distance = findClosestAlivePlayer(enemyState)
	if not targetPlayer or not targetRoot then
		runService.CheckPartyWipe(enemyState.run.id)
		return
	end

	enemyState.targetPlayer = targetPlayer
	enemyState.humanoid:MoveTo(targetRoot.Position)

	if enemyState.attackState == "Cooldown" and now >= enemyState.attackReadyAt then
		enemyState.attackState = "Chasing"
	end

	if enemyState.attackState == "Chasing" and distance <= enemyState.attackPattern.TriggerRange then
		beginTelegraph(enemyState, targetPlayer, targetRoot)
	end
end

local function flashEnemy(enemyState)
	local originalColors = {}

	for _, descendant in ipairs(enemyState.model:GetDescendants()) do
		if descendant:IsA("BasePart") then
			originalColors[descendant] = descendant.Color
			descendant.Color = Color3.fromRGB(255, 255, 255)
		end
	end

	task.delay(0.1, function()
		if enemyState.dead or not enemyState.model.Parent then
			return
		end

		for part, color in pairs(originalColors) do
			if part.Parent then
				part.Color = color
			end
		end
	end)
end

function EnemyService.Init(dependencies)
	waveService = dependencies.WaveService
	runService = dependencies.RunService
	combatUpdatedRemote = dependencies.RemoteFolder and dependencies.RemoteFolder:WaitForChild("CombatUpdated") or nil

	RunService.Heartbeat:Connect(function(deltaTime)
		aiAccumulator += deltaTime

		if aiAccumulator < EnemyConfig.AiUpdateInterval then
			return
		end

		aiAccumulator = 0

		for _, runEnemies in pairs(enemiesByRunId) do
			for _, enemyState in pairs(runEnemies) do
				updateEnemy(enemyState)
			end
		end
	end)
end

function EnemyService.SpawnWaveEnemies(run, enemyCount, spawnCFrames, encounterId)
	local spawnedEnemies = {}
	enemiesByRunId[run.id] = enemiesByRunId[run.id] or {}
	local currentEncounterId = encounterId or "Combat"
	local maxHealth, damage = getEncounterStats(currentEncounterId)
	local attackPattern = EnemyAttackConfig.GetPattern(currentEncounterId)

	for index = 1, enemyCount do
		local spawnCFrame = spawnCFrames[((index - 1) % #spawnCFrames) + 1]
		local model, humanoid, rootPart = createEnemyModel(index, spawnCFrame, currentEncounterId)

		local enemyState = {
			model = model,
			humanoid = humanoid,
			rootPart = rootPart,
			run = run,
			runId = run.id,
			targetPlayer = nil,
			dead = false,
			damage = damage,
			attackPattern = attackPattern,
			attackState = "Chasing",
			attackReadyAt = 0,
			resolveAt = 0,
			telegraph = nil,
			telegraphData = nil,
		}

		enemiesByModel[model] = enemyState
		enemiesByRunId[run.id][model] = enemyState
		table.insert(spawnedEnemies, model)

		humanoid.Died:Connect(function()
			handleEnemyDeath(enemyState)
		end)

		model.Destroying:Connect(function()
			handleEnemyDeath(enemyState)
		end)

		print(("[EnemyService] Spawned %s for run %d with %.0f health and %s."):format(
			model.Name,
			run.id,
			maxHealth,
			attackPattern.Id
		))
	end

	return spawnedEnemies
end

function EnemyService.GetClosestEnemyInCone(runId, position, lookVector, range, coneAngle)
	local runEnemies = enemiesByRunId[runId]
	if not runEnemies then
		return nil
	end

	local flatLook = Vector3.new(lookVector.X, 0, lookVector.Z)
	if flatLook.Magnitude < 0.001 then
		return nil
	end

	flatLook = flatLook.Unit
	local minimumDot = math.cos(math.rad(coneAngle / 2))
	local closestState = nil
	local closestDistance = math.huge

	for _, enemyState in pairs(runEnemies) do
		if not enemyState.dead and enemyState.model.Parent and enemyState.humanoid.Health > 0 then
			local offset = enemyState.rootPart.Position - position
			local flatOffset = Vector3.new(offset.X, 0, offset.Z)
			local distance = flatOffset.Magnitude

			if distance <= range and distance > 0.001 then
				local directionDot = flatLook:Dot(flatOffset.Unit)

				if directionDot >= minimumDot and distance < closestDistance then
					closestState = enemyState
					closestDistance = distance
				end
			end
		end
	end

	return closestState, closestDistance
end

function EnemyService.DamageEnemy(enemyState, damage, sourcePlayer)
	if not enemyState or enemyState.dead or enemyState.humanoid.Health <= 0 then
		return false
	end

	local beforeHealth = enemyState.humanoid.Health
	enemyState.humanoid:TakeDamage(damage)
	local afterHealth = math.max(enemyState.humanoid.Health, 0)
	flashEnemy(enemyState)

	print(("[EnemyService] %s hit %s for %d damage. Health: %.0f -> %.0f"):format(
		sourcePlayer.Name,
		enemyState.model.Name,
		damage,
		beforeHealth,
		afterHealth
	))

	if afterHealth <= 0 then
		handleEnemyDeath(enemyState)
	end

	return true
end

function EnemyService.ClearRunEnemies(runId)
	local runEnemies = enemiesByRunId[runId]

	if runEnemies then
		for _, enemyState in pairs(runEnemies) do
			enemyState.dead = true
			destroyTelegraph(enemyState)

			if enemyState.model.Parent then
				enemyState.model:Destroy()
			end
		end
	end

	clearRunTelegraphs(runId)
	enemiesByRunId[runId] = nil
	print(("[EnemyService] Cleared enemies and telegraphs for run %d."):format(runId))
end

return EnemyService
