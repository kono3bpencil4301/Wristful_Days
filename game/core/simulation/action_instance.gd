class_name ActionInstance
extends RefCounted

enum Status {
	PENDING,
	RUNNING,
	COMPLETED,
	CANCELED,
	FAILED
}

var instance_id: int = 0
var definition_id: StringName
var participants: Array[StringName] = []
var status: Status = Status.PENDING
var started_at: int = -1
var progressed_minutes: int = 0
var finished_at: int = -1
var finish_reason: StringName


func snapshot() -> Dictionary:
	return {
		"instance_id": instance_id,
		"definition_id": definition_id,
		"participants": participants.duplicate(),
		"status": status,
		"started_at": started_at,
		"progressed_minutes": progressed_minutes,
		"finished_at": finished_at,
		"finish_reason": finish_reason
	}


func is_terminal() -> bool:
	return status == Status.COMPLETED or status == Status.CANCELED or status == Status.FAILED
