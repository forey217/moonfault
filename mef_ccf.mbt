///|
fn XmlNode::scalar(self : XmlNode, t : MefTable) -> Double raise FaultError {
  guard self.children.length() == 1 else {
    raise self.error("expected one expression")
  }
  self.structural()
  let n = self.children[0]
  t.check_expression(n, "", Map([]), Map([]), 0)
  let p = t.expression(n, "", Map([]), Map([]), 0)
  valid_probability(p)
  p
}

///|
fn combinations(n : Int32, k : Int32) -> Double {
  let mut v = 1.0
  for i = 1; i <= k; i = i + 1 {
    v = v * (n - i + 1).to_double() / i.to_double()
  }
  v
}

///|
fn expand_groups(
  groups : Array[XmlNode],
  t : MefTable,
  basics : Array[MefBasic],
  gates : Array[FormulaGate],
) -> Unit raise FaultError {
  let used : Map[String, Bool] = Map([])
  let names : Map[String, Bool] = Map([])
  for group in groups {
    group.allow_attributes(["name", "model"])
    let id = group.require("name")
    validate_mef_name(id)
    guard !names.contains(id) else { raise group.error("duplicate group") }
    names[id] = true
    let model = group.require("model")
    let ms : Array[String] = []
    let fs : Map[String, Double] = Map([])
    let mut distribution = None
    for node in group.content() {
      match node.tag {
        "members" => {
          node.allow_attributes([])
          node.structural()
          guard ms.is_empty() &&
            node.children.length() >= 2 &&
            node.children.length() <= 6 else {
            raise node.error("expected one list of 2..6 members")
          }
          for m in node.children {
            guard m.tag == "basic-event" else {
              raise m.error("expected basic-event")
            }
            m.leaf(["name"])
            let d = t.read_reference(m, "", "basic-event")
            guard !used.contains(d.path) && d.body.is_empty() else {
              raise m.error("repeated CCF member or conflicting probability")
            }
            used[d.path] = true
            ms.push(d.path)
          }
        }
        "distribution" => {
          node.allow_attributes([])
          guard distribution is None else {
            raise node.error("duplicate distribution")
          }
          distribution = Some(node.scalar(t))
        }
        "factors" | "factor" => {
          guard fs.is_empty() else {
            raise node.error("duplicate factor block")
          }
          let entries = if node.tag == "factor" {
            [node]
          } else {
            node.allow_attributes([])
            node.structural()
            guard !node.children.is_empty() else {
              raise node.error("empty factors")
            }
            node.children
          }
          for i, f in entries {
            guard f.tag == "factor" else { raise f.error("expected factor") }
            f.allow_attributes(["level"])
            let start = if model == "MGL" || model == "beta-factor" {
              2
            } else {
              1
            }
            let level = if f.get("level") is Some(_) {
              xml_int(f, "level")
            } else {
              i + start
            }
            guard !fs.contains(level.to_string()) else {
              raise f.error("duplicate factor level")
            }
            fs[level.to_string()] = f.scalar(t)
          }
        }
        _ => raise node.error("unknown group child")
      }
    }
    guard distribution is Some(q) && ms.length() >= 2 else {
      raise group.error("missing distribution or members")
    }
    let n = ms.length()
    let count = match model {
      "MGL" => n - 1
      "alpha-factor" | "phi-factor" => n
      "beta-factor" => 1
      _ => raise group.error("unknown CCF model")
    }
    guard fs.length() == count else { raise group.error("wrong factor count") }
    let weights : Array[Double] = [0.0]
    let mut denom = 0.0
    let mut remain = 1.0
    for k = 1; k <= n; k = k + 1 {
      let w = match model {
        "beta-factor" => {
          let beta = fs
            .get("2")
            .unwrap_or(fs.get(n.to_string()).unwrap_or(-1.0))
          guard beta >= 0.0 else { raise group.error("bad beta level") }
          if k == 1 {
            1.0 - beta
          } else if k == n {
            beta
          } else {
            0.0
          }
        }
        "MGL" => {
          let rho = if k == n {
            0.0
          } else {
            guard fs.get((k + 1).to_string()) is Some(v) else {
              raise group.error("missing MGL level")
            }
            v
          }
          let part = remain * (1.0 - rho)
          remain = remain * rho
          part
        }
        _ => {
          guard fs.get(k.to_string()) is Some(v) else {
            raise group.error("missing factor level")
          }
          if model == "alpha-factor" {
            v * k.to_double()
          } else {
            v
          }
        }
      }
      weights.push(w)
      denom = denom + w
    }
    guard denom > 0.0 &&
      (model != "phi-factor" || (denom - 1.0).abs() < 1.0e-10) else {
      raise group.error("invalid factor normalization")
    }
    let inputs : Array[Array[Formula]] = ms.map(_ => [])
    for mask = 1; mask < 1 << n; mask = mask + 1 {
      let mut k = 0
      for i = 0; i < n; i = i + 1 {
        if (mask & (1 << i)) != 0 {
          k = k + 1
        }
      }
      if model == "beta-factor" && k != 1 && k != n {
        continue
      }
      let key = "_ccf_" + id + "_" + mask.to_string()
      guard !t.occupied.contains(key) &&
        !t.implicit_basics.contains(key) &&
        !t.public_names.contains(key) else {
        raise group.error("generated name collision")
      }
      // Phi specifies per-subset factors directly (SCRAM PhiFactorModel).
      let p = if model == "phi-factor" {
        q * weights[k]
      } else {
        q * (weights[k] / denom) / combinations(n - 1, k - 1)
      }
      basics.push({ id: key, probability: Some(p), })
      for i = 0; i < n; i = i + 1 {
        if (mask & (1 << i)) != 0 {
          inputs[i].push(EventRef(key))
        }
      }
    }
    for i, m in ms {
      gates.push({ id: m, formula: Any(inputs[i]), })
    }
  }
  let retained = basics.filter(b => !used.contains(b.id))
  basics.clear()
  for b in retained {
    basics.push(b)
  }
}
