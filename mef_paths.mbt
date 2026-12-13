///|
priv struct SequencePath {
  origin : String
  quantified : Bool
  tree : String
  sequence : String
  states : Array[String]
  weight : Double
  conditions : Array[Formula]
}

///|
priv struct PathWalker {
  mut origin : String
  mut trail : Array[String]
  mut collects : Int32
  table : MefTable
  name : String
  sequences : Map[String, XmlNode]
  branches : Map[String, XmlNode]
  columns : Map[String, Int32]
  rules : Map[String, XmlNode]
  paths : Array[SequencePath]
  mut steps : Int32
}

///|
fn PathWalker::collect_items(
  self : PathWalker,
  nodes : Array[XmlNode],
  conditions : Array[Formula],
  depth : Int32,
) -> Double raise FaultError {
  guard depth <= 48 else { raise Limit("recursive instructions") }
  let mut weight = 1.0
  for node in nodes {
    self.steps += 1
    guard self.steps <= 10000 else { raise Limit("event instruction budget") }
    node.structural()
    match node.tag {
      "collect-expression" => {
        node.allow_attributes([])
        self.collects += 1
        weight = weight * node.scalar(self.table)
      }
      "collect-formula" => {
        node.allow_attributes([])
        guard node.children.length() == 1 && conditions.length() < 64 else {
          raise node.error("expected one formula, at most 64 per path")
        }
        conditions.push(self.table.formula(node.children[0], "", Map([])))
      }
      "if" => {
        node.allow_attributes([])
        let c = node.children
        guard c.length() == 2 || c.length() == 3 else {
          raise node.error("expected if test and one or two instructions")
        }
        let chosen = if self.matches(c[0]) { 1 } else { 2 }
        if chosen < c.length() {
          weight = weight *
            self.collect_items([c[chosen]], conditions, depth + 1)
        }
      }
      "block" => {
        node.allow_attributes([])
        weight = weight *
          self.collect_items(node.children, conditions, depth + 1)
      }
      "rule" => {
        node.leaf(["name"])
        guard self.rules.get(node.require("name")) is Some(r) else {
          raise node.error("unknown rule")
        }
        weight = weight * self.collect_items(r.content(), conditions, depth + 1)
      }
      _ => raise node.error("unsupported event instruction")
    }
  }
  weight
}

///|
fn PathWalker::walk(
  self : PathWalker,
  node : XmlNode,
  prefix_conds : Array[Formula],
  states : Array[String],
  previous : Int32,
  prob : Double,
  depth : Int32,
) -> Unit raise FaultError {
  self.steps += 1
  guard depth <= 64 && self.paths.length() < 1024 && self.steps <= 10000 else {
    raise Limit("event path budget or recursive branch")
  }
  self.trail = states
  let nodes = node.content()
  guard nodes.pop() is Some(end) else {
    raise node.error("missing event branch terminal")
  }
  let conditions = prefix_conds.copy()
  let weight = prob * self.collect_items(nodes, conditions, 0)
  match end.tag {
    "fork" => {
      end.allow_attributes(["functional-event"])
      end.structural()
      let name = end.require("functional-event")
      guard self.columns.get(name) is Some(index) &&
        index > previous &&
        !end.children.is_empty() else {
        raise end.error("invalid functional event order or empty fork")
      }
      let seen : Map[String, Bool] = Map([])
      let baseline = self.collects
      for path in end.children {
        self.collects = baseline
        path.allow_attributes(["state"])
        let state = path.require("state")
        validate_mef_name(state)
        guard path.tag == "path" && !seen.contains(state) else {
          raise path.error("duplicate state or invalid path")
        }
        seen[state] = true
        let trail = states.copy()
        trail.push(name + "=" + state)
        self.walk(path, conditions, trail, index, weight, depth + 1)
      }
    }
    "branch" => {
      end.leaf(["name"])
      guard self.branches.get(end.require("name")) is Some(branch) else {
        raise end.error("unknown branch")
      }
      self.walk(branch, conditions, states, previous, weight, depth + 1)
    }
    "sequence" => {
      end.leaf(["name"])
      let sequence = end.require("name")
      guard self.sequences.get(sequence) is Some(s) else {
        raise end.error("unknown sequence")
      }
      let p = weight * self.collect_items(s.content(), conditions, 0)
      self.paths.push({
        tree: self.name,
        origin: self.origin,
        quantified: !conditions.is_empty() || self.collects > 0,
        sequence,
        states,
        weight: p,
        conditions,
      })
    }
    _ => raise end.error("expected fork, branch or sequence")
  }
}

