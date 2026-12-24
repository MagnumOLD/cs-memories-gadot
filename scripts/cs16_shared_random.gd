extends RefCounted
class_name CS16SharedRandom
## GoldSrc UTIL_SharedRandomFloat port from the pinned ReGameDLL_CS util.cpp.
## The caller must supply the actual usercmd.random_seed; this helper does not invent one.

const SEED_TABLE := PackedInt32Array([
	28985, 27138, 26457, 9451, 17764, 10909, 28790, 8716, 6361, 4853, 17798, 21977, 19643, 20662, 10834, 20103,
	27067, 28634, 18623, 25849, 8576, 26234, 23887, 18228, 32587, 4836, 3306, 1811, 3035, 24559, 18399, 315,
	26766, 907, 24102, 12370, 9674, 2972, 10472, 16492, 22683, 11529, 27968, 30406, 13213, 2319, 23620, 16823,
	10013, 23772, 21567, 1251, 19579, 20313, 18241, 30130, 8402, 20807, 27354, 7169, 21211, 17293, 5410, 19223,
	10255, 22480, 27388, 9946, 15628, 24389, 17308, 2370, 9530, 31683, 25927, 23567, 11694, 26397, 32602, 15031,
	18255, 17582, 1422, 28835, 23607, 12597, 20602, 10138, 5212, 1252, 10074, 23166, 19823, 31667, 5902, 24630,
	18948, 14330, 14950, 8939, 23540, 21311, 22428, 22391, 3583, 29004, 30498, 18714, 4278, 2437, 22430, 3439,
	28313, 23161, 25396, 13471, 19324, 15287, 2563, 18901, 13103, 16867, 9714, 14322, 15197, 26889, 19372, 26241,
	31925, 14640, 11497, 8941, 10056, 6451, 28656, 10737, 13874, 17356, 8281, 25937, 1661, 4850, 7448, 12744,
	21826, 5477, 10167, 16705, 26897, 8839, 30947, 27978, 27283, 24685, 32298, 3525, 12398, 28726, 9475, 10208,
	617, 13467, 22287, 2376, 6097, 26312, 2974, 9114, 21787, 28010, 4725, 15387, 3274, 10762, 31695, 17320,
	18324, 12441, 16801, 27376, 22464, 7500, 5666, 18144, 15314, 31914, 31627, 6495, 5226, 31203, 2331, 4668,
	12650, 18275, 351, 7268, 31319, 30119, 7600, 2905, 13826, 11343, 13053, 15583, 30055, 31093, 5067, 761,
	9685, 11070, 21369, 27155, 3663, 26542, 20169, 12161, 15411, 30401, 7580, 31784, 8985, 29367, 20989, 14203,
	29694, 21167, 10337, 1706, 28578, 887, 3373, 19477, 14382, 675, 7033, 15111, 26138, 12252, 30996, 21409,
	25678, 18555, 13256, 23316, 22407, 16727, 991, 9236, 5373, 29402, 6117, 15241, 27715, 19291, 19888, 19847
])


static func shared_random_float(seed: int, low: float, high: float) -> float:
	var bytes := PackedByteArray()
	bytes.resize(4)
	bytes.encode_float(0, low)
	var low_bits := bytes.decode_u32(0)
	bytes.encode_float(0, high)
	var high_bits := bytes.decode_u32(0)
	var gl_seed := (seed + int(low_bits) + int(high_bits)) & 0xFFFFFFFF
	gl_seed = SEED_TABLE[gl_seed & 0xFF]
	# U_Random wraps as unsigned 32-bit before returning its low 28 bits.
	gl_seed = (gl_seed * 69069 + SEED_TABLE[gl_seed & 0xFF] + 1) & 0xFFFFFFFF
	gl_seed = (gl_seed * 69069 + SEED_TABLE[gl_seed & 0xFF] + 1) & 0xFFFFFFFF
	gl_seed = (gl_seed * 69069 + SEED_TABLE[gl_seed & 0xFF] + 1) & 0xFFFFFFFF
	# GoldSrc stores (high - low) in an unsigned int before scaling the 16-bit sample.
	var range := int(high - low) & 0xFFFFFFFF
	if range == 0:
		return low
	return low + (float(gl_seed & 0xFFFF) / 65536.0) * float(range)



static func fire_bullets3_spread(seed: int) -> Vector2:
	## ReGameDLL CBaseEntity::FireBullets3: sum two shared samples per axis.
	return Vector2(
		shared_random_float(seed, -0.5, 0.5) + shared_random_float(seed + 1, -0.5, 0.5),
		shared_random_float(seed + 2, -0.5, 0.5) + shared_random_float(seed + 3, -0.5, 0.5)
	)
