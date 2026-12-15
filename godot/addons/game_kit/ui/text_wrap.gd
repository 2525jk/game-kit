class_name TextWrap
## Even line wrapping for labels: Godot's word wrap fills each line and can leave a
## single word on the last one ("sides."). balanced() puts the line breaks in itself.


## `text` with line breaks put in so each paragraph that doesn't fit in `width` wraps into
## as few lines as it must, all about as long (the narrowest width that still takes that
## many lines), instead of filling each line and leaving the last one short.
static func balanced(text: String, font: Font, font_size: int, width: float) -> String:
	var paragraphs: PackedStringArray = text.split("
")
	for i in paragraphs.size():
		var words: PackedStringArray = paragraphs[i].split(" ", false)
		var lines: int = _wrap(words, font, font_size, width).size()
		if lines < 2:
			continue
		var low: float = 0.0
		var high: float = width
		while high - low > 1.0:  # the narrowest width that still takes no more lines
			var middle: float = (low + high) / 2.0
			if _wrap(words, font, font_size, middle).size() <= lines:
				high = middle
			else:
				low = middle
		paragraphs[i] = "
".join(_wrap(words, font, font_size, high))
	return "
".join(paragraphs)


## `words` filled into lines no wider than `width` (a word wider than that gets a line of its own).
static func _wrap(words: PackedStringArray, font: Font, font_size: int, width: float) -> PackedStringArray:
	var lines := PackedStringArray()
	var line: String = ""
	for word in words:
		var longer: String = word if line.is_empty() else line + " " + word
		if line.is_empty() or font.get_string_size(longer, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x <= width:
			line = longer
		else:
			lines.append(line)
			line = word
	if not line.is_empty():
		lines.append(line)
	return lines
