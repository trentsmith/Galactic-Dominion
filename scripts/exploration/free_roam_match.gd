class_name FreeRoamMatch
extends BattleMatch
signal encounter_won(attacker, victim, event_id)
signal ship_replaced(index: int)
signal travel_requested(index)
signal army_requested(action, argument)
signal landing_requested(index)
var landing_bot_id := ""
signal dock_requested

var cooperative:=false
var frontier: FrontierDirector
var mining: MiningField
var journey_log: JourneyRecorder
var navigation: NavigationBeacon
var pings: TeamPings
var peaceful := false
var scenic_hud := false
var war: WorldWar
var war_status: Label
var surveyed: Dictionary = {}
var army: CreatureArmy
var army_status: Label
var army_species: OptionButton
var world: FreeRoamWorld
var map_panel: PanelContainer
var info: Label
var prompt: Label
var log_label: Label
var respawns: Dictionary = {}
var encounters: Array[Dictionary] = []
var beacons: Array[Node3D] = []
var scan_progress := 0.0
var scan_index := -1
var reward_sequence := 0
var current_region := -1
var recruits: SpaceRecruitDirector

func _ready() -> void:
 battle_id = Crypto.new().generate_random_bytes(16).hex_encode()
 world = FreeRoamWorld.new()
 add_child(world)
 zone = BattleZone.new()
 add_child(zone)
 zone.visible = false
 zone.radius = 1000000000.0
 camera = Camera3D.new()
 camera.far = 30000
 camera.current = network_role != "server"
 add_child(camera)
 pilot = PlayerPilot.new()
 pilot.camera = camera
 add_child(pilot)
 fleet = FleetManager.new()
 fleet.pilot = pilot
 add_child(fleet)
 var local_manifest: Array[Dictionary]=[]
 if network_role=="offline" and profile!=null and GameFeatures.cities_enabled():local_manifest=LocalArmada.deployed(profile)
 var count := local_manifest.size() if not local_manifest.is_empty() else 3 if network_role == "offline" else 6
 for index in range(count):
  var ship := CombatShip.new()
  ship.team = 0 if network_role == "offline" or cooperative else index / 3
  ship.fleet_slot = index if not local_manifest.is_empty() else index % 3
  ship.lightweight=not local_manifest.is_empty() and index>=3;ship.set_meta("armada_lod",ship.lightweight)
  ship.stats = LocalArmada.stats(profile,local_manifest[index]) if not local_manifest.is_empty() else profile.configured_stats(index) if profile != null else preconfigured_stats[index] if preconfigured_stats.size() == 6 else CLASSES[index % 3]
  ship.callsign = "Explorer %d" % (index + 1)
  ship.position = FreeRoamWorld.CENTERS[ship.team] + Vector3((index % 3 - 1) * 35, 0, 160)
  add_child(ship)
  ships.append(ship)
  ship.targeting.selection_range = 1400
  ship.brain.roaming = true
  ship.brain.sensor_range = 1100
  ship.brain.roam_center = FreeRoamWorld.CENTERS[ship.team] + Vector3(0, 0, -800)
  if not local_manifest.is_empty():
   ship.set_meta("armada_id",str(local_manifest[index].id));ship.callsign=str(local_manifest[index].name);ship.crew_name=str(local_manifest[index].get("pilot_name","Pilot"))
  elif profile != null:
   var crew := CollectionCatalog.find(str(profile.loadouts[index].crew))
   ship.crew_name = crew.display_name if crew != null else "Unassigned"
  if ship.team == 0:
   fleet.ships.append(ship)
   if network_role == "offline": ship.eliminated.connect(fleet.on_eliminated)
  ship.eliminated.connect(_on_eliminated)
  ship.set_meta("spawn_protection", 8.0)
 fleet.switch_to(0)
 fleet.issue_command("follow")
 for region in range(FreeRoamWorld.CENTERS.size()):
  _create_encounter(region)
 if network_role == "offline":
  _create_signals()
  _create_traffic()
 else:
  pilot.set_physics_process(false)
  pilot.set_process_unhandled_input(false)
  fleet.set_process_unhandled_input(false)
  for ship in ships:
   ship.player_controlled = false
   ship.brain.command = "attack"
   if network_role == "client":
    ship.set_physics_process(false)
    ship.collision_layer = 0
    ship.collision_mask = 0
 hud = BattleHUD.new()
 hud.battle = self
 add_child(hud)
 army = CreatureArmy.new()
 army.battle = self
 add_child(army)
 war = WorldWar.new()
 war.battle = self
 _build_roam_ui()
 frontier=FrontierDirector.new();frontier.battle=self;frontier.cooperative=cooperative;add_child(frontier)
 if network_role=="offline" and profile!=null:
  var salvage:=ComponentSalvage.new();salvage.profile=profile;salvage.host=self;add_child(salvage)
 mining=MiningField.new();mining.battle=self;add_child(mining)
 journey_log=JourneyRecorder.new();journey_log.battle=self;add_child(journey_log)
 navigation=NavigationBeacon.new();navigation.battle=self;add_child(navigation)
 pings=TeamPings.new();pings.battle=self;add_child(pings)
 if network_role=="offline" and GameFeatures.cities_enabled():
  recruits=SpaceRecruitDirector.new();recruits.battle=self;add_child(recruits)
  spatial=BattleSpatialIndex.new();spatial.rebuild(ships)
 if network_role == "server":
  hud.visible = false
  map_panel.get_parent().visible = false
 else:
  Input.mouse_mode = Input.MOUSE_MODE_CAPTURED

