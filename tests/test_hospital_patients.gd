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

	# The chain: patients go on from the emergency room to imaging, an operating room and a ward, counted per room.
	var full := Helper._tower([["emergency_room", 3, 110], ["imaging", 4, 110], ["operating_room", 5, 110], ["patient_ward", 6, 110]])
	var img := Helper._room(full, "imaging")
	var opr := Helper._room(full, "operating_room")
	var ward := Helper._room(full, "patient_ward")
	var er2 := Helper._room(full, "emergency_room")
	check.call(Hospital.plan_of(4) == ["emergency_room", "imaging", "operating_room", "patient_ward"] and Hospital.plan_of(2) == ["emergency_room", "imaging"] and Hospital.plan_of(3) == ["emergency_room"], "chain: a patient's stages follow their id")
	var seen_img := 0
	var seen_op := 0
	var seen_ward := 0
	for _wave in Hospital.ARRIVALS.size():
		_until(full, Hospital.ARRIVALS[_wave] + 1)
		for _m in 200:
			full.step()
			seen_img = maxi(seen_img, full.hospital.room_served(img))
			seen_op = maxi(seen_op, full.hospital.room_served(opr))
			seen_ward = maxi(seen_ward, full.hospital.room_served(ward))
	check.call(full.hospital.room_served(er2) > 0 and full.hospital.served_total() >= full.hospital.served_today, "chain: the emergency room serves, the total counts every room (%d)" % full.hospital.served_total())
	check.call(seen_img > 0, "chain: patients are sent on to imaging (%d)" % seen_img)
	check.call(seen_op + seen_ward > 0, "chain: patients reach the operating room or ward (%d/%d)" % [seen_op, seen_ward])
	check.call(full.permanent_population() == full.people.count() - full.hospital.patient_count(), "chain: patients in later rooms are still not the population")
	# Dependency rules: no operating room (cut off), no surgery and so no ward stay.
	var no_op := Helper._tower([["emergency_room", 3, 110], ["operating_room", 10, 110], ["patient_ward", 6, 110]])
	for _wave in Hospital.ARRIVALS.size():
		_until(no_op, Hospital.ARRIVALS[_wave] + 200)
	check.call(no_op.hospital.room_served(Helper._room(no_op, "operating_room")) == 0 and no_op.hospital.room_served(Helper._room(no_op, "patient_ward")) == 0, "chain: a degraded operating room serves nobody and so no ward stay follows")
	# A save mid-chain goes on identically.
	var c := Helper._tower([["emergency_room", 3, 110], ["imaging", 4, 110], ["operating_room", 5, 110], ["patient_ward", 6, 110]])
	_until(c, first + 60)
	var cc := TowerSim.new(1, 1)
	check.call(cc.load_state(c.save()) and cc.hospital.state_ints() == c.hospital.state_ints(), "chain: a save mid-chain round-trips the stages")
	for _n in 600:
		c.step()
		cc.step()
	check.call(cc.state_hash() == c.state_hash() and cc.hospital.state_ints() == c.hospital.state_ints(), "chain: the loaded tower goes on exactly like the original")
	# A new wave leaves travelling patients alone.
	var w := Helper._tower([["emergency_room", 3, 110], ["imaging", 4, 110]])
	_until(w, first + 5)
	var n0 := w.hospital.patient_count()
	w.hospital._walk_in(1, w.rooms, w.grid, w.people)
	check.call(w.hospital.patient_count() >= n0 and n0 > 0, "wave: a new wave does not remove patients still travelling (%d -> %d)" % [n0, w.hospital.patient_count()])
