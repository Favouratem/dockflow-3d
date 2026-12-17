class_name PhoneDial
extends RefCounted
## The German emergency numbers: what the dispatcher says to a dialled number.
##   110 the police;  112 the fire brigade and the ambulance (the dispatcher asks which).

const NO_LINE := {"service": "", "de": "Kein Anschluss unter dieser Nummer", "en": "There is no line at this number"}
const LINES := {
	"110": {"service": "police", "de": "Polizei, Notruf", "en": "Police emergency line"},
	"112": {"service": "ask", "de": "Feuerwehr und Rettungsdienst. Feuer oder Rettungsdienst?", "en": "Fire and rescue. Fire or ambulance?"},
}


## {service: "police" | "ask" | "", de, en}: "ask" means the dispatcher wants to know fire or ambulance.
static func dial(number: String) -> Dictionary:
	return LINES.get(number, NO_LINE).duplicate()
