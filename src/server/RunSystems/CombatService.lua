local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CombatConfig = require(ReplicatedStorage.ModuleScripts.CombatConfig)
local EncounterConfig = require(ReplicatedStorage.ModuleScripts.EncounterConfig)

local CombatService = {}

local runService
local enemyService
local runStatsService
local remotes
local lastAttackTimesByPlayer = {}

local function getAliveCharacterRoot(player)
	local character = player.Character
	if not character then
		return nil
	end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local rootPart = character:FindFirstChild("HumanoidRootPart")

	if not humanoid or humanoid.Health <= 0 or not rootPart then
		return nil
	end

	return rootPart
end

local function isCombatEncounter(encounterType)
	local encounter = EncounterConfig.GetEncounterById(encounterType)
	return encounter ~= nil and encounter.IsCombatEncounter
end

function CombatService.Init(dependencies)
	runService = dependencies.RunService
	enemyService = dependencies.EnemyService
	runStatsService = dependencies.RunStatsService
	remotes = {
		CombatUpdated = dependencies.RemoteFolder:WaitForChild("CombatUpdated"),
	}
end

function CombatService.HandleAttackRequest(player)
	local run = runService.GetRunForPlayer(player)

	if not run or not run.runActive or not isCombatEncounter(run.CurrentEncounterType) then
		print(("[CombatService] Ignored attack from %s: not in active Combat stage."):format(player.Name))
		return
	end

	local now = os.clock()
	local lastAttackTime = lastAttackTimesByPlayer[player] or 0
	local attackCooldown = CombatConfig.AttackCooldown * runStatsService.GetAttackCooldownMultiplier(run)

	if now - lastAttackTime < attackCooldown then
		print(("[CombatService] Ignored attack from %s: cooldown."):format(player.Name))
		return
	end

	local rootPart = getAliveCharacterRoot(player)
	if not rootPart then
		print(("[CombatService] Ignored attack from %s: character is not alive/ready."):format(player.Name))
		return
	end

	lastAttackTimesByPlayer[player] = now

	local enemyState, distance = enemyService.GetClosestEnemyInCone(
		run.id,
		rootPart.Position,
		rootPart.CFrame.LookVector,
		CombatConfig.AttackRange,
		CombatConfig.AttackConeAngle
	)
	if not enemyState then
		print(("[CombatService] %s attacked but no enemy was inside the forward cone."):format(player.Name))
		return
	end

	local totalDamage = CombatConfig.AttackDamage + runStatsService.GetBonusDamage(run)
	local didDamage = enemyService.DamageEnemy(enemyState, totalDamage, player)
	if didDamage then
		print(("[CombatService] %s hit %s at %.1f studs."):format(player.Name, enemyState.model.Name, distance))
		remotes.CombatUpdated:FireClient(player, {
			type = "PlayerHit",
			damage = totalDamage,
			enemyName = enemyState.model.Name,
		})
	end
end

function CombatService.RemovePlayer(player)
	lastAttackTimesByPlayer[player] = nil
end

return CombatService
