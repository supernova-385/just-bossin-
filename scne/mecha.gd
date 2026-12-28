extends CharacterBody2D

@onready var boss_life_bar = $ProgressBar
@export var max_health: int = 100
var current_health: int = 100

enum State { CHASE, ATTACK_MELEE, ATTACK_RANGED, COOLDOWN }
var current_state: State = State.CHASE

# --- PARAMETRI DI MOVIMENTO E DISTANZE ---
@export var speed: float = 100.0
@export var stop_distance: float = 120.0      # Distanza minima (non si incolla al player)
@export var melee_range: float = 200.0        # Distanza per i 3 laser
@export var far_range: float = 380.0          # Distanza per attivare il braccio gigante
@export var time_before_big_arm: float = 3.0  # Secondi lontano prima del braccio gigante

# --- PARAMETRI DELLE BRACCIA ---
@export var arm_launch_speed: float = 350.0
@export var arm_homing_force: float = 600.0
@export var small_arm_scale: float = 1.4      # Scala delle 4 braccia a curva
@export var big_arm_speed: float = 240.0
@export var big_arm_scale: float = 2.2        # Scala del braccio gigante

# --- DANNI ---
@export var laser_damage: int = 15
@export var arm_damage: int = 10
@export var big_arm_damage: int = 25

var player: Node2D = null
var direction: int = -1
var can_hit_player: bool = true
var active_arms: Array[Dictionary] = []

@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var ranged_timer: Timer = $RangedTimer
@onready var weapon_pivot_2: Node2D = get_node_or_null("WeaponPivot2")
@onready var arm_template: Node2D = $WeaponPivot/arm

var periodic_arms_timer: Timer

func _ready() -> void:
	current_health = max_health
	if boss_life_bar:
		boss_life_bar.max_value = max_health
		boss_life_bar.value = current_health
	
	player = get_tree().get_first_node_in_group("player")
	
	# Collegamento segnali base
	ranged_timer.timeout.connect(_on_ranged_timer_timeout)
	anim.animation_finished.connect(_on_animation_finished)
	
	# Collegamento danno del laser
	if has_node("WeaponPivot/laser"):
		$WeaponPivot/laser.body_entered.connect(_on_laser_body_entered)
	
	# Timer automatico da 10 secondi per le 4 braccia a curva
	periodic_arms_timer = Timer.new()
	periodic_arms_timer.wait_time = 10.0
	periodic_arms_timer.autostart = true
	periodic_arms_timer.timeout.connect(_on_periodic_arms_timeout)
	add_child(periodic_arms_timer)
	
	# Nascondiamo tutti i laser e lo stampino del braccio all'inizio
	$WeaponPivot/laser/AnimatedSprite2D.hide()
	$WeaponPivot/laser/AnimatedSprite2D2.hide()
	$WeaponPivot/laser/AnimatedSprite2D3.hide()
	arm_template.hide()
	
	change_state(State.CHASE)

func _physics_process(delta: float) -> void:
	# 1. Aggiorna tutte le braccia in volo
	update_active_arms(delta)
	$ProgressBar.value = current_health
	# 2. Comportamento del Boss
	match current_state:
		State.CHASE:
			process_chase()
		State.ATTACK_MELEE, State.ATTACK_RANGED, State.COOLDOWN:
			velocity = Vector2.ZERO
			
	if weapon_pivot_2 and direction != 0:
		weapon_pivot_2.scale.x = direction
		
	if $WeaponPivot and direction != 0:
		$WeaponPivot.scale.x = direction
		
	move_and_slide()

func process_chase() -> void:
	if not player: return
	
	var dist_to_player = global_position.distance_to(player.global_position)
	var vector_to_player = (player.global_position - global_position).normalized()
	
	if vector_to_player.x != 0:
		direction = sign(vector_to_player.x)
		anim.flip_h = (direction < 0)
	
	# Si muove solo se è più lontano di stop_distance
	if dist_to_player > stop_distance:
		velocity = vector_to_player * speed
	else:
		velocity = Vector2.ZERO
		
	$AnimatedSprite2D.play("idle")
	
	if dist_to_player <= melee_range:
		change_state(State.ATTACK_MELEE)
	elif dist_to_player >= far_range:
		if ranged_timer.is_stopped():
			ranged_timer.start(time_before_big_arm)
	else:
		ranged_timer.stop()