func _create_encounter(region: int) -> void:
 var members: Array[CombatShip] = []
 for slot in range(3):
  var ship := CombatShip.new()
  ship.team = 0 if peaceful else FreeRoamWorld.FACTIONS[region]
  ship.fleet_slot = slot
  ship.stats = CollectionCatalog.SHIP_TYPES.values()[(region + slot) % 5].duplicate(true)
  ship.stats.crew_id = ["crew_nyx", "crew_kael", "crew_orith", "crew_threx"][region % 4]
  if not GameFeatures.creatures_enabled():NexusFaction.configure(ship.stats,"nexus_abyss" if region%4==3 else "",slot)
  ship.crew_name = CollectionCatalog.find(ship.stats.crew_id).display_name
  ship.callsign = ["Crimson Patrol", "Crimson Marauders", "Pelagian Wardens", "Eldritch Hunters"][region % 4] + " %d" % (slot + 1)
  ship.position = FreeRoamWorld.CENTERS[region] + Vector3(700 + slot * 35, slot * 20, -300)
  add_child(ship)
  ship.targeting.selection_range = 1400
  ship.brain.roaming = true
  ship.brain.sensor_range = 850
  ship.brain.roam_center = ship.position
  ship.brain.command = "attack"
  ship.eliminated.connect(_on_eliminated)
  ships.append(ship)
  members.append(ship)
 encounters.append({"ships": members, "region": region, "credited": false, "kills": 0, "wave": 0, "respawn": -1.0})
 if network_role != "offline": return
 var trader := CombatShip.new()
 trader.team = 0
 trader.stats = CollectionCatalog.SHIP_TYPES.support
 trader.callsign = "Civilian escort / " + FreeRoamWorld.NAMES[region]
 trader.position = FreeRoamWorld.CENTERS[region] + Vector3(-400, 120, 350)
 add_child(trader)
 trader.brain.roaming = true
 trader.brain.sensor_range = 400
 trader.brain.command = "defend"
 trader.brain.roam_center = trader.position
 trader.eliminated.connect(_on_eliminated)
 ships.append(trader)

func _create_traffic() -> void:
 # Local civilian traffic does not enlarge authoritative online snapshots.
 for region in range(FreeRoamWorld.CENTERS.size()):
  for slot in range(2):
   var trader:=CombatShip.new()
   trader.team=0
   trader.stats=CollectionCatalog.SHIP_TYPES.values()[(region+slot)%5].duplicate(true)
   trader.callsign=("Survey courier" if slot==0 else "Supply freighter")+" / "+FreeRoamWorld.NAMES[region]
   trader.position=FreeRoamWorld.CENTERS[region]+Vector3(-650+slot*180,80+slot*90,450)
   add_child(trader)
   trader.brain.roaming=true;trader.brain.sensor_range=400;trader.brain.command="defend";trader.brain.roam_center=trader.position
   trader.eliminated.connect(_on_eliminated);ships.append(trader)

