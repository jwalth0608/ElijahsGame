extends RefCounted
## The mods that come with the game. They are copied to the mods folder the first time,
## so you can switch them on, or open the files and change them to make your own.

const FILES := {
	"candy_land.json": {
		"name": "Candy Land",
		"about": "A sweet new country and three candy colors",
		"countries": {
			"Candia": {
				"about": "Sweet shop: people and dogs cost 30% less",
				"flag": ["#ff8fc7", "#fff4fa"],
				"land": ["#a8577a", "#e79ab9", "#f2a9cf", "#ffd9ec", "#fff0f8"],
				"cheaper": ["sprout", "lobber", "mender", "dog"],
				"discount": 30,
				"bonus_money": 200,
				"super": "weather",
			},
		},
		"colors": {"Bubblegum": "#ff6fb5", "Mint": "#8ff0c8", "Grape": "#8a4fd0"},
	},
	"big_toys.json": {
		"name": "Big Toys",
		"about": "A giant tank, a tiny dog and a tough captain",
		"units": {
			"mega_cobble": {
				"like": "tank", "name": "Mega Cobble", "about": "Giant, slow and strong",
				"cost": 1600, "health": 320, "damage": 70, "speed": 4.5, "reload": 2.2, "size": 1.5, "color": "#7a3fb0",
			},
			"pocket_pup": {
				"like": "dog", "name": "Pocket Pup", "about": "Tiny and super fast",
				"cost": 90, "health": 35, "damage": 30, "speed": 14, "size": 0.65, "color": "#ffb02e",
			},
			"captain": {
				"like": "sprout", "name": "Captain", "about": "A tough, quick shooter",
				"cost": 350, "health": 160, "damage": 14, "range": 18, "size": 1.25, "color": "#d0312d",
			},
		},
	},
	"wild_bots.json": {
		"name": "Wild Bots",
		"about": "Two new ways for the bots to play",
		"modes": {
			"Sleepy": {
				"like": "Easy", "about": "The bots nap for 5 minutes first",
				"first_crawler": 300, "max_crawlers": 4, "wave_size": 2,
			},
			"Storm": {
				"like": "Hard", "about": "Giant waves. Good luck!",
				"base_income": 45, "crawler_every": 8, "max_crawlers": 16, "wave_size": 7,
			},
		},
	},
}
