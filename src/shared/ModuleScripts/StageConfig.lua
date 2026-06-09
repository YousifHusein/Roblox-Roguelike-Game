local StageConfig = {}

StageConfig.StageTypes = {
	Combat = "Combat",
	Base = "Base",
	Camp = "Camp",
	Shop = "Shop",
	Boss = "Boss",
}

StageConfig.SpawnNamesByStageType = {
	[StageConfig.StageTypes.Combat] = "CombatSpawn",
	[StageConfig.StageTypes.Base] = "BaseSpawn",
	[StageConfig.StageTypes.Camp] = "CampSpawn",
	[StageConfig.StageTypes.Shop] = "ShopSpawn",
	[StageConfig.StageTypes.Boss] = "BossSpawn",
}

return StageConfig
