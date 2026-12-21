///|
pub fn uri(s : String, strict~ : Bool = false) -> Bool {
  if s.has_prefix("\u{0}") {
    return false
  }
  let mut empty = true
  for c in s {
    if c == '.' {
      if empty {
        return false
      }
      empty = true
    } else {
      if c == '#' || c.is_whitespace() {
        return false
      }
      if strict && !(c is ('a'..<='z' | '0'..<='9' | '_')) {
        return false
      }
      empty = false
    }
  }
  !empty
}

///|
/// Inspect original digits before relying on the rounded binary64 value.
pub fn id(value : Json) -> Int64? {
  guard value is Number(n, repr~) && n >= 1 && n <= 9007199254740992.0 else {
    return None
  }
  let i = n.to_int64()
  if i.to_double() != n {
    return None
  }
  if repr is Some(raw) && raw != i.to_string() {
    return None
  }
  Some(i)
}
