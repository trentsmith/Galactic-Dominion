class_name OnlineSession
extends Node
signal lobby_changed(data)
signal status_changed(message)
var api: OnlineAPI
var arena: BattleMatch
var server_mode := false
var members: Dictionary = {}
var slot_owners: Array[int] = [0, 0, 0, 0, 0, 0]
var fleet_commanders: Array[int] = [0, 0]
var inputs: Dictionary = {}
var metrics: Dictionary = {}
var ship_totals: Array[Vector2] = []
var roster: Array[Dictionary] = []
var match_id := ""
var server_key := ""
var match_mode := "royale"
var lease_clock := 0.0
var roam_joining_slots: Array[int] = []
var max_seconds := 480.0
var aim := Vector2.ZERO
var input_provider: Callable
var peer_id := 0
var joining := false
var starting := false
var snapshot_clock := 0.0
var army_snapshot_clock := 0.0
var send_clock := 0.0
var desired_states: Array = []
var pending_feedback: Array[Dictionary] = []
var pending_peers: Dictionary = {}
var client_lobby: Dictionary = {}
var loading_peers: Dictionary = {}
var loading_connection:=true
var contract_busy:=false
var contract_payload: Dictionary={}
var contract_retry:=0.0
var deferred_roam_leaves: Array[Dictionary]=[]
var pending_roam_ends: Array[String]=[]
var settlement_busy:=false
var settlement_retry:=0.0
var battle_result_pending: Dictionary = {}
var battle_result_busy := false
var battle_result_retry := 0.0
var fleet_projectiles: Dictionary = {}

func _ready() -> void:
 api = get_parent().online_api
 multiplayer.peer_connected.connect(_peer_connected)
 multiplayer.peer_disconnected.connect(_peer_disconnected)
 multiplayer.connected_to_server.connect(_connected)
 multiplayer.connection_failed.connect(func():
  joining = false
  status_changed.emit("Could not connect to the combat server."))
 multiplayer.server_disconnected.connect(_server_lost)

func start_server(port: int = 7777) -> Error:
 server_mode = true
 server_key = OS.get_environment("GD_SERVER_KEY")
 if server_key.is_empty():
  push_error("Use server/launch.py to start combat with its account-service key.")
  return ERR_UNAUTHORIZED
 api.base_url = OS.get_environment("GD_API_URL") if not OS.get_environment("GD_API_URL").is_empty() else "http://127.0.0.1:8080"
 var peer := ENetMultiplayerPeer.new()
 (multiplayer as SceneMultiplayer).server_relay = false
 var error := peer.create_server(port, 6, 3)
 if error != OK:
  push_error("Could not listen on combat UDP port %d" % port)
  return error
 multiplayer.multiplayer_peer = peer
 print("GALACTIC_COMBAT_READY port=%d" % port)
 return OK

func join_server(host: String, port: int = 7777) -> bool:
 if not client_lobby.is_empty():
  status_changed.emit("Leave your current lobby before joining another.")
  return false
 if api.token.is_empty() or joining:
  return false
 joining = true
 var ticket := await api.request("/ticket")
 if ticket.has("error"):
  joining = false
  status_changed.emit(str(ticket.error))
  return false
 var peer := ENetMultiplayerPeer.new()
 var error := peer.create_client(host, port, 3)
 if error != OK:
  joining = false
  status_changed.emit("Could not create multiplayer connection.")
  return false
 set_meta("ticket", str(ticket.data.ticket))
 multiplayer.multiplayer_peer = peer
 status_changed.emit("Connecting to combat server…")
 return true

func _peer_connected(id: int) -> void:
 _set_peer_timeout(id,true)
 if server_mode:
  pending_peers[id] = 0.0

func _connected() -> void:
 loading_connection=true;_set_peer_timeout(1,true)
 peer_id = multiplayer.get_unique_id()
 authenticate.rpc_id(1, str(get_meta("ticket", "")), str(ProjectSettings.get_setting("application/config/version", "0.47.0")))

@rpc("any_peer", "call_remote", "reliable")
func authenticate(ticket: String, version: String = "") -> void:
 if not server_mode:
  return
 var sender := multiplayer.get_remote_sender_id()
 if version != str(ProjectSettings.get_setting("application/config/version", "0.47.0")):
  reject.rpc_id(sender, "Different game build. Download the same version as the server.")
  multiplayer.multiplayer_peer.disconnect_peer(sender)
  return
 if not pending_peers.has(sender) or ticket.length() > 128 or starting or (is_instance_valid(arena) and not arena.finished and not arena is FreeRoamMatch):
  reject.rpc_id(sender, "The current arena is busy. Try again after its match.")
  multiplayer.multiplayer_peer.disconnect_peer(sender)
  return
 pending_peers.erase(sender)
 var reply := await api.request("/server/ticket", {"ticket": ticket}, HTTPClient.METHOD_POST, server_key)
 if not multiplayer.get_peers().has(sender):
  return
 if starting or (is_instance_valid(arena) and not arena.finished and not arena is FreeRoamMatch):
  reject.rpc_id(sender, "The arena has started. Join after the current match.")
  multiplayer.multiplayer_peer.disconnect_peer(sender)
  return
 if reply.has("error"):
  reject.rpc_id(sender, str(reply.error))
  multiplayer.multiplayer_peer.disconnect_peer(sender)
  return
 for existing in members.values():
  if existing.profile.user_id == reply.data.user_id:
   reject.rpc_id(sender, "This account is already in the lobby.")
   multiplayer.multiplayer_peer.disconnect_peer(sender)
   return
 if arena is FreeRoamMatch and not arena.finished:
  _join_running_roam(sender, reply.data)
  return
 var used_slots: Array[int] = []
 for existing in members.values():
  used_slots.append(int(existing.index))
 var index := -1
 for candidate in [0, 3, 1, 4, 2, 5]:
  if not candidate in used_slots:
   index = candidate
   break
 if index < 0:
  reject.rpc_id(sender, "Lobby is full.")
  multiplayer.multiplayer_peer.disconnect_peer(sender)
  return
 members[sender] = {"profile": reply.data, "index": index, "ready": false}
 _broadcast_lobby()

@rpc("authority", "call_remote", "reliable")
func reject(message: String) -> void:
 joining = false
 status_changed.emit(message)

func _broadcast_lobby() -> void:
 var entries: Array = []
 for id in members:
  entries.append({"peer": id, "name": members[id].profile.commander_name, "team": int(members[id].index) / 3, "slot": int(members[id].index) % 3, "ready": members[id].ready, "fleet": members[id].profile.ship_classes})
 var leader: int = members.keys()[0] if not members.is_empty() else 0
 for id in members:
  if not _connected_peer(id):
   continue
  receive_lobby.rpc_id(id, {"players": entries, "leader": leader, "active": is_instance_valid(arena) and not arena.finished})

@rpc("authority", "call_remote", "reliable")
func receive_lobby(data: Dictionary) -> void:
 joining = false
 client_lobby = data
 lobby_changed.emit(data)
 status_changed.emit("Lobby connected. Ready up; the first pilot can launch with AI filling empty slots.")

