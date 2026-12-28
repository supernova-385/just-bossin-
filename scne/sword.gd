extends Area2D

@export var damage: int = 20

@onready var collision_shape: CollisionShape2D = $CollisionShape2D
@onready var anim: AnimatedSprite2D = $AnimatedSprite2D

var is_attacking: bool = false
var has_hit_in_this_swing: bool = false

func _ready() -> void:
	# Parte spenta di sicurezza finché non attacchi
	collision_shape.disabled = true
	
	# Colleghiamo i segnali via codice
	body_entered.connect(_on_body_entered)
	anim.animation_finished.connect(_on_animation_finished)

func _process(delta: float) -> void:
	# Uso 'just_pressed' così fa un attacco per ogni clic (e non a raffica tenendo premuto)
	if Input.is_action_just_pressed("left_mouse") and not is_attacking:
		attack()

func attack() -> void:
	is_attacking = true
	has_hit_in_this_swing = false
	
	# Accende la hitbox della spada e fa partire la tua animazione!
	collision_shape.set_deferred("disabled", false)
	anim.play("attack")

# Quando l'animazione "attack" finisce, spegne la hitbox e permette di attaccare di nuovo
func _on_animation_finished() -> void:
	if anim.animation == "attack":
		collision_shape.set_deferred("disabled", true)
		is_attacking = false
		# Opzionale: se hai un'animazione "idle" per la spada, scommenta la riga sotto:
		# anim.play("idle")

# Quando la lama tocca un corpo (il Boss)
func _on_body_entered(body: Node2D) -> void:
	# Colpisce solo una volta per fendente e ignora il giocatore stesso
	if not has_hit_in_this_swing and body.has_method("take_damage") and not body.is_in_group("player"):
		has_hit_in_this_swing = true
		body.take_damage(damage)
