local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local PartyConfig = require(ReplicatedStorage.ModuleScripts.PartyConfig)

local PartyService = {}

local partiesById = {}
local partyIdByPlayer = {}
local statConnectionsByPlayer = {}
local nextPartyId = 0

local remotes

local function getPlayerClass(player)
	local className = player:GetAttribute("Class")
	if typeof(className) == "string" and className ~= "" then
		return className
	end

	return PartyConfig.DefaultClass
end

local function getPlayerLevel(player)
	local leaderstats = player:FindFirstChild("leaderstats")
	local levelValue = leaderstats and leaderstats:FindFirstChild("Level")

	if levelValue and levelValue:IsA("ValueBase") and typeof(levelValue.Value) == "number" then
		return levelValue.Value
	end

	return PartyConfig.DefaultLevel
end

local function getPlayerNames(players)
	local names = {}

	for _, player in ipairs(players) do
		table.insert(names, player.Name)
	end

	return names
end

local function getMemberRecords(players)
	local members = {}

	for _, player in ipairs(players) do
		table.insert(members, {
			name = player.Name,
			userId = player.UserId,
			class = getPlayerClass(player),
			level = getPlayerLevel(player),
		})
	end

	return members
end

local function sanitizeParty(party)
	if not party then
		return nil
	end

	local memberCount = #party.members

	return {
		id = party.id,
		leaderName = party.leader.Name,
		leaderUserId = party.leader.UserId,
		memberNames = getPlayerNames(party.members),
		members = getMemberRecords(party.members),
		memberCount = memberCount,
		maxMembers = PartyConfig.MaxMembers,
		isFull = memberCount >= PartyConfig.MaxMembers,
		isAvailable = party.runActive ~= true,
	}
end

local function firePartyUpdated(party)
	if not remotes or not remotes.PartyUpdated then
		return
	end

	local payload = sanitizeParty(party)

	for _, member in ipairs(party.members) do
		remotes.PartyUpdated:FireClient(member, payload)
	end
end

local function getPublicParties()
	local publicParties = {}

	for _, party in pairs(partiesById) do
		if party.runActive ~= true and #party.members < PartyConfig.MaxMembers then
			table.insert(publicParties, sanitizeParty(party))
		end
	end

	table.sort(publicParties, function(left, right)
		return left.id < right.id
	end)

	return publicParties
end

local function broadcastPartyList()
	if not remotes or not remotes.PartyListUpdated then
		return
	end

	remotes.PartyListUpdated:FireAllClients(getPublicParties())
end

local function firePartyCleared(player)
	if remotes and remotes.PartyUpdated and player.Parent == Players then
		remotes.PartyUpdated:FireClient(player, nil)
	end
end

local function refreshPlayerParty(player)
	local party = PartyService.GetParty(player)
	if party then
		firePartyUpdated(party)
		broadcastPartyList()
	end
end

local function disconnectPlayerStatConnections(player)
	local connections = statConnectionsByPlayer[player]
	if not connections then
		return
	end

	for _, connection in ipairs(connections) do
		connection:Disconnect()
	end

	statConnectionsByPlayer[player] = nil
end

local function watchPlayerStats(player)
	disconnectPlayerStatConnections(player)

	local connections = {}
	local levelConnection
	local leaderstatsConnection

	local function connectLevelValue()
		if levelConnection then
			levelConnection:Disconnect()
			levelConnection = nil
		end

		if leaderstatsConnection then
			leaderstatsConnection:Disconnect()
			leaderstatsConnection = nil
		end

		local leaderstats = player:FindFirstChild("leaderstats")
		if not leaderstats then
			return
		end

		local levelValue = leaderstats:FindFirstChild("Level")
		if levelValue and levelValue:IsA("ValueBase") then
			levelConnection = levelValue.Changed:Connect(function()
				refreshPlayerParty(player)
			end)
			table.insert(connections, levelConnection)
		end

		leaderstatsConnection = leaderstats.ChildAdded:Connect(function(child)
			if child.Name == "Level" then
				connectLevelValue()
				refreshPlayerParty(player)
			end
		end)
		table.insert(connections, leaderstatsConnection)
	end

	table.insert(connections, player:GetAttributeChangedSignal("Class"):Connect(function()
		refreshPlayerParty(player)
	end))

	table.insert(connections, player.ChildAdded:Connect(function(child)
		if child.Name == "leaderstats" then
			connectLevelValue()
			refreshPlayerParty(player)
		end
	end))

	connectLevelValue()
	statConnectionsByPlayer[player] = connections
