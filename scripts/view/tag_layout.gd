class_name TagLayout
extends RefCounted
## Keeps floating labels (Label3D with fixed_size: one size on screen) from covering each other: each frame the
## labels are laid out on the screen in order: one that would cover a label already placed slides up by just
## enough (or stays put when there is no free place), and one that would go under a side panel slides into `area`.
## The slide eases in, so a label does not jump as forklifts pass.

const GAP := 3.0  ## screen pixels kept between two labels
const EASE := 14.0  ## how fast a label slides to its place (per second)
const TRIES := 12


## labels: in order of importance (placed first, moved least). camera: the view's camera. area: the part of the
## screen the scene shows in (between the side panels); empty: the whole screen.
static func spread(labels: Array[Label3D], camera: Camera3D, delta: float, area := Rect2()) -> void:
	if camera == null:
		return
	var view_h := camera.get_viewport().get_visible_rect().size.y
	var placed: Array[Rect2] = []
	for label in labels:
		if not label.is_visible_in_tree() or label.text.is_empty() or camera.is_position_behind(label.global_position):
			continue
		# A fixed-size label shows pixel_size * view height / 2 screen pixels per pixel of its own.
		var scale := label.pixel_size * view_h / 2.0
		var font := label.font if label.font != null else ThemeDB.fallback_font
		var text_size := font.get_multiline_string_size(label.text, HORIZONTAL_ALIGNMENT_CENTER, -1, label.font_size)
		var size := (text_size + Vector2.ONE * label.outline_size) * scale
		var centre := camera.unproject_position(label.global_position)
		var rect := Rect2(centre - size / 2.0, size)
		var slide := 0.0  # sideways, into the area
		if area.has_area() and area.intersects(rect):
			slide = clampf(rect.position.x, area.position.x + GAP, maxf(area.position.x + GAP, area.end.x - GAP - size.x)) - rect.position.x
			rect.position.x += slide
		var shift := 0.0
		for i in TRIES:
			var hit: Variant = _first_overlap(rect, placed)
			if hit == null:
				break
			var up: float = rect.end.y - (hit as Rect2).position.y + GAP  # slide up over the one in the way
			shift -= up
			rect.position.y -= up
		if _first_overlap(rect, placed) != null:  # no room: leave it where it belongs
			rect.position.y -= shift
			shift = 0.0
		placed.append(rect)
		# Label3D.offset is in the label's own pixels, +y upwards on the screen.
		var target := -shift / scale
		var ease := clampf(EASE * delta, 0.0, 1.0)
		label.offset.y = lerpf(label.offset.y, target, ease)
		label.offset.x = lerpf(label.offset.x, slide / scale, ease)


static func _first_overlap(rect: Rect2, placed: Array[Rect2]) -> Variant:
	for other in placed:
		if rect.intersects(other):
			return other
	return null
