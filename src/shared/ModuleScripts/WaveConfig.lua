local WaveConfig = {}

WaveConfig.DefaultEnemyCount = 3

WaveConfig.CombatEnemyCounts = {
	[1] = 3,
	[2] = 4,
	[3] = 5,
	[4] = 7,
}

function WaveConfig.GetEnemyCount(combatStageNumber)
	return WaveConfig.CombatEnemyCounts[combatStageNumber] or WaveConfig.DefaultEnemyCount
end

return WaveConfig