func _create_signals() -> void:
 for region in range(FreeRoamWorld.CENTERS.size()):
  for slot in range(3):
   var signal_node := Node3D.new()
   signal_node.position = FreeRoamWorld.CENTERS[region] + [Vector3(-500, 120, -200), Vector3(0, -180, -800), Vector3(650, 150, 600)][slot]
   var mesh := MeshInstance3D.new()
   var shape := TorusMesh.new()
   shape.inner_radius = 6
   shape.outer_radius = 8
   mesh.mesh = shape
   signal_node.add_child(mesh)
   add_child(signal_node)
   beacons.append(signal_node)

func _build_roam_ui() -> void:
 var layer := CanvasLayer.new()
 add_child(layer)
 var column := VBoxContainer.new()
 column.position = Vector2(30, 170)
 column.mouse_filter = Control.MOUSE_FILTER_IGNORE
 layer.add_child(column)
 info = Label.new()
 info.add_theme_font_size_override("font_size", 14)
 info.custom_minimum_size.x = 400
 info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 column.add_child(info)
 prompt = Label.new()
 prompt.custom_minimum_size.x = 400
 prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 column.add_child(prompt)
 log_label = Label.new()
 log_label.text = "J / Star chart · H / Hide HUD for a scenic flight"
 log_label.custom_minimum_size.x = 400
 log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 log_label.add_theme_color_override("font_color", Color(.55,.64,.75))
 column.add_child(log_label)
 map_panel = PanelContainer.new()
 map_panel.theme = CartoonStyle.ui_theme()
 var chart_style := StyleBoxFlat.new()
 chart_style.bg_color = Color(.02, .028, .065, .98)
 chart_style.border_color = Color(.2, .55, .8)
 chart_style.set_border_width_all(1)
 chart_style.set_corner_radius_all(10)
 chart_style.content_margin_left = 10
 chart_style.content_margin_right = 10
 chart_style.content_margin_top = 10
 chart_style.content_margin_bottom = 10
 map_panel.add_theme_stylebox_override("panel", chart_style)
 map_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
 map_panel.position = (get_viewport().get_visible_rect().size - Vector2(600, 560)) / 2
 map_panel.size = Vector2(600, 560)
 layer.add_child(map_panel)
 var choices := VBoxContainer.new()
 choices.add_theme_constant_override("separation", 12)
 var chart_scroll := ScrollContainer.new()
 chart_scroll.custom_minimum_size = Vector2(580, 540)
 map_panel.add_child(chart_scroll)
 choices.size_flags_horizontal = Control.SIZE_EXPAND_FILL
 chart_scroll.add_child(choices)
 var title := Label.new()
 title.text = "FREE-ROAM STAR CHART / CONNECTED SPACE"
 title.add_theme_font_size_override("font_size", 22)
 choices.add_child(title)
 if network_role == "offline":
  var quiet := Button.new()
  quiet.text = "RESTART WITH FACTION WAR" if peaceful else "RESTART IN PEACEFUL EXPLORATION"
  quiet.pressed.connect(func():get_parent().start_free_roam(not peaceful))
  choices.add_child(quiet)
 var chart := GalaxyChart.new()
 chart.battle = self
 chart.course_requested.connect(func(region):
  if network_role == "client": travel_requested.emit(region)
  else: travel_fleet(region))
 choices.add_child(chart)
 var destinations := OptionButton.new()
 for index in range(FreeRoamWorld.CENTERS.size()):
  destinations.add_item(FreeRoamWorld.NAMES[index] + " / " + FreeRoamWorld.DESCRIPTIONS[index])
 choices.add_child(destinations)
 var warp := Button.new()
 warp.text = "WARP TO SELECTED STATION / OR CLICK A MAP DOT"
 warp.pressed.connect(func():
  if network_role == "client": travel_requested.emit(destinations.selected)
  else: travel_fleet(destinations.selected))
 choices.add_child(warp)
 war_status = Label.new()
 war_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
 war_status.custom_minimum_size.x = 550
 choices.add_child(war_status)
 if GameFeatures.wildlife_enabled():
  var bot_picker := OptionButton.new()
  bot_picker.name="LandingBotPicker"
  var available: Array[CollectibleDefinition]=[]
  if profile!=null:available=PlanetCatalog.available_bots(profile)
  if available.is_empty():available.append(CollectionCatalog.find("crew_pixlet"))
  for item in available:
   bot_picker.add_item("EXPLORER / "+item.display_name)
   bot_picker.set_item_metadata(bot_picker.item_count-1,item.id)
  landing_bot_id=str(available[0].id)
  bot_picker.item_selected.connect(func(i):landing_bot_id=str(bot_picker.get_item_metadata(i)))
  choices.add_child(bot_picker)
 if GameFeatures.wildlife_enabled() or GameFeatures.cities_enabled():
  for index in range(3):
   var land := Button.new()
   land.text = "LAND AT CITY / "+str(CityPeople.data().planets[index].name) if GameFeatures.cities_enabled() else "LAND SHIP + DEPLOY BOT / " + PlanetCatalog.WORLDS[index].display_name
   land.disabled = network_role != "offline"
   land.tooltip_text = "Approach this planet's outpost within 650m or the planet surface within 520m outside combat. Online city visits are available from the lobby." if GameFeatures.cities_enabled() else "Solo: own this world and approach its outpost within 650m or the planet within 520m of its surface, outside combat."
   land.pressed.connect(func(): landing_requested.emit(index))
   choices.add_child(land)
 var note := Label.new()
 note.text = "You can also fly directly between stations. Warp and service require\nno hostiles within 650m and no recent damage. Warp preserves health."
 choices.add_child(note)
 army_status = Label.new()
 choices.add_child(army_status)
 var close := Button.new()
 close.text = "RESUME FREE FLIGHT"
 close.pressed.connect(toggle_chart)
 choices.add_child(close)
 map_panel.visible = false

