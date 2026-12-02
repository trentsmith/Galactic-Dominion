class_name LocalArmada
extends RefCounted
const OWNED_CAP := 200
const DEPLOY_CAP := 50

static func ensure(profile: PlayerProfile) -> void:
 if not profile.armada.is_empty():
  if not profile.armada.has("contacts"):profile.armada["contacts"]={}
  return
 var records: Array=[]
 for i in range(3):
  var crew:=CollectionCatalog.find(str(profile.loadouts[i].crew))
  records.append({"id":"issued-%d"%i,"name":"Vanguard %d"%(i+1),"hull":profile.ship_classes[i],"loadout":profile.loadouts[i].duplicate(true),"pilot_name":profile.commander_name if i==0 else crew.display_name if crew!=null else "Wing pilot","permadeath":i!=0,"trait":{},"source":"Fleet issue"})
 profile.armada={"roster":records,"deployed":["issued-0","issued-1","issued-2"],"flagship_id":"issued-0","losses":[],"visit_sequence":0,"current_visit":{},"stipend":false,"contacts":{}}

static func vessel(profile: PlayerProfile, sid: String) -> Dictionary:
 for ship in profile.armada.get("roster",[]):
  if str(ship.id)==sid:return ship
 return {}

static func deployed(profile: PlayerProfile) -> Array[Dictionary]:
 ensure(profile)
 var result: Array[Dictionary]=[]
 for sid in profile.armada.deployed:
  var ship:=vessel(profile,str(sid))
  if not ship.is_empty():result.append(ship)
 return result

static func stats(profile: PlayerProfile, ship: Dictionary) -> ShipStats:
 var model:=PlayerProfile.new()
 model.inventory=profile.inventory
 model.ship_classes[0]=str(ship.hull);model.loadouts[0]=ship.loadout
 return CityPeople.trait_stats(model.configured_stats(0),ship)

static func sync_leads(profile: PlayerProfile) -> void:
 if profile.armada.is_empty():return
 var ships:=deployed(profile)
 for i in range(mini(3,ships.size())):
  ships[i].loadout=profile.loadouts[i].duplicate(true)
  ships[i].hull=profile.ship_classes[i]

static func views(profile: PlayerProfile) -> void:
 var ships:=deployed(profile)
 for i in range(3):
  profile.ship_classes[i]=str(ships[i].hull) if i<ships.size() else "interceptor"
  profile.loadouts[i]=ships[i].loadout.duplicate(true) if i<ships.size() else CityPeople.standard_fit()

static func commit(profile: PlayerProfile, before: Dictionary, inventory: Dictionary, salvage: int) -> bool:
 views(profile)
 if profile.save_profile():profile.changed.emit();return true
 profile.armada=before;profile.inventory=inventory;profile.salvage=salvage;views(profile)
 return false

static func begin_visit(profile: PlayerProfile, planet: int) -> Dictionary:
 ensure(profile)
 var before:=profile.armada.duplicate(true);var cash:=profile.salvage
 profile.armada.visit_sequence=int(profile.armada.visit_sequence)+1
 var rng:=RandomNumberGenerator.new();rng.randomize()
 var uid:=Crypto.new().generate_random_bytes(16).hex_encode()
 var board:=CityPeople.visit(clampi(planet,0,2),rng.randi_range(1,2147483646),uid)
 profile.armada.current_visit=board
 if not bool(profile.armada.stipend):profile.salvage+=200;profile.armada.stipend=true
 if not profile.save_profile():profile.armada=before;profile.salvage=cash;return {}
 profile.changed.emit()
 return board

static func buy(profile: PlayerProfile, board_id: String, offer_id: String) -> Dictionary:
 ensure(profile)
 var board: Dictionary=profile.armada.current_visit
 if str(board.get("visit_id",""))!=board_id:return {"error":"This visit has ended. Talk to the current city's residents."}
 if offer_id in board.sold:return {"error":"This contract or part has already been taken. New arrivals bring new stock."}
 var offer: Dictionary={}
 for entry in board.offers:
  if str(entry.id)==offer_id:offer=entry;break
 if offer.is_empty():return {"error":"That offer is no longer available."}
 return _purchase(profile,offer,true)

