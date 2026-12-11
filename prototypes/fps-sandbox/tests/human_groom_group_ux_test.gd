extends SceneTree

const GroupPanel = preload("res://labs/character_lab/groom_studio_preview/studio_group_panel.gd")
const Brush = preload("res://labs/character_lab/groom_studio_preview/studio_brush.gd")
const Set = preload("res://systems/character/groom/data/guide_set.gd")
const Edit = preload("res://systems/character/groom/editing/guide_edit_session.gd")
const NaturalTexture = preload("res://systems/character/groom/curves/natural_texture.gd")
var checks: int = 0
var failures: int = 0
var document: Set
var editor: Edit
var brush: Brush
var panel: GroupPanel
var selection_events: int = 0
var prepares: int = 0
var changed_events: int = 0

func _initialize() -> void:
	_run.call_deferred()

func expect(ok: bool, message: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		printerr("FAIL: ",message)

func _run() -> void:
	document = Set.new()
	for id: int in 6:
		expect(document.replace(id,NaturalTexture.generate(0.08,0,Vector3.DOWN,id)),"Real guide document fixture")
	editor = Edit.new()
	editor.bind(document)
	brush = Brush.new()
	panel = GroupPanel.new()
	root.add_child(panel)
	panel.build(editor,brush,func() -> void: prepares+=1)
	panel.selection_changed.connect(func() -> void: selection_events+=1)
	panel.changed.connect(func(_message: String) -> void: changed_events+=1)
	await process_frame
	_check_creation()
	_check_transfer()
	_check_empty_and_history()
	_check_advanced()
	panel.queue_free()
	await process_frame
	print("Human groom group UX: %d passed, %d failed"%[checks-failures,failures])
	quit(0 if failures==0 else 1)

func _select(ids: Array[int]) -> void:
	brush.selected = ids.duplicate()
	panel.sync_selection()

func _choose(id: int) -> void:
	for index: int in panel.group_list.item_count:
		if panel.group_list.get_item_metadata(index)==id:
			panel.group_list.select(index)
			panel.group_list.item_selected.emit(index)
			return
	expect(false,"Requested group visible in menu")

func _check_creation() -> void:
	expect(panel.name_field.text=="Groupe 1" and panel.active_group_id()==-1,"Initial draft has unique default")
	expect(panel.create_button.disabled and panel.clear_button.disabled and panel.add_button.disabled and panel.remove_button.disabled,"Empty selection actions disabled")
	expect(panel.selection_mode.item_count==2 and panel.selection_mode.selected==0 and panel.selection_mode.get_item_text(1).contains("retirer"),"Explicit add/subtract control")
	_select([0,1])
	expect(not panel.create_button.disabled and panel.selection_count.text.contains("2 guides"),"Selection count enables create")
	panel.create_button.pressed.emit()
	expect(document.groups().size()==1 and document.group_of(0)==0 and brush.selected==[0,1],"Create group keeps selection")
	expect(panel.active_group_id()==0 and panel.active_members()==[0,1],"Created group active")
	panel.selection_mode.select(1)
	var before_events: int = selection_events
	panel.new_group_button.pressed.emit()
	expect(panel.active_group_id()==-1 and brush.selected.is_empty() and panel.active_members().is_empty(),"New group explicitly clears active and transient selection")
	expect(panel.name_field.text=="Groupe 2" and panel.selection_mode.selected==0 and not panel.move_existing.button_pressed,"New group uses unique default and resets mode")
	expect(selection_events==before_events+1 and panel.create_button.disabled and panel.selection_count.text.contains("0 guides"),"New group publishes new selection state")
	_select([2,3])
	panel.create_button.pressed.emit()
	expect(document.groups().size()==2 and document.group_of(2)==1 and document.group_of(0)==0,"Second group created independently")
	expect(brush.selected==[2,3] and panel.active_members()==[2,3],"Second create retains selected members")
	panel.new_group_button.pressed.emit()
	expect(panel.name_field.text=="Groupe 3","Next unique default")
	_select([4])
	panel.create_button.pressed.emit()
	expect(document.groups().size()==3 and document.group_of(4)==2,"Third group created")
	expect(changed_events==3,"Only committed group creations emit changed")

func _check_transfer() -> void:
	panel.new_group_button.pressed.emit()
	_select([0,5])
	var before: String = document.encode()
	expect(not panel.create_group() and document.encode()==before,"Default overlap refuses whole creation")
	expect(panel.feedback.text.contains("Autoriser le transfert") and panel.action_hint.text.contains("déjà groupés"),"Actionable overlap feedback")
	panel.move_existing.button_pressed = true
	expect(panel.move_existing.button_pressed,"Explicit transfer consent")
	_select([1,5])
	expect(not panel.move_existing.button_pressed,"Changing selected guides revokes transfer consent")
	expect(not panel.create_group() and document.encode()==before,"Changed selection cannot inherit transfer consent")
	_select([0,5])
	panel.move_existing.button_pressed = true
	expect(panel.create_group(),"Explicit atomic move into new group")
	var after: String = document.encode()
	expect(document.group_of(0)==3 and document.group_of(5)==3 and document.groups()[0].members==[1] and document.groups().size()==4,"Only selected members move; old groups retained")
	expect(not panel.move_existing.button_pressed and brush.selected==[0,5],"Transfer resets consent and preserves selection")
	expect(editor.undo() and document.encode()==before,"Transfer creation undo exact")
	panel.refresh()
	expect(panel.active_group_id()==-1 and panel.active_members().is_empty(),"Undo clears invalid active ID")
	expect(editor.redo() and document.encode()==after,"Transfer creation redo exact")
	panel.refresh()
	_choose(1)
	_select([0,2])
	var before_add: String = document.encode()
	expect(not panel.add_members() and document.encode()==before_add,"Add to existing group refuses overlap by default")
	panel.move_existing.button_pressed = true
	expect(panel.add_members() and document.groups()[1].members==[0,2,3] and document.groups()[3].members==[5],"Explicit add transfers selected guide atomically")
	var after_add: String = document.encode()
	expect(editor.undo() and document.encode()==before_add,"Existing group transfer undo")
	panel.refresh()
	expect(editor.redo() and document.encode()==after_add,"Existing group transfer redo")
	panel.refresh()

func _check_empty_and_history() -> void:
	_choose(0)
	panel.select_members()
	expect(brush.selected==[1] and not panel.remove_button.disabled,"Select saved group")
	var before: String = document.encode()
	panel.remove_button.pressed.emit()
	var empty: String = document.encode()
	expect(document.groups().has(0) and document.groups()[0].members.is_empty() and document.group_of(1)==-1,"Remove final member keeps empty named group")
	expect(panel.select_button.disabled and panel.remove_button.disabled and not panel.add_button.disabled,"Empty group action states")
	expect(editor.undo() and document.encode()==before,"Undo empty group")
	panel.refresh()
	expect(editor.redo() and document.encode()==empty,"Redo empty group")
	panel.refresh()
	panel.clear_button.pressed.emit()
	expect(brush.selected.is_empty() and panel.create_button.disabled and panel.clear_button.disabled,"Clear selection disables selection actions")
	expect(not panel.create_group() and document.encode()==empty,"Empty creation explicitly rejected without change")
	expect(panel.rename_button.disabled==false and panel.delete_button.disabled==false,"Empty group remains editable")
	panel.name_field.text = "Vide renommé"
	expect(panel.rename_group() and document.groups()[0].name=="Vide renommé","Rename empty group")
	expect(panel.delete_group() and not document.groups().has(0) and document.count()==6,"Delete empty group preserves all guides")
	expect(editor.undo(),"Undo deletion")
	panel.refresh()
	expect(document.groups()[0].name=="Vide renommé","Undo restores empty group's name")
	expect(editor.redo(),"Redo deletion")
	panel.refresh()

func _check_advanced() -> void:
	expect(not panel.attachment_controls.visible and not panel.braid_controls.visible,"Advanced panels initially collapsed")
	panel.attachment_toggle.button_pressed = true
	panel.braid_toggle.button_pressed = true
	expect(panel.attachment_controls.visible and panel.braid_controls.visible and panel.fraction_slider.is_visible_in_tree() and panel.turns.is_visible_in_tree(),"Advanced tools accessible")
	panel.attachment_toggle.button_pressed = false
	panel.braid_toggle.button_pressed = false
	expect(not panel.attachment_controls.visible and not panel.braid_controls.visible,"Collapse restores compact workflow")
	var events: int = selection_events
	panel.sync_selection()
	expect(selection_events==events,"Sync does not emit selection changes")
	expect(prepares>0,"Existing before-edit coordination invoked")
