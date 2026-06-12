local StageConfig = {}

StageConfig.StageTypes = {
	Combat = "Combat",
	Base = "Base",
	Camp = "Camp",
	Shop = "Shop",
	Boss = "Boss",
}

StageConfig.SpawnNamesByStageType = {
	[StageConfig.StageTypes.Combat] = "ForestBifrostSpawn",
	[StageConfig.StageTypes.Base] = "BaseSpawn",
	[StageConfig.StageTypes.Camp] = "BaseSpawn",
	[StageConfig.StageTypes.Shop] = "BaseSpawn",
	[StageConfig.StageTypes.Boss] = "ForestBifrostSpawn",
}

return StageConfig