@rpc("any_peer", "call_remote", "reliable")
func ready_up(ready: bool) -> void:
 var sender := multiplayer.get_remote_sender_id()
 if server_mode and members.has(sender) and not starting and not (is_instance_valid(arena) and not arena.finished):
  members[sender].ready = ready
  _broadcast_lobby()

@rpc("any_peer", "call_remote", "reliable")
func request_start(mode: String = "royale") -> void:
 var sender := multiplayer.get_remote_sender_id()
 if not server_mode or starting or members.is_empty() or sender != members.keys()[0] or (is_instance_valid(arena) and not arena.finished):
  return
 if contract_busy or not contract_payload.is_empty() or settlement_busy or not deferred_roam_leaves.is_empty() or not pending_roam_ends.is_empty() or battle_result_busy or not battle_result_pending.is_empty():
  reject.rpc_id(sender,"Previous session rewards are still saving. Try launching again in a moment.");return
 for member in members.values():
  if not member.ready:
   reject.rpc_id(sender, "All connected pilots must be ready.")
   return
 if mode not in ["royale", "free_roam", "co_op", "fleet_duel"]: return
 if mode == "fleet_duel":
  var teams: Array[int] = []
  for member in members.values(): teams.append(int(member.index) / 3)
  if members.size() != 2 or not (0 in teams and 1 in teams):
   reject.rpc_id(sender, "Fleet Duel needs exactly two ready commanders, one on TEAM 1 and one on TEAM 2.")
   return
 match_mode = mode
 fleet_projectiles.clear()
 starting = true
 roster.clear()
 match_id = Crypto.new().generate_random_bytes(16).hex_encode()
 for member in members.values():
  roster.append({"user_id": member.profile.user_id, "team": 0 if match_mode=="co_op" else int(member.index) / 3})
 var launching_peers := members.keys()
 var reply := await api.request("/server/start", {"match_id": match_id, "roster": roster, "mode": match_mode}, HTTPClient.METHOD_POST, server_key)
 if reply.has("error"):
  starting = false
  for id in members:
   reject.rpc_id(id, str(reply.error))
  return
 if match_mode == "fleet_duel" and members.keys() != launching_peers:
  # A commander may disconnect while the account service is locking fleets.
  # Settle that match without spawning a ghost opponent or keeping locks held.
  var remaining_team := -1
  for member in members.values(): remaining_team = int(member.index) / 3
  battle_result_pending = {"payload": {"match_id": match_id, "winner": remaining_team, "metrics": {}}, "reason": "Opponent disconnected during launch", "statistics": []}
  _save_battle_result()
  starting = false
  return
 if is_instance_valid(arena):
  remove_child(arena)
  arena.queue_free()
 inputs.clear()
 metrics.clear()
 ship_totals.clear()
 fleet_commanders.assign([0, 0])
 for id in members:
  for fresh in reply.data.get("profiles", []):
   if fresh.user_id == members[id].profile.user_id: members[id].profile = fresh
  var data: Dictionary = members[id].profile
  metrics[id] = {"kills": 0.0, "damage": 0.0, "user_id": data.user_id}
  if match_mode == "fleet_duel": fleet_commanders[int(members[id].index) / 3] = id
 var stats_list: Array[ShipStats] = []
 var names: Array[String] = []
 var crew_names: Array[String] = []
 var fleet_sizes := Vector2i(3, 3)
 slot_owners.clear()
 if match_mode == "fleet_duel":
  for team in range(2):
   var id: int = fleet_commanders[team]
   var data: Dictionary = members[id].profile
   var vessels := FleetManifest.battle_vessels(data)
   fleet_sizes[team] = vessels.size()
   for slot in range(vessels.size()):
    var vessel: Dictionary = vessels[slot]
    stats_list.append(FleetManifest.vessel_stats(data, vessel))
    names.append(str(vessel.name))
    var crew := CollectionCatalog.find(str(vessel.loadout.crew))
    crew_names.append(str(vessel.get("pilot_name",crew.display_name if crew != null else "AI flight computer")))
    slot_owners.append(id if slot == 0 else 0)
    ship_totals.append(Vector2.ZERO)
 else:
  for index in range(6):
   var stats: ShipStats = BattleMatch.CLASSES[index % 3]
   var ship_name := "AI %d" % (index + 1)
   var crew_name := "AI flight computer"
   var owner := 0
   for id in members:
    if members[id].index == index:
     var data: Dictionary = members[id].profile
     stats = FleetManifest.configured_stats(data, index % 3)
     ship_name = str(data.commander_name)
     crew_name = FleetManifest.crew_name(data, index % 3)
     owner = id
   stats_list.append(stats)
   names.append(ship_name)
   crew_names.append(crew_name)
   slot_owners.append(owner)
   ship_totals.append(Vector2.ZERO)
 for id in members:_set_peer_timeout(int(id),true)
 arena = FreeRoamMatch.new() if match_mode in ["free_roam","co_op"] else BattleMatch.new()
 if arena is FreeRoamMatch:arena.cooperative=match_mode=="co_op"
 arena.name = "Arena"
 arena.network_role = "server"
 arena.fleet_duel = match_mode == "fleet_duel"
 arena.team_size = fleet_sizes.x
 arena.enemy_team_size = fleet_sizes.y
 arena.preconfigured_stats = stats_list
 arena.max_duration = max_seconds
 add_child(arena)
 while slot_owners.size() < arena.ships.size():
  slot_owners.append(0)
  ship_totals.append(Vector2.ZERO)
 if arena is FreeRoamMatch:
  arena.encounter_won.connect(_roam_encounter_won)
  arena.frontier.shared_completed.connect(_frontier_completed)
  arena.ship_replaced.connect(func(index):arena.ships[index].health.damaged.connect(_queue_feedback.bind(index)))
 for index in range(stats_list.size()):
  arena.ships[index].callsign = names[index]
  arena.ships[index].crew_name = crew_names[index]
  arena.ships[index].player_controlled = slot_owners[index] != 0
  if match_mode == "fleet_duel":
   var team: int=arena.ships[index].team
   var data: Dictionary=members[fleet_commanders[team]].profile
   var manifest:=FleetManifest.battle_vessels(data)
   var slot:=index if team==0 else index-fleet_sizes.x
   arena.ships[index].set_meta("roster_id",str(manifest[slot].id))
   arena.ships[index].set_meta("roster_user",str(data.user_id))
 pending_feedback.clear()
 for index in range(arena.ships.size()):
  arena.ships[index].health.damaged.connect(_queue_feedback.bind(index))
 for ship in arena.ships:
  ship.brain.command = "attack"
 arena.ended.connect(_server_finished)
 arena.set_physics_process(false)
 for ship in arena.ships:
  ship.set_physics_process(false)
 loading_peers.clear()
 for id in members:
  loading_peers[id] = 0.0
 var serialized: Array = []
 for stats in stats_list:
  var entry := {}
  for property in stats.get_property_list():
   if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
    entry[property.name] = stats.get(property.name)
  serialized.append(entry)
 for id in members:
  if _connected_peer(id):
   begin_match.rpc_id(id, serialized, names, slot_owners, crew_names, match_mode, fleet_sizes)
 starting = false

