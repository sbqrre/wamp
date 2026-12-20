///|
fn forwarding(value : Json) -> Bool {
  guard value is Array(hops) else { return false }
  hops
  .iter()
  .all(fn(h) {
    h is Object(d) &&
    d.get("session") is Some(s) &&
    id(s) is Some(_) &&
    d.get("authid") is Some(String(_) | Null) &&
    d.get("authrole") is Some(String(_))
  })
}

///|
fn valid(code : Int32, key : String, value : Json) -> Bool {
  match (code, key) {
    (1 | 2, "agent") | (3 | 6, "message") => value is String(_)
    (16, "acknowledge" | "exclude_me" | "retain" | "disclose_me")
    | (32, "get_retained")
    | (36, "retained" | "x_acknowledged_delivery")
    | (48, "receive_progress" | "disclose_me")
    | (50 | 70, "progress")
    | (68, "receive_progress")
    | (64, "disclose_caller") => value is (True | False)
    (16, "exclude" | "eligible") =>
      value is Array(a) && a.iter().all(fn(x) { id(x) is Some(_) })
    (
      16,
      "exclude_authid"
      | "exclude_authrole"
      | "eligible_authid"
      | "eligible_authrole",
    ) => value is Array(a) && a.iter().all(fn(x) { x is String(_) })
    (36, "publisher") | (68, "caller") => id(value) is Some(_)
    (36, "publisher_authid" | "publisher_authrole")
    | (16 | 36, "transaction_hash") => value is String(_)
    (36, "topic") | (68, "procedure") => value is String(s) && uri(s)
    (16 | 32 | 36, "forward_for") => forwarding(value)
    (16 | 36, "enc_algo") =>
      value is String("cryptobox" | "mqtt" | "xbr") ||
      (value is String(s) && s.has_prefix("x_"))
    (16 | 36, "enc_serializer") =>
      value is String("json" | "msgpack" | "cbor" | "ubjson" | "flatbuffers")
    (32 | 64, "match") => value is String("exact" | "prefix" | "wildcard")
    _ => true
  }
}

///|
pub fn invalid_field(code : Int32, d : Map[String, Json]) -> String? {
  if code == 1 || code == 2 {
    guard d.get("roles") is Some(Object(roles)) && !roles.is_empty() else {
      return Some("roles")
    }
    for name, role in roles {
      let known = if code == 1 {
        name is ("publisher" | "subscriber" | "caller" | "callee")
      } else {
        name is ("broker" | "dealer")
      }
      guard known && role is Object(description) else { return Some("roles") }
      if description.get("features") is Some(value) {
        guard value is Object(features) &&
          features.values().all(fn(flag) { flag is (True | False) }) else {
          return Some("roles.features")
        }
      }
    }
  }
  for key, value in d {
    if !valid(code, key, value) {
      return Some(key)
    }
  }
  None
}
