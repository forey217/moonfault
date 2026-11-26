///|
fn expression_test_probability(
  expr : String,
  mission_hours? : Double,
) -> Double raise FaultError {
  let source = "<opsa-mef><define-fault-tree name=\"T\"><define-gate name=\"top\"><basic-event name=\"a\"/></define-gate></define-fault-tree><model-data><define-basic-event name=\"a\">" +
    expr +
    "</define-basic-event></model-data></opsa-mef>"
  let doc = match mission_hours {
    Some(hours) => import_mef_at(source, hours)
    None => import_mef(source)
  }
  doc.compile("", Map([]), []).probability(Map([]), Map([]))
}

///|
test "MEF mission time builds independent single-time probability snapshots" {
  let expr = "<exponential><float value=\"0.01\"/><system-mission-time/></exponential>"
  assert_eq(expression_test_probability(expr, mission_hours=0.0), 0.0)
  let p = expression_test_probability(expr, mission_hours=100.0)
  assert_true((p - (1.0 - @math.exp(-1.0))).abs() < 1.0e-14)
}

///|
test "MEF periodic tests reset on the schedule and preserve a small test offset" {
  let expression = "<periodic-test><float value=\"0.1\"/><int value=\"8\"/><int value=\"1\"/><system-mission-time/></periodic-test>"
  assert_eq(expression_test_probability(expression, mission_hours=17.0), 0.0)
  let p = expression_test_probability(expression, mission_hours=1.0e300)
  assert_true((p - (1.0 - @math.exp(-0.7))).abs() < 1.0e-14)
}

///|
test "MEF periodic tests keep detected failures unavailable until exponential repair" {
  let expression = "<periodic-test><float value=\"0.01\"/><float value=\"0.2\"/><int value=\"20\"/><int value=\"10\"/><system-mission-time/></periodic-test>"
  let first = expression_test_probability(expression, mission_hours=10.0)
  assert_true((first - (1.0 - @math.exp(-0.1))).abs() < 1.0e-14)
  let after_repair = expression_test_probability(expression, mission_hours=15.0)
  let available = @math.exp(-0.15) +
    first * 0.2 / 0.19 * (@math.exp(-0.05) - @math.exp(-1.0))
  assert_true((after_repair - (1.0 - available)).abs() < 1.0e-14)
}

///|
test "MEF stable time distributions and Boolean condition across backends" {
  let p = expression_test_probability(
    "<exponential><float value=\"1e-20\"/><int value=\"1\"/></exponential>",
  )
  assert_true((p / 1.0e-20 - 1.0).abs() < 1.0e-12)
  assert_eq(
    expression_test_probability(
      "<GLM><float value=\"0.3\"/><float value=\"1e308\"/><float value=\"1e308\"/><int value=\"0\"/></GLM>",
    ),
    0.3,
  )
  assert_eq(
    expression_test_probability(
      "<GLM><float value=\"0.3\"/><float value=\"1e308\"/><float value=\"1e308\"/><int value=\"1\"/></GLM>",
    ),
    0.5,
  )
  assert_eq(
    expression_test_probability(
      "<ite><bool value=\"true\"/><float value=\"0.25\"/><div><int value=\"1\"/><int value=\"0\"/></div></ite>",
    ),
    0.25,
  )
  let w = expression_test_probability(
    "<Weibull><float value=\"1e300\"/><float value=\"0.1\"/><int value=\"0\"/><float value=\"1e-300\"/></Weibull>",
  )
  assert_true((w / 1.0e-60 - 1.0).abs() < 1.0e-12)
}

///|
test "MEF mathematical functions have consistent scalar values across targets" {
  assert_eq(
    expression_test_probability(
      "<div><int value=\"4294967296\"/><float value=\"8589934592\"/></div>",
    ),
    0.5,
  )
  let p = expression_test_probability(
    "<div><acos><int value=\"0\"/></acos><pi/></div>",
  )
  assert_true((p - 0.5).abs() < 1.0e-14)
  assert_eq(
    expression_test_probability(
      "<div><mean><float value=\"1e308\"/><float value=\"1e308\"/></mean><float value=\"1e308\"/></div>",
    ),
    1.0,
  )
  assert_eq(
    expression_test_probability(
      "<neg><mod><float value=\"-0.5\"/><int value=\"2\"/></mod></neg>",
    ),
    0.5,
  )
}

///|
test "MEF arithmetic catches invalid intermediate even if final value looks usable" {
  try
    expression_test_probability(
      "<div><float value=\"1e308\"/><float value=\"1e-308\"/><float value=\"1e308\"/></div>",
    )
  catch {
    FaultError::Invalid(_) => ()
    _ => fail("expected numerical error")
  } noraise {
    _ => fail("overflow must not become an apparent probability")
  }
  try
    expression_test_probability(
      "<ite><bool value=\"true\"/><float value=\"0.2\"/><parameter name=\"missing\"/></ite>",
    )
  catch {
    FaultError::Invalid(_) => ()
    _ => fail("expected unknown reference error")
  } noraise {
    _ => fail("dead branch must still be structurally validated")
  }
}
