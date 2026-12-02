extends SceneTree
var checks:=0
var failures:=0
var main: Node
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
 checks+=1
 if value:print("PASS: "+message)
 else:failures+=1;push_error("FAIL: "+message)
func frames(count: int=3) -> void:
 for i in range(count):await physics_frame;await process_frame
func run() -> void:
 check(GameFeatures.cities_enabled() and not GameFeatures.wildlife_enabled() and GameFeatures.companions_enabled(),"Cities replace wildlife/sanctuary while orbiting companions remain enabled")
 main=load("res://scenes/main.tscn").instantiate();main.profile_path="user://city-armada-%d.json"%Time.get_ticks_usec();root.add_child(main);await frames()
 var p: PlayerProfile=main.profile
 var sanctuary_before:=p.sanctuary.duplicate(true);var cargo_before:=p.surface_transport.duplicate(true)
 main.start_planet(0);await frames()
 var city: CityExpedition=main.city
 check(city!=null and main.surface==null and main.sanctuary_scene==null,"The existing planet launch route opens the city instead of animals")
 check(city.citizens.size()==18 and city.board.offers.size()==20,"Each city visit creates eight recruits, four vendors and six residents")
 check(city.walker is CharacterBody3D and city.walker.camera.current and city.world.find_children("","StaticBody3D",true,false).size()>20,"City has a controllable pedestrian, chase camera and solid walkable buildings")
 check(p.salvage==200 and p.armada.roster.size()==3,"First city arrival saves a one-time local port stipend and migrated starter fleet")
 check(p.sanctuary==sanctuary_before and p.surface_transport==cargo_before,"Paused creature and sanctuary data are preserved")
 var visit_id:=str(city.board.visit_id)
 var origin:=city.walker.position
 city.walker.input_provider=func():return {"move":Vector2(1,0)}
 await frames(35);city.walker.input_provider=Callable()
 check(city.walker.position.distance_to(origin)>1,"WASD-equivalent inputs move the city pedestrian through real physics")
 city.walker.position=Vector3(0,.2,110);await frames()
 check(not city.talk() and city.notice.text.contains("approach"),"Distant conversations explain the interaction range")
 check(not city.depart() and city.notice.text.contains("return within"),"Departing away from the landing ship is refused clearly")
 var recruit: CityCitizen
 var vendor: CityCitizen
 for citizen in city.citizens:
  if recruit==null and str(citizen.person.kind)=="recruit":recruit=citizen
  if vendor==null and str(citizen.person.kind)=="vendor":vendor=citizen
 city.walker.position=recruit.position+Vector3(0,.2,2);city.walker.velocity=Vector3.ZERO;await frames()
 check(city.talk() and is_instance_valid(city.conversation),"Approaching a recruit and talking opens their dialogue")
 check(not city.conversation.discussed,"Hiring is preceded by a conversation about the contract")
 city.conversation.discussed=true;city.conversation.refresh()
 check(city.conversation.details.text.contains("LOST PERMANENTLY") and city.conversation.details.text.contains("Laser"),"Recruit dialogue shows actual stats and permanent-loss terms")
 p.salvage=2000;p.save_profile()
 var offer: Dictionary
 for entry in city.board.offers:
  if str(entry.id)==str(recruit.person.offer_id):offer=entry
 var before_cash:=p.salvage
 var response: Dictionary=await city.purchase_offer(str(offer.id))
 var sid:=str(response.get("ship_id",""))
 check(not response.has("error") and not sid.is_empty() and p.salvage==before_cash-int(offer.cost),"Enlistment charges exactly the quoted amount and saves a unique ship")
 check(p.armada.roster.size()==4 and sid in p.armada.deployed and recruit.departed,"A hired pilot boards their ship and joins the deployed armada")
 var vessel:=LocalArmada.vessel(p,sid)
 check(vessel.get("pilot_name")==offer.name and not vessel.get("trait",{}).is_empty(),"Named pilots keep their authored combat traits")
 var reloaded:=PlayerProfile.new(main.profile_path);reloaded.load_profile()
 check(LocalArmada.vessel(reloaded,sid)==vessel and reloaded.armada.deployed==p.armada.deployed,"NPC identity, equipment and deployment survive a save reload")
 check(LocalArmada.buy(p,visit_id,str(offer.id)).has("error"),"The same city contract cannot be bought twice")
 city.conversation.dismiss();await frames()
 city.walker.position=vendor.position+Vector3(0,.2,2);city.walker.velocity=Vector3.ZERO;await frames();city.talk()
 var part_offer: Dictionary
 for entry in city.board.offers:
  if str(entry.get("vendor_id",""))==str(vendor.person.id):part_offer=entry;break
 before_cash=p.salvage
 var before_count:=int(p.inventory.get(str(part_offer.item),{}).get("count",0))
 response=await city.purchase_offer(str(part_offer.id))
 check(not response.has("error") and p.owns(str(part_offer.item)) and p.salvage==before_cash-int(part_offer.cost),"Talking to a vendor buys a real saved part for the displayed price")
 check(int(p.inventory[str(part_offer.item)].count)==before_count+1,"Part purchases grant exactly one schematic without duplicate-salvage refunds")
 city.conversation.dismiss();await frames()
 p.acquire("engine_sprint","Test fixture");p.save_profile()
 var prior_speed:=LocalArmada.stats(p,vessel).speed
 check(LocalArmada.fit(p,sid,"engine","engine_sprint").is_empty() and LocalArmada.stats(p,LocalArmada.vessel(p,sid)).speed>=prior_speed,"Every recruited ship can be fitted and exposes the resulting stats")
 var before_armada:=p.armada.duplicate(true);before_cash=p.salvage
 p.save_blocked=true
 var unbought: Dictionary
 for entry in city.board.offers:
  if str(entry.id) not in city.board.sold:unbought=entry;break
 response=LocalArmada.buy(p,visit_id,str(unbought.id))
 check(response.has("error") and p.armada==before_armada and p.salvage==before_cash,"Failed saving rolls back currency, stock and recruitment together")
 p.save_blocked=false;p.save_profile()
 var next_board:=LocalArmada.begin_visit(p,1)
 check(str(next_board.visit_id)!=visit_id and next_board.people!=city.board.people,"A new visit rolls new residents, pilots and vendor stock")
 check(p.salvage==before_cash,"The port stipend cannot be farmed by revisiting cities")
 check(LocalArmada.buy(p,visit_id,str(unbought.id)).has("error"),"Offers from an earlier visit expire")
 main.return_to_menu();await frames();main.start_free_roam(true);await frames()
 var roam: FreeRoamMatch=main.battle
 check(roam.fleet.ships.size()==p.armada.deployed.size() and roam.recruits.contacts.size()==7,"Free roam deploys owned pilots and adds fresh space contacts in every region")
 var victim: CombatShip
 for ship in roam.fleet.ships:
  if str(ship.get_meta("armada_id",""))==sid:victim=ship
 roam.fleet.switch_to(victim.fleet_slot)
 victim.set_meta("spawn_protection",0.0);victim.health.protection=1;victim.health.damage(10000,null,"test battle")
 await frames()
 check(LocalArmada.vessel(p,sid).is_empty() and not sid in p.armada.deployed,"Destroyed NPC pilots and their ships are removed permanently")
 check(not str(roam.pilot.ship.get_meta("armada_id",""))==sid and is_instance_valid(roam.pilot.ship),"Destruction transfers control to a surviving friendly ship")
 reloaded=PlayerProfile.new(main.profile_path);reloaded.load_profile()
 check(LocalArmada.vessel(reloaded,sid).is_empty() and reloaded.armada.losses.back().id==sid,"Casualty records persist across restarting the game")
 check(not LocalArmada.lose(p,str(p.armada.flagship_id),"test"),"The personal flagship remains recoverable")
 var contact: Dictionary=roam.recruits.contacts[0]
 var old_offer_id:=str(contact.offer.id)
 var civilian: CombatShip=contact.ship
 civilian.set_meta("spawn_protection",0.0);civilian.health.protection=1;civilian.health.damage(10000,null,"test hazard");await frames()
 check(not is_instance_valid(contact.ship) and float(contact.respawn)>0,"A destroyed un-enlisted contact starts a replacement timer")
 roam.recruits._process(46)
 check(is_instance_valid(contact.ship) and str(contact.offer.id)!=old_offer_id,"Space replacements are newly generated NPCs rather than resurrected contacts")
 p.salvage=2000;p.save_profile()
 roam.pilot.ship.position=(contact.ship as CombatShip).position+Vector3(0,0,35)
 check(roam.recruits.hail(),"A nearby ship can be hailed to discuss enlistment")
 check(not roam.recruits.held_ship.is_physics_processing() and roam.pilot.ship.velocity==Vector3.ZERO,"Safe hailing holds the contact and brakes the player so the conversation cannot drift away")
 var enlisted_body: CombatShip=roam.recruits.held_ship
 var contact_offer: Dictionary=contact.offer.duplicate(true)
 response=roam.recruits.enlist(str(contact.offer.id));var space_sid:=str(response.get("ship_id",""))
 check(not response.has("error") and not space_sid.is_empty() and roam.fleet.ships.any(func(ship):return str(ship.get_meta("armada_id",""))==space_sid),"Enlisted space contacts become physical friendly fleet members immediately")
 before_cash=p.salvage
 response=LocalArmada.enlist_space(p,contact_offer)
 check(str(response.ship_id)==space_sid and p.salvage==before_cash,"Repeating a confirmed space enlistment cannot duplicate or charge it again")
 if is_instance_valid(roam.recruits.conversation):roam.recruits.conversation.dismiss()
 check(enlisted_body.is_physics_processing(),"An enlisted ship resumes AI physics after the hail ends")
 roam.pilot.ship.position=roam.army.worlds[0].position+Vector3(0,20,100)
 check(roam.can_land(0),"Neutral city ports can be landed at without conquering their world")
 check(main.land_from_roam(0),"The flight landing action enters a city")
 await frames()
 check(main.city!=null and main.parked_roam==roam and main.battle==null,"Landing parks the same ongoing space session")
 main.city.walker.position=CityWorld.PAD+Vector3(0,.2,-5);main.city.walker.velocity=Vector3.ZERO
 check(main.city.depart(),"Returning to the pad departs the city")
 await frames()
 check(main.battle==roam and main.city==null and main.battle.fleet.ships.size()==p.armada.deployed.size(),"Returning to orbit restores and synchronizes the same owned fleet")
 var path: String=main.profile_path
 main.queue_free();await frames()
 for suffix in ["",".bak",".tmp"]:
  if FileAccess.file_exists(path+suffix):DirAccess.remove_absolute(ProjectSettings.globalize_path(path+suffix))
 print("CITY_ARMADA_TEST: %d checks, %d failures"%[checks,failures]);quit(1 if failures else 0)
