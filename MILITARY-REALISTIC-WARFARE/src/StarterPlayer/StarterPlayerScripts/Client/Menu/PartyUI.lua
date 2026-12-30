--!nonstrict
-- ============================================================================
--  PARTY UI — create, invite, accept/decline, leave, kick, ready status.
--  All actions are requests; the server owns the party state.
-- ============================================================================

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared:WaitForChild("Net"))
local Theme = require(script.Parent.Parent:WaitForChild("Theme"))
local Widgets = require(script.Parent.Parent:WaitForChild("Widgets"))
local ClientState = require(script.Parent.Parent:WaitForChild("ClientState"))

local PartyUI = {}

local function send(payload)
	local remote = Net.RE("RE_PartyAction")
	if remote then
		remote:FireServer(payload)
	end
end

local function section(parent, text, order)
	return Widgets.Label(parent, { Text = text, Font = Theme.Fonts.Tech, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.Accent, Size = UDim2.new(1, 0, 0, 14), LayoutOrder = order })
end

function PartyUI.Build(body)
	body:ClearAllChildren()
	local list = Instance.new("UIListLayout")
	list.Padding = UDim.new(0, 10)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = body
	local player = Players.LocalPlayer
	local order = 0
	local function next()
		order += 1
		return order
	end

	-- Invitations
	local invites = ClientState.Party and ClientState.Party.Invites or {}
	section(body, "INVITATIONS", next())
	if #invites == 0 then
		Widgets.Label(body, { Text = "No pending invitations.", TextColor3 = Theme.Colors.TextDim, TextSize = Theme.Text.Sm, LayoutOrder = next() })
	end
	for _, invite in ipairs(invites) do
		local row = Widgets.Frame(body, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = 0.1, Size = UDim2.new(1, -8, 0, 44), LayoutOrder = next(), Stroke = true, StrokeColor = Theme.Colors.Border })
		Widgets.Padding(row, 10, 6, 10, 6)
		Widgets.Label(row, { Text = invite.FromName .. " invited you", Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, Size = UDim2.new(0.5, 0, 1, 0) })
		Widgets.Label(row, { Text = string.format("%ds", math.max(0, math.floor(invite.ExpiresIn or 0))), Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = Theme.Colors.TextFaint, Size = UDim2.new(0, 40, 1, 0), Position = UDim2.new(0.5, 0, 0, 0) })
		Widgets.Button(row, { Text = "ACCEPT", Size = UDim2.fromOffset(100, 30), Position = UDim2.new(1, -216, 0.5, -15), Style = "primary", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
			send({ Action = "Accept", PartyId = invite.PartyId })
		end })
		Widgets.Button(row, { Text = "DECLINE", Size = UDim2.fromOffset(100, 30), Position = UDim2.new(1, -108, 0.5, -15), Style = "quiet", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
			send({ Action = "Decline", PartyId = invite.PartyId })
		end })
	end

	-- Party members
	local party = ClientState.Party and ClientState.Party.Party
	section(body, party and ("YOUR PARTY  •  " .. #party.Members .. " / " .. party.MaxSize) or "PARTY", next())
	if not party then
		Widgets.Label(body, { Text = "You are not in a party. Invite players from this lobby or create a party first.", TextColor3 = Theme.Colors.TextDim, TextSize = Theme.Text.Sm, TextWrapped = true, Size = UDim2.new(1, 0, 0, 32), LayoutOrder = next() })
		Widgets.Button(body, { Text = "CREATE PARTY", Size = UDim2.new(0, 200, 0, 38), Style = "primary", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = next(), OnClick = function()
			send({ Action = "Create" })
		end })
	else
		for index, member in ipairs(party.Members) do
			local isMe = member.UserId == player.UserId
			local row = Widgets.Frame(body, { BackgroundColor3 = Theme.Colors.PanelLight, BackgroundTransparency = isMe and 0 or 0.2, Size = UDim2.new(1, -8, 0, 44), LayoutOrder = next(), Stroke = true, StrokeColor = isMe and Theme.Colors.AccentDim or Theme.Colors.Border })
			Widgets.Padding(row, 10, 6, 10, 6)
			Widgets.Label(row, { Text = (member.IsLeader and "★ " or "") .. member.Name .. (isMe and "  (you)" or "") .. (not member.Online and "  (offline)" or ""), Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, Size = UDim2.new(0.5, 0, 1, 0) })
			Widgets.Label(row, { Text = member.Ready and "READY" or "NOT READY", Font = Theme.Fonts.Mono, TextSize = Theme.Text.Xs, TextColor3 = member.Ready and Theme.Colors.Success or Theme.Colors.Warning, Size = UDim2.new(0, 80, 1, 0), Position = UDim2.new(0.5, 0, 0, 0) })
			local amLeader = party.LeaderUserId == player.UserId
			if isMe and not member.IsLeader then
				Widgets.Button(row, { Text = member.Ready and "NOT READY" or "READY UP", Size = UDim2.fromOffset(110, 30), Position = UDim2.new(1, -122, 0.5, -15), Style = "ghost", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
					send({ Action = "Ready", Ready = not member.Ready })
				end })
			elseif amLeader and not isMe then
				Widgets.Button(row, { Text = "KICK", Size = UDim2.fromOffset(110, 30), Position = UDim2.new(1, -122, 0.5, -15), Style = "quiet", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
					send({ Action = "Kick", TargetUserId = member.UserId })
				end })
			end
		end
		Widgets.Button(body, { Text = "LEAVE PARTY", Size = UDim2.new(0, 200, 0, 38), Style = "danger", TextXAlignment = Enum.TextXAlignment.Center, LayoutOrder = next(), OnClick = function()
			send({ Action = "Leave" })
		end })
		local hint = if party.LeaderUserId == player.UserId then "As leader you start matchmaking; every member must be ready first." else "Ready up so your leader can start matchmaking."
		Widgets.Label(body, { Text = hint, TextColor3 = Theme.Colors.TextFaint, TextSize = Theme.Text.Xs, TextWrapped = true, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = next() })
	end

	-- Players in this lobby to invite
	if not party or #party.Members < party.MaxSize then
		section(body, "PLAYERS IN THIS LOBBY", next())
		local shown = 0
		for _, other in ipairs(Players:GetPlayers()) do
			if other ~= player and shown < 10 then
				shown += 1
				local row = Widgets.Frame(body, { BackgroundColor3 = Theme.Colors.Panel, BackgroundTransparency = 0.1, Size = UDim2.new(1, -8, 0, 36), LayoutOrder = next(), Stroke = true, StrokeColor = Theme.Colors.Border, StrokeTransparency = 0.5 })
				Widgets.Padding(row, 10, 4, 10, 4)
				Widgets.Label(row, { Text = other.Name, Font = Theme.Fonts.Body, TextSize = Theme.Text.Sm, Size = UDim2.new(0.6, 0, 1, 0) })
				local canInvite = not party or party.LeaderUserId == player.UserId
				local invite = Widgets.Button(row, { Text = "INVITE", Size = UDim2.fromOffset(90, 26), Position = UDim2.new(1, -100, 0.5, -13), Style = canInvite and "ghost" or "quiet", TextSize = Theme.Text.Xs, TextXAlignment = Enum.TextXAlignment.Center, OnClick = function()
					send({ Action = "Invite", TargetUserId = other.UserId })
				end })
				invite:SetEnabled(canInvite)
			end
		end
		if shown == 0 then
			Widgets.Label(body, { Text = "No other players in this lobby right now.", TextColor3 = Theme.Colors.TextDim, TextSize = Theme.Text.Sm, LayoutOrder = next() })
		end
	end
	Widgets.Label(body, { Text = "Parties are formed within a lobby server. The whole party is teleported to the same match server.", TextColor3 = Theme.Colors.TextFaint, TextSize = Theme.Text.Xs, TextWrapped = true, Size = UDim2.new(1, 0, 0, 28), LayoutOrder = next() })
	return nil
end

return PartyUI