static func _purchase(profile: PlayerProfile,offer: Dictionary,city_stock: bool) -> Dictionary:
 if profile.salvage<int(offer.cost):return {"error":"Need %d salvage; you have %d."%[int(offer.cost),profile.salvage]}
 if offer.kind=="recruit" and profile.armada.roster.size()>=OWNED_CAP:return {"error":"Your armada already contains 200 ships."}
 var before:=profile.armada.duplicate(true);var inventory:=profile.inventory.duplicate(true);var cash:=profile.salvage
 profile.salvage-=int(offer.cost)
 var sid:=""
 if offer.kind=="recruit":
  var ship: Dictionary=offer.vessel.duplicate(true)
  sid=Crypto.new().generate_random_bytes(16).hex_encode();ship.id=sid
  profile.armada.roster.append(ship)
  if profile.armada.deployed.size()<DEPLOY_CAP:profile.armada.deployed.append(sid)
  for item in offer.get("grants",[]):
   if not profile.owns(str(item)):profile.acquire(str(item),"Enlisted pilot equipment")
 else:
  # Parts are reusable schematics. Buying a copy does not produce duplicate
  # discovery salvage; the price shown is the exact amount deducted.
  var item:=str(offer.item)
  if profile.owns(item):profile.inventory[item].count=int(profile.inventory[item].count)+1
  else:profile.inventory[item]={"count":1,"discovered_at":int(Time.get_unix_time_from_system()),"source":"City parts vendor"}
 if city_stock:profile.armada.current_visit.sold.append(str(offer.id))
 else:
  profile.armada.contacts[str(offer.id)]=sid
  while profile.armada.contacts.size()>300:profile.armada.contacts.erase(profile.armada.contacts.keys()[0])
 if not commit(profile,before,inventory,cash):return {"error":"Purchase could not save; nothing was charged. "+profile.save_error}
 return {"ship_id":sid,"name":str(offer.name),"deployed":sid in profile.armada.deployed if not sid.is_empty() else false}

static func enlist_space(profile: PlayerProfile, offer: Dictionary) -> Dictionary:
 ensure(profile)
 if profile.armada.contacts.has(str(offer.id)):
  var sid:=str(profile.armada.contacts[str(offer.id)])
  return {"ship_id":sid,"already_settled":true,"deployed":sid in profile.armada.deployed}
 return _purchase(profile,offer,false)

static func assign(profile: PlayerProfile,sid: String,active: bool) -> String:
 ensure(profile)
 var ship:=vessel(profile,sid)
 if ship.is_empty():return "That ship is no longer in your armada."
 if not active and sid==str(profile.armada.flagship_id):return "Your personal flagship stays in the deployed fleet."
 var selected: Array=profile.armada.deployed
 if active and sid not in selected and selected.size()>=DEPLOY_CAP:return "The deployed fleet is full (50). Return a wingmate to reserve first."
 var crew:=str(ship.loadout.get("crew",""))
 if active and not crew.is_empty():
  for other in deployed(profile):
   if str(other.id)!=sid and str(other.loadout.get("crew",""))==crew:return "Unassign this crew member from the other deployed ship first."
 var before:=profile.armada.duplicate(true)
 if active and sid not in selected:selected.append(sid)
 elif not active:selected.erase(sid)
 if not commit(profile,before,profile.inventory.duplicate(true),profile.salvage):return profile.save_error
 return ""

static func fit(profile: PlayerProfile,sid: String,slot: String,item: String) -> String:
 ensure(profile)
 var ship:=vessel(profile,sid)
 var definition:=CollectionCatalog.find(item)
 if ship.is_empty():return "That ship is no longer in your armada."
 if not slot in PlayerProfile.SLOTS:return "Select a fitting slot."
 if not (slot=="crew" and item.is_empty()):
  if definition==null or not profile.owns(item) or definition.slot!=slot:return "This fitting is not owned or does not fit that slot."
  if not definition.ship_class.is_empty() and definition.ship_class!=CollectionCatalog.SHIP_TYPES[ship.hull].class_name_text:return "This appearance needs a different hull."
 if slot=="crew" and not item.is_empty() and sid in profile.armada.deployed:
  for other in deployed(profile):
   if str(other.id)!=sid and str(other.loadout.get("crew",""))==item:return "Crew is already assigned to a deployed ship."
 var before:=profile.armada.duplicate(true)
 ship.loadout[slot]=item
 return "" if commit(profile,before,profile.inventory.duplicate(true),profile.salvage) else profile.save_error