@rpc("authority", "call_remote", "reliable")
func begin_match(serialized: Array, names: Array, owners: Array, crew_names: Array, mode: String = "royale", fleet_sizes: Vector2i = Vector2i(3, 3)) -> void:
 loading_connection=true;_set_peer_timeout(1,true)
 if server_mode or serialized.size() != fleet_sizes.x + fleet_sizes.y or mini(fleet_sizes.x, fleet_sizes.y) < 1 or maxi(fleet_sizes.x, fleet_sizes.y) > 50:
  return
 var host := get_parent()
 if is_instance_valid(host.menu):
  host.menu.queue_free()
 if is_instance_valid(arena):
  remove_child(arena)
  arena.queue_free()
 match_mode = mode
 arena = FreeRoamMatch.new() if mode in ["free_roam","co_op"] else BattleMatch.new()
 if arena is FreeRoamMatch:arena.cooperative=match_mode=="co_op"
 arena.name = "Arena"
 arena.network_role = "client"
 arena.fleet_duel = mode == "fleet_duel"
 arena.team_size = fleet_sizes.x
 arena.enemy_team_size = fleet_sizes.y
 desired_states.clear()
 for entry in serialized:
  var stats := ShipStats.new()
  for key in entry:
   stats.set(key, entry[key])
  arena.preconfigured_stats.append(stats)
 add_child(arena)
 host.battle = arena
 if arena is FreeRoamMatch:
  arena.travel_requested.connect(func(index): ship_event.rpc_id(1, "warp", index))
  arena.army_requested.connect(func(action, argument): ship_event.rpc_id(1, "army_" + action, argument))
  arena.dock_requested.connect(func(): ship_event.rpc_id(1, "dock"))
 slot_owners.clear()
 for owner in owners:
  slot_owners.append(int(owner))
 for index in range(serialized.size()):
  arena.ships[index].callsign = str(names[index])
  arena.ships[index].crew_name = str(crew_names[index])
 _choose_client_ship()
 arena.fleet.current_command = "attack"
 aim = Vector2.ZERO
 Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 status_changed.emit("Fleet Duel · F1–F3 lead ships · [ / ] cycle fleet · 1–5 command wingmates" if mode == "fleet_duel" else "Online free-roam running" if match_mode in ["free_roam","co_op"] else "Online match running")
 match_loaded.rpc_id(1)

func _choose_client_ship() -> void:
 for index in range(mini(arena.ships.size(), slot_owners.size())):
  if slot_owners[index] == peer_id:
   if is_instance_valid(arena.pilot.ship): arena.pilot.ship.demote_visual()
   arena.ships[index].promote_visual()
   arena.pilot.take_control(arena.ships[index])
   arena.fleet.ships.clear()
   var team := arena.ships[index].team
   for ship in arena.ships:
    if ship.team == team:
     arena.fleet.ships.append(ship)
   return

func _controlled_index(id: int) -> int:
 return slot_owners.find(id)

func fleet_span(index: int) -> Vector2i:
 if match_mode == "fleet_duel" and is_instance_valid(arena):
  return Vector2i(0, arena.team_size) if index < arena.team_size else Vector2i(arena.team_size, arena.ships.size())
 return Vector2i((index / 3) * 3, (index / 3) * 3 + 3)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func send_input(thrust: Vector3, steering: Vector2, roll: float, boost: bool, laser: bool) -> void:
 if not server_mode or not is_instance_valid(arena) or arena.finished:
  return
 var sender := multiplayer.get_remote_sender_id()
 if _controlled_index(sender) < 0 or not thrust.is_finite() or not steering.is_finite() or not is_finite(roll):
  return
 inputs[sender] = {"thrust": thrust.limit_length(), "steering": steering.limit_length(0.8), "roll": clampf(roll, -1, 1), "boost": boost, "laser": laser, "age": 0.0}

@rpc("any_peer", "call_remote", "reliable")
func ship_event(action: String, argument: int = 0) -> void:
 if not server_mode or not is_instance_valid(arena) or arena.finished:
  return
 var sender := multiplayer.get_remote_sender_id()
 var index := _controlled_index(sender)
 if index < 0:
  return
 var ship := arena.ships[index]
 if action in ["switch", "cycle"]:
  var span := fleet_span(index)
  var requested := span.x + argument
  if action == "cycle":
   requested = index
   for offset in range(1, span.y - span.x + 1):
    var candidate := span.x + posmod(index - span.x + offset * (1 if argument >= 0 else -1), span.y - span.x)
    if arena.ships[candidate].alive and slot_owners[candidate] in [0, sender]:
     requested = candidate
     break
  if requested < span.x or requested >= span.y: return
  if slot_owners[requested] != 0 and slot_owners[requested] != sender or not arena.ships[requested].alive:
   return
  slot_owners[index] = 0
  ship.player_controlled = false
  slot_owners[requested] = sender
  arena.ships[requested].player_controlled = true
  inputs.erase(sender)
 elif ship.alive:
  if arena is FreeRoamMatch:
   if action=="ping":
    arena.pings.add_ping(sender,ship,argument);return
   if action=="frontier_start":
    if match_mode=="co_op" and sender==members.keys()[0] and argument in range(3):
     arena.frontier.start_shared(["rescue","repair","escort"][argument],ship)
    return
   if action=="frontier_use":
    if match_mode=="co_op":arena.frontier.request_use(index)
    return
   if action.begins_with("army_"):
    army_notice.rpc_id(sender, arena.army_action(sender, ship, action.trim_prefix("army_"), argument))
    return
   if action == "warp":
    var moved: bool = arena.travel_ship(ship, argument)
    roam_notice.rpc_id(sender, "Arrived / " + FreeRoamWorld.NAMES[argument] if moved else "Warp denied: leave combat before travelling.")
    return
   if action == "dock":
    var survey: String = arena.survey_landmark(sender, ship)
    if not survey.is_empty():
     army_notice.rpc_id(sender, survey)
     return
    var serviced: bool = arena.service_ship(ship)
    roam_notice.rpc_id(sender, "Station service complete." if serviced else "Service denied: approach a station outside combat.")
    return
  match action:
   "target": ship.targeting.cycle()
   "missile":
    if not ship.weapons.fire(true):
     combat_notice.rpc_id(sender,ship.weapons.missile_refusal())
   "ability": ship.activate_ability()
   "command":
    var commands := ["follow", "attack", "defend", "regroup", "retreat"]
    if argument < 0 or argument >= commands.size():
     return
    for ally in arena.ships:
     if ally.team == ship.team and not ally.player_controlled:
      ally.brain.command = commands[argument]
      ally.brain.leader = ship
      ally.brain.commanded_target = ship.targeting.target

