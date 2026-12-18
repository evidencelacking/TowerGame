extends RefCounted
## Outside patients as people (#703): waves set out from outside, ride to an emergency room, are counted once they are inside a
## working one, pay through the day's income, leave and are removed. Never part of the permanent population or the shops'
## customers; deterministic; a save mid-wave finds them again.

const TowerSim := preload("res://scripts/sim/tower.gd")
const People := preload("res://scripts/sim/people.gd")
const Hospital := preload("res://scripts/sim/hospital.gd")
const Ledger := preload("res://scripts/sim/ledger.gd")
const Helper := preload("res://tests/test_hospital.gd")


static func _until(t: TowerSim, minute: int) -> void:
	var guard := 0
	while t.clock.minute_of_day() != minute and guard < 2 * Helper.DAY_TICKS:
		t.step()
		guard += 1


static func run(check: Callable) -> void:
	var first := Hospital.ARRIVALS[0]
	var t := Helper._tower([["emergency_room", 3, 110]])
	var er := Helper._room(t, "emergency_room")
	var base := t.people.count()
	_until(t, first - 1)
	check.call(t.hospital.patient_count() == 0 and t.people.count() == base, "patients: nobody before the first wave")
	_until(t, first + 1)
	var wave := Hospital.outside_arrivals(1, false) / 3
	check.call(t.hospital.patient_count() == wave and t.people.count() == base + wave, "patients: a wave of real people sets out (%d)" % t.hospital.patient_count())
	var homes := 0
	for i in t.people.count():
		if t.hospital.is_patient(t.people.id_at(i)) and t.people.home_of(i) == er and t.people.work_of(i) == People.NONE:
			homes += 1
	check.call(homes == wave, "patients: each is bound to the emergency room and has no work")
	check.call(t.permanent_population() == base, "patients: never part of the permanent population")
	_until(t, first + 30)
	check.call(t.hospital.served_today == wave, "patients: those who reach the room are counted (%d)" % t.hospital.served_today)
	# Out of the shops' customers: a patient inside is not a person the shops count (the sim skips them like the audience).
	_until(t, first + Hospital.STAY_MINUTES + 20)
	check.call(t.hospital.patient_count() == 0 and t.people.count() == base, "patients: they leave and are removed once outside")
	check.call(t.hospital.served_today == wave, "patients: the day's count stays until it is paid")

	# Payment: the next morning's collect pays what was served, then starts clean.
	var before := t.ledger.balance
	var guard := 0
	while t.hospital.served_today > 0 and guard < 3 * Helper.DAY_TICKS:
		t.step()
		guard += 1
	var pays := Ledger.daily(Hospital.day_income(mini(wave * 3, Hospital.outside_arrivals(1, false)), 0, 0, 0))
	check.call(t.hospital.served_today == 0 and t.ledger.balance > before, "patients: the morning's collect pays and resets (%d)" % (t.ledger.balance - before))
	check.call(pays > 0, "patients: the day's pay is positive")

	# A hospital the lifts cannot reach earns nothing: the wave never gets in.
	var cut := Helper._tower([["emergency_room", 3, 110]])
	cut.rooms.bulldoze(cut.grid, cut.floors, cut.ledger, 0, 1, 100)
	_until(cut, first + Hospital.STAY_MINUTES + 20)
	check.call(cut.hospital.served_today == 0, "patients: no route, no one served")

	# Deterministic and saved: two seeded runs agree mid-wave, and a loaded copy goes on identically.
	var a := Helper._tower([["emergency_room", 3, 110]])
	var b := Helper._tower([["emergency_room", 3, 110]])
	_until(a, first + 20)
	_until(b, first + 20)
	check.call(a.state_hash() == b.state_hash() and a.hospital.patient_count() == b.hospital.patient_count(), "patients: two seeded runs agree mid-wave")
	var copy := TowerSim.new(1, 1)
	check.call(copy.load_state(a.save()) and copy.hospital.patient_count() == a.hospital.patient_count() and copy.hospital.served_today == a.hospital.served_today and copy.permanent_population() == a.permanent_population(), "patients: a save mid-wave finds the patients again")
	for _n in 800:
		a.step()
		copy.step()
	check.call(copy.state_hash() == a.state_hash() and copy.hospital.served_today == a.hospital.served_today, "patients: the loaded tower goes on exactly like the original")

	# A tower without an emergency room has no patients and no state.
	var none := Helper._tower([["condo", 4, 110]])
	_until(none, first + 5)
	check.call(none.hospital.patient_count() == 0 and none.hospital.hash_ints().is_empty(), "patients: no emergency room, no patients, nothing hashed")
