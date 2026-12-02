class_name NPCConversation
extends CanvasLayer
signal closed
var person: Dictionary
var state_provider: Callable
var stats_provider: Callable
var purchase: Callable
var balance: Label
var details: Label
var notice: Label
var stock: ItemList
var action: Button
var offers: Array=[]
var busy:=false
var discussed:=false

func _ready() -> void:
 layer=24
 var cover:=ColorRect.new();cover.color=Color(.008,.015,.03,.84);cover.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(cover)
 var center:=CenterContainer.new();center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(center)
 var panel:=PanelContainer.new();panel.theme=CartoonStyle.ui_theme();panel.custom_minimum_size=Vector2(720,0);center.add_child(panel)
 var scroll:=ScrollContainer.new();scroll.custom_minimum_size=Vector2(720,minf(630,get_viewport().get_visible_rect().size.y-50));scroll.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED;panel.add_child(scroll)
 var margin:=MarginContainer.new()
 for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,22)
 margin.size_flags_horizontal=Control.SIZE_EXPAND_FILL;scroll.add_child(margin)
 var column:=VBoxContainer.new();column.add_theme_constant_override("separation",13);margin.add_child(column)
 var title:=Label.new();title.text=str(person.get("name","Contact"));title.add_theme_font_size_override("font_size",27);column.add_child(title)
 var intro:=Label.new();intro.text="“"+str(person.get("intro","What can I do for you?"))+"”";intro.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;intro.custom_minimum_size.x=675;column.add_child(intro)
 balance=Label.new();column.add_child(balance)
 var talk:=Button.new();talk.text="SHOW ME YOUR STOCK" if str(person.kind)=="vendor" else "LET'S TALK ABOUT ENLISTING" if str(person.kind)=="recruit" else "ASK ABOUT THE CITY"
 talk.pressed.connect(func():discussed=true;refresh());column.add_child(talk)
 stock=ItemList.new();stock.custom_minimum_size=Vector2(675,105);stock.item_selected.connect(func(_index):_selection());column.add_child(stock)
 details=Label.new();details.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;details.custom_minimum_size.x=675;column.add_child(details)
 action=Button.new();action.custom_minimum_size.y=40;action.pressed.connect(_buy);column.add_child(action)
 notice=Label.new();notice.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;notice.custom_minimum_size.x=675;notice.modulate=Color(1,.79,.48);column.add_child(notice)
 var close:=Button.new();close.text="END CONVERSATION";close.custom_minimum_size.y=36;close.pressed.connect(dismiss);column.add_child(close)
 Input.mouse_mode=Input.MOUSE_MODE_VISIBLE;refresh()

func refresh() -> void:
 if not state_provider.is_valid():return
 var state: Dictionary=state_provider.call()
 balance.text="%d SALVAGE  ·  %d / 200 SHIPS OWNED"%[int(state.get("salvage",0)),int(state.get("owned",0))]
 var selected_id:=""
 var selected:=stock.get_selected_items()
 if not selected.is_empty() and selected[0]<offers.size():selected_id=str(offers[selected[0]].id)
 offers.clear();stock.clear()
 for offer in state.get("offers",[]):
  if str(person.kind)=="recruit" and str(offer.id)!=str(person.get("offer_id","")):continue
  if str(person.kind)=="vendor" and str(offer.get("vendor_id",""))!=str(person.id):continue
  if str(person.kind)=="resident":continue
  offers.append(offer)
  stock.add_item("%s  ·  %d SALVAGE%s"%[str(offer.name),int(offer.cost),"  ·  TAKEN" if str(offer.id) in state.get("sold",[]) else ""])
  if str(offer.id)==selected_id:stock.select(stock.item_count-1)
 if stock.item_count>0 and stock.get_selected_items().is_empty():stock.select(0)
 stock.visible=discussed and not offers.is_empty();action.visible=stock.visible
 details.visible=discussed
 if discussed and offers.is_empty():details.text=str(person.get("intro","No contracts available."))
 elif discussed:_selection()

func _selection() -> void:
 var selected:=stock.get_selected_items()
 if selected.is_empty() or selected[0]>=offers.size():return
 var offer: Dictionary=offers[selected[0]]
 var state: Dictionary=state_provider.call()
 var sold: bool=str(offer.id) in state.get("sold",[])
 action.disabled=sold or busy
 if str(offer.kind)=="recruit":
  var vessel: Dictionary=offer.vessel
  var stats: ShipStats=stats_provider.call(vessel)
  var pilot_trait: Dictionary=vessel.get("trait",{})
  details.text="%s · %s\n%s / %s\nHull %d · Shields %d · Speed %d m/s\nLaser %d / %.2fs · Missile %d / %.1fs\nAbility: %s\nNPC AND SHIP ARE LOST PERMANENTLY IF DESTROYED."%[str(vessel.get("pilot_name",offer.name)),str(pilot_trait.get("name","Pilot")),str(vessel.name),stats.class_name_text,stats.hull,stats.shield,stats.speed,stats.laser_damage,stats.laser_cooldown,stats.missile_damage,stats.missile_cooldown,stats.ability.to_upper()]
  action.text="CONTRACT TAKEN" if sold else "ENLIST %s · %d SALVAGE"%[str(offer.name),int(offer.cost)]
 else:
  var item:=CollectionCatalog.find(str(offer.item))
  details.text=(item.description if item!=null else str(offer.name))+"\nReusable schematic · one copy in this visit's stock."
  action.text="SOLD" if sold else "BUY SCHEMATIC · %d SALVAGE"%int(offer.cost)

func _buy() -> void:
 if busy or not purchase.is_valid():return
 var selected:=stock.get_selected_items()
 if selected.is_empty() or selected[0]>=offers.size():return
 busy=true;action.disabled=true;notice.text="Confirming the contract…"
 var result: Dictionary=await purchase.call(str(offers[selected[0]].id))
 if not is_inside_tree():return
 busy=false
 notice.text=str(result.get("error",result.get("message","Saved. Your armada has been updated.")))
 refresh()

func dismiss() -> void:
 if busy:
  notice.text="Waiting for the current transaction. It will not be charged twice if retried.";return
 closed.emit();queue_free()

func _unhandled_input(event: InputEvent) -> void:
 if event.is_action_pressed("pause"):dismiss();get_viewport().set_input_as_handled()
