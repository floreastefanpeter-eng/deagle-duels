--!strict
-- First-time tutorial: the client shows the steps (TutorialController) to
-- players whose saved `tutorialDone` is false, and sends TutorialDone when
-- they finish or skip it. The flag only hides the tutorial; it gives
-- nothing, so a client sending it early changes nothing that matters.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local DataService = require(script.Parent.DataService)

local OnboardingService = {}

function OnboardingService.start()
	Remotes.TutorialDone.connect(function(player: Player)
		local data = DataService.get(player)
		if data and not data.tutorialDone then
			DataService.update(player, function(live)
				live.tutorialDone = true
			end)
		end
	end)
end

return OnboardingService
