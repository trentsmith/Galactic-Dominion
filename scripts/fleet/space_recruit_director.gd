class_name SpaceRecruitDirector
extends Node
## Independent space contacts, renewed after enlistment or destruction.
var battle: FreeRoamMatch
var rng:=RandomNumberGenerator.new()
var contacts: Array[Dictionary]=[]
var conversation: NPCConversation
var current: Dictionary={}
var label: Label
var held_ship: CombatShip

func _ready() -> void:
 rng.randomize()
 for region in range(FreeRoamWorld.CENTERS.size()):
  var contact:={"region":region,"ship":null,"offer":{},"respawn":0.0,"hired":false}
  contacts.append(contact);spawn(contact)
 var layer:=CanvasLayer.new();layer.layer=7;add_child(layer)
 label=Label.new();label.position=Vector2(30,352);label.size=Vector2(360,65);label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;label.modulate=Color(.45,.85,1);label.add_theme_constant_override("outline_size",4);layer.add_child(label)

func spawn(contact: Dictionary) -> void:
 var region:=int(contact.region)
 var planet:=0 if region in [0,1,4] else 2 if region==3 else 1
 var offer:=CityPeople.candidate(rng,planet,Crypto.new().generate_random_bytes(16).hex_encode())
 var ship:=CombatShip.new();ship.stats=LocalArmada.stats(battle.profile,offer.vessel);ship.team=0;ship.lightweight=region!=0;ship.set_meta("armada_lod",true)
 ship.callsign=str(offer.name)+" / HAIL TO ENLIST";ship.crew_name=str(offer.vessel.trait.name)
 ship.position=FreeRoamWorld.CENTERS[region]+Vector3(rng.randf_range(-120,120),rng.randf_range(35,90),rng.randf_range(220,320))
 ship.set_meta("potential_recruit",true);battle.add_child(ship);battle.ships.append(ship)
 ship.brain.roaming=true;ship.brain.command="defend";ship.brain.sensor_range=450;ship.brain.roam_center=ship.position
 ship.targeting.selection_range=900;ship.set_meta("spawn_protection",8.0)
 ship.eliminated.connect(func(vessel: CombatShip,_attacker: CombatShip):
  if contact.get("ship")==vessel:
   contact.ship=null;contact.respawn=45.0;contact.hired=false;battle.ships.erase(vessel);vessel.queue_free())
 contact.ship=ship;contact.offer=offer;contact.hired=false
 var marker:=CityWorld.sign_text(ship,str(offer.name)+"\nF · HAIL TO ENLIST",Vector3(0,9,0),Color(.5,.86,1),28);marker.pixel_size=.06;marker.visibility_range_end=450

func _process(delta: float) -> void:
 if not is_instance_valid(battle.pilot.ship):return
 for contact in contacts:
  if not is_instance_valid(contact.get("ship")):
   contact.respawn=float(contact.respawn)-delta
   if contact.respawn<=0:spawn(contact)
 var nearest:=nearest_contact()
 label.visible=not battle.scenic_hud and not battle.map_panel.visible and not nearest.is_empty()
 if not nearest.is_empty():
  var ship: CombatShip=nearest.ship
  label.text="F · HAIL %s\n%s · %d salvage · %dm"%[str(nearest.offer.name),str(nearest.offer.vessel.hull).capitalize(),int(nearest.offer.cost),int(ship.position.distance_to(battle.pilot.ship.position))]
 if is_instance_valid(conversation):
  var contact_ship: CombatShip=current.get("ship")
  if not is_instance_valid(contact_ship) or not contact_ship.alive or contact_ship.position.distance_to(battle.pilot.ship.position)>190 or not battle.safe_to_service(battle.pilot.ship):
   if not conversation.busy:
    if not current.get("hired",false):battle.log_label.text="HAIL ENDED / contact lost, range exceeded or combat resumed."
    conversation.dismiss()

func nearest_contact() -> Dictionary:
 var nearest: Dictionary={};var distance:=160.0
 for contact in contacts:
  var ship: CombatShip=contact.get("ship")
  if not is_instance_valid(ship) or not ship.alive or contact.get("hired",false):continue
  var next:=ship.position.distance_to(battle.pilot.ship.position)
  if next<distance:nearest=contact;distance=next
 return nearest

func hail() -> bool:
 if is_instance_valid(conversation):return true
 current=nearest_contact()
 if current.is_empty():return false
 if not battle.safe_to_service(battle.pilot.ship):battle.log_label.text="HAIL REFUSED / leave combat and let your shields recover before negotiating.";return true
 held_ship=current.ship;held_ship.velocity=Vector3.ZERO;held_ship.set_physics_process(false)
 battle.pilot.ship.velocity=Vector3.ZERO;battle.pilot.ship.movement.thrust=Vector3.ZERO
 var offer: Dictionary=current.offer
 conversation=NPCConversation.new();conversation.person={"id":offer.id,"offer_id":offer.id,"name":offer.name,"kind":"recruit","intro":offer.intro}
 conversation.state_provider=func():return {"offers":[current.offer],"sold":[str(current.offer.id)] if current.get("hired",false) else [],"salvage":battle.profile.salvage,"owned":battle.profile.armada.roster.size()}
 conversation.stats_provider=func(vessel: Dictionary):return LocalArmada.stats(battle.profile,vessel)
 conversation.purchase=enlist
 conversation.closed.connect(func():
  if is_instance_valid(held_ship) and held_ship.alive:held_ship.set_physics_process(true)
  held_ship=null;conversation=null;Input.mouse_mode=Input.MOUSE_MODE_CAPTURED)
 add_child(conversation);return true

func enlist(offer_id: String) -> Dictionary:
 var ship: CombatShip=current.get("ship")
 if not is_instance_valid(ship) or not ship.alive or str(current.offer.id)!=offer_id:return {"error":"This contact is no longer available."}
 if ship.position.distance_to(battle.pilot.ship.position)>180 or not battle.safe_to_service(battle.pilot.ship):return {"error":"Hail refused: move within 160m and leave combat."}
 var result:=LocalArmada.enlist_space(battle.profile,current.offer)
 if result.has("error"):return result
 var sid:=str(result.ship_id);var vessel:=LocalArmada.vessel(battle.profile,sid)
 current.hired=true;current.ship=null;current.respawn=45.0
 ship.remove_meta("potential_recruit")
 for marker in ship.find_children("","Label3D",true,false):marker.queue_free()
 if sid in battle.profile.armada.deployed:
  ship.set_meta("armada_id",sid);ship.callsign=str(vessel.name);ship.crew_name=str(vessel.pilot_name);ship.fleet_slot=battle.fleet.ships.size()
  ship.brain.command="follow";ship.brain.leader=battle.pilot.ship
  ship.brain.sensor_range=1100;ship.targeting.selection_range=1400
  battle.fleet.ships.append(ship);ship.eliminated.connect(battle.fleet.on_eliminated);ship.eliminated.connect(battle._on_eliminated)
 else:battle.ships.erase(ship);ship.queue_free()
 result.message="%s enlisted. Their ship %s. New contacts arrive in 45 seconds. NPC destruction is permanent."%[str(vessel.pilot_name),"joined your fleet" if result.get("deployed",false) else "is waiting in reserve"]
 battle.log_label.text=str(result.message)
 return result
