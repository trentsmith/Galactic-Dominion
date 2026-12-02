extends SceneTree
var main: Node
var checks:=0
func _initialize() -> void:call_deferred("run")
func check(value: bool,message: String) -> void:
 if not value:push_error("ONLINE_CITY_FAIL: "+message);quit(1)
 else:checks+=1;print("PASS: "+message)
func frames() -> void:
 for i in range(3):await physics_frame;await process_frame
func run() -> void:
 main=load("res://scenes/main.tscn").instantiate();main.profile_path="user://city-online-fixture.json";root.add_child(main);await frames()
 var local_before: Dictionary=main.profile.to_dict()
 main.online_api.base_url=OS.get_environment("GD_API_URL")
 var reply: Dictionary=await main.online_api.sign_in("City_Walker","city-online-password")
 check(not reply.has("error"),"Real account-service login succeeds")
 await main.start_city(2,true);await frames()
 var city: CityExpedition=main.city
 check(city!=null and city.api==main.online_api and int(city.board.planet)==2,"Online city entry uses a server-issued visit and its account")
 check(city.citizens.size()==18 and city.board.offers.size()==20,"Server-generated people and stock become walkable city actors")
 var recruit: CityCitizen
 var vendor: CityCitizen
 for citizen in city.citizens:
  if recruit==null and str(citizen.person.kind)=="recruit":recruit=citizen
  if vendor==null and str(citizen.person.kind)=="vendor":vendor=citizen
 city.walker.position=recruit.position+Vector3(0,.2,2);city.walker.velocity=Vector3.ZERO;await frames();check(city.talk(),"Talking to a nearby online recruit opens the dialogue")
 var offer: Dictionary
 for entry in city.board.offers:
  if str(entry.id)==str(recruit.person.offer_id):offer=entry;break
 var cash:=int(main.online_api.account.salvage)
 var result: Dictionary=await city.purchase_offer(str(offer.id))
 var sid:=str(result.get("ship_id",""))
 check(not result.has("error") and not sid.is_empty(),"The dialogue enlists a real server-owned pilot")
 check(int(main.online_api.account.salvage)==cash-int(offer.cost) and sid in main.online_api.account.battle_fleet,"Server price, saved roster and deployment update together")
 cash=int(main.online_api.account.salvage)
 result=await city.purchase_offer(str(offer.id))
 check(not result.has("error") and str(result.ship_id)==sid and int(main.online_api.account.salvage)==cash,"Retrying the UI's receipt confirms the same ship without another charge")
 city.conversation.dismiss();await frames()
 city.walker.position=vendor.position+Vector3(0,.2,2);city.walker.velocity=Vector3.ZERO;await frames();check(city.talk(),"An online parts vendor can be approached and spoken to")
 var part: Dictionary
 for entry in city.board.offers:
  if str(entry.get("vendor_id",""))==str(vendor.person.id):part=entry;break
 cash=int(main.online_api.account.salvage)
 result=await city.purchase_offer(str(part.id))
 check(not result.has("error") and main.online_api.account.inventory.has(str(part.item)) and int(main.online_api.account.salvage)==cash-int(part.cost),"Vendor dialogue purchases a saved online fitting at the quoted price")
 check(main.profile.to_dict()==local_before,"Online city trading never copies or modifies local progression")
 city.conversation.dismiss();await frames()
 var old_visit:=str(city.board.visit_id)
 await main.start_city(0,true);await frames()
 check(str(main.city.board.visit_id)!=old_visit and int(main.city.board.planet)==0,"Another online city visit refreshes the server-issued residents and inventory")
 check(main.online_api.account.fleet_roster.any(func(ship):return str(ship.id)==sid),"Previously enlisted NPCs stay owned when the city population refreshes")
 main.queue_free();await frames()
 print("ONLINE_CITY_PASS: %d checks, real HTTP transactions and private city instance"%checks);quit(0)
