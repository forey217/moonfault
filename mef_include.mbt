///|
priv struct MefSources {
  files : Map[String, String]
  active : Array[String]
  loaded : Map[String, Bool]
  budget : XmlBudget
}

///|
fn mef_path(path : String, from? : String) -> String raise FaultError {
  guard !path.trim().is_empty() &&
    !path.has_prefix("/") &&
    !path
    .iter()
    .any(c => c <= '\u{1F}' || c == '\\' || c == ':' || c == '?' || c == '#') else {
    raise Invalid("invalid relative MEF path: " + path)
  }
  let parts : Array[String] = []
  if from is Some(parent) {
    for part in parent.split("/") {
      parts.push(part.to_owned())
    }
    ignore(parts.pop())
  }
  for part in path.split("/") {
    match part.to_owned() {
      "" | "." => ()
      ".." => {
        guard parts.pop() is Some(_) else {
          raise Invalid("MEF path escapes the source root: " + path)
        }
      }
      segment => parts.push(segment)
    }
  }
  guard !parts.is_empty() else { raise Invalid("empty MEF path: " + path) }
  parts.join("/")
}

///|
fn MefSources::read(
  self : MefSources,
  path : String,
) -> XmlNode raise FaultError {
  guard self.files.get(path) is Some(source) else {
    raise Invalid("missing MEF source: " + path)
  }
  let xml = parse_xml(source, file=path, budget=self.budget) catch {
    Invalid(message) => raise Invalid(path + ": " + message)
    Limit(message) => raise Limit(path + ": " + message)
  }
  guard xml.tag == "opsa-mef" else { raise xml.error("expected opsa-mef root") }
  xml.allow_attributes(["name"])
  xml
}

///|
fn MefSources::expand(
  self : MefSources,
  xml : XmlNode,
  path : String,
  output : Array[XmlNode],
) -> Unit raise FaultError {
  self.active.push(path)
  for node in xml.content() {
    if node.tag == "include" {
      node.leaf(["file"])
      let target = mef_path(node.require("file"), from=path)
      guard !self.active.contains(target) else {
        raise node.error(
          "cyclic MEF include: " + self.active.join(" -> ") + " -> " + target,
        )
      }
      if !self.loaded.contains(target) {
        self.expand(self.read(target), target, output)
      }
    } else {
      output.push(node)
    }
  }
  ignore(self.active.pop())
  self.loaded[path] = true
}

///|
/// Loads a static model from caller-supplied XML files keyed by relative paths.
pub fn import_mef_files(
  entry : String,
  sources : Map[String, String],
  mission_hours? : Double,
) -> MefDocument raise FaultError {
  read_mef(compose_mef_sources(entry, sources), mission_hours)
}

///|
fn compose_mef_sources(
  entry : String,
  sources : Map[String, String],
) -> XmlNode raise FaultError {
  guard sources.length() <= 64 else { raise Limit("MEF exceeds 64 sources") }
  let files : Map[String, String] = Map([])
  let mut length = 0
  for path, source in sources {
    guard source.length() <= 1000000 - length else {
      raise Limit("combined MEF XML exceeds 1000000 UTF-16 units")
    }
    length += source.length()
    let key = mef_path(path)
    guard !files.contains(key) else {
      raise Invalid("duplicate MEF source: " + key)
    }
    files[key] = source
  }
  let state : MefSources = {
    files,
    active: [],
    loaded: Map([]),
    budget: { nodes: 0, },
  }
  let path = mef_path(entry)
  let xml = state.read(path)
  let children = xml.children.filter(n => {
    n.tag == "label" || n.tag == "attributes"
  })
  state.expand(xml, path, children)
  { ..xml, children, }
}
