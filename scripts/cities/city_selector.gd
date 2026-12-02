class_name CitySelector
extends Control
signal launched(index: int)
signal back_requested
var online:=false
func _ready() -> void:
 theme=CartoonStyle.ui_theme();set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 var bg:=ColorRect.new();bg.color=Color(.015,.026,.045);bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT);add_child(bg)
 var margin:=MarginContainer.new();margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
 for side in ["left","right","top","bottom"]:margin.add_theme_constant_override("margin_"+side,28)
 add_child(margin)
 var column:=VBoxContainer.new();column.add_theme_constant_override("separation",18);margin.add_child(column)
 var title:=Label.new();title.text="PLANETARY CITY PORTS";title.add_theme_font_size_override("font_size",30);column.add_child(title)
 var hint:=Label.new();hint.text="Walk the streets, talk to prospective pilots and shop for parts. New visits bring new faces and stock.\nNPC recruits are lost permanently if destroyed. Animals and sanctuary are on hold; their saves are preserved.";hint.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;column.add_child(hint)
 var row:=HBoxContainer.new();row.add_theme_constant_override("separation",18);row.size_flags_vertical=Control.SIZE_EXPAND_FILL;column.add_child(row)
 for index in range(3):
  var data: Dictionary=CityPeople.data().planets[index]
  var panel:=PanelContainer.new();panel.size_flags_horizontal=Control.SIZE_EXPAND_FILL;row.add_child(panel)
  var body:=VBoxContainer.new();body.add_theme_constant_override("separation",18);panel.add_child(body)
  var name_label:=Label.new();name_label.text=str(data.name);name_label.add_theme_font_size_override("font_size",25);name_label.modulate=Color(str(data.accent));body.add_child(name_label)
  var planet_label:=Label.new();planet_label.text=str(data.subtitle);body.add_child(planet_label)
  var description:=Label.new();description.text=str(data.description)+"\n\n8 prospective pilots\n4 parts stalls · 12 stock offers\n6 residents with local advice\n\nWASD walk · F talk · E return at ship";description.custom_minimum_size.x=300;description.autowrap_mode=TextServer.AUTOWRAP_WORD_SMART;description.size_flags_vertical=Control.SIZE_EXPAND_FILL;body.add_child(description)
  var button:=Button.new();button.text="VISIT ONLINE CITY" if online else "LAND AT CITY";button.custom_minimum_size.y=46;button.pressed.connect(func():launched.emit(index));body.add_child(button)
 var back:=Button.new();back.text="BACK";back.custom_minimum_size.y=42;back.pressed.connect(func():back_requested.emit());column.add_child(back)