func _unhandled_input(event: InputEvent) -> void:
 if server_mode or not is_instance_valid(arena) or arena.finished:
  return
 if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
  aim = (aim + event.relative * get_parent().sensitivity).limit_length(0.8)
 for index in range(3):
  if event.is_action_pressed("ship_%d" % (index + 1)):
   ship_event.rpc_id(1, "switch", index)
 if match_mode == "fleet_duel":
  if event.is_action_pressed("fleet_next"): ship_event.rpc_id(1, "cycle", 1)
  elif event.is_action_pressed("fleet_previous"): ship_event.rpc_id(1, "cycle", -1)
 for index in range(5):
  if event.is_action_pressed("command_%d" % (index + 1)):
   arena.fleet.current_command = ["follow", "attack", "defend", "regroup", "retreat"][index]
   ship_event.rpc_id(1, "command", index)
 for action in ["target", "missile", "ability"]:
  if event.is_action_pressed(action):
   ship_event.rpc_id(1, action)

func _physics_process(delta: float) -> void:
 if server_mode:
  battle_result_retry = maxf(0, battle_result_retry - delta)
  if not battle_result_pending.is_empty() and not battle_result_busy and battle_result_retry <= 0: _save_battle_result()
  contract_retry=maxf(0,contract_retry-delta);settlement_retry=maxf(0,settlement_retry-delta)
  if not contract_payload.is_empty() and not contract_busy and contract_retry<=0:_save_frontier_contract()
  if contract_payload.is_empty() and not contract_busy and not settlement_busy and settlement_retry<=0 and (not deferred_roam_leaves.is_empty() or not pending_roam_ends.is_empty()):_flush_roam_departures()
  for id in pending_peers.keys():
   pending_peers[id] += delta
   if pending_peers[id] > 15:
    pending_peers.erase(id)
    multiplayer.multiplayer_peer.disconnect_peer(id)
  if not is_instance_valid(arena) or arena.finished:
   return
  if not loading_peers.is_empty():
   for id in loading_peers.keys():
    loading_peers[id] += delta
    if loading_peers[id] > 60:
     loading_peers.erase(id)
     multiplayer.multiplayer_peer.disconnect_peer(id)
   _start_if_loaded()
   return
  for id in members:
   var index := _controlled_index(id)
   if index < 0:
    continue
   var ship := arena.ships[index]
   if arena is FreeRoamMatch:
    for troop in arena.army.units.values():
     if troop.owner == id and troop.order == "follow": troop.leader = index
   if not ship.alive:
    var span := fleet_span(index)
    for candidate in range(span.x, span.y):
     if arena.ships[candidate].alive and slot_owners[candidate] == 0:
      slot_owners[index] = 0
      slot_owners[candidate] = id
      arena.ships[candidate].player_controlled = true
      break
    continue
   var input: Dictionary = inputs.get(id, {"thrust": Vector3.ZERO, "steering": Vector2.ZERO, "roll": 0.0, "boost": false, "laser": false, "age": 1.0})
   input.age += delta
   var active: bool = input.age < 0.3
   ship.movement.thrust = input.thrust if active else Vector3.ZERO
   ship.movement.boost_requested = input.boost and active
   if active:
    ship.rotate_object_local(Vector3.UP, -input.steering.x * ship.stats.turn_speed * delta)
    ship.rotate_object_local(Vector3.RIGHT, -input.steering.y * ship.stats.turn_speed * delta)
    ship.rotate_object_local(Vector3.FORWARD, input.roll * 1.8 * delta)
    ship.basis = ship.basis.orthonormalized()
    if input.laser:
     ship.weapons.fire()
  if match_mode in ["free_roam","co_op"]:
   lease_clock += delta
   if lease_clock >= 60:
    lease_clock = 0
    _renew_roam_lease()
  army_snapshot_clock += delta
  snapshot_clock += delta
  if snapshot_clock >= 1.0 / 15.0:
   snapshot_clock = 0
   _collect_metrics()
   var states: Array = []
   for index in range(arena.ships.size()):
    var ship := arena.ships[index]
    var owner := slot_owners[index]
    states.append({"position": ship.position, "rotation": ship.basis.get_rotation_quaternion(), "velocity": ship.velocity, "hull": ship.health.hull, "shield": ship.health.shield, "boost": ship.movement.boost_energy, "boosting": ship.movement.boost_active, "boost_recovering":ship.movement.boost_recovering, "alive": ship.alive, "laser": ship.weapons.laser_remaining, "missile": ship.weapons.missile_remaining, "ability": ship.ability_remaining, "recharge": ship.ability_cooldown, "target": arena.ships.find(ship.targeting.target), "lock": ship.targeting.lock_time, "lock_reason":ship.targeting.lock_reason if owner!=0 else "", "flash": ship.muzzle_flash, "taken":Vector3(ship.health.shield_damage,ship.health.hull_damage,ship.health.environment_damage)})
   var bullets: Array = []
   for child in arena.get_children():
    if child is SpaceProjectile:
     var bullet:={"id":child.get_instance_id(),"position":child.position,"direction":child.direction,"team":child.team,"missile":child.spec.tracking,"companion":child.companion_shot,"color":child.projectile_color,"style":child.spec.impact_style,"target":arena.ships.find(child.target)}
     if child.spec.tracking or match_mode == "fleet_duel":bullet.speed=child.spec.speed
     bullets.append(bullet)
   for id in members:
    if _connected_peer(id):
     if arena is FreeRoamMatch and army_snapshot_clock >= 0.2:
      receive_army.rpc_id(id, arena.army.snapshot())
      receive_frontier.rpc_id(id,arena.frontier.snapshot())
      var controlled:=_controlled_index(id)
      if controlled>=0:receive_pings.rpc_id(id,arena.pings.snapshot(arena.ships[controlled].team))
     if match_mode == "fleet_duel":
      _send_fleet_snapshot(id, states, bullets)
      var controlled := _controlled_index(id)
      var relevant := pending_feedback.filter(func(event): return int(event.victim) == controlled or int(event.attacker) == controlled)
      for offset in range(0, relevant.size(), 2): receive_feedback.rpc_id(id, relevant.slice(offset, offset + 2))
     else:
      receive_snapshot.rpc_id(id, states, slot_owners, arena.elapsed, arena.zone.radius, bullets)
      if not pending_feedback.is_empty():receive_feedback.rpc_id(id,pending_feedback)
   pending_feedback.clear()
   if army_snapshot_clock >= 0.2: army_snapshot_clock = 0.0
 else:
  if not is_instance_valid(arena) or arena.finished:
   return
  if match_mode == "fleet_duel":
   for id in fleet_projectiles.keys():
    var mesh: MeshInstance3D = fleet_projectiles[id]
    if not is_instance_valid(mesh) or Time.get_ticks_msec() - int(mesh.get_meta("seen_at", 0)) > 300:
     if is_instance_valid(mesh): mesh.queue_free()
     fleet_projectiles.erase(id)
    else: mesh.position += (mesh.get_meta("flight_velocity") as Vector3) * delta
  for index in range(mini(arena.ships.size(), desired_states.size())):
   var ship := arena.ships[index]
   var state: Dictionary = desired_states[index]
   if state.is_empty(): continue
   ship.position = state.position if ship.position.distance_to(state.position) > 1000 else ship.position.lerp(state.position, minf(1, delta * 18))
   ship.basis = ship.basis.slerp(Basis(state.rotation), minf(1, delta * 18)).orthonormalized()
  arena.pilot.update_camera(delta)
  aim = aim.move_toward(Vector2.ZERO, delta * 0.75)
  if Input.mouse_mode==Input.MOUSE_MODE_CAPTURED:
   aim=(aim+FlightPreferences.look()*delta*1.6).limit_length(.8)
  send_clock += delta
  if send_clock >= 1.0 / 30.0:
   send_clock = 0
   var captured := Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
   if captured and match_mode=="co_op" and Input.is_action_pressed("frontier_use"):ship_event.rpc_id(1,"frontier_use")
   var thrust := Vector3(Input.get_axis("strafe_left", "strafe_right"), Input.get_axis("down", "up"), Input.get_axis("forward", "reverse")) if captured else Vector3.ZERO
   var steering := aim * Vector2(1, -1 if get_parent().inverted else 1) if captured else Vector2.ZERO
   if input_provider.is_valid():
    var supplied: Dictionary = input_provider.call()
    if match_mode=="co_op" and bool(supplied.get("frontier_use",false)):ship_event.rpc_id(1,"frontier_use")
    send_input.rpc_id(1, supplied.thrust, supplied.steering, supplied.roll, supplied.boost, supplied.laser)
   else:
    send_input.rpc_id(1, thrust, steering, Input.get_axis("roll_left", "roll_right") if captured else 0.0, captured and Input.is_action_pressed("boost"), captured and Input.is_action_pressed("laser"))

