extends CharacterBody2D

@onready var boss_life_bar = $bosslife
@export var max_health: int = 100
var current_health: int = 100
enum State { CHASE, ATTACK_MELEE, ATTACK_RANGED, COOLDOWN }

var current_state: State = State.CHASE

# Variabili modificabili comodamente dall'Inspector
@export var speed: float = 180.0
@export var melee_range: float = 100.0      # Distanza orizzontale per attack1 (vicino)
@export var time_before_ranged: float = 3.0 # Secondi lontano prima di attack2

var gravity: float = ProjectSettings.get_setting("physics/2d/default_gravity")
var player: Node2D = null
var direction: int = -1

# Riferimenti ai tuoi nodi
@onready var anim: AnimatedSprite2D = $AnimatedSprite2D
@onready var ranged_timer: Timer = $RangedTimer
@onready var weapon_pivot_2: Node2D = get_node_or_null("WeaponPivot2")

func _ready() -> void:
	current_health = max_health
	$bosslife.max_value = max_health
	$bosslife.value = current_health

	
	
	current_health = max_health
	player = get_tree().get_first_node_in_group("player")
	
	# Colleghiamo i segnali via codice
	ranged_timer.timeout.connect(_on_ranged_timer_timeout)
	anim.animation_finished.connect(_on_animation_finished)
	
	# Inizia subito a inseguire
	change_state(State.CHASE)

func _physics_process(delta: float) -> void:
	# 1. Gravità sempre attiva
	if not is_on_floor():
		velocity.y += gravity * delta

	# 2. Comportamento in base allo stato
	match current_state:
		State.CHASE:
			process_chase()
		State.ATTACK_MELEE, State.ATTACK_RANGED, State.COOLDOWN:
			# Durante gli attacchi o la pausa, il boss sta fermo sul posto
			velocity.x = 0
			
	if weapon_pivot_2 and direction != 0:
		weapon_pivot_2.scale.x = direction
			
	move_and_slide()

# --- LOGICA DI INSEGUIMENTO ---
func process_chase() -> void:
	if not player: return

	# Guarda verso il giocatore e gira lo sprite
	var diff_x = player.global_position.x - global_position.x
	direction = sign(diff_x)
	if direction != 0:
		anim.flip_h = (direction < 0) # Cambia < in > se il tuo sprite guarda a sinistra di default

	# Cammina verso il giocatore
	velocity.x = direction * speed

	# Controlla se è abbastanza vicino in orizzontale per attack1
	if abs(diff_x) <= melee_range:
		change_state(State.ATTACK_MELEE)

# --- CAMBIO DI STATO ---
func change_state(new_state: State) -> void:
	current_state = new_state

	match current_state:
		State.CHASE:
			Global.can_deal_damage = false
			anim.play("move")
			ranged_timer.start(time_before_ranged)

		State.ATTACK_MELEE:
			ranged_timer.stop() # Ferma il timer perché è riuscito ad avvicinarsi!
			anim.play("attack1")
			Global.can_deal_damage = true # Attiva la possibilità di fare danno

		State.ATTACK_RANGED:
			Global.can_deal_damage = false
			# Si gira verso il giocatore prima di lanciare l'attacco a distanza
			if player:
				var diff_x = player.global_position.x - global_position.x
				if diff_x != 0:
					direction = sign(diff_x)
					anim.flip_h = (direction < 0)
			anim.play("attack2")

		State.COOLDOWN:
			Global.can_deal_damage = false # Spegne SUBITO il danno
			anim.play("idle")
			# Piccola pausa di 1 secondo dopo un attacco prima di ripartire
			await get_tree().create_timer(1.0).timeout
			if current_state == State.COOLDOWN:
				change_state(State.CHASE)

# --- SEGNALI AUTOMATICI ---

# Scatta se il boss ha inseguito per troppo tempo senza arrivare a melee_range
func _on_ranged_timer_timeout() -> void:
	if current_state == State.CHASE:
		change_state(State.ATTACK_RANGED)

# Scatta quando finisce l'animazione di un attacco
func _on_animation_finished() -> void:
	if current_state == State.ATTACK_MELEE or current_state == State.ATTACK_RANGED:
		change_state(State.COOLDOWN)
		
		
		
func take_damage(amount: int) -> void:
	current_health -= 1
	
	# Aggiorna la ProgressBar 'bosslife'
	if boss_life_bar:
		boss_life_bar.value = current_health
	
	# Lampeggia di rosso quando viene colpito
	anim.modulate = Color.RED
	await get_tree().create_timer(0.1).timeout
	anim.modulate = Color.WHITE
	
	if current_health <= 0:
		if boss_life_bar:
			boss_life_bar.visible = false # Nasconde la barra quando il boss muore
		queue_free()

