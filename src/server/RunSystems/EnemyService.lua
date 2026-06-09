local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EnemyConfig = require(ReplicatedStorage.ModuleScripts.EnemyConfig)

local EnemyService = {}

local waveService
local runService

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

local function removeEnemyState(enemyState)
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
end

local function updateEnemy(enemyState)
	if enemyState.dead or not enemyState.model.Parent or enemyState.humanoid.Health <= 0 then
		handleEnemyDeath(enemyState)
		return
	end

	if not enemyState.run.runActive then
		return
	end

	local targetPlayer, targetRoot, distance = findClosestAlivePlayer(enemyState)
	if not targetPlayer or not targetRoot then
		runService.CheckPartyWipe(enemyState.run.id)
		return
	end

	enemyState.targetPlayer = targetPlayer
	enemyState.humanoid:MoveTo(targetRoot.Position)

	if distance <= EnemyConfig.AttackRange then
		local now = os.clock()

		if now - enemyState.lastAttackTime >= EnemyConfig.AttackCooldown then
			local targetHumanoid = targetPlayer.Character and targetPlayer.Character:FindFirstChildOfClass("Humanoid")

			if targetHumanoid and targetHumanoid.Health > 0 then
				enemyState.lastAttackTime = now
				targetHumanoid:TakeDamage(enemyState.damage)
				print(("[EnemyService] %s hit %s for %.0f damage."):format(enemyState.model.Name, targetPlayer.Name, enemyState.damage))
				runService.CheckPartyWipe(enemyState.run.id)
			end
		end
	end
end

function EnemyService.Init(dependencies)
	waveService = dependencies.WaveService
	runService = dependencies.RunService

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
			lastAttackTime = 0,
			dead = false,
			damage = damage,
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

		print(("[EnemyService] Spawned %s for run %d with %.0f health."):format(model.Name, run.id, maxHealth))
	end

	return spawnedEnemies
end

function EnemyService.GetClosestEnemyInRange(runId, position, range)
	local runEnemies = enemiesByRunId[runId]
	if not runEnemies then
		return nil
	end

	local closestState = nil
	local closestDistance = math.huge

	for _, enemyState in pairs(runEnemies) do
		if not enemyState.dead and enemyState.model.Parent and enemyState.humanoid.Health > 0 then
			local distance = (enemyState.rootPart.Position - position).Magnitude

			if distance <= range and distance < closestDistance then
				closestState = enemyState
				closestDistance = distance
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
	if not runEnemies then
		return
	end

	for _, enemyState in pairs(runEnemies) do
		enemyState.dead = true

		if enemyState.model.Parent then
			enemyState.model:Destroy()
		end
	end

	enemiesByRunId[runId] = nil
	print(("[EnemyService] Cleared enemies for run %d."):format(runId))
end

return EnemyService
