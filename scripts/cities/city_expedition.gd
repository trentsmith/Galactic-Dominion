class_name CityExpedition
extends Node3D
signal return_requested
signal armada_requested
var profile: PlayerProfile
var api: OnlineAPI
var planet:=0
var board: Dictionary={}
var landing_stats: ShipStats
var walker: CityWalker
var world: CityWorld
var citizens: Array[CityCitizen]=[]
var conversation: NPCConversation
var engaged: CityCitizen
var title: Label
var prompt: Label
var notice: Label
var sensitivity:=.0025
var inverted:=false
var pending: Dictionary={}
var paused:=false
var purchase_busy:=false
var return_label:="RETURN TO ORBIT"
var input_provider: Callable

func _ready() -> void:
 if api==null:
  if board.is_empty():board=LocalArmada.begin_visit(profile,planet)
  if landing_stats==null:landing_stats=profile.configured_stats(0)
 elif landing_stats==null:landing_stats=FleetManifest.configured_stats(api.account,0)
 world=CityWorld.new();world.planet=planet;world.visit_seed=int(board.get("seed",1));world.landing_stats=landing_stats
 for person in board.get("people",[]):
  if str(person.kind)=="vendor":world.vendor_names.append(str(person.name))
 add_child(world)
 walker=CityWalker.new();walker.position=Vector3(0,.2,55);walker.sensitivity=sensitivity;walker.inverted=inverted;add_child(walker)
 var vendor_index:=0
 for person in board.get("people",[]):
  var citizen:=CityCitizen.new();citizen.person=person;citizen.position=CityWorld.SPOTS[clampi(int(person.spot),0,CityWorld.SPOTS.size()-1)]
  if str(person.kind)=="vendor":citizen.position=Vector3((-1 if vendor_index%2==0 else 1)*28,0,-8-(vendor_index/2)*25);vendor_index+=1
  citizen.tint=Color(.3,.75,.9) if str(person.kind)=="recruit" else Color(1,.67,.3) if str(person.kind)=="vendor" else Color(.55,.6,.73)
  add_child(citizen);citizens.append(citizen)
 _build_hud()
 notice.text="Animals and sanctuary are on hold. Meet pilots and shop for randomized parts."
 if board.is_empty():notice.text="City visit could not save. Return to your ship and check saving. "+profile.save_error
 Input.mouse_mode=Input.MOUSE_MODE_CAPTURED
 print("GALACTIC_CITY_READY planet=%d citizens=%d offers=%d online=%s"%[planet,citizens.size(),board.get("offers",[]).size(),api!=null])

func _build_hud() -> void:
 var layer:=CanvasLayer.new();layer.layer=10;add_child(layer)
 var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,24)
 margin.mouse_filter=Control.MOUSE_FILTER_IGNORE;layer.add_child(margin)
 var column:=VBoxContainer.new();column.mouse_filter=Control.MOUSE_FILTER_IGNORE;margin.add_child(column)
 var top:=HBoxContainer.new();column.add_child(top)
 title=Label.new();title.add_theme_font_size_override("font_size",22);title.size_flags_horizontal=Control.SIZE_EXPAND_FILL;top.add_child(title)
 var fleet:=Button.new();fleet.text="MY ARMADA";fleet.pressed.connect(func():if not purchase_busy:armada_requested.emit());top.add_child(fleet)
 var leave:=Button.new();leave.text=return_label;leave.pressed.connect(request_departure);top.add_child(leave)
 var spacer:=Control.new();spacer.mouse_filter=Control.MOUSE_FILTER_IGNORE;spacer.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(spacer)
 prompt=Label.new();prompt.add_theme_font_size_override("font_size",19);column.add_child(prompt)
 notice=Label.new();notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;notice.custom_minimum_size.x=700;column.add_child(notice)
 var hint:=Label.new();hint.text="WASD walk · Mouse look · Shift run · Space jump · F talk · E depart at ship · Esc release/capture mouse";hint.add_theme_font_size_override("font_size",13);column.add_child(hint)

func _process(_delta: float) -> void:
 if not is_instance_valid(walker):return
 var state:=state_data()
 title.text="%s  /  %d SALVAGE  /  %d DEPLOYED"%[str(CityPeople.data().planets[planet].name).to_upper(),int(state.salvage),int(state.deployed)]
 var nearest:=nearest_citizen()
 if is_instance_valid(nearest):prompt.text="F · TALK TO "+str(nearest.person.name)
 elif walker.position.distance_to(CityWorld.PAD)<=12:prompt.text="E · RETURN TO LANDING SHIP"
 else:prompt.text="Recruitment plaza · blue markers are pilots · amber markers are parts vendors"
 if input_provider.is_valid():
  var input: Dictionary=input_provider.call()
  if bool(input.get("talk",false)):talk()
  if bool(input.get("depart",false)):depart()

