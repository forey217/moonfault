///|
fn report_num(n : XmlNode, key : String) -> Double raise FaultError {
  let value = @string.parse_double(n.require(key).trim()) catch {
    _ => raise n.error("invalid number " + key)
  }
  expression_finite(n, value)
}

///|
fn report_count(
  n : XmlNode,
  key : String,
  expected : Int32,
) -> Unit raise FaultError {
  if n.get(key) is Some(_) && xml_int(n, key) != expected {
    raise n.error("inconsistent " + key)
  }
}

///|
fn validate_products(n : XmlNode) -> Unit raise FaultError {
  n.allow_attributes(["name", "description", "products", "basic-events"])
  report_count(n, "products", n.children.length())
  let ids : Map[String, Bool] = Map([])
  for p in n.children {
    guard p.tag == "product" else { raise p.error("expected product") }
    p.structural()
    p.allow_attributes(["order"])
    report_count(p, "order", p.children.length())
    guard p.get("order") is None || !p.children.is_empty() else {
      raise p.error("order must be positive")
    }
    let seen : Map[String, Bool] = Map([])
    for l in p.children {
      let b = if l.tag == "not" {
        l.structural()
        l.allow_attributes([])
        guard l.children.length() == 1 else {
          raise l.error("expected one negated event")
        }
        l.children[0]
      } else {
        l
      }
      guard b.tag == "basic-event" else {
        raise b.error("expected basic event")
      }
      b.leaf(["name"])
      let key = b.require("name")
      guard !key.is_empty() && !seen.contains(key) else {
        raise b.error("empty or duplicate literal")
      }
      seen[key] = true
      ids[key] = true
    }
  }
  report_count(n, "basic-events", ids.length())
}

///|
fn validate_measure(n : XmlNode) -> Unit raise FaultError {
  n.allow_attributes(["name", "description"])
  let ranks = Map([
    ("mean", 1),
    ("standard-deviation", 2),
    ("confidence-range", 3),
    ("error-factor", 4),
    ("quantiles", 5),
  ])
  let mut last = 0
  for c in n.children {
    guard ranks.get(c.tag) is Some(rank) && rank > last else {
      raise c.error("unknown, repeated or unordered measure")
    }
    last = rank
    if rank == 3 || rank == 4 {
      let p = report_num(c, "percentage")
      guard p > 0 && p < 100 else { raise c.error("invalid percentage") }
    }
    match c.tag {
      "confidence-range" => {
        c.leaf(["percentage", "lower-bound", "upper-bound"])
        guard report_num(c, "lower-bound") <= report_num(c, "upper-bound") else {
          raise c.error("reversed interval")
        }
      }
      "quantiles" => {
        c.structural()
        c.allow_attributes(["number"])
        guard !c.children.is_empty() &&
          xml_int(c, "number") == c.children.length() else {
          raise c.error("wrong bin count")
        }
        for i, b in c.children {
          b.leaf(["number", "mean", "lower-bound", "upper-bound"])
          guard b.tag == "quantile" && xml_int(b, "number") == i + 1 else {
            raise b.error("expected consecutive quantile")
          }
          for key in ["mean", "lower-bound", "upper-bound"] {
            if b.get(key) is Some(_) {
              ignore(report_num(b, key))
            }
          }
          if b.get("lower-bound") is Some(_) &&
            b.get("upper-bound") is Some(_) &&
            report_num(b, "lower-bound") > report_num(b, "upper-bound") {
            raise b.error("reversed bin")
          }
        }
      }
      _ => {
        c.leaf(if rank == 4 { ["percentage", "value"] } else { ["value"] })
        let v = report_num(c, "value")
        guard rank == 1 || (rank == 2 && v >= 0) || (rank == 4 && v > 0) else {
          raise c.error("invalid measure value")
        }
      }
    }
  }
}

///|
/// Validate and reserialize one Open-PSA chapter 9 report fragment.
pub fn normalize_report(xml : String) -> String raise FaultError {
  let n = parse_xml(xml)
  n.structural()
  match n.tag {
    "sum-of-products" => validate_products(n)
    "measure" => validate_measure(n)
    "curve" => {
      n.allow_attributes([
        "name", "description", "X-title", "Y-title", "Z-title", "X-unit", "Y-unit",
        "Z-unit",
      ])
      for suffix in ["-title", "-unit"] {
        let x = n.get("X" + suffix)
        let y = n.get("Y" + suffix)
        guard (x is None) == (y is None) &&
          (x is Some(_) || n.get("Z" + suffix) is None) else {
          raise n.error("incomplete axis metadata")
        }
      }
      for p in n.children {
        guard p.tag == "point" else { raise p.error("expected point") }
        p.leaf(["X", "Y", "Z"])
        ignore(report_num(p, "X"))
        ignore(report_num(p, "Y"))
        if p.get("Z") is Some(_) {
          ignore(report_num(p, "Z"))
        }
      }
    }
    _ => raise n.error("unknown report")
  }
  try {
    let w = @xml.Writer::new()
    n.write(w)
    w.to_string() + "\n"
  } catch {
    _ => raise Invalid("report serialization failed")
  }
}

///|
pub fn Tree::product_report(
  self : Tree,
  budget : Int32,
) -> String raise FaultError {
  let terms = self.prime_implicants(budget)
  let ids : Map[String, Bool] = Map([])
  for term in terms {
    for l in term {
      ids[l.event] = true
    }
  }
  let w = @xml.Writer::new()
  try {
    w.start_element("sum-of-products", [
      ("name", "primes"),
      ("basic-events", ids.length().to_string()),
      ("products", terms.length().to_string()),
    ])
    for term in terms {
      w.start_element(
        "product",
        if term.is_empty() {
          []
        } else {
          [("order", term.length().to_string())]
        },
      )
      for l in term {
        if !l.failed {
          w.start_element("not", [])
        }
        w.empty_element("basic-event", [("name", l.event)])
        if !l.failed {
          w.end_element("not")
        }
      }
      w.end_element("product")
    }
    w.end_element("sum-of-products")
  } catch {
    _ => raise Invalid("cannot write products")
  }
  normalize_report(
    w.to_string() catch {
      _ => raise Invalid("cannot finish report")
    },
  )
}

///|
pub fn Tree::measure_report(self : Tree) -> String raise FaultError {
  let p = self.probability(Map([]), Map([]))
  normalize_report(
    "<measure name=\"topIndicator\"><mean value=\"" +
    p.to_string() +
    "\"/></measure>",
  )
}

///|
pub fn mission_curve(
  source : String,
  top : String,
  times : Array[Double],
) -> String raise FaultError {
  guard times.length() > 0 && times.length() <= 128 else {
    raise Limit("expected 1..128 mission times")
  }
  let buf = StringBuilder()
  buf.write_string(
    "<curve name=\"mission\" X-title=\"Hours\" Y-title=\"Probability\">",
  )
  for h in times {
    let p = import_mef_at(source, h)
      .compile(top, Map([]), [])
      .probability(Map([]), Map([]))
    buf.write_string(
      "<point X=\"" + h.to_string() + "\" Y=\"" + p.to_string() + "\"/>",
    )
  }
  buf.write_string("</curve>")
  normalize_report(buf.to_string())
}
