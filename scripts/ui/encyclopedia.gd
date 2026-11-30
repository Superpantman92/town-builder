class_name Encyclopedia
extends ScreenPanel
## Search and cross-reference the in-game guide while the match is paused.

var catalog: EncyclopediaCatalog
var search_field: LineEdit
var category: OptionButton
var back_button: Button
var article_id: String = ""
var _history: Array[String] = []


func _init() -> void:
	super("Encyclopedia", Vector2(740, 560))
	name = "Encyclopedia"
	var toolbar := HBoxContainer.new()
	scroll.get_parent().add_child(toolbar)
	scroll.get_parent().move_child(toolbar, scroll.get_index())
	back_button = Button.new()
	back_button.name = "BackToIndex"
	back_button.text = "Back"
	back_button.pressed.connect(_previous)
	toolbar.add_child(back_button)
	search_field = LineEdit.new()
	search_field.name = "ArticleSearch"
	search_field.placeholder_text = "Search the encyclopedia"
	search_field.accessibility_name = "Search the encyclopedia"
	search_field.clear_button_enabled = true
	search_field.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	search_field.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 36.0
	search_field.text_changed.connect(_on_search)
	search_field.text_submitted.connect(_open_first_match)
	toolbar.add_child(search_field)
	category = OptionButton.new()
	category.name = "ArticleCategory"
	category.accessibility_name = "Encyclopedia category"
	category.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	category.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 36.0
	category.item_selected.connect(_on_category)
	scroll.get_parent().add_child(category)
	scroll.get_parent().move_child(category, scroll.get_index())


func open() -> void:
	open_article("")


func open_article(id: String) -> void:
	_load_catalog()
	_history.clear()
	search_field.clear()
	category.select(0)
	_render(id)
	super.open()
	if article_id.is_empty() and not TouchMap.available():
		search_field.grab_focus()
	else:
		scroll.grab_focus()


func _input(event: InputEvent) -> void:
	# LineEdit handles Escape before the menu's unhandled shortcut can see it.
	if not is_visible_in_tree() or not search_field.has_focus():
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close()


func _load_catalog() -> void:
	if catalog != null:
		return
	catalog = EncyclopediaCatalog.new()
	for section: String in catalog.sections:
		category.add_item(section)


func _on_search(_query: String) -> void:
	_history.clear()
	_render("")


func _on_category(_index: int) -> void:
	_render("")


func _matches() -> Array[EncyclopediaCatalog.Article]:
	var query: String = search_field.text.strip_edges()
	var section: String = category.get_item_text(category.selected) if query.is_empty() else ""
	return catalog.search(query, section)


func _open_first_match(_query: String) -> void:
	if not article_id.is_empty():
		return
	var matches: Array[EncyclopediaCatalog.Article] = _matches()
	if not matches.is_empty():
		_follow(matches[0].id)


func _follow(id: String) -> void:
	_history.append(article_id)
	_render(id)
	scroll.grab_focus()


func _previous() -> void:
	var previous: String = _history.pop_back() if not _history.is_empty() else ""
	var departed: String = article_id
	_render(previous)
	var link := content.find_child("Article_" + departed, true, false) as Button
	if link != null:
		link.grab_focus()
	else:
		scroll.grab_focus()


func _render(id: String) -> void:
	for node: Node in content.get_children():
		content.remove_child(node)
		node.queue_free()
	var article: EncyclopediaCatalog.Article = catalog.articles.get(id)
	article_id = id if article != null else ""
	back_button.visible = article != null
	category.visible = article == null and search_field.text.strip_edges().is_empty()
	scroll.set_deferred("scroll_vertical", 0)
	if article != null:
		_render_article(article)
		return
	var matches: Array[EncyclopediaCatalog.Article] = _matches()
	if matches.is_empty():
		add_text("No articles match your search.")
		return
	var section: String = ""
	for match_article: EncyclopediaCatalog.Article in matches:
		if not category.visible and match_article.section != section:
			section = match_article.section
			add_heading(section)
		_article_button(content, match_article)


func _render_article(article: EncyclopediaCatalog.Article) -> void:
	var heading := HBoxContainer.new()
	heading.add_theme_constant_override("separation", UiTheme.GAP)
	content.add_child(heading)
	heading.add_child(UiTheme.icon_rect(article.icon, 56))
	var title := Label.new()
	title.name = "ArticleTitle"
	title.text = article.title
	title.theme_type_variation = "Heading"
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	heading.add_child(title)
	var body: Label = add_text(article.body)
	body.name = "ArticleBody"
	if not article.links.is_empty():
		add_heading("Related articles")
		var links := HFlowContainer.new()
		links.add_theme_constant_override("h_separation", UiTheme.GAP)
		content.add_child(links)
		for id: String in article.links:
			_article_button(links, catalog.articles[id])


func _article_button(parent: Container, article: EncyclopediaCatalog.Article) -> void:
	var button := Button.new()
	button.name = "Article_" + article.id
	button.text = article.title
	button.icon = UiTheme.icon(article.icon)
	button.add_theme_constant_override("icon_max_width", 24)
	button.custom_minimum_size.y = TouchMap.CONTROL_TARGET if TouchMap.available() else 34.0
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.pressed.connect(_follow.bind(article.id))
	parent.add_child(button)
