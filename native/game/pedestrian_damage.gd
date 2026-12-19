extends RefCounted

# Gameplay values in the same order as Simulation.detonate. Each attack
# applies one hit. The two visual beams share a single damage calculation.
const MAX_HP := 100
const PUNCH := 5
const PEAK := [125.,40.,180.,80.,32.,10.]
const ALERT := [44.,27.,86.,55.,17.,6.]
const IMPULSE := [6.2,2.9,8.1,7.4,3.1,1.9]
const KNOCKDOWN := 12

# Shells and beams lose energy in flight. A meteor or a player-centred wave
# has the same energy at its origin regardless of the shooter's position.
static func damage(attack: int, distance: float, radius: float, travel := 0.) -> int:
	if radius<=0. or distance>=radius:return 0
	var strength := 1.-smoothstep(0.,radius,maxf(0.,distance))
	if attack==0:strength*=1.-.25*smoothstep(25.,160.,travel)
	if attack==1:strength*=1.-.50*smoothstep(12.,135.,travel)
	return roundi(PEAK[attack]*strength)
