///|
priv struct PeriodicTestState {
  available : Double
  unavailable : Double
}

///|
priv struct PeriodicTestTransition {
  from_available : PeriodicTestState
  from_repair : PeriodicTestState
}

///|
fn periodic_failure(failure_exposure : Double) -> PeriodicTestState {
  {
    available: @math.exp(-failure_exposure),
    unavailable: -@math.expm1(-failure_exposure),
  }
}

///|
fn periodic_repair(
  failure_exposure : Double,
  repair_exposure : Double,
) -> PeriodicTestState {
  if repair_exposure == 0.0 || failure_exposure.is_inf() {
    return { available: 0.0, unavailable: 1.0, }
  }
  if repair_exposure.is_inf() {
    return periodic_failure(failure_exposure)
  }
  let slow = if failure_exposure < repair_exposure {
    failure_exposure
  } else {
    repair_exposure
  }
  let gap = (failure_exposure - repair_exposure).abs()
  let decay = @math.exp(-slow)
  let integral = if gap == 0.0 { 1.0 } else { -@math.expm1(-gap) / gap }
  // Integrate the repair density times the survival probability after repair.
  let available = repair_exposure * integral * decay
  // Unavailability is the sum of unfinished repair and failure after repair.
  // Evaluating it separately preserves small probabilities near full recovery.
  let after_repair = -@math.expm1(-slow) - slow * integral * decay
  let unavailable = @math.exp(-repair_exposure) +
    (if after_repair < 0.0 { 0.0 } else { after_repair })
  { available, unavailable, }
}

///|
fn periodic_transition(
  failure_rate : Double,
  repair_rate : Double,
  duration : Double,
) -> PeriodicTestTransition {
  let failure = failure_rate * duration
  {
    from_available: periodic_failure(failure),
    from_repair: periodic_repair(failure, repair_rate * duration),
  }
}

///|
fn PeriodicTestTransition::apply(
  self : PeriodicTestTransition,
  state : PeriodicTestState,
) -> PeriodicTestState {
  let available = state.available * self.from_available.available +
    state.unavailable * self.from_repair.available
  let unavailable = state.available * self.from_available.unavailable +
    state.unavailable * self.from_repair.unavailable
  let total = available + unavailable
  { available: available / total, unavailable: unavailable / total, }
}

///|
fn periodic_test_probability(
  node : XmlNode,
  operands : Array[Double],
) -> Double raise FaultError {
  let finite_repair = operands.length() == 5
  let rate = operands[0]
  let repair = if finite_repair { operands[1] } else { 0.0 }
  let interval = operands[operands.length() - 3]
  let first_test = operands[operands.length() - 2]
  let time = operands[operands.length() - 1]
  guard rate >= 0.0 &&
    repair >= 0.0 &&
    interval > 0.0 &&
    first_test >= 0.0 &&
    time >= 0.0 else {
    raise node.error(
      "periodic-test needs a positive interval and nonnegative rates/times",
    )
  }
  if rate == 0.0 || time < first_test || (finite_repair && repair == 0.0) {
    return periodic_failure(rate * time).unavailable
  }
  // Reduce the times first so subtracting a large mission time retains the offset.
  let phase = time % interval - first_test % interval
  let age = if phase < 0.0 { phase + interval } else { phase }
  if !finite_repair {
    return periodic_failure(rate * age).unavailable
  }
  // Round the completed count after removing the partial interval.
  let mut cycles = @math.floor((time - first_test - age) / interval + 0.5)
  guard cycles >= 0.0 && cycles <= 562949953421312.0 else {
    raise Limit("periodic-test exceeds 2^49 complete repair cycles")
  }
  let mut state = periodic_failure(rate * first_test)
  if cycles > 0.0 {
    let mut transition = periodic_transition(rate, repair, interval)
    // After each test all unavailable components are in repair. Squaring the
    // two-state transition advances many full cycles without a per-test loop.
    while cycles > 0.0 {
      if cycles % 2.0 == 1.0 {
        state = transition.apply(state)
      }
      cycles = @math.floor(cycles / 2.0)
      if cycles > 0.0 {
        transition = {
          from_available: transition.apply(transition.from_available),
          from_repair: transition.apply(transition.from_repair),
        }
      }
    }
  }
  periodic_transition(rate, repair, age).apply(state).unavailable
}
