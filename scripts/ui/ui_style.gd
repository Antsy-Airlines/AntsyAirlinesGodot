class_name UiStyle
extends Resource
## One look for the whole UI: the theme every Control uses, the font for in-world text, and whether text and
## 2D are drawn as hard pixels. UiStyles applies one of these to the game (a developer-only switch).

# Declaring Default/Const variables
@export var style_name: StringName = &"" # shown when switching, and saved as the developer's choice
@export var theme: Theme # set on the root window, so every Control uses it
@export var world_font: Font # in-world text (WorldLabel); null for Godot's default font
@export var pixel_snap: bool = false # true: crisp pixels (font sizes on the font's grid, nearest filtering, 2D snapped)
@export var fade_material: Material # full-screen fades (e.g. the dithered steps); null for a smooth fade
