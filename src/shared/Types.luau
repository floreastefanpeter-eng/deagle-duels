--!strict
-- Data types shared by the server and the client, mostly the shapes of
-- what travels through remotes (see Remotes.luau).

-- Where a bullet hit a character.
export type HitZone = "Head" | "Body" | "Legs"

-- Client -> server: "I fired from here, in this direction".
export type FireRequest = {
	origin: Vector3, -- the shooter's camera position
	direction: Vector3, -- unit vector
}

-- Server -> everyone: where a shot went, so every client can draw it.
export type ShotEvent = {
	shooter: Player,
	origin: Vector3,
	hitPosition: Vector3,
	hitNormal: Vector3, -- zero vector when the shot hit nothing or a player
	victim: Player?, -- set only when the shot did damage
	headshot: boolean,
}

-- Server -> the shooter: your shot did damage.
export type HitConfirm = {
	victim: Player,
	position: Vector3,
	damage: number,
	zone: HitZone,
	killed: boolean,
}

-- Server -> the victim: you were killed, show the kill cam.
export type KillInfo = {
	killer: Player,
	headshot: boolean,
	killerHealth: number,
}

return {}
