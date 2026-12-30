extends RefCounted
# Every weapon in the game, by the number that crosses the network. Add new ones at the end.
const LIST=[null,preload("res://combat/missiles/adder.tres"),preload("res://combat/missiles/pike.tres"),preload("res://combat/missiles/anvil.tres"),
	preload("res://combat/missiles/ember.tres"),preload("res://combat/missiles/mantis.tres"),preload("res://combat/missiles/scorpion.tres"),preload("res://combat/missiles/dragonfly.tres"),
	preload("res://combat/missiles/beagle.tres"),preload("res://combat/missiles/lance.tres"),preload("res://combat/missiles/heron.tres"),preload("res://combat/missiles/hornet.tres")]
enum {GUN,ADDER,PIKE,ANVIL,EMBER,MANTIS,SCORPION,DRAGONFLY,BEAGLE,LANCE,HERON,HORNET}
const SPARE_GUN=preload("res://combat/guns/rotary_20.tres") # For a shell whose owner is not known yet
static func get_one(id): return LIST[id] if id>0 and id<LIST.size() else null
static func slot(id): return LIST[id].slot if id>0 and id<LIST.size() else 0
static func seeks(id): return id>0 and id<LIST.size() and LIST[id].guidance!=3
