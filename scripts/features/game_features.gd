class_name GameFeatures
extends RefCounted
## Wildlife and sanctuary are on hold. Their code/data remain available through
## GD_ENABLE_WILDLIFE=1 (or the archived GD_ENABLE_CREATURES development mode).
static func creatures_enabled() -> bool:
 return OS.get_environment("GD_ENABLE_CREATURES")=="1" or bool(ProjectSettings.get_setting("gameplay/creatures_enabled",false))
static func campaign_enabled() -> bool:
 return creatures_enabled() or OS.get_environment("GD_ENABLE_CAMPAIGN")=="1" or bool(ProjectSettings.get_setting("gameplay/campaign_enabled",false))
static func wildlife_enabled() -> bool:
 if creatures_enabled():return true
 if OS.has_environment("GD_ENABLE_WILDLIFE"):return OS.get_environment("GD_ENABLE_WILDLIFE")=="1"
 return bool(ProjectSettings.get_setting("gameplay/wildlife_enabled",false))
static func cities_enabled() -> bool:
 return bool(ProjectSettings.get_setting("gameplay/city_ports_enabled",true)) and not wildlife_enabled()
static func companions_enabled() -> bool:
 if OS.has_environment("GD_ENABLE_COMPANIONS"):return OS.get_environment("GD_ENABLE_COMPANIONS")=="1"
 return bool(ProjectSettings.get_setting("gameplay/companions_enabled",true))
static func collectible_active(item: CollectibleDefinition) -> bool:
 if creatures_enabled():return true
 if item.id in ["crew_pixlet","crew_cinderbit","crew_lunaflutter","crew_orbitot","crew_glimbloom"]:return companions_enabled()
 return not item.id in ["variant_cinderbit","variant_lunaflutter","variant_orbitot","variant_glimbloom"]