func toggle_chart() -> void:
 map_panel.visible = not map_panel.visible
 Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if map_panel.visible else Input.MOUSE_MODE_CAPTURED

func _unhandled_input(event: InputEvent) -> void:
 if recruits!=null and event.is_action_pressed("frontier_use") and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED and recruits.hail():get_viewport().set_input_as_handled();return
 if event.is_action_pressed("ping") and network_role!="server" and Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
  var kind:=0
  if event is InputEventKey:kind=2 if event.ctrl_pressed else 1 if event.shift_pressed else 0
  pings.request(kind);get_viewport().set_input_as_handled();return
 if (GameFeatures.wildlife_enabled() or GameFeatures.cities_enabled()) and event.is_action_pressed("surface_land"):
  for index in range(3):
   if can_land(index):
    get_viewport().set_input_as_handled();landing_requested.emit(index);return
  log_label.text="CITY LANDING / approach a planet or its outpost outside combat" if GameFeatures.cities_enabled() else "LANDING / approach an owned world outside combat; choose Peaceful Flight for free exploration"
  return
 if network_role == "server": return
 if event.is_action_pressed("scenic_hud"):
  scenic_hud = not scenic_hud
  hud.visible = not scenic_hud
  info.get_parent().visible = not scenic_hud
  for label in find_children("", "Label3D", true, false): label.visible = not scenic_hud
 if event.is_action_pressed("sector_map"):
  toggle_chart()
 if event.is_action_pressed("scan") and network_role == "client":
  dock_requested.emit()

