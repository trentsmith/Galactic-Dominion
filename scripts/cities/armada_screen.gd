class_name ArmadaScreen
extends Control
signal back_requested
var profile: PlayerProfile
var api: OnlineAPI
var roster: ItemList
var heading: Label
var stats_label: Label
var notice: Label
var slot_choice: OptionButton
var item_choice: OptionButton
var entries: Array=[]
var busy:=false

func _ready() -> void:
 theme=CartoonStyle.ui_theme();set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var background:=ColorRect.new();background.color=Color(.014,.025,.045,.98);background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(background)
 var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,26)
 add_child(margin)
 var column:=VBoxContainer.new();column.add_theme_constant_override("separation",14);margin.add_child(column)
 heading=Label.new();heading.add_theme_font_size_override("font_size",25);column.add_child(heading)
 var hint:=Label.new();hint.text="Named NPC pilots and their ships are lost permanently when destroyed. Your personal flagship is recoverable.\nDeploy up to 50; additional ships wait in reserve. Fittings and pilot traits determine each ship's stats.";hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(hint)
 var row:=HBoxContainer.new();row.size_flags_vertical=Control.SIZE_EXPAND_FILL;row.add_theme_constant_override("separation",18);column.add_child(row)
 roster=ItemList.new();roster.custom_minimum_size.x=470;roster.size_flags_horizontal=Control.SIZE_EXPAND_FILL;roster.item_selected.connect(func(_index):selection());row.add_child(roster)
 var details:=VBoxContainer.new();details.size_flags_horizontal=Control.SIZE_EXPAND_FILL;details.add_theme_constant_override("separation",12);row.add_child(details)
 stats_label=Label.new();stats_label.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;stats_label.size_flags_vertical=Control.SIZE_EXPAND_FILL;details.add_child(stats_label)
 slot_choice=OptionButton.new()
 for slot in PlayerProfile.SLOTS:slot_choice.add_item(slot.capitalize())
 slot_choice.item_selected.connect(func(_index):selection());details.add_child(slot_choice)
 item_choice=OptionButton.new();details.add_child(item_choice)
 button(details,"FIT TO THIS SHIP",fit_selected)
 notice=Label.new();notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;notice.modulate=Color(1,.77,.43);column.add_child(notice)
 var actions:=HBoxContainer.new();column.add_child(actions)
 button(actions,"DEPLOY",func():assign_selected(true))
 button(actions,"RETURN TO RESERVE",func():assign_selected(false))
 button(actions,"FALLEN PILOTS",show_memorial)
 button(actions,"BACK",dismiss)
 refresh()
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE

func button(parent: Control,text: String,callback: Callable) -> Button:
 var node:=Button.new();node.text=text;node.custom_minimum_size.y=38;node.pressed.connect(callback);parent.add_child(node);return node

func account() -> Dictionary:
 if api!=null:return api.account
 LocalArmada.ensure(profile)
 return {"fleet_roster":profile.armada.roster,"battle_fleet":profile.armada.deployed,"flagship_id":profile.armada.flagship_id,"inventory":profile.inventory,"salvage":profile.salvage}

func selected() -> Dictionary:
 var indices:=roster.get_selected_items()
 return entries[indices[0]] if not indices.is_empty() and indices[0]<entries.size() else {}

func refresh() -> void:
 var previous:=str(selected().get("id",""))
 var data:=account();entries=data.fleet_roster
 heading.text="MY ARMADA / %d DEPLOYED · %d OWNED · %d SALVAGE"%[data.battle_fleet.size(),entries.size(),int(data.salvage)]
 roster.clear();var choice:=0
 for i in range(entries.size()):
  var ship: Dictionary=entries[i];var index: int=data.battle_fleet.find(ship.id)
  var pilot_name:=str(ship.get("pilot_name",ship.name))
  roster.add_item("%s  %s · %s"%["%02d"%(index+1) if index>=0 else "—",pilot_name,str(ship.hull).capitalize()])
  roster.set_item_custom_fg_color(i,Color(.4,.9,1) if index>=0 else Color(.6,.7,.8))
  if str(ship.id)==previous:choice=i
 if not entries.is_empty():roster.select(choice)
 selection()

