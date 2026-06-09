local RunStatsService = {}

local DEFAULT_STATS = {
	BonusDamage = 0,
	MaxHealthBonus = 0,
	MoveSpeedBonus = 0,
	CooldownReduction = 0,
	Potions = 0,
}

local remotes

local function copyStats(stats)
	return {
		BonusDamage = stats.BonusDamage or 0,
		MaxHealthBonus = stats.MaxHealthBonus or 0,
		MoveSpeedBonus = stats.MoveSpeedBonus or 0,
		CooldownReduction = stats.CooldownReduction or 0,
		Potions = stats.Potions or 0,
	}
end

local function getHumanoid(player)
	local character = player.Character
	return character and character:FindFirstChildOfClass("Humanoid")
end

local function applyPlayerStats(player, stats)
	local humanoid = getHumanoid(player)
	if not humanoid then
		return
	end

	local oldMaxHealth = humanoid.MaxHealth
	humanoid.MaxHealth = 100 + (stats.MaxHealthBonus or 0)
	humanoid.WalkSpeed = 16 + (stats.MoveSpeedBonus or 0)

	if humanoid.MaxHealth > oldMaxHealth then
		humanoid.Health = math.min(humanoid.Health + (humanoid.MaxHealth - oldMaxHealth), humanoid.MaxHealth)
	end
end

function RunStatsService.Init(dependencies)
	remotes = {
		RunStatsUpdated = dependencies.RemoteFolder:WaitForChild("RunStatsUpdated"),
		RewardGranted = dependencies.RemoteFolder:WaitForChild("RewardGranted"),
	}

	print("[RunStatsService] Initialized run-only stat service.")
end

function RunStatsService.InitializeRun(run)
	run.RunStats = copyStats(DEFAULT_STATS)

	for _, player in ipairs(run.players) do
		applyPlayerStats(player, run.RunStats)
	end

	RunStatsService.BroadcastStats(run)
end

function RunStatsService.BroadcastStats(run)
	if not remotes or not remotes.RunStatsUpdated then
		return
	end

	local payload = copyStats(run.RunStats or DEFAULT_STATS)

	for _, player in ipairs(run.players) do
		remotes.RunStatsUpdated:FireClient(player, payload)
	end
end

function RunStatsService.BroadcastReward(run, title, description)
	if not remotes or not remotes.RewardGranted then
		return
	end

	local payload = {
		title = title,
		description = description,
		stats = copyStats(run.RunStats or DEFAULT_STATS),
	}

	for _, player in ipairs(run.players) do
		remotes.RewardGranted:FireClient(player, payload)
	end
end

function RunStatsService.ApplyStatDelta(run, delta, title, description)
	run.RunStats = run.RunStats or copyStats(DEFAULT_STATS)

	for statName, amount in pairs(delta) do
		run.RunStats[statName] = (run.RunStats[statName] or 0) + amount
	end

	for _, player in ipairs(run.players) do
		applyPlayerStats(player, run.RunStats)
	end

	print(("[RunStatsService] Run %d reward: %s - %s"):format(run.id, title, description))
	RunStatsService.BroadcastStats(run)
	RunStatsService.BroadcastReward(run, title, description)
end

function RunStatsService.ApplyStatsToPlayer(run, player)
	if not run or not run.RunStats then
		return
	end

	applyPlayerStats(player, run.RunStats)
end

function RunStatsService.GetBonusDamage(run)
	return run and run.RunStats and run.RunStats.BonusDamage or 0
end

function RunStatsService.GetAttackCooldownMultiplier(run)
	local cooldownReduction = run and run.RunStats and run.RunStats.CooldownReduction or 0
	return math.max(0.35, 1 - cooldownReduction)
end

function RunStatsService.GetPublicStats(run)
	return copyStats(run and run.RunStats or DEFAULT_STATS)
end

return RunStatsService
