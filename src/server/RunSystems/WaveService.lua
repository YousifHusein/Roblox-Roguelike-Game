local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local EncounterConfig = require(ReplicatedStorage.ModuleScripts.EncounterConfig)
local EnemyConfig = require(ReplicatedStorage.ModuleScripts.EnemyConfig)
local WaveConfig = require(ReplicatedStorage.ModuleScripts.WaveConfig)

local WaveService = {}

local runService
local enemyService
local activeWavesByRunId = {}

local function getEnemySpawnCFrames(run)
	local enemySpawns = Workspace:FindFirstChild("EnemySpawns")
	local spawnCFrames = {}

	if enemySpawns then
		local spawnParts = {}

		for _, child in ipairs(enemySpawns:GetChildren()) do
			if child:IsA("BasePart") then
				table.insert(spawnParts, child)
			end
		end

		table.sort(spawnParts, function(left, right)
			return left.Name < right.Name
		end)

		for _, spawnPart in ipairs(spawnParts) do
			table.insert(spawnCFrames, spawnPart.CFrame * CFrame.new(0, EnemyConfig.SpawnHeightOffset, 0))
		end
	end

	if #spawnCFrames == 0 then
		print("[WaveService] Workspace.EnemySpawns has no spawn parts. Using fallback enemy position.")
		table.insert(spawnCFrames, CFrame.new(run.id * 24, EnemyConfig.SpawnHeightOffset, run.MainStageNumber * 24 + 12))
	end

	return spawnCFrames
end

function WaveService.Init(dependencies)
	runService = dependencies.RunService
	enemyService = dependencies.EnemyService
end

local function getEnemyCount(run, encounterId)
	local baseCount = WaveConfig.GetEnemyCount(run.combatStageNumber)

	if encounterId == EncounterConfig.EncounterTypes.Elite then
		return baseCount + 2
	elseif encounterId == EncounterConfig.EncounterTypes.Boss then
		return 1
	end

	return baseCount
end

function WaveService.StartWave(run, encounterId)
	local currentEncounterId = encounterId or EncounterConfig.EncounterTypes.Combat
	local enemyCount = getEnemyCount(run, currentEncounterId)
	local spawnCFrames = getEnemySpawnCFrames(run)

	local wave = {
		runId = run.id,
		active = true,
		remainingEnemies = enemyCount,
		encounterId = currentEncounterId,
	}

	activeWavesByRunId[run.id] = wave

	print(("[WaveService] Starting %s wave %d for run %d with %d enemies."):format(
		currentEncounterId,
		run.combatStageNumber,
		run.id,
		enemyCount
	))

	if enemyCount <= 0 then
		wave.active = false
		activeWavesByRunId[run.id] = nil
		runService.CompleteEncounter(run.id, currentEncounterId)
		return
	end

	enemyService.SpawnWaveEnemies(run, enemyCount, spawnCFrames, currentEncounterId)
end

function WaveService.NotifyEnemyDied(runId, enemyModel)
	local wave = activeWavesByRunId[runId]
	if not wave or not wave.active then
		return
	end

	wave.remainingEnemies -= 1
	print(("[WaveService] %s died in run %d. Remaining enemies: %d"):format(
		enemyModel.Name,
		runId,
		wave.remainingEnemies
	))

	if wave.remainingEnemies <= 0 then
		wave.active = false
		activeWavesByRunId[runId] = nil
		print(("[WaveService] Run %d %s wave complete."):format(runId, wave.encounterId))
		runService.CompleteEncounter(runId, wave.encounterId)
	end
end

function WaveService.CancelWave(runId)
	local wave = activeWavesByRunId[runId]
	if wave then
		wave.active = false
		activeWavesByRunId[runId] = nil
	end

	if enemyService then
		enemyService.ClearRunEnemies(runId)
	end

	print(("[WaveService] Cancelled active wave for run %d."):format(runId))
end

return WaveService