static func lose(profile: PlayerProfile,sid: String,cause: String) -> bool:
 ensure(profile)
 if sid==str(profile.armada.flagship_id):return false
 var ship:=vessel(profile,sid)
 if ship.is_empty():return false
 profile.armada.losses.append({"id":sid,"name":ship.get("pilot_name",ship.name),"ship":ship.name,"cause":cause,"at":int(Time.get_unix_time_from_system())})
 while profile.armada.losses.size()>100:profile.armada.losses.pop_front()
 profile.armada.roster.erase(ship);profile.armada.deployed.erase(sid)
 views(profile)
 # Death is never rolled back into a live NPC if storage fails. The live
 # session retains the loss and retries saving through its normal checkpoint.
 profile.save_profile();profile.changed.emit()
 return true

static func sanitize(raw: Variant,profile: PlayerProfile) -> Dictionary:
 if not raw is Dictionary or not raw.get("roster") is Array or raw.roster.is_empty():return {}
 var result:={"roster":[],"deployed":[],"flagship_id":str(raw.get("flagship_id","")),"losses":[],"visit_sequence":profile._integer(raw.get("visit_sequence",0),0,9999999),"current_visit":{},"stipend":bool(raw.get("stipend",false)),"contacts":{}}
 var saved_contacts: Dictionary=raw.contacts if raw.get("contacts") is Dictionary else {}
 for key in saved_contacts.keys().slice(-300):result.contacts[str(key).left(64)]=str(saved_contacts[key]).left(64)
 var ids: Array[String]=[]
 for entry in raw.roster.slice(0,OWNED_CAP):
  if not entry is Dictionary or not CollectionCatalog.SHIP_TYPES.has(str(entry.get("hull",""))):continue
  var sid:=str(entry.get("id",""))
  if sid.is_empty() or sid.length()>64 or sid in ids:continue
  var ship: Dictionary=entry.duplicate(true);ship.id=sid;ship.name=str(ship.get("name","Vessel")).left(48);ship.pilot_name=str(ship.get("pilot_name","Pilot")).left(48)
  ship.permadeath=sid!=str(result.flagship_id);ship.trait={}
  var raw_trait: Dictionary=entry.trait if entry.get("trait") is Dictionary else {}
  for pilot_trait in CityPeople.data().traits:
   if str(pilot_trait.id)==str(raw_trait.get("id","")):ship.trait=pilot_trait.duplicate(true)
  var raw_fit: Dictionary=entry.loadout if entry.get("loadout") is Dictionary else {}
  var fitting:=CityPeople.standard_fit()
  for slot in PlayerProfile.SLOTS:
   var item:=str(raw_fit.get(slot,fitting[slot]))
   var definition:=CollectionCatalog.find(item)
   if slot=="crew" and item.is_empty():fitting[slot]=""
   elif definition!=null and definition.slot==slot and profile.owns(item):fitting[slot]=item
  ship.loadout=fitting
  result.roster.append(ship);ids.append(sid)
 if result.roster.is_empty():return {}
 if not str(result.flagship_id) in ids:result.flagship_id=str(result.roster[0].id);result.roster[0].permadeath=false
 result.deployed.append(str(result.flagship_id))
 var used_crew: Array[String]=[]
 var selected: Array=raw.deployed if raw.get("deployed") is Array else []
 for sid in selected:
  if result.deployed.size()>=DEPLOY_CAP:break
  if str(sid) in ids and not str(sid) in result.deployed:result.deployed.append(str(sid))
 for ship in result.roster:
  if not str(ship.id) in result.deployed:continue
  var crew:=str(ship.loadout.crew)
  if crew in used_crew:ship.loadout.crew=""
  elif not crew.is_empty():used_crew.append(crew)
 var losses: Array=raw.losses if raw.get("losses") is Array else []
 for entry in losses.slice(-100):
  if entry is Dictionary:result.losses.append({"id":str(entry.get("id","")).left(64),"name":str(entry.get("name","")).left(48),"ship":str(entry.get("ship","")).left(48),"cause":str(entry.get("cause","")).left(80),"at":profile._integer(entry.get("at",0),0,4102444800)})
 return result
