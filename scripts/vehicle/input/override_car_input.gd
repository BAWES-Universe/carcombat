extends CarInput
class_name OverrideCarInput

## Scripted input: the AI brain, tests and capture tools write `car.override_in` (the historical
## API, kept so every tool still works) and set `car.use_override`. This source reads it back.
## Bots set Combatant.want_mg / want_rocket directly, so weapons() stays neutral here.

func drive(car) -> Dictionary:
	return car.override_in