func change_state(new_state: State) -> void:
	current_state = new_state

	match current_state:
		State.CHASE:
			Global.can_deal_damage = false
			$WeaponPivot/laser/AnimatedSprite2D.hide()
			$WeaponPivot/laser/AnimatedSprite2D2.hide()
			$WeaponPivot/laser/AnimatedSprite2D3.hide()
			$AnimatedSprite2D.play("idle")

		State.ATTACK_MELEE:
			ranged_timer.stop()
			$WeaponPivot/laser/AnimatedSprite2D.show()
			$WeaponPivot/laser/AnimatedSprite2D2.show()
			$WeaponPivot/laser/AnimatedSprite2D3.show()
			$WeaponPivot/laser/AnimatedSprite2D.play("default")
			$WeaponPivot/laser/AnimatedSprite2D2.play("default")
			$WeaponPivot/laser/AnimatedSprite2D3.play("default")
			$AnimatedSprite2D.play("laser")
			spawn_4_boomerang_arms() # Lancia le 4 braccia insieme ai laser
			Global.can_deal_damage = true

		State.ATTACK_RANGED:
			Global.can_deal_damage = false
			if player:
				var diff_x = player.global_position.x - global_position.x
				if diff_x != 0:
					direction = sign(diff_x)
					anim.flip_h = (direction < 0)
					$WeaponPivot.scale.x = direction
			
			$AnimatedSprite2D.play("arm")
			spawn_big_direct_arm()
			spawn_4_boomerang_arms() # Lancia le 4 braccia insieme al braccio gigante
			
			await get_tree().create_timer(0.4).timeout
			if current_state == State.ATTACK_RANGED:
				change_state(State.CHASE)

		State.COOLDOWN:
			Global.can_deal_damage = false
			$WeaponPivot/laser/AnimatedSprite2D.hide()
			$WeaponPivot/laser/AnimatedSprite2D2.hide()
			$WeaponPivot/laser/AnimatedSprite2D3.hide()
			$AnimatedSprite2D.play("idle")
			
			await get_tree().create_timer(0.8).timeout
			if current_state == State.COOLDOWN:
				change_state(State.CHASE)

# --- ATTACCO PERIODICO (OGNI 10s): 4 BRACCIA A CURVA ---

func _on_periodic_arms_timeout() -> void:
	spawn_4_boomerang_arms()

func spawn_4_boomerang_arms() -> void:
	var launch_directions = [
		Vector2(-1, -1).normalized(),
		Vector2(1, -1).normalized(),
		Vector2(-1, 1).normalized(),
		Vector2(1, 1).normalized()
	]
	
	for launch_dir in launch_directions:
		var new_arm = arm_template.duplicate()
		get_parent().add_child(new_arm)
		new_arm.global_position = global_position
		new_arm.scale = Vector2(small_arm_scale, small_arm_scale)
		new_arm.show()
		
		if new_arm is Area2D:
			new_arm.body_entered.connect(_on_arm_body_entered.bind(arm_damage, new_arm))
		elif new_arm.has_node("Area2D"):
			new_arm.get_node("Area2D").body_entered.connect(_on_arm_body_entered.bind(arm_damage, new_arm))
		
		var sprite = new_arm.get_node("AnimatedSprite2D")
		sprite.modulate.a = 1.0
		sprite.show()
		sprite.play("default")
		
		var arm_data = {
			"node": new_arm,
			"type": "boomerang",
			"velocity": launch_dir * arm_launch_speed
		}
		active_arms.append(arm_data)
		despawn_arm_after_delay(arm_data, 5.0)

# --- ATTACCO DA LONTANO: 1 BRACCIO GIGANTE DIRETTO ---

func spawn_big_direct_arm() -> void:
	var big_arm = arm_template.duplicate()
	get_parent().add_child(big_arm)
	big_arm.global_position = global_position
	big_arm.scale = Vector2(big_arm_scale, big_arm_scale)
	big_arm.show()
	
	if big_arm is Area2D:
		big_arm.body_entered.connect(_on_arm_body_entered.bind(big_arm_damage, big_arm))
	elif big_arm.has_node("Area2D"):
		big_arm.get_node("Area2D").body_entered.connect(_on_arm_body_entered.bind(big_arm_damage, big_arm))
	
	var sprite = big_arm.get_node("AnimatedSprite2D")
	sprite.modulate.a = 1.0
	sprite.show()
	sprite.play("default")
	
	var arm_data = {
		"node": big_arm,
		"type": "direct",
		"velocity": Vector2.ZERO
	}
	active_arms.append(arm_data)
	despawn_arm_after_delay(arm_data, 5.0)

