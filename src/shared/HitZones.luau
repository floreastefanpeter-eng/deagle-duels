--!strict
-- Which body parts count as which hit zone. Only these parts can be hit:
-- hats, hair, holsters and guns are ignored by the hit check.

local Types = require(script.Parent.Types)

local ZONES: { [string]: Types.HitZone } = {
	Head = "Head",

	-- R15
	UpperTorso = "Body",
	LowerTorso = "Body",
	LeftUpperArm = "Body",
	LeftLowerArm = "Body",
	LeftHand = "Body",
	RightUpperArm = "Body",
	RightLowerArm = "Body",
	RightHand = "Body",
	LeftUpperLeg = "Legs",
	LeftLowerLeg = "Legs",
	LeftFoot = "Legs",
	RightUpperLeg = "Legs",
	RightLowerLeg = "Legs",
	RightFoot = "Legs",

	-- R6
	Torso = "Body",
	["Left Arm"] = "Body",
	["Right Arm"] = "Body",
	["Left Leg"] = "Legs",
	["Right Leg"] = "Legs",
}
table.freeze(ZONES)

local HitZones = {}

function HitZones.of(part: BasePart): Types.HitZone?
	return ZONES[part.Name]
end

return HitZones