func _send_fleet_snapshot(id: int, states: Array, bullets: Array) -> void:
 var controls := PackedInt32Array()
 for commander in fleet_commanders:
  controls.append(commander)
  controls.append(_controlled_index(commander))
 var controlled := _controlled_index(id)
 var reason := arena.ships[controlled].targeting.lock_reason if controlled >= 0 else ""
 for start in range(0, states.size(), FleetSnapshotCodec.CHUNK_SHIPS):
  receive_fleet_snapshot.rpc_id(id, start, FleetSnapshotCodec.encode_states(states, start, FleetSnapshotCodec.CHUNK_SHIPS), controls, arena.elapsed, arena.zone.radius, reason)
 if controlled < 0: return
 var at := arena.ships[controlled].position
 # Keep every nearby/incoming missile, then the nearest visible laser rounds.
 var nearby := bullets.filter(func(b): return b.position.distance_squared_to(at) < 1440000 or int(b.target) == controlled)
 nearby.sort_custom(func(a, b):
  if bool(a.missile) != bool(b.missile): return bool(a.missile)
  return a.position.distance_squared_to(at) < b.position.distance_squared_to(at))
 nearby = nearby.slice(0, 192)
 for start in range(0, nearby.size(), FleetSnapshotCodec.CHUNK_BULLETS):
  var chunk := nearby.slice(start, start + FleetSnapshotCodec.CHUNK_BULLETS)
  var ids := PackedInt64Array()
  for bullet in chunk: ids.append(int(bullet.id))
  receive_fleet_projectiles.rpc_id(id, ids, FleetSnapshotCodec.encode_bullets(chunk))

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func receive_fleet_snapshot(start: int, packed: PackedFloat32Array, controls: PackedInt32Array, elapsed: float, radius: float, lock_reason: String) -> void:
 if not is_instance_valid(arena) or not arena.fleet_duel or arena.finished: return
 var states := FleetSnapshotCodec.decode_states(packed)
 if start < 0 or start + states.size() > arena.ships.size() or controls.size() != 4: return
 if loading_connection:
  _set_peer_timeout(1,false); loading_connection = false
 if desired_states.size() != arena.ships.size():
  desired_states.resize(arena.ships.size())
  for i in range(desired_states.size()): desired_states[i] = {}
 var old_index := _controlled_index(peer_id)
 slot_owners.fill(0)
 for offset in [0, 2]:
  var index := controls[offset+1]
  if index >= 0 and index < slot_owners.size(): slot_owners[index] = controls[offset]
 if _controlled_index(peer_id) != old_index: _choose_client_ship()
 arena.elapsed = elapsed
 arena.zone.radius = radius
 for ring in arena.zone.rings: ring.scale = Vector3.ONE * radius
 for offset in range(states.size()):
  var index := start + offset
  var state: Dictionary = states[offset]
  state["lock_reason"] = lock_reason if slot_owners[index] == peer_id else ""
  desired_states[index] = state
  _apply_ship_state(index, state, radius)

@rpc("authority", "call_remote", "unreliable_ordered", 1)
func receive_fleet_projectiles(ids: PackedInt64Array, packed: PackedFloat32Array) -> void:
 if not is_instance_valid(arena) or not arena.fleet_duel or arena.finished: return
 var bullets := FleetSnapshotCodec.decode_bullets(packed)
 if ids.size() != bullets.size(): return
 for index in range(ids.size()):
  var bullet: Dictionary = bullets[index]
  var mesh: MeshInstance3D = fleet_projectiles.get(ids[index])
  if not is_instance_valid(mesh):
   mesh = _projectile_mesh(bullet)
   fleet_projectiles[ids[index]] = mesh
  mesh.position = bullet.position
  mesh.set_meta("flight_velocity", (bullet.direction as Vector3) * float(bullet.speed))
  mesh.set_meta("seen_at", Time.get_ticks_msec())

@rpc("authority", "call_remote", "reliable", 2)
func receive_snapshot(states: Array, owners: Array, elapsed: float, radius: float, bullets: Array) -> void:
 if loading_connection:
  _set_peer_timeout(1,false);loading_connection=false
 if not is_instance_valid(arena) or states.size() != arena.ships.size() or owners.size() != arena.ships.size():
  return
 desired_states = states
 var old_index := _controlled_index(peer_id)
 slot_owners.clear()
 for owner in owners:
  slot_owners.append(int(owner))
 if _controlled_index(peer_id) != old_index:
  _choose_client_ship()
 arena.elapsed = elapsed
 arena.zone.radius = radius
 for ring in arena.zone.rings:
  ring.scale = Vector3.ONE * radius
 for index in range(arena.ships.size()):
  _apply_ship_state(index, states[index], radius)
 # Render server-owned projectiles; clients never apply damage.
 for child in arena.get_children():
  if child.has_meta("network_projectile"):
   child.queue_free()
 for bullet in bullets: _projectile_mesh(bullet)