end

function PartyService.Init(remoteFolder)
	remotes = {
		PartyUpdated = remoteFolder:WaitForChild("PartyUpdated"),
		PartyListUpdated = remoteFolder:WaitForChild("PartyListUpdated"),
	}
end

function PartyService.CreateParty(player)
	local existingParty = PartyService.GetParty(player)
	if existingParty then
		print(("[PartyService] %s already belongs to party %d."):format(player.Name, existingParty.id))
		return existingParty
	end

	nextPartyId += 1

	local party = {
		id = nextPartyId,
		leader = player,
		members = { player },
		runActive = false,
	}

	partiesById[party.id] = party
	partyIdByPlayer[player] = party.id
	watchPlayerStats(player)

	print(("[PartyService] %s created party %d and became leader."):format(player.Name, party.id))
	firePartyUpdated(party)
	broadcastPartyList()

	return party
end

function PartyService.JoinParty(player, leaderPlayer)
	if not leaderPlayer or not leaderPlayer:IsA("Player") then
		print(("[PartyService] %s tried to join an invalid leader."):format(player.Name))
		return nil
	end

	if player == leaderPlayer then
		return PartyService.CreateParty(player)
	end

	local targetParty = PartyService.GetParty(leaderPlayer)
	if not targetParty then
		print(("[PartyService] %s tried to join %s, but that player has no party."):format(player.Name, leaderPlayer.Name))
		return nil
	end

	if targetParty.leader ~= leaderPlayer then
		print(("[PartyService] %s tried to join %s, but they are not the party leader."):format(player.Name, leaderPlayer.Name))
		return nil
	end

	if targetParty.runActive then
		print(("[PartyService] %s tried to join party %d during an active run."):format(player.Name, targetParty.id))
		return nil
	end

	if #targetParty.members >= PartyConfig.MaxMembers then
		print(("[PartyService] %s tried to join full party %d."):format(player.Name, targetParty.id))
		return nil
	end

	local existingParty = PartyService.GetParty(player)
	if existingParty and existingParty.id == targetParty.id then
		print(("[PartyService] %s is already in party %d."):format(player.Name, targetParty.id))
		return targetParty
	end

	if existingParty then
		PartyService.LeaveParty(player)
	end

	table.insert(targetParty.members, player)
	partyIdByPlayer[player] = targetParty.id
	watchPlayerStats(player)

	print(("[PartyService] %s joined %s's party %d."):format(player.Name, leaderPlayer.Name, targetParty.id))
	firePartyUpdated(targetParty)
	broadcastPartyList()

	return targetParty
end

function PartyService.LeaveParty(player)
	local partyId = partyIdByPlayer[player]
	if not partyId then
		return nil
	end

	local party = partiesById[partyId]
	partyIdByPlayer[player] = nil
	disconnectPlayerStatConnections(player)

	if not party then
		return nil
	end

	for index, member in ipairs(party.members) do
		if member == player then
			table.remove(party.members, index)
			break
		end
	end

	print(("[PartyService] %s left party %d."):format(player.Name, party.id))

	if #party.members == 0 then
		partiesById[party.id] = nil
		print(("[PartyService] Party %d was disbanded."):format(party.id))
		firePartyCleared(player)
		broadcastPartyList()
		return party
	end

	if party.leader == player then
		party.leader = party.members[1]
		print(("[PartyService] %s is now leader of party %d."):format(party.leader.Name, party.id))
	end

	firePartyUpdated(party)
	firePartyCleared(player)
	broadcastPartyList()

	return party
end

function PartyService.SetRunActive(partyId, isActive)
	local party = partiesById[partyId]
	if not party then
		return nil
	end

	party.runActive = isActive == true
	print(("[PartyService] Party %d run availability changed: %s."):format(party.id, tostring(party.runActive)))
	firePartyUpdated(party)
	broadcastPartyList()

	return party
end

function PartyService.GetParty(player)
	local partyId = partyIdByPlayer[player]
	if not partyId then
		return nil
	end

	return partiesById[partyId]
end

function PartyService.GetPartyById(partyId)
	return partiesById[partyId]
end

function PartyService.IsLeader(player)
	local party = PartyService.GetParty(player)
	return party ~= nil and party.leader == player
end

function PartyService.GetPublicParty(player)
	return sanitizeParty(PartyService.GetParty(player))
end

function PartyService.SendPartyList(player)
	if remotes and remotes.PartyListUpdated then
		remotes.PartyListUpdated:FireClient(player, getPublicParties())
	end
end

return PartyService
