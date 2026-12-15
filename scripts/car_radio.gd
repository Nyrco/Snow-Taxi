extends RefCounted
## Autoradio : éteinte -> Radio Nocturne -> Fréquence perdue -> éteinte.
## (Le central des taxis passe par la CB, toujours allumée.)

const STATIONS := [
	{"name": "RADIO NOCTURNE", "freq": "94.7", "kind": "music"},
	{"name": "FRÉQUENCE PERDUE", "freq": "107.3", "kind": "static"},
]

var on := false
var index := 0

func press() -> void:
	if not on:
		on = true
		index = 0
	elif index < STATIONS.size() - 1:
		index += 1
	else:
		on = false

func kind() -> String:
	return STATIONS[index].kind if on else ""

func display() -> String:
	if not on:
		return ""
	return "%s FM\n%s" % [STATIONS[index].freq, STATIONS[index].name]