///|
fn parse_paths(
  t : MefTable,
  trees : Array[XmlNode],
  rules : Map[String, XmlNode],
  origins : Map[String, XmlNode],
) -> Array[SequencePath] raise FaultError {
  let paths : Array[SequencePath] = []
  let seen : Map[String, Bool] = Map([])
  for tree in trees {
    tree.allow_attributes(["name"])
    let name = tree.require("name")
    validate_mef_name(name)
    guard !seen.contains(name) else { raise tree.error("duplicate event tree") }
    seen[name] = true
    let w : PathWalker = {
      table: t,
      origin: "",
      collects: 0,
      trail: [],
      name,
      sequences: Map([]),
      branches: Map([]),
      columns: Map([]),
      rules,
      paths,
      steps: 0,
    }
    let items = tree.content()
    guard items.pop() is Some(initial) && initial.tag == "initial-state" else {
      raise tree.error("expected final initial-state")
    }
    initial.allow_attributes([])
    for d in items {
      d.allow_attributes(["name"])
      let key = d.require("name")
      validate_mef_name(key)
      match d.tag {
        "define-functional-event" if !w.columns.contains(key) &&
          d.content().is_empty() => w.columns[key] = w.columns.length()
        "define-branch" if !w.branches.contains(key) => w.branches[key] = d
        "define-sequence" if !w.sequences.contains(key) => w.sequences[key] = d
        _ => raise d.error("invalid or duplicate event tree definition")
      }
    }
    let mut linked = false
    for id, o in origins {
      if o.get("event-tree").unwrap_or(id) != name {
        continue
      }
      linked = true
      w.origin = id
      w.collects = 0
      let args = o.content()
      let conditions : Array[Formula] = []
      let mut weight = 1.0
      guard args.length() <= 1 else {
        raise o.error("at most one initiating item")
      }
      if !args.is_empty() {
        match args[0].tag {
          "gate" | "basic-event" =>
            conditions.push(t.formula(args[0], "", Map([])))
          "parameter" => {
            t.check_expression(args[0], "", Map([]), Map([]), 0)
            weight = t.expression(args[0], "", Map([]), Map([]), 0)
            valid_probability(weight)
            w.collects = 1
          }
          _ => raise o.error("unsupported initiating item")
        }
      }
      w.walk(initial, conditions, [], -1, weight, 0)
    }
    if !linked {
      w.walk(initial, [], [], -1, 1.0, 0)
    }
  }
  for id, o in origins {
    guard seen.contains(o.get("event-tree").unwrap_or(id)) else {
      raise o.error("unresolved event tree")
    }
  }
  paths
}

///|
fn PathWalker::matches(self : PathWalker, n : XmlNode) -> Bool raise FaultError {
  n.structural()
  match n.tag {
    "test-initiating-event" => {
      n.leaf(["name"])
      n.require("name") == self.origin
    }
    "test-functional-event" => {
      n.leaf(["name", "state"])
      let id = n.require("name")
      guard self.columns.contains(id) else {
        raise n.error("unknown functional event")
      }
      self.trail.contains(id + "=" + n.require("state"))
    }
    "and" | "or" => {
      n.allow_attributes([])
      guard n.children.length() >= 2 else {
        raise n.error("expected multiple predicates")
      }
      let mut result = n.tag == "and"
      for c in n.children {
        let v = self.matches(c)
        result = if n.tag == "and" { result && v } else { result || v }
      }
      result
    }
    "not" => {
      n.allow_attributes([])
      guard n.children.length() == 1 else {
        raise n.error("expected one predicate")
      }
      !self.matches(n.children[0])
    }
    _ => raise n.error("unsupported event predicate")
  }
}

///|
/// Evaluate explicit collects, including any initiating item.
pub fn MefDocument::sequences(
  self : MefDocument,
  probabilities : Map[String, Double],
) -> Json raise FaultError {
  self.validate_probabilities(probabilities)
  let rows : Array[Json] = []
  for path in self.paths {
    let mut p = path.weight
    if !path.conditions.is_empty() {
      let events = self.basics.map(b => {
        guard probabilities.get(b.id).unwrap_or(b.probability.unwrap_or(-1.0))
          is v &&
          v >= 0.0 else {
          raise Invalid("missing probability for " + b.id)
        }
        Event::{ id: b.id, probability: v, }
      })
      let gates = self.gates.copy()
      gates.push({ id: "@event-path", formula: All(path.conditions), })
      let tree = compile_logic(
        { events, houses: self.houses, gates, top: "@event-path", },
        [],
      )
      p = p * tree.probability(Map([]), Map([]))
    }
    rows.push(
      jo([
        ("tree", Json::string(path.tree)),
        ("sequence", Json::string(path.sequence)),
        ("states", @json.to_json(path.states)),
        (
          "initiating_event",
          if path.origin == "" {
            Json::null()
          } else {
            Json::string(path.origin)
          },
        ),
        (
          "probability",
          if path.quantified {
            Json::number(p)
          } else {
            Json::null()
          },
        ),
      ]),
    )
  }
  Json::array(rows)
}
