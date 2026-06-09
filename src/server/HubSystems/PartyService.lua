local Players = game:GetService("Players")

local PartyService = {}

local partiesById = {}
local partyIdByPlayer = {}
local nextPartyId = 0

local remotes

local function getPlayerNames(players)
	local names = {}

	for _, player in ipairs(players) do
		table.insert(names, player.Name)
	end

	return names
end

local function sanitizeParty(party)
	if not party then
		return nil
	end

	return {
		id = party.id,
		leaderName = party.leader.Name,
		memberNames = getPlayerNames(party.members),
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
		table.insert(publicParties, sanitizeParty(party))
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
	}

	partiesById[party.id] = party
	partyIdByPlayer[player] = party.id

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
