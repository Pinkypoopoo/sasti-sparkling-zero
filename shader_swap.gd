extends RefCounted

# Gives a shader that may be on the stage new code without the risk of a frozen game.
# Godot 4.7 (Mobile): Shader.code = ... waits for the pipelines of that shader that are still being compiled beside the game, and holds the lock those very
# compilers need. Now and then both wait for each other for ever (seen as a freeze right after TARGET or the ink was switched on, about 1 start in 20 here; a
# tiny scene that rewrites six visible shaders froze 5 times out of 5, and never with the empty code first).
# Empty code first throws the old shader away before the lock is taken. Materials keep their shader object and their parameters.
static func write(shader: Shader, code: String) -> void:
	if shader.code == code:
		return
	if not shader.code.is_empty():
		shader.code = ""
	shader.code = code
