--!strict
-- Data types shared by the server and the client, mostly the shapes of
-- what travels through remotes (see Remotes.luau).

export type ShotEvent = {
	shooter: Player,
	hitPosition: Vector3,
	hitNormal: Vector3, -- zero vector when the shot hit nothing
	victim: Player?, -- set only when the shot did damage
	headshot: boolean,
}

return {}