func selection() -> void:
 var ship:=selected();item_choice.clear()
 if ship.is_empty():stats_label.text="No vessels available.";return
 var data:=account()
 var stats:=FleetManifest.vessel_stats(data,ship) if api!=null else LocalArmada.stats(profile,ship)
 var pilot_trait: Dictionary=ship.get("trait",{})
 stats_label.text="%s\n%s · %s\n%s\n\nHull %d · Shields %d\nSpeed %d m/s · Turn %.1f\nLaser %d / %.2fs\nMissile %d / %.1fs\nAbility %s / %.0fs\n\n%s"%[str(ship.name),str(ship.get("pilot_name","Flight computer")),str(pilot_trait.get("name","Pilot")),"RECOVERABLE PERSONAL FLAGSHIP" if str(ship.id)==str(data.get("flagship_id","issued-0")) else "PERMANENT NPC LOSS ON DESTRUCTION",stats.hull,stats.shield,stats.speed,stats.turn_speed,stats.laser_damage,stats.laser_cooldown,stats.missile_damage,stats.missile_cooldown,stats.ability.to_upper(),stats.ability_recharge,stats.variant_name]
 var slot: String=PlayerProfile.SLOTS[slot_choice.selected]
 if slot=="crew":item_choice.add_item("Resident pilot / no assigned collectible crew");item_choice.set_item_metadata(0,"")
 for item in CollectionCatalog.for_slot(slot,stats.class_name_text):
  if not data.inventory.has(item.id):continue
  var index:=item_choice.item_count;item_choice.add_item(item.display_name);item_choice.set_item_metadata(index,item.id)
  if str(ship.loadout.get(slot,""))==item.id:item_choice.select(index)

func fit_selected() -> void:
 var ship:=selected()
 if ship.is_empty() or item_choice.selected<0 or busy:return
 var slot: String=PlayerProfile.SLOTS[slot_choice.selected]
 var item:=str(item_choice.get_item_metadata(item_choice.selected))
 if api==null:
  var error:=LocalArmada.fit(profile,str(ship.id),slot,item);notice.text="Fitting saved." if error.is_empty() else error;refresh()
 else:await mutation("/fleet/fit",{"ship_id":ship.id,"slot":slot,"item":item})

func assign_selected(active: bool) -> void:
 var ship:=selected()
 if ship.is_empty() or busy:return
 if api==null:
  var error:=LocalArmada.assign(profile,str(ship.id),active);notice.text="Deployment saved." if error.is_empty() else error;refresh()
 else:await mutation("/fleet/assign",{"ship_id":ship.id,"deployed":active})

func mutation(path: String,data: Dictionary) -> void:
 busy=true;notice.text="Saving with the account service…"
 var reply:=await api.request(path,data)
 if not is_inside_tree():return
 busy=false
 if reply.has("error"):notice.text=str(reply.error)
 else:api.account=reply.data;notice.text="Saved.";refresh()

func dismiss() -> void:
 if busy:notice.text="Wait for the transaction to finish.";return
 back_requested.emit();queue_free()

func show_memorial() -> void:
 var losses: Array=api.account.get("fleet_losses",[]) if api!=null else profile.armada.get("losses",[])
 var lines: PackedStringArray=[]
 for entry in losses.slice(-10):lines.append("%s — %s"%[str(entry.get("name","Pilot")),str(entry.get("ship","Vessel"))])
 var dialog:=AcceptDialog.new();dialog.title="FALLEN PILOTS / %d RECORDED LOSSES"%losses.size();dialog.theme=theme
 dialog.dialog_text="No enlisted pilots have been lost." if lines.is_empty() else "These pilots and ships are permanently gone. New arrivals are different people.\n\n"+"\n".join(lines)
 dialog.get_label().autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;add_child(dialog);dialog.confirmed.connect(dialog.queue_free);dialog.canceled.connect(dialog.queue_free);dialog.popup_centered(Vector2i(700,360))

func _unhandled_input(event: InputEvent) -> void:
 if event.is_action_pressed("pause"):dismiss();get_viewport().set_input_as_handled()