func _physics_process(delta: float) -> void:
 if finished: return
 if network_role != "client":
  elapsed += delta
  if spatial!=null:
   broadphase_clock-=delta
   if broadphase_clock<=0:spatial.rebuild(ships);broadphase_clock=.1
  update_auras()
  if not peaceful: war.tick(delta)
  for vessel in ships:
   if not peaceful and vessel.alive and world.hazard_at(vessel.position): vessel.health.damage(delta * 5, null, "ion storm")
  for ship in ships:
   var protection := maxf(0, float(ship.get_meta("spawn_protection", 0)) - delta)
   ship.set_meta("spawn_protection", protection)
   if protection > 0:
    ship.health.protection = 0
  for ship in respawns.keys():
   respawns[ship] -= delta
   if respawns[ship] <= 0:
    var region := FreeRoamWorld.nearest_region(ship.position)
    ship.redeploy(FreeRoamWorld.CENTERS[region] + Vector3(ship.fleet_slot * 35, 0, 160))
    respawns.erase(ship)
    if network_role == "offline" and fleet.ships.has(ship) and not pilot.ship.alive:
     fleet.switch_to(ship.fleet_slot)
  for encounter in encounters:
   if encounter.respawn >= 0:
    encounter.respawn -= delta
    if encounter.respawn <= 0:
     for slot in range(encounter.ships.size()):
      var member: CombatShip = encounter.ships[slot]
      member.redeploy(FreeRoamWorld.CENTERS[encounter.region] + Vector3(700 + slot * 35, slot * 20, -300))
      member.brain.roam_center = member.position
     encounter.respawn = -1.0
     encounter.credited = false
     encounter.kills = 0
     encounter.wave += 1
 _update_roam_ui(delta)

func _update_roam_ui(delta: float) -> void:
 if network_role == "server" or not is_instance_valid(pilot.ship): return
 if network_role == "client" and (multiplayer.multiplayer_peer == null or multiplayer.multiplayer_peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED): return
 var ship := pilot.ship
 if is_instance_valid(army_status):
  var owner := 1 if network_role == "offline" else multiplayer.get_unique_id()
  army_status.text = "OUTPOST CONTROL / hold with ships\n"
  for outpost in army.worlds:
   army_status.text += "%s: Team %d / %d%%\n" % [outpost.name, outpost.owner + 1, int(outpost.progress / CreatureArmy.CAPTURE_SECONDS * 100)]
 if is_instance_valid(war_status): war_status.text = "PEACEFUL EXPLORATION / No raids or environmental damage" if peaceful else war.briefing()
 for index in range(3):
  if can_land(index):
   log_label.text="L: LAND AT CITY / "+str(CityPeople.data().planets[index].name) if GameFeatures.cities_enabled() else "L: LAND SHIP / "+PlanetCatalog.WORLDS[index].display_name+" / choose explorer in the landing bot picker"
   break
 var region := FreeRoamWorld.nearest_region(ship.position)
 if region != current_region:
  current_region = region
  if profile != null:
   profile.record_discovery("open.region.%d" % region, FreeRoamWorld.NAMES[region])
 var nearby: Dictionary = army.worlds[army.nearest_world(ship.position)]
 info.text = "%s  /  %dm TO STATION\n%s  /  %dm\n%s  /  FLEET OPERATIONS" % [FreeRoamWorld.NAMES[region].to_upper(), int(ship.position.distance_to(FreeRoamWorld.CENTERS[region])), nearby.name, int(ship.position.distance_to(nearby.position)), "PEACEFUL FLIGHT" if peaceful else "NEXT RAID %ds" % maxi(0, ceili(war.countdown))]
 if not ship.alive:
  prompt.text = "SHIP LOST / REDEPLOYING AT NEAREST STATION"
  return
 if ship.position.distance_to(FreeRoamWorld.CENTERS[region]) < 180:
  prompt.text = "G / DOCK: REPAIR AND REFILL YOUR FLEET" if safe_to_service(ship) else "STATION SERVICE BLOCKED / HOSTILES OR RECENT DAMAGE"
  if network_role == "offline" and Input.is_action_just_pressed("scan") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
   service_ship(ship, true)
 else:
  prompt.text = "J  Star chart · G  Survey · H  Scenic view"
  if not peaceful and world.hazard_at(ship.position): prompt.text = "ION STORM / TAKING DAMAGE / LEAVE THE GLOWING CLOUD"
  if network_role == "offline" and Input.is_action_just_pressed("scan") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
   var result := survey_landmark(1, ship)
   if not result.is_empty(): log_label.text = result
  if profile != null:
   _scan_nearby(delta)