func _apply_ship_state(index: int, state: Dictionary, radius: float) -> void:
 var ship := arena.ships[index]
 if ship.alive and not state.alive:
  SpaceEffects.burst(arena, ship.position, Color(1, 0.5, 0.2), 12)
 ship.alive = state.alive
 ship.visible = state.alive
 if state.alive and (state.shield < ship.health.shield or state.hull < ship.health.hull):
  SpaceEffects.burst(arena, ship.position, Color(0.15, 0.7, 1) if state.shield < ship.health.shield else Color(1, 0.45, 0.1), 4 if state.shield < ship.health.shield else 1.8)
 if ship == arena.pilot.ship:
  if state.missile > ship.weapons.missile_remaining + .1:
   SpaceAudio.play("missile")
  elif state.flash > 0 and not ship.muzzle_mesh.visible:
   SpaceAudio.play("laser")
 var taken: Vector3 = state.get("taken",Vector3.ZERO)
 ship.health.shield_damage = taken.x
 ship.health.hull_damage = taken.y
 ship.health.environment_damage = taken.z
 ship.health.damage_received = taken.x+taken.y
 ship.health.hull = state.hull
 ship.health.shield = state.shield
 ship.velocity = state.velocity
 ship.movement.boost_energy = state.boost
 ship.movement.boost_requested = state.boosting
 ship.movement.boost_active=state.boosting
 ship.movement.boost_recovering=bool(state.get("boost_recovering",false))
 ship.health.dead = not state.alive
 ship.weapons.laser_remaining = state.laser
 ship.weapons.missile_remaining = state.missile
 ship.ability_remaining = state.ability
 ship.ability_cooldown = state.recharge
 ship.targeting.target = arena.ships[int(state.target)] if state.target >= 0 else null
 ship.targeting.lock_time = state.lock
 ship.targeting.lock_reason=str(state.get("lock_reason",""))
 ship.muzzle_mesh.visible = state.flash > 0
 ship.shield_mesh.visible = state.ability > 0 and ship.stats.ability == "aegis"
 ship.outside_time = 1.0 if ship.position.length() > radius else 0.0

func _projectile_mesh(bullet: Dictionary) -> MeshInstance3D:
 var mesh := MeshInstance3D.new()
 mesh.set_meta("network_projectile", true)
 mesh.set_meta("companion", bullet.get("companion", false))
 mesh.set_meta("incoming_target",int(bullet.get("target",-1)))
 mesh.set_meta("missile",bool(bullet.missile))
 mesh.set_meta("team",int(bullet.team))
 mesh.set_meta("flight_velocity",(bullet.direction as Vector3)*float(bullet.get("speed",125.0)))
 var shape := SphereMesh.new()
 shape.radius = 0.28 if bullet.get("companion", false) else 0.32 if bullet.missile else 0.18
 shape.height = shape.radius * 2
 mesh.mesh = shape
 var material := StandardMaterial3D.new()
 material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
 material.albedo_color = bullet.color if bullet.get("color", Color.TRANSPARENT).a > 0 else Color(1, 0.7, 0.2) if bullet.missile else Color(0.2, 0.8, 1) if bullet.team == 0 else Color(1, 0.3, 0.2)
 mesh.material_override = material
 arena.add_child(mesh)
 mesh.position = bullet.position
 FleetCompanionArt.attack(mesh,str(bullet.get("style","")))
 return mesh


func _collect_metrics() -> void:
 if not is_instance_valid(arena): return
 for index in range(mini(arena.ships.size(), ship_totals.size())):
  var ship := arena.ships[index]
  var owner: int = fleet_commanders[arena.ships[index].team] if match_mode == "fleet_duel" else slot_owners[index]
  var totals := Vector2(ship.kills, ship.damage_dealt)
  if metrics.has(owner):
   metrics[owner].kills += maxf(0, totals.x - ship_totals[index].x)
   metrics[owner].damage += maxf(0, totals.y - ship_totals[index].y)
  ship_totals[index] = totals

func _server_finished(winner: int, reason: String) -> void:
 if match_mode in ["free_roam","co_op"]:
  if not match_id in pending_roam_ends:pending_roam_ends.append(match_id)
  _flush_roam_departures()
  return
 _collect_metrics() # Includes the final blow between snapshot ticks.
 var results := {}
 for entry in roster:
  results[entry.user_id] = {"kills": 0, "damage": 0.0}
  for id in metrics:
   if metrics[id].user_id == entry.user_id:
    results[entry.user_id] = metrics[id]
  if match_mode=="fleet_duel":
   var lost: Array[String]=[]
   for ship in arena.ships:
    if not ship.alive and str(ship.get_meta("roster_user",""))==str(entry.user_id):lost.append(str(ship.get_meta("roster_id","")))
   results[entry.user_id]["destroyed_ships"]=lost
 var statistics: Array = []
 for ship in arena.ships:
  statistics.append({"kills": ship.kills, "damage": ship.damage_dealt, "shots": ship.shots, "hits": ship.hits,"taken":Vector3(ship.health.shield_damage,ship.health.hull_damage,ship.health.environment_damage),"history":ship.health.damage_history,"alive":ship.alive,"hull":ship.health.hull,"shield":ship.health.shield})
 battle_result_pending = {"payload": {"match_id": match_id, "winner": winner, "metrics": results}, "reason": reason, "statistics": statistics}
 _save_battle_result()

func _save_battle_result() -> void:
 if battle_result_busy or battle_result_pending.is_empty(): return
 battle_result_busy = true
 var entry := battle_result_pending.duplicate(true)
 var reply := await api.request("/server/finish", entry.payload, HTTPClient.METHOD_POST, server_key)
 battle_result_busy = false
 if reply.has("error"):
  battle_result_retry = 2.0
  _deliver_battle_result(entry, str(entry.reason) + " · Rewards pending; host is retrying", {})
  return
 battle_result_pending.clear()
 _deliver_battle_result(entry, str(entry.reason) + " · Online rewards saved", reply.data)
 for member in members.values(): member.ready = false
 _broadcast_lobby()

func _deliver_battle_result(entry: Dictionary, message: String, saved: Dictionary) -> void:
 for id in members:
  if _connected_peer(id):
   var personal_message := message
   var prizes: Dictionary = saved.get("victory_ships", {})
   var prize := CollectionCatalog.find(str(prizes.get(members[id].profile.user_id, "")))
   if prize != null:
    personal_message += "\nPERMANENT VICTORY SHIP: " + prize.display_name + " — available in Online Fleet / Marketplace"
   receive_result.rpc_id(id, int(entry.payload.winner), personal_message, entry.statistics)

