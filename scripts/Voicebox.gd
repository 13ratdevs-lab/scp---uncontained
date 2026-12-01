class_name VoiceboxRow
extends Resource

enum CommandType {
	OPEN,
	LURE,
	CLEAR,
	DISTRACT, 
}

@export var speaker_name: String = "D-Class Voicebox"
@export var icon: Texture2D
@export var voicelines: Array[AudioStream] = []
@export var voiceline_labels: Array[String] = []
@export var voiceline_commands: Array[CommandType] = []