func safe_to_service(ship: CombatShip) -> bool:
 if not ship.alive or ship.health.regen_delay > 0 or (not peaceful and world.hazard_at(ship.position)):
  return false
 for unit in army.units.values():
  if unit.team != ship.team and unit.position.distance_to(ship.position) < 350: return false
 for enemy in ships:
  if enemy.alive and enemy.team != ship.team and enemy.position.distance_to(ship.position) < 650:
   return false
 return true

func service_ship(ship: CombatShip, whole_fleet: bool = false) -> bool:
 var region := FreeRoamWorld.nearest_region(ship.position)
 if ship.position.distance_to(FreeRoamWorld.CENTERS[region]) >= 180 or not safe_to_service(ship):
  log_label.text = "Service denied: approach a station and disengage from combat."
  return false
 var serviced: Array[CombatShip] = []
 if whole_fleet:
  serviced.assign(fleet.ships)
 else:
  serviced.append(ship)
 for member in serviced:
  if member.alive and member.position.distance_to(ship.position) < 250 and safe_to_service(member):
   member.health.configure(member.stats)
   member.movement.boost_energy = member.stats.boost_capacity
 if network_role=="offline" and ship==pilot.ship and is_instance_valid(journey_log):journey_log.docked(region)
 log_label.text = "Station service complete / hull, shields and boost restored."
 return true

func travel_ship(ship: CombatShip, region: int) -> bool:
 if region < 0 or region >= FreeRoamWorld.CENTERS.size() or not safe_to_service(ship):
  log_label.text = "Warp denied: disengage from nearby enemies and wait for damage to stop."
  return false
 ship.position = FreeRoamWorld.CENTERS[region] + Vector3(ship.fleet_slot * 35, 0, 160)
 ship.velocity = Vector3.ZERO
 ship.movement.thrust = Vector3.ZERO
 ship.targeting.select(null)
 ship.brain.roam_center = FreeRoamWorld.CENTERS[region] + Vector3(0, 0, -800)
 return true

func travel_fleet(region: int) -> bool:
 if not is_instance_valid(pilot.ship) or not travel_ship(pilot.ship, region): return false
 for member in fleet.ships:
  if member != pilot.ship and member.alive:
   member.position = pilot.ship.position + Vector3((member.fleet_slot - 1) * 35, 10, 35)
   member.velocity = Vector3.ZERO
   member.targeting.select(null)
 map_panel.visible = false
 Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 log_label.text = "Arrived / " + FreeRoamWorld.NAMES[region] + ". Fly, scan signals, dock or engage ships."
 return true

func _scan_nearby(delta: float) -> void:
 var selected := -1
 for index in range(beacons.size()):
  var definition: SectorDefinition = ExplorationMatch.SECTORS[(index / 3) % 4]
  if not profile.exploration_records.has(signal_record(index)) and pilot.ship.position.distance_to(beacons[index].position) < 35:
   selected = index
   break
 if selected < 0:
  scan_progress = 0
  return
 if scan_index != selected: scan_progress = 0
 scan_index = selected
 scan_progress = scan_progress + delta if Input.is_action_pressed("scan") and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED else 0
 prompt.text = "HOLD G / SCAN SIGNAL / %d%%" % int(scan_progress / 2 * 100)
 if scan_progress >= 2:
  discover_signal(selected)
  scan_progress = 0

func discover_signal(index: int) -> bool:
 if profile == null or index < 0 or index >= beacons.size(): return false
 var definition: SectorDefinition = ExplorationMatch.SECTORS[(index / 3) % 4]
 var id := definition.rewards[index % 3]
 if not profile.record_discovery(signal_record(index), CollectionCatalog.find(id).display_name, id): return false
 log_label.text = "DISCOVERY / " + CollectionCatalog.find(id).display_name + " / Saved to your collection"
 return true

