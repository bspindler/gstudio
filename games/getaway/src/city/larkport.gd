class_name Larkport
## What the city and its parts are called. Larkport is invented: a harbour city of brick rows, rail yards and docks
## on the middle Atlantic coast, in the spirit of Baltimore and with none of its real names.

const NAME := "Larkport"

## West to east. The fifth is the wide one, which runs through the tunnel down to the quay.
const STREETS_NORTH_SOUTH: Array[String] = [
	"Tanner Street", "Mercy Street", "Chandler Street", "Calder Street", "Admiral Avenue", "Lantern Street",
	"Oyster Street", "Sailmaker Street", "Eastgate Street",
]
## North to south. The elevated road runs above the third, and the yard lies south of the sixth.
const STREETS_EAST_WEST: Array[String] = [
	"Marble Street", "Foundry Street", "Viaduct Street", "Orchard Street", "Bell Street", "Yard Street",
	"Drydock Street", "Quay Street",
]
const ELEVATED_ROAD := "The Viaduct"
## The Harbor's areas from north to south: each name, and the street it ends at (-1 is the water).
const HARBOR_AREAS: Array[Array] = [["Foundry Hill", 2], ["Lantern Row", 4], ["The Yards", 6], ["The Docks", -1]]