# --- AGGIORNAMENTO E RIMOZIONE SICURA DELLE BRACCIA ---

func update_active_arms(delta: float) -> void:
	if not player: return
	
	for i in range(active_arms.size() - 1, -1, -1):
		var arm_data = active_arms[i]
		var arm_node = arm_data["node"]
		
		if not is_instance_valid(arm_node):
			active_arms.remove_at(i)
			continue
		
		var dir_to_player = (player.global_position - arm_node.global_position).normalized()
		
		if arm_data["type"] == "boomerang":
			arm_data["velocity"] += dir_to_player * arm_homing_force * delta
			arm_data["velocity"] = arm_data["velocity"].limit_length(arm_launch_speed)
			arm_node.global_position += arm_data["velocity"] * delta
			
			var sprite = arm_node.get_node("AnimatedSprite2D")
			if arm_data["velocity"].x != 0:
				sprite.flip_h = (arm_data["velocity"].x < 0)
				
		elif arm_data["type"] == "direct":
			var target_pos = player.global_position + (dir_to_player * 20.0)
			arm_node.global_position = arm_node.global_position.move_toward(target_pos, big_arm_speed * delta)
			
			var sprite = arm_node.get_node("AnimatedSprite2D")
			if dir_to_player.x != 0:
				sprite.flip_h = (dir_to_player.x < 0)

func despawn_arm_after_delay(arm_data: Dictionary, duration: float) -> void:
	await get_tree().create_timer(duration).timeout
	
	var arm_node = arm_data["node"]
	if not is_instance_valid(arm_node):
		active_arms.erase(arm_data)
		return
		
	var sprite = arm_node.get_node("AnimatedSprite2D")
	var tween = create_tween()
	tween.tween_property(sprite, "modulate:a", 0.0, 0.5)
	await tween.finished
	
	active_arms.erase(arm_data)
	if is_instance_valid(arm_node):
		arm_node.queue_free()

# --- GESTIONE DANNO AL GIOCATORE E AL BOSS ---

func _on_laser_body_entered(body: Node2D) -> void:
	if $WeaponPivot/laser/AnimatedSprite2D.visible and body.is_in_group("player"):
		damage_player(laser_damage)

func _on_arm_body_entered(body: Node2D, dmg: int, arm_node) -> void:
	if body.is_in_group("player"):
		damage_player(dmg)
		if is_instance_valid(arm_node):
			arm_node.queue_free()

func damage_player(amount: int) -> void:
	if not can_hit_player: return
	
	can_hit_player = false
	Global.life -= amount
	print("Giocatore colpito! Danno: ", amount, " | Vita rimasta: ", Global.life)
	
	if player:
		player.modulate = Color.RED
		await get_tree().create_timer(0.15).timeout
		if is_instance_valid(player):
			player.modulate = Color.WHITE
			
	if Global.life <= 0:
		print("Game Over!")
		Global.life = 100 # Ripristina la vita prima di riavviare la scena!
		get_tree().call_deferred("reload_current_scene")
		return
		
	await get_tree().create_timer(0.65).timeout
	can_hit_player = true

func _on_ranged_timer_timeout() -> void:
	if current_state == State.CHASE:
		change_state(State.ATTACK_RANGED)



func _on_animation_finished() -> void:
	if current_state == State.ATTACK_MELEE:
		change_state(State.COOLDOWN)

func take_damage(amount: int) -> void:
	current_health -= 5
	
	if boss_life_bar:
		boss_life_bar = current_health
	anim.modulate = Color.RED
	await  get_tree().create_timer(0.1).timeout
	anim.modulate = Color.WHITE
	
	if current_health <= 0:
		for arm_data in active_arms:
			if is_instance_valid(arm_data["node"]):
				arm_data["node"].queue_free()
				active_arms.clear()
				
	if current_health <= 0:
		queue_free()