func _on_eliminated(ship: CombatShip, attacker: CombatShip) -> void:
 if network_role == "client": return
 if network_role=="offline" and is_instance_valid(frontier):frontier.record_destruction(ship,attacker)
 if network_role == "server":
  respawns[ship] = 12.0
  if is_instance_valid(attacker) and attacker.team != ship.team:
   reward_sequence += 1
   encounter_won.emit(attacker, ship, battle_id + "-" + str(reward_sequence))
  return
 if fleet.ships.has(ship):
  if GameFeatures.cities_enabled() and ship.has_meta("armada_id") and str(ship.get_meta("armada_id"))!=str(profile.armada.flagship_id):
   var sid:=str(ship.get_meta("armada_id"));var pilot_name:=ship.crew_name
   LocalArmada.lose(profile,sid,"Destroyed in free roam")
   fleet.ships.erase(ship)
   for i in range(fleet.ships.size()):fleet.ships[i].fleet_slot=i
   if pilot.ship==ship and not fleet.ships.is_empty():pilot.take_control(fleet.ships[0])
   ships.erase(ship);ship.queue_free()
   log_label.text="PERMANENT LOSS / %s and their ship are gone. New contacts will arrive in space and cities."%pilot_name
   if not profile.save_error.is_empty():log_label.text+=" SAVE FAILED / keep this session open and retry saving: "+profile.save_error
   return
  respawns[ship] = 12.0
  return
 for encounter in encounters:
  if not encounter.ships.has(ship): continue
  if encounter.respawn >= 0: return
  if is_instance_valid(attacker) and fleet.ships.has(attacker):
   encounter.credited = true
   encounter.kills += 1
  var survivors := 0
  for member in encounter.ships:
   if member.alive: survivors += 1
  if survivors == 0 and encounter.respawn < 0:
   encounter.respawn = 45.0
   if encounter.credited:
    var kills := 0
    var damage := 0.0
    for member in encounter.ships:
     for friendly in fleet.ships:
      damage += float(member.health.damage_by_attacker.get(friendly.get_instance_id(), 0))
    kills = int(encounter.kills)
    rewards = profile.settle_battle(battle_id + "-%d-%d" % [encounter.region, encounter.wave], 0, kills, damage)
    var prize := CollectionCatalog.find(str(rewards[0].id))
    log_label.text = "ENCOUNTER WON / PERMANENT SHIP: " + prize.display_name + "\n+60 salvage and 2 discovery rolls. Patrols return in 45 seconds."
  return
 # Civilian escorts return to service after destruction too.
 respawns[ship] = 30.0

func replace_pilot_ship(index: int, stats: ShipStats, callsign: String, crew_name: String, controlled: bool) -> void:
 var previous := ships[index]
 var ship := CombatShip.new()
 ship.team = previous.team
 ship.fleet_slot = previous.fleet_slot
 ship.stats = stats
 ship.callsign = callsign
 ship.crew_name = crew_name
 ship.position = FreeRoamWorld.CENTERS[ship.team] + Vector3(ship.fleet_slot * 35, 0, 160)
 add_child(ship)
 ship.targeting.selection_range = 1400
 ship.set_meta("spawn_protection", 8.0)
 ship.brain.roaming = true
 ship.brain.sensor_range = 1100
 ship.brain.roam_center = ship.position + Vector3(0, 0, -800)
 ship.brain.command = "attack"
 ship.player_controlled = controlled
 ship.eliminated.connect(_on_eliminated)
 ships[index] = ship
 var fleet_index := fleet.ships.find(previous)
 if fleet_index >= 0: fleet.ships[fleet_index] = ship
 if pilot.ship == previous: pilot.take_control(ship)
 respawns.erase(previous)
 remove_child(previous)
 previous.queue_free()
 if network_role == "client":
  ship.set_physics_process(false)
  ship.collision_layer = 0
  ship.collision_mask = 0
 ship_replaced.emit(index)

func army_action(owner: int, ship: CombatShip, action: String, argument: int = 0) -> String:
 if network_role == "client": return "Orders require the host."
 if action == "deploy": return army.deploy(owner, ship, argument)
 if army.command(owner, ship, action): return "Army order / " + action
 return "Order denied / approach a world outpost within 1600m and use a living ship."

func signal_record(index: int) -> String:
 if index < 12:
  return "%s.signal.%d" % [ExplorationMatch.SECTORS[index / 3].id, index % 3]
 return "open.region.%d.signal.%d" % [index / 3, index % 3]

