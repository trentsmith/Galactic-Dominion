extends SceneTree
var main: Node
func _initialize() -> void:call_deferred("run")
func capture(name_text: String) -> void:
 for i in range(10):await process_frame
 await RenderingServer.frame_post_draw
 var picture:=root.get_texture().get_image();picture.save_png("/tmp/gd47-"+name_text+".png")
 picture.save_webp("res://docs/images/city-"+name_text+".webp",true,.9)
 print("CITY_RENDER_CAPTURE ",name_text)
func run() -> void:
 root.size=Vector2i(1280,720)
 main=load("res://scenes/main.tscn").instantiate();main.profile_path="user://city-render-fixture.json";root.add_child(main);await process_frame
 for planet in range(3):
  main.start_city(planet)
  for i in range(5):await physics_frame
  var city: CityExpedition=main.city
  city.walker.position=Vector3(0,.2,36);city.walker.velocity=Vector3.ZERO;city.walker.yaw=0;city.walker.pitch=.07
  city.walker.update_camera(1)
  await capture(["cinderlight","lumen","threshold"][planet])
  if planet==0:
   var citizen: CityCitizen
   for person in city.citizens:
    if str(person.person.kind)=="recruit":citizen=person;break
   city.walker.position=citizen.position+Vector3(0,.2,2);city.walker.velocity=Vector3.ZERO
   for i in range(3):await physics_frame
   city.talk();city.conversation.discussed=true;city.conversation.refresh();await capture("conversation");city.conversation.dismiss()
   main.show_city_armada();await capture("armada")
   for child in main.armada_layer.get_children():
    if child is ArmadaScreen:child.dismiss()
 main.queue_free()
 for i in range(5):await process_frame
 quit()
