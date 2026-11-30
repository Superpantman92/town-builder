class_name OverlayLayout
extends RefCounted
## Issue #167 bug sweep: the attack banner sat on top of the crown strip
## (and the tutorial card) at 1280x720, worse at 150% UI scale. This places
## the banner in the free map band between the left cards and the right
## column (crown strip / toasts / trade strip), shrinking it to fit, and
## drops it below any card it would still cover.

const MARGIN := 8.0
const MIN_W := 300.0


## Banner rect for a view of `view` size. `left_edge` is where the free band
## starts (right edge of the left cards), `right_edge` where it ends (left
## edge of the right column). `blockers` are rects the banner must not
## overlap (visible cards); it moves down below them when it has to.
static func banner_rect(view: Vector2, banner_size: Vector2, top: float, left_edge: float,
		right_edge: float, blockers: Array[Rect2]) -> Rect2:
	var band_l: float = left_edge + MARGIN
	var band_r: float = right_edge - MARGIN
	var w: float = minf(banner_size.x, band_r - band_l)
	var r := Rect2()
	if w >= MIN_W:
		r = Rect2(Vector2((band_l + band_r - w) / 2.0, top), Vector2(w, banner_size.y))
	else:
		# No room beside the cards: centre on the map left of the right column.
		w = minf(banner_size.x, maxf(right_edge - 2.0 * MARGIN, MIN_W))
		r = Rect2(Vector2(maxf(MARGIN, (right_edge - w) / 2.0), top), Vector2(w, banner_size.y))
	var moved: bool = true
	var guard: int = 0
	while moved and guard < 8:
		moved = false
		guard += 1
		for b: Rect2 in blockers:
			if b.has_area() and r.intersects(b):
				r.position.y = b.end.y + MARGIN
				moved = true
	r.position.y = minf(r.position.y, maxf(top, view.y - r.size.y - MARGIN))
	return r
