class_name UiStyle
extends Resource
## One look for the whole UI: the theme every Control uses, the font for in-world text, whether text and
## 2D are drawn as hard pixels, and whether the 3D view is drawn as big pixels (PixelView). UiStyles applies one of these to the game (a developer-only switch).

# Declaring Default/Const variables
@export var style_name: StringName = &"" # shown when switching, and saved as the developer's choice
@export var theme: Theme # set on the root window, so every Control uses it
@export var world_font: Font # in-world text (WorldLabel); null for Godot's default font
@export var pixel_snap: bool = false # true: crisp pixels (font sizes on the font's grid, nearest filtering, 2D snapped)
@export var fade_material: Material # full-screen fades (e.g. the dithered steps); null for a smooth fade
@export var view_material: ShaderMaterial # the 3D view's look (pixel_view_material.tres: big pixels); null keeps it sharp
@export var view_lines: int = 360 # rows of big pixels the 3D view's height is split into (with a view_material)
