local EnemyAttackConfig = {}

EnemyAttackConfig.IndicatorColor = Color3.fromRGB(230, 45, 55)
EnemyAttackConfig.IndicatorTransparency = 0.45
EnemyAttackConfig.IndicatorHeight = 0.2

EnemyAttackConfig.Patterns = {
	MeleeStrike = {
		Id = "MeleeStrike",
		Shape = "Rectangle",
		TriggerRange = 7,
		Width = 7,
		Length = 9,
		Windup = 1,
		Cooldown = 1.25,
		DamageMultiplier = 1,
	},
	BossSlam = {
		Id = "BossSlam",
		Shape = "Circle",
		TriggerRange = 18,
		Radius = 12,
		Windup = 1.5,
		Cooldown = 2.5,
		DamageMultiplier = 1.25,
	},
}

function EnemyAttackConfig.GetPattern(encounterId)
	if encounterId == "Boss" then
		return EnemyAttackConfig.Patterns.BossSlam
	end

	return EnemyAttackConfig.Patterns.MeleeStrike
end

return EnemyAttackConfig