func _unhandled_input(event: InputEvent) -> void:
 if event.is_action_pressed("pause"):
  if is_instance_valid(conversation):conversation.dismiss()
  else:
   paused=not paused;Input.mouse_mode=Input.MOUSE_MODE_VISIBLE if paused else Input.MOUSE_MODE_CAPTURED
  get_viewport().set_input_as_handled();return
 if Input.mouse_mode!=Input.MOUSE_MODE_CAPTURED:return
 if event.is_action_pressed("frontier_use"):talk();get_viewport().set_input_as_handled()
 elif event.is_action_pressed("surface_extract"):depart();get_viewport().set_input_as_handled()

func nearest_citizen() -> CityCitizen:
 var closest: CityCitizen
 var distance:=4.8
 for citizen in citizens:
  if not citizen.visible or citizen.departed:continue
  var next:=walker.position.distance_to(citizen.position)
  if next>=distance:continue
  var ray:=PhysicsRayQueryParameters3D.create(walker.position+Vector3.UP*1.4,citizen.position+Vector3.UP*1.4,1)
  if not get_world_3d().direct_space_state.intersect_ray(ray).is_empty():continue
  distance=next;closest=citizen
 return closest

func talk() -> bool:
 if is_instance_valid(conversation) or purchase_busy:return false
 var citizen:=nearest_citizen()
 if citizen==null:notice.text="TALK / approach a resident within 4.8m with a clear path, then press F.";return false
 engaged=citizen;citizen.engaged=true
 conversation=NPCConversation.new();conversation.person=citizen.person
 conversation.state_provider=state_data;conversation.stats_provider=vessel_stats;conversation.purchase=purchase_offer
 conversation.closed.connect(func():
  if is_instance_valid(engaged):engaged.engaged=false
  conversation=null;Input.mouse_mode=Input.MOUSE_MODE_CAPTURED)
 add_child(conversation)
 return true

func state_data() -> Dictionary:
 var count: int=api.account.get("fleet_roster",[]).size() if api!=null else profile.armada.get("roster",[]).size()
 var selected: int=api.account.get("battle_fleet",[]).size() if api!=null else profile.armada.get("deployed",[]).size()
 return {"salvage":int(api.account.get("salvage",0)) if api!=null else profile.salvage,"owned":count,"deployed":selected,"offers":board.get("offers",[]),"sold":board.get("sold",[])}

func vessel_stats(vessel: Dictionary) -> ShipStats:
 return FleetManifest.vessel_stats(api.account,vessel) if api!=null else LocalArmada.stats(profile,vessel)

func purchase_offer(offer_id: String) -> Dictionary:
 if purchase_busy:return {"error":"Wait for the current transaction."}
 if not is_instance_valid(engaged) or walker.position.distance_to(engaged.position)>5.2:return {"error":"Move closer to this contact before confirming."}
 purchase_busy=true
 var result: Dictionary
 if api==null:
  result=LocalArmada.buy(profile,str(board.visit_id),offer_id)
  board=profile.armada.current_visit
 else:
  if not pending.has(offer_id):pending[offer_id]=Crypto.new().generate_random_bytes(16).hex_encode()
  var reply:=await api.request("/city/buy",{"visit_id":board.visit_id,"offer_id":offer_id,"request_id":pending[offer_id]})
  if reply.has("error"):result={"error":str(reply.error)+(" Retry the same offer to confirm it safely." if reply.get("retryable",false) else "")}
  else:
   api.account=reply.data.profile;board=reply.data.board;result=reply.data
 if not is_inside_tree():return result
 purchase_busy=false
 if not result.has("error"):
  var enlisted:=not str(result.get("ship_id","")).is_empty()
  var text:="ENLISTED / %s · %s · NPC loss is permanent."%[str(result.get("name","Pilot")),"joined deployed fleet" if result.get("deployed",false) else "waiting in reserve"] if enlisted else "PURCHASED / schematic saved. Fit it in MY ARMADA."
  result.message=text;notice.text=text
  if enlisted and is_instance_valid(engaged):engaged.leave()
 return result

func depart() -> bool:
 if purchase_busy:notice.text="Wait for the transaction before departing.";return false
 if is_instance_valid(conversation):notice.text="Finish the conversation before departing.";return false
 if walker.position.distance_to(CityWorld.PAD)>12:notice.text="DEPART / return within 12m of your landing ship (%dm away), then press E."%int(walker.position.distance_to(CityWorld.PAD));return false
 return_requested.emit();return true

func request_departure() -> void:
 if walker.position.distance_to(CityWorld.PAD)>12:
  notice.text="Your ship is %dm away. Walk back to the lit landing pad and press E."%int(walker.position.distance_to(CityWorld.PAD));return
 depart()
