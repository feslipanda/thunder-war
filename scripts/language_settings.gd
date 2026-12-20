extends Node

const SETTINGS_PATH := "user://language.cfg"
const SUPPORTED := ["en", "tr"]

func _enter_tree() -> void:
	var settings := ConfigFile.new()
	var language := "en"
	if settings.load(SETTINGS_PATH) == OK:
		language = str(settings.get_value("interface", "language", "en"))
	if not language in SUPPORTED:
		language = "en"
	TranslationServer.set_locale(language)

func set_language(language: String) -> void:
	if not language in SUPPORTED:
		return
	var settings := ConfigFile.new()
	settings.set_value("interface", "language", language)
	settings.save(SETTINGS_PATH)
	TranslationServer.set_locale(language)

func vehicle_name(id: String, fallback: String) -> String:
	var key := "UI_VEHICLE_" + id.to_upper()
	var translated := tr(key)
	return fallback if translated == key else translated
