class_name CityPeople
extends RefCounted
## Shared authored content, independently rolled visits and stable offer IDs.
## Online offers/prices are supplied by the account service, never by clients.
static var catalog: Dictionary = {}

static func data() -> Dictionary:
 if catalog.is_empty(): catalog = JSON.parse_string(FileAccess.get_file_as_string("res://resources/cities/city_catalog.json"))
 return catalog

static func standard_fit() -> Dictionary:
 return {"engine":"engine_standard","shield":"shield_standard","weapon":"weapon_standard","utility":"utility_standard","crew":"","variant":"variant_standard"}

static func pick(items: Array, rng: RandomNumberGenerator) -> Variant:
 return items[rng.randi_range(0, items.size()-1)]

static func candidate(rng: RandomNumberGenerator, planet: int, uid: String) -> Dictionary:
 var content := data()
 var name := str(pick(content.first_names,rng))+" "+str(pick(content.last_names,rng))
 var hull := str(pick(content.hulls,rng))
 var pilot_trait: Dictionary = pick(content.traits,rng).duplicate(true)
 var fitting := standard_fit()
 var variant := "variant_nexus_eldritch" if planet == 2 or (planet==1 and rng.randf()<.5) else "variant_nexus_crimson"
 fitting.variant=variant
 var extras: Array[String]=[variant]
 var cost := int(content.costs[hull]) + rng.randi_range(-15,35)
 if rng.randf()<.45:
  var part := str(pick(content.fittings,rng))
  var item := CollectionCatalog.find(part)
  fitting[item.slot]=part;extras.append(part);cost+=25
 return {"id":uid,"kind":"recruit","name":name,"intro":str(pick(content.greetings,rng)),"cost":cost,
  "vessel":{"name":str(pick(content.ship_names,rng)),"hull":hull,"loadout":fitting,"pilot_name":name,"trait":pilot_trait,"permadeath":true,"source":"NPC enlistment"},"grants":extras}

static func visit(planet: int, seed_value: int, visit_id: String) -> Dictionary:
 var rng:=RandomNumberGenerator.new();rng.seed=seed_value
 var content:=data()
 var result:={"visit_id":visit_id,"planet":planet,"seed":seed_value,"people":[],"offers":[],"sold":[]}
 var spots: Array=range(18)
 # Fisher–Yates uses the visit RNG; global RNG changes cannot move citizens.
 for i in range(spots.size()-1,0,-1):
  var j:=rng.randi_range(0,i);var swap: int=spots[i];spots[i]=spots[j];spots[j]=swap
 for i in range(8):
  var offer:=candidate(rng,planet,"recruit-%d"%i)
  result.offers.append(offer)
  result.people.append({"id":"person-%d"%i,"name":offer.name,"kind":"recruit","offer_id":offer.id,"spot":spots[i],"intro":offer.intro})
 var parts: Array=[]
 for item in CollectionCatalog.DEFINITIONS:
  if item.kind=="component" and item.research_cost>0 and not item.rarity in ["legendary","mythic"]:parts.append(item)
 for i in range(4):
  var vendor_id:="vendor-%d"%i
  result.people.append({"id":vendor_id,"name":str(pick(content.vendor_names,rng)),"kind":"vendor","spot":spots[8+i],"intro":"Fresh stock from the latest convoy. These are reusable fitting schematics."})
  var available:=parts.duplicate()
  for slot in range(3):
   var index:=rng.randi_range(0,available.size()-1)
   var item: CollectibleDefinition=available.pop_at(index)
   result.offers.append({"id":"%s-%d"%[vendor_id,slot],"kind":"part","vendor_id":vendor_id,"item":item.id,"name":item.display_name,"cost":maxi(15,roundi(item.research_cost*rng.randf_range(.75,1.25)))})
 for i in range(6):
  result.people.append({"id":"resident-%d"%i,"name":str(pick(content.first_names,rng))+" "+str(pick(content.last_names,rng)),"kind":"resident","spot":spots[12+i],"intro":str(pick(content.resident_lines,rng))})
 return result

static func trait_stats(stats: ShipStats, vessel: Dictionary) -> ShipStats:
 var pilot_trait: Dictionary=vessel.get("trait",{})
 for key in pilot_trait.get("modifiers",{}):
  if key in CollectionCatalog.MODIFIABLE_STATS:stats.set(key,float(stats.get(key))*clampf(float(pilot_trait.modifiers[key]),.85,1.15))
 return stats
