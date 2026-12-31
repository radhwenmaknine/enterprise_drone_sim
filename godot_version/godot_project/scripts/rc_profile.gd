class_name RcProfile
extends Resource
## Official DJI Remote Controller hardware & screen configuration resource (.tres)

@export var id := "dji_rc"
@export var model_code := "RM330"
@export var display_name := "DJI RC"
@export var app_style := "fly" # "fly" (DJI Fly) | "pilot2" (DJI Pilot 2)
@export var body_color := Color(0.75, 0.78, 0.81)
@export var accent_color := Color(0.05, 0.65, 0.91)
@export var grip_color := Color(0.32, 0.35, 0.40)
@export var chassis_size := Vector2(720, 232)
@export var screen_size := Vector2(280, 152)
@export var screen_desc := "5.5\" FHD 1920x1080 · 700 nits"
@export var has_external_antennas := false
@export var has_phone_clamp := false
@export var flight_mode_labels := PackedStringArray(["C", "N", "S"])
@export var separate_pause_rth := false
@export var has_5d_button := false
@export var has_back_button := false
@export var has_confirm_c3 := false
@export var has_fn_button := false
@export var has_photo_video_toggle := false
@export var has_right_zoom_dial := true
@export var has_separate_rec_shutter := true
@export var has_shoulder_bank_lr := false
@export var rear_custom_buttons := PackedStringArray(["C1", "C2"])
@export var ports_list := PackedStringArray(["USB-C", "microSD"])
@export var manual_notes := ""
