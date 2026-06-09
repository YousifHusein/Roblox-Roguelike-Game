local TeleportService = {}

function TeleportService.Init()
	print("[TeleportService] Initialized in-place stage movement service.")
end

function TeleportService.TeleportPartyToStage(run, stageType, spawnPart)
	if not spawnPart then
		print(("[TeleportService] Cannot move run %d to %s: missing spawn part."):format(run.id, stageType))
		return
	end

	for index, player in ipairs(run.players) do
		local character = player.Character or player.CharacterAdded:Wait()
		local rootPart = character:FindFirstChild("HumanoidRootPart") or character:WaitForChild("HumanoidRootPart", 5)
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		local offset = CFrame.new((index - 1) * 5, 4, 0)

		local function moveRespawnedCharacter(newCharacter)
			local newRootPart = newCharacter:WaitForChild("HumanoidRootPart", 5)
			if newRootPart then
				newRootPart.CFrame = spawnPart.CFrame * offset
				print(("[TeleportService] Moved respawned %s to %s."):format(player.Name, spawnPart.Name))
			end
		end

		if rootPart then
			rootPart.CFrame = spawnPart.CFrame * offset
			print(("[TeleportService] Moved %s to %s for run %d."):format(player.Name, spawnPart.Name, run.id))

			if humanoid and humanoid.Health <= 0 then
				local connection
				connection = player.CharacterAdded:Connect(function(newCharacter)
					if connection then
						connection:Disconnect()
					end

					moveRespawnedCharacter(newCharacter)
				end)
			end
		else
			print(("[TeleportService] Could not move %s now: HumanoidRootPart missing. Will try on respawn."):format(player.Name))

			local connection
			connection = player.CharacterAdded:Connect(function(newCharacter)
				if connection then
					connection:Disconnect()
				end

				moveRespawnedCharacter(newCharacter)
			end)
		end
	end
end

return TeleportService