func survey_landmark(owner: int, ship: CombatShip) -> String:
 if network_role == "client" or not ship.alive: return ""
 for landmark in world.landmarks:
  if ship.position.distance_to(landmark.position) > 100: continue
  var record := "%d.%d" % [owner, landmark.region]
  if surveyed.has(record): return "Landmark already surveyed this session."
  if profile != null and not profile.exploration_records.has("open.landmark.%d"%landmark.region):
   if not profile.record_discovery("open.landmark.%d" % landmark.region, landmark.name):return "SURVEY NOT SAVED / "+profile.save_error
  surveyed[record] = true
  return "SURVEY COMPLETE / " + landmark.name
 return ""

func can_land(index: int) -> bool:
 if not GameFeatures.wildlife_enabled() and not GameFeatures.cities_enabled():return false
 if network_role != "offline" or index < 0 or index >= army.worlds.size() or not is_instance_valid(pilot.ship): return false
 var ship := pilot.ship
 var region: int=[0,2,3][index]
 var planet_at: Vector3=FreeRoamWorld.CENTERS[region]+Vector3(-1000,-600,-1400)
 var near_planet:=ship.position.distance_to(planet_at)<850
 var clearance: bool=index==0 and GameFeatures.creatures_enabled() and profile!=null and profile.story.accepted and StoryCampaign.stage(profile) in [1,2]
 return ship.alive and (GameFeatures.cities_enabled() or army.worlds[index].owner == ship.team or clearance) and (ship.position.distance_to(army.worlds[index].position)<650 or near_planet) and safe_to_service(ship)

func sync_armada() -> void:
 if network_role!="offline" or profile==null or not GameFeatures.cities_enabled():return
 var manifest:=LocalArmada.deployed(profile)
 var existing: Dictionary={}
 for ship in fleet.ships:
  if ship.has_meta("armada_id"):existing[str(ship.get_meta("armada_id"))]=ship
 var origin: Vector3=pilot.ship.position if is_instance_valid(pilot.ship) else FreeRoamWorld.CENTERS[0]+Vector3(0,0,160)
 var current: Array[CombatShip]=[]
 for i in range(manifest.size()):
  var vessel: Dictionary=manifest[i];var sid:=str(vessel.id)
  var ship: CombatShip=existing.get(sid)
  if not is_instance_valid(ship):
   ship=CombatShip.new();ship.stats=LocalArmada.stats(profile,vessel);ship.team=0;ship.fleet_slot=i
   ship.lightweight=i>=3;ship.set_meta("armada_lod",ship.lightweight);ship.position=origin+Vector3((i%6-2)*25,20+(i/6)*12,65)
   ship.set_meta("armada_id",sid);add_child(ship);ships.append(ship)
   ship.eliminated.connect(fleet.on_eliminated);ship.eliminated.connect(_on_eliminated)
   ship.targeting.selection_range=1400;ship.brain.sensor_range=1100;ship.brain.roaming=true
   ship.brain.command="follow";ship.brain.leader=pilot.ship;ship.set_meta("spawn_protection",5.0)
  else:
   var hull_ratio:=ship.health.hull/ship.health.max_hull;var shield_ratio:=ship.health.shield/maxf(1,ship.health.max_shield)
   ship.stats=LocalArmada.stats(profile,vessel)
   ship.health.max_hull=ship.stats.hull;ship.health.max_shield=ship.stats.shield;ship.health.regen_rate=ship.stats.shield_regen
   ship.health.hull=hull_ratio*ship.health.max_hull;ship.health.shield=shield_ratio*ship.health.max_shield;ship.weapons.configure(ship.stats)
   ship.movement.boost_energy=minf(ship.movement.boost_energy,ship.stats.boost_capacity);ship.refresh_fitting_visuals()
  ship.callsign=str(vessel.name);ship.crew_name=str(vessel.get("pilot_name","Pilot"));ship.fleet_slot=i;current.append(ship)
 for sid in existing:
  if not str(sid) in profile.armada.deployed:
   var old: CombatShip=existing[sid]
   if pilot.ship==old:pilot.take_control(current[0])
   respawns.erase(old);ships.erase(old);old.queue_free()
 fleet.ships=current
 if spatial!=null:spatial.rebuild(ships)
