extends RefCounted
## The countries that were in World War 2. team_style.gd adds them after Bloomtide's own.
## Each line: flag picture in flags/, what it is good at, its land, and two colors for
## the flags on your things.
## The flags are the ones of today (from the free flag-icons pack, see flags/LICENSE.txt),
## except for the Soviet Union and Yugoslavia, which are gone now.

## What a country can be good at.
const GOOD_AT := {
	"boats": {"perk": "Sailors: boats cost 25% less", "cheaper": ["minnow", "walrus", "ferry", "raft"], "price": 0.75, "bonus": 0},
	"people": {"perk": "Brave people: people cost 25% less", "cheaper": ["sprout", "lobber", "mender", "dog"], "price": 0.75, "bonus": 0},
	"vehicles": {"perk": "Builders: vehicles cost 20% less", "cheaper": ["hauler", "tank"], "price": 0.8, "bonus": 0},
	"money": {"perk": "Traders: start with $800 more", "cheaper": [], "price": 1.0, "bonus": 800},
	"silo": {"perk": "Rocket builders: nuclear silos and an Iron Curtain", "cheaper": [], "price": 1.0, "bonus": 0, "super": "silo"},
}
## Which land from team_style.gd the ground looks like.
const LAND := {"coast": "Marisol", "forest": "Brackenfell", "rock": "Ironmoor", "dry": "Solvane", "snow": "Russia"}

const LIST := {
	"United States": ["us", "vehicles", "forest", "b22234", "3c3b6e"],
	"United Kingdom": ["gb", "boats", "forest", "012169", "c8102e"],
	"Soviet Union": ["su", "silo", "snow", "cc0000", "ffd700"],
	"France": ["fr", "people", "forest", "002654", "ce1126"],
	"China": ["cn", "people", "forest", "ee1c25", "ffff00"],
	"Germany": ["de", "vehicles", "forest", "1a1a1a", "ffce00"],
	"Italy": ["it", "boats", "dry", "009246", "ce2b37"],
	"Japan": ["jp", "boats", "coast", "f4f4f4", "bc002d"],
	"Albania": ["al", "people", "rock", "e41e20", "1a1a1a"],
	"Argentina": ["ar", "money", "coast", "74acdf", "f6b40e"],
	"Australia": ["au", "boats", "dry", "012169", "f4f4f4"],
	"Belgium": ["be", "money", "forest", "1a1a1a", "ffd90c"],
	"Bolivia": ["bo", "people", "rock", "d52b1e", "007934"],
	"Brazil": ["br", "people", "forest", "229e45", "f8e509"],
	"Bulgaria": ["bg", "people", "rock", "00966e", "d62612"],
	"Canada": ["ca", "vehicles", "snow", "d52b1e", "f4f4f4"],
	"Chile": ["cl", "boats", "rock", "0039a6", "d52b1e"],
	"Colombia": ["co", "money", "forest", "ffcd00", "003087"],
	"Costa Rica": ["cr", "money", "coast", "00138a", "da291c"],
	"Croatia": ["hr", "boats", "coast", "171796", "ff0000"],
	"Cuba": ["cu", "boats", "coast", "002a8f", "cf142b"],
	"Czechoslovakia": ["cz", "vehicles", "forest", "11457e", "d7141a"],
	"Denmark": ["dk", "boats", "coast", "c8102e", "f4f4f4"],
	"Dominican Republic": ["do", "boats", "coast", "002d62", "ce1126"],
	"Ecuador": ["ec", "money", "coast", "ffe800", "00148e"],
	"Egypt": ["eg", "money", "dry", "ce1126", "c09300"],
	"El Salvador": ["sv", "people", "coast", "0f47af", "f4f4f4"],
	"Estonia": ["ee", "boats", "snow", "0072ce", "1a1a1a"],
	"Ethiopia": ["et", "people", "dry", "078930", "fcdd09"],
	"Finland": ["fi", "people", "snow", "f4f4f4", "002f6c"],
	"Greece": ["gr", "boats", "dry", "0d5eaf", "f4f4f4"],
	"Guatemala": ["gt", "people", "forest", "4997d0", "f4f4f4"],
	"Haiti": ["ht", "people", "coast", "00209f", "d21034"],
	"Honduras": ["hn", "people", "forest", "0d3b99", "f4f4f4"],
	"Hungary": ["hu", "vehicles", "forest", "ce2939", "477050"],
	"Iceland": ["is", "boats", "rock", "003897", "d72828"],
	"India": ["in", "people", "dry", "ff9933", "128807"],
	"Iran": ["ir", "money", "dry", "239f40", "da0000"],
	"Iraq": ["iq", "money", "dry", "ce1126", "1a1a1a"],
	"Latvia": ["lv", "people", "snow", "981e32", "f4f4f4"],
	"Lebanon": ["lb", "money", "dry", "ee161f", "00a850"],
	"Liberia": ["lr", "money", "coast", "bf0a30", "002868"],
	"Lithuania": ["lt", "people", "snow", "fdb913", "006a44"],
	"Luxembourg": ["lu", "money", "forest", "ed2939", "00a1de"],
	"Mexico": ["mx", "money", "dry", "006847", "ce1126"],
	"Mongolia": ["mn", "people", "dry", "da2032", "ffd900"],
	"Nepal": ["np", "people", "rock", "ce0000", "000063"],
	"Netherlands": ["nl", "boats", "coast", "ae1c28", "21468b"],
	"New Zealand": ["nz", "boats", "coast", "012169", "c8102e"],
	"Nicaragua": ["ni", "people", "coast", "0067c6", "f4f4f4"],
	"Norway": ["no", "boats", "rock", "ba0c2f", "00205b"],
	"Panama": ["pa", "boats", "coast", "db1219", "072357"],
	"Paraguay": ["py", "people", "forest", "d52b1e", "0038a8"],
	"Peru": ["pe", "money", "rock", "d91023", "f4f4f4"],
	"Philippines": ["ph", "boats", "coast", "0038a8", "fcd116"],
	"Poland": ["pl", "people", "forest", "f4f4f4", "dc143c"],
	"Romania": ["ro", "money", "forest", "00319c", "ffde00"],
	"Saudi Arabia": ["sa", "money", "dry", "165d31", "f4f4f4"],
	"Slovakia": ["sk", "vehicles", "rock", "0b4ea2", "ee1c25"],
	"South Africa": ["za", "vehicles", "dry", "007847", "ffb915"],
	"Syria": ["sy", "people", "dry", "007a3d", "ce1126"],
	"Thailand": ["th", "people", "coast", "a51931", "2d2a4a"],
	"Turkey": ["tr", "vehicles", "dry", "e30a17", "f4f4f4"],
	"Uruguay": ["uy", "money", "coast", "0038a8", "fcd116"],
	"Venezuela": ["ve", "money", "coast", "ffcc00", "cf142b"],
	"Yugoslavia": ["yu", "people", "rock", "003893", "de0000"],
}


## Bloomtide's own countries with these added.
static func add_countries(own: Dictionary) -> Dictionary:
	if own.has("Russia"):
		own["Russia"]["flag"] = "ru"
	for name in LIST:
		var line: Array = LIST[name]
		var country: Dictionary = GOOD_AT[line[1]].duplicate(true)
		country["flag"] = line[0]
		country["main"] = Color(line[3])
		country["second"] = Color(line[4])
		own[name] = country
	return own


static func add_lands(own: Dictionary) -> Dictionary:
	for name in LIST:
		own[name] = own[LAND[LIST[name][2]]].duplicate()
	return own