@rpc("authority", "call_remote", "reliable")
func receive_result(winner: int, reason: String, statistics: Array) -> void:
 if is_instance_valid(arena):
  for index in range(mini(arena.ships.size(), statistics.size())):
   arena.ships[index].kills = int(statistics[index].kills)
   arena.ships[index].damage_dealt = float(statistics[index].damage)
   arena.ships[index].shots = int(statistics[index].shots)
   arena.ships[index].hits = int(statistics[index].hits)
   var taken: Vector3 = statistics[index].get("taken",Vector3.ZERO)
   arena.ships[index].health.shield_damage = taken.x
   arena.ships[index].health.hull_damage = taken.y
   arena.ships[index].health.environment_damage = taken.z
   arena.ships[index].health.damage_history.assign(statistics[index].get("history",[]))
   arena.ships[index].alive = bool(statistics[index].get("alive",arena.ships[index].alive))
   arena.ships[index].health.hull = float(statistics[index].get("hull",arena.ships[index].health.hull))
   arena.ships[index].health.shield = float(statistics[index].get("shield",arena.ships[index].health.shield))
   arena.ships[index].health.dead = not arena.ships[index].alive
   arena.ships[index].visible = arena.ships[index].alive
  if arena.finished:
   arena.end_reason = reason
   arena.hud.show_results()
  else: arena.finish(winner, reason)
 await api.refresh()

func _peer_disconnected(id: int) -> void:
 if not server_mode:
  return
 pending_peers.erase(id)
 if match_mode in ["free_roam","co_op"] and members.has(id):
  _leave_roam_account(str(members[id].profile.user_id))
 if arena is FreeRoamMatch:
  arena.army.remove_owner(id)
  arena.pings.forget_owner(id)
 members.erase(id)
 inputs.erase(id)
 loading_peers.erase(id)
 _start_if_loaded()
 var index := _controlled_index(id)
 if index >= 0:
  slot_owners[index] = 0
  if is_instance_valid(arena):
   arena.ships[index].player_controlled = false
   arena.ships[index].movement.boost_requested = false
 if match_mode == "fleet_duel" and id in fleet_commanders and is_instance_valid(arena) and not arena.finished:
  arena.finish(1 - fleet_commanders.find(id), "Opponent disconnected · fleet duel forfeited")
 if members.is_empty() and is_instance_valid(arena) and not arena.finished:
  arena.finish(-1, "All pilots disconnected")
 if not is_instance_valid(arena) or arena.finished:
  _broadcast_lobby()

func _server_lost() -> void:
 joining = false
 if not server_mode:
  status_changed.emit("Combat server disconnected. Return to the online menu to reconnect.")
  if is_instance_valid(arena) and not arena.finished:
   arena.finish(-1, "Combat server disconnected")

func disconnect_session() -> void:
 if server_mode:
  return
 joining = false
 arena = null
 desired_states.clear()
 fleet_projectiles.clear()
 client_lobby.clear()
 var old_peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
 if old_peer != null and old_peer.get_connection_status() == MultiplayerPeer.CONNECTION_CONNECTED:
  old_peer.disconnect_peer(1)
  await get_tree().create_timer(0.5).timeout
  old_peer.close()
  if multiplayer.multiplayer_peer == old_peer:
   multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
 elif old_peer != null:
  old_peer.close()
  multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()

func return_to_menu() -> void:
 disconnect_session()
 get_parent().return_to_menu()

func start_battle(_team_size: int = 3) -> void:
 disconnect_session()
 get_parent().return_to_menu()
 get_parent().show_online()

