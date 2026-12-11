extends CarInput
class_name RemoteCarInput

## Input for a car owned by another machine. The network layer pushes the latest frames it
## received; the car then animates wheels / boost FX from them. Online, remote cars are placed by
## interpolated snapshots (owner-authoritative movement), so this only feeds cosmetics and any
## local prediction. Offline it is unused.

var drive_frame := CarInput.neutral_drive()
var weapons_frame := CarInput.neutral_weapons()


func push(drive_in: Dictionary, weapons_in: Dictionary = {}) -> void:
	for k in drive_in:
		drive_frame[k] = drive_in[k]
	for k in weapons_in:
		weapons_frame[k] = weapons_in[k]


func drive(_car) -> Dictionary:
	return drive_frame


func weapons(_car) -> Dictionary:
	return weapons_frame
