///|
test "MEF public import composes files and supplies mission time" {
  let document = import_mef_files(
    "main.xml",
    Map([
      (
        "main.xml", "<opsa-mef><include file=\"input/events.xml\"/><define-fault-tree name=\"T\"><define-gate name=\"top\"><basic-event name=\"a\"/></define-gate></define-fault-tree></opsa-mef>",
      ),
      (
        "input/events.xml", "<opsa-mef><model-data><define-basic-event name=\"a\"><exponential><float value=\"0.001\"/><system-mission-time/></exponential></define-basic-event></model-data></opsa-mef>",
      ),
    ]),
    mission_hours=100.0,
  )
  let actual = document
    .compile("T.top", Map([]), [])
    .probability(Map([]), Map([]))
  assert_true((actual - 0.09516258196404043).abs() < 1.0e-14)
}