func _connected_peer(id: int) -> bool:
 if not id in multiplayer.get_peers():
  return false
 var packet_peer := (multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
 return packet_peer != null and packet_peer.get_state() == ENetPacketPeer.STATE_CONNECTED

@rpc("any_peer", "call_remote", "reliable")
func match_loaded() -> void:
 if not server_mode:
  return
 var sender := multiplayer.get_remote_sender_id()
 loading_peers.erase(sender)
 _start_if_loaded()

func _start_if_loaded() -> void:
 if server_mode and loading_peers.is_empty() and is_instance_valid(arena) and not arena.finished:
  for id in members:_set_peer_timeout(int(id),false)
  arena.set_physics_process(true)
  for ship in arena.ships:
   ship.set_physics_process(true)

@rpc("any_peer", "call_remote", "reliable")
func choose_team(team: int) -> void:
 var sender := multiplayer.get_remote_sender_id()
 if not server_mode or not members.has(sender) or team not in [0, 1] or starting or (is_instance_valid(arena) and not arena.finished):
  return
 var used: Array[int] = []
 for id in members:
  if id != sender:
   used.append(int(members[id].index))
 for index in range(team * 3, team * 3 + 3):
  if not index in used:
   members[sender].index = index
   members[sender].ready = false
   _broadcast_lobby()
   return
 reject.rpc_id(sender, "That team already has three pilots.")

func _renew_roam_lease() -> void:
 var reply := await api.request("/server/roam/lease", {"match_id": match_id}, HTTPClient.METHOD_POST, server_key)
 if reply.has("error"):
  push_error("Free-roam inventory lease failed: " + str(reply.error))

func _roam_encounter_won(attacker: CombatShip, victim: CombatShip, event_id: String) -> void:
 var index := arena.ships.find(attacker)
 if index < 0: return
 var owner := slot_owners[index]
 if not members.has(owner): return
 var reply := await api.request("/server/roam/reward", {"match_id": match_id, "event_id": event_id, "user_id": members[owner].profile.user_id, "damage": float(victim.health.damage_by_attacker.get(attacker.get_instance_id(), 0))}, HTTPClient.METHOD_POST, server_key)
 if not _connected_peer(owner): return
 if reply.has("error"):
  roam_notice.rpc_id(owner, "Encounter reward could not save: " + str(reply.error))
 elif reply.data.has("ship"):
  var prize := CollectionCatalog.find(str(reply.data.ship))
  roam_notice.rpc_id(owner, "ENCOUNTER WON / PERMANENT SHIP: " + prize.display_name + " / +60 salvage and 2 discoveries saved online")

@rpc("authority", "call_remote", "reliable")
func roam_notice(message: String) -> void:
 if arena is FreeRoamMatch:
  arena.log_label.text = message
  arena.map_panel.visible = false
  Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
 status_changed.emit(message)

func _leave_roam_account(user_id: String) -> void:
 var entry:={"match_id":match_id,"user_id":user_id}
 if not entry in deferred_roam_leaves:deferred_roam_leaves.append(entry)
 _flush_roam_departures()

func _flush_roam_departures() -> void:
 if settlement_busy or contract_busy or not contract_payload.is_empty():return
 settlement_busy=true
 while not deferred_roam_leaves.is_empty():
  if contract_busy or not contract_payload.is_empty():settlement_busy=false;return
  var entry: Dictionary=deferred_roam_leaves[0]
  var reply:=await api.request("/server/roam/leave",entry,HTTPClient.METHOD_POST,server_key)
  if reply.has("error"):settlement_retry=2;settlement_busy=false;return
  deferred_roam_leaves.pop_front()
 while not pending_roam_ends.is_empty():
  if contract_busy or not contract_payload.is_empty():settlement_busy=false;return
  var session_id: String=pending_roam_ends[0]
  var reply:=await api.request("/server/roam/end",{"match_id":session_id},HTTPClient.METHOD_POST,server_key)
  if reply.has("error"):settlement_retry=2;settlement_busy=false;return
  pending_roam_ends.pop_front()
 settlement_busy=false

func _join_running_roam(id: int, account: Dictionary) -> void:
 var index := -1
 for candidate in [0, 3, 1, 4, 2, 5]:
  if slot_owners[candidate] == 0 and not candidate in roam_joining_slots:
   index = candidate
   break
 if index < 0:
  reject.rpc_id(id, "Free-roam session has six pilots already.")
  multiplayer.multiplayer_peer.disconnect_peer(id)
  return
 roam_joining_slots.append(index)
 var session_id := match_id
 var reply := await api.request("/server/roam/join", {"match_id": session_id, "user_id": account.user_id, "team": 0 if match_mode=="co_op" else index / 3}, HTTPClient.METHOD_POST, server_key)
 roam_joining_slots.erase(index)
 if reply.has("error"):
  if _connected_peer(id): reject.rpc_id(id, str(reply.error))
  return
 if not _connected_peer(id) or not arena is FreeRoamMatch or arena.finished or match_id != session_id:
  await api.request("/server/roam/leave", {"match_id": session_id, "user_id": account.user_id}, HTTPClient.METHOD_POST, server_key)
  return
 account = reply.data.profile
 var profile := PlayerProfile.new()
 profile.inventory = account.inventory
 profile.ship_classes.clear()
 for hull in account.ship_classes: profile.ship_classes.append(str(hull))
 profile.loadouts.clear()
 for fitting in account.loadouts: profile.loadouts.append(fitting)
 var stats := profile.configured_stats(index % 3)
 var crew := CollectionCatalog.find(str(account.loadouts[index % 3].crew))
 var crew_name := crew.display_name if crew != null else "Unassigned"
 members[id] = {"profile": account, "index": index, "ready": true}
 metrics[id] = {"kills": 0.0, "damage": 0.0, "user_id": account.user_id}
 slot_owners[index] = id
 arena.replace_pilot_ship(index, stats, str(account.commander_name), crew_name, true)
 ship_totals[index] = Vector2.ZERO
 var serialized := _serialize_stats(stats)
 for other in members:
  if other != id and _connected_peer(other):
   refit_roam_ship.rpc_id(other, index, serialized, str(account.commander_name), crew_name)
 var configurations: Array = []
 var names: Array[String] = []
 var crew_names: Array[String] = []
 for slot in range(6):
  configurations.append(_serialize_stats(arena.ships[slot].stats))
  names.append(arena.ships[slot].callsign)
  crew_names.append(arena.ships[slot].crew_name)
 begin_match.rpc_id(id, configurations, names, slot_owners, crew_names, match_mode)

func _serialize_stats(stats: ShipStats) -> Dictionary:
 var result := {}
 for property in stats.get_property_list():
  if property.usage & PROPERTY_USAGE_SCRIPT_VARIABLE:
   result[property.name] = stats.get(property.name)
 return result

@rpc("authority", "call_remote", "reliable")
func refit_roam_ship(index: int, serialized: Dictionary, callsign: String, crew_name: String) -> void:
 if not arena is FreeRoamMatch or index < 0 or index >= 6: return
 var stats := ShipStats.new()
 for key in serialized: stats.set(key, serialized[key])
 arena.replace_pilot_ship(index, stats, callsign, crew_name, false)

@rpc("authority", "call_remote", "reliable", 2)
func receive_army(data: Dictionary) -> void:
 if not server_mode and arena is FreeRoamMatch:
  arena.army.apply_snapshot(data)

@rpc("authority", "call_remote", "reliable")
func army_notice(message: String) -> void:
 if arena is FreeRoamMatch: arena.log_label.text = message
 status_changed.emit(message)

func _set_peer_timeout(id: int,loading: bool) -> void:
 if not multiplayer.multiplayer_peer is ENetMultiplayerPeer:return
 var connection: ENetPacketPeer=(multiplayer.multiplayer_peer as ENetMultiplayerPeer).get_peer(id)
 if connection!=null:connection.set_timeout(32,60000 if loading else 5000,120000 if loading else 30000)

func _queue_feedback(report: Dictionary, victim_index: int) -> void:
 var event := report.duplicate(true)
 event["victim"] = victim_index
 var attacker := instance_from_id(int(event.attacker_id)) if int(event.attacker_id)>0 else null
 event["attacker"] = arena.ships.find(attacker)
 # A bounded cosmetic queue cannot affect authoritative damage or rewards.
 pending_feedback.append(event)
 if pending_feedback.size()>128:pending_feedback.pop_front()

@rpc("authority", "call_remote", "reliable", 2)
func receive_feedback(events: Array) -> void:
 if not is_instance_valid(arena):return
 for event in events:
  var index := int(event.get("victim",-1))
  if index<0 or index>=arena.ships.size():continue
  var health := arena.ships[index].health
  if int(event.sequence)<=health.damage_sequence:continue
  health.damage_sequence = int(event.sequence)
  var report: Dictionary = event.duplicate(true)
  var attacker_index := int(event.get("attacker",-1))
  report.attacker_id = arena.ships[attacker_index].get_instance_id() if attacker_index>=0 and attacker_index<arena.ships.size() else 0
  health.damage_history.append(report)
  if health.damage_history.size()>8:health.damage_history.pop_front()
  # These notifications are visual only: never call health.damage on clients.
  health.damaged.emit(report)

@rpc("authority", "call_remote", "reliable")
func combat_notice(message: String) -> void:
 if is_instance_valid(arena):arena.hud.feedback.notify(message,Color(1,.8,.4))

@rpc("authority", "call_remote", "reliable", 2)
func receive_frontier(data: Dictionary) -> void:
 if not server_mode and arena is FreeRoamMatch:arena.frontier.apply_snapshot(data)

func _frontier_completed(event_id: String,kind: String,contributors: Array) -> void:
 var users: Array[String]=[]
 for account in contributors:
  for member in members.values():
   if str(member.profile.user_id)==str(account) and not str(account) in users:users.append(str(account));break
 if users.is_empty():arena.frontier.shared_saved(true);return
 contract_payload={"match_id":match_id,"event_id":event_id,"kind":kind,"participants":users}
 _save_frontier_contract()

func _save_frontier_contract() -> void:
 if contract_busy or contract_payload.is_empty():return
 contract_busy=true
 var payload:=contract_payload.duplicate(true)
 var reply:=await api.request("/server/roam/contract",payload,HTTPClient.METHOD_POST,server_key)
 contract_busy=false
 if payload.match_id!=match_id:return
 if reply.has("error"):
  contract_retry=5
  for id in members:
   if _connected_peer(id):army_notice.rpc_id(id,"CO-OP REWARD PENDING / server will retry")
  return
 contract_payload.clear()
 if arena is FreeRoamMatch:arena.frontier.shared_saved(true)
 _flush_roam_departures()

@rpc("authority", "call_remote", "reliable", 2)
func receive_pings(data: Array) -> void:
 if not server_mode and arena is FreeRoamMatch:arena.pings.apply_snapshot(data)
