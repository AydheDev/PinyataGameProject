extends RefCounted
## Edit named fields only. ResourceSaver would rewrite UIDs, dependencies,
## comments and unrelated subresources in an author-edited text resource.
var error := ""

func _value_end(lines: PackedStringArray, start: int, comments: PackedStringArray) -> int:
	var depth := 0
	var quoted := false
	var escape := false
	for line_index in range(start, lines.size()):
		var line := lines[line_index]
		for column in line.length():
			var ch := line[column]
			if escape:
				escape = false
			elif quoted and ch == "\\":
				escape = true
			elif ch == "\"":
				quoted = not quoted
			elif not quoted:
				if ch == ";":
					comments.append(line.substr(column))
					break
				if ch in ["[", "(", "{"]:
					depth += 1
				elif ch in ["]", ")", "}"]:
					depth -= 1
		if not quoted and depth == 0:
			return line_index + 1
	error = "Unterminated resource property at line %d." % (start + 1)
	return lines.size()

func _encode(value: Variant) -> String:
	if value is float:
		return JSON.stringify(value, "", true, true)
	return var_to_str(value)

func rewrite(original: String, updates: Dictionary) -> String:
	var newline := "\r\n" if original.contains("\r\n") else "\n"
	var lines := original.replace("\r\n", "\n").split("\n")
	var output := PackedStringArray()
	var pending := updates.duplicate(true)
	var section := {}
	var i := 0
	while i < lines.size():
		var line := lines[i].strip_edges()
		if line.begins_with("["):
			_append_missing(output, section)
			var id := ""
			if line.begins_with("[sub_resource "):
				id = line.get_slice(" id=\"", 1).get_slice("\"", 0)
			elif line == "[resource]":
				id = "@root"
			section = pending.get(id, {})
			pending.erase(id)
		elif not line.begins_with(";") and line.contains("="):
			var name := line.get_slice("=", 0).strip_edges()
			var comments := PackedStringArray()
			var end := _value_end(lines, i, comments)
			if section.has(name):
				var replacement := name + " = " + _encode(section[name])
				if end == i + 1 and not comments.is_empty():
					replacement += " " + comments[0]
				else:
					output.append_array(comments)
				output.append(replacement)
				section.erase(name)
			else:
				output.append_array(lines.slice(i, end))
			i = end
			continue
		output.append(lines[i])
		i += 1
	_append_missing(output, section)
	if not pending.is_empty():
		error = "Resource sections missing: " + str(pending.keys())
	return newline.join(output)

func _append_missing(output: PackedStringArray, section: Dictionary) -> void:
	var at := output.size()
	while at > 0 and output[at - 1].is_empty():
		at -= 1
	for key in section:
		output.insert(at, key + " = " + _encode(section[key]))
		at += 1
