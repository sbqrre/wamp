///|
/// Wrap application bytes using the WAMP JSON binary convention.
pub fn binary(bytes : Bytes) -> Json {
  Json::string("\u{0}" + @base64.encode(bytes, padding=true))
}

///|
pub fn unbinary(value : Json) -> Bytes raise ProtocolViolation {
  guard value is String(s) && s.has_prefix("\u{0}") else {
    raise ProtocolViolation("binary prefix")
  }
  let data = @base64.decode(s[1:], ignore_whitespace=false) catch {
    _ => raise ProtocolViolation("base64")
  }
  guard binary(data) == value else { raise ProtocolViolation("base64 padding") }
  data
}

///|
pub fn Payload::bytes(self : Payload) -> Bytes raise ProtocolViolation {
  guard self is Opaque(s) else { raise ProtocolViolation("opaque payload") }
  if s.has_prefix("\u{0}") {
    return unbinary(Json::string(s))
  }
  @hex.decode(s) catch {
    _ => raise ProtocolViolation("hex payload")
  }
}

///|
fn ident(j : Json) -> Int64 raise ProtocolViolation {
  guard @fields.id(j) is Some(n) else { raise ProtocolViolation("id") }
  n
}

///|
fn tag(j : Json) -> Int32 raise ProtocolViolation {
  let n = ident(j)
  guard n <= 255 else { raise ProtocolViolation("message type") }
  n.to_int()
}

///|
fn checked(code : Int32, d : Dict) -> Dict raise ProtocolViolation {
  if @fields.invalid_field(code, d) is Some(key) {
    raise ProtocolViolation(key)
  }
  d
}

///|
/// In WAMP JSON a leading NUL marks binary data at any payload depth.
fn check_binary(value : Json) -> Unit raise ProtocolViolation {
  match value {
    String(s) if s.has_prefix("\u{0}") => ignore(unbinary(value))
    Array(items) =>
      for item in items {
        check_binary(item)
      }
    Object(fields) =>
      for item in fields.values() {
        check_binary(item)
      }
    _ => ()
  }
}

///|
fn tail(
  rest : ArrayView[Json],
  envelope~ : Dict = {},
) -> Payload raise ProtocolViolation {
  for item in rest {
    check_binary(item)
  }
  match rest {
    [] => Absent
    [Array(xs)] => Args(xs)
    [Array(xs), Object(kw)] => Keywords(xs, kw)
    [String(s)] if envelope.contains("enc_algo") => {
      let p = Payload::Opaque(s)
      ignore(p.bytes())
      p
    }
    _ => raise ProtocolViolation("arguments")
  }
}

///|
fn uri(s : String) -> String raise ProtocolViolation {
  guard valid_uri(s) else { raise ProtocolViolation("uri") }
  s
}

///|
fn application_uri(s : String) -> Bool {
  valid_uri(s) && s != "wamp" && !s.has_prefix("wamp.")
}

///|
/// Parse shape separately so a router can answer a bad destination URI
/// with a correlated ERROR without relaxing the public decoder.
fn parse_frame(text : String) -> Message raise ProtocolViolation {
  let j = @json.parse(
    text,
    reject_duplicate_keys=true,
    preserve_number_repr=true,
  ) catch {
    _ => raise ProtocolViolation("JSON")
  }
  guard j is Array([kind, .. fields]) else {
    raise ProtocolViolation("message array")
  }
  let code = tag(kind)
  // A NUL-prefixed JSON value is a byte string, even when its Base64 is valid.
  // Only the codec-only encrypted envelope can use bytes as a top-level field.
  for i, field in fields {
    if field is String(s) &&
      s.has_prefix("\u{0}") &&
      !(i == 3 && (code == 16 || code == 36)) {
      raise ProtocolViolation("binary in text field")
    }
  }
  match (code, fields) {
    (1, [String(realm), Object(d)]) => Hello(realm, checked(code, d))
    (2, [s, Object(d)]) => Welcome(ident(s), checked(code, d))
    (3, [Object(d), String(reason), .. a]) =>
      Abort(checked(code, d), uri(reason), tail(a))
    (4, [String(scheme), Object(d)]) => Challenge(scheme, d)
    (5, [String(signature), Object(d)]) => Authenticate(signature, d)
    (6, [Object(d), String(reason)]) => Goodbye(checked(code, d), uri(reason))
    (8, [t, i, Object(d), String(reason), .. a]) => {
      let request = tag(t)
      guard request is (16 | 32 | 34 | 48 | 64 | 66 | 68) else {
        raise ProtocolViolation("request type")
      }
      ErrorReply(request, ident(i), checked(code, d), uri(reason), tail(a))
    }
    (16, [i, Object(d), String(topic), .. a]) =>
      Publish(ident(i), checked(code, d), topic, tail(a, envelope=d))
    (17, [i, p]) => Published(ident(i), ident(p))
    (32, [i, Object(d), String(topic)]) =>
      Subscribe(ident(i), checked(code, d), topic)
    (33, [i, s]) => Subscribed(ident(i), ident(s))
    (34, [i, s]) => Unsubscribe(ident(i), ident(s))
    (35, [i]) => Unsubscribed(ident(i))
    (36, [s, p, Object(d), .. a]) =>
      Event(ident(s), ident(p), checked(code, d), tail(a, envelope=d))
    (48, [i, Object(d), String(proc), .. a]) =>
      Call(ident(i), checked(code, d), proc, tail(a))
    (50, [i, Object(d), .. a]) =>
      ResultReply(ident(i), checked(code, d), tail(a))
    (64, [i, Object(d), String(proc)]) =>
      Register(ident(i), checked(code, d), proc)
    (65, [i, r]) => Registered(ident(i), ident(r))
    (66, [i, r]) => Unregister(ident(i), ident(r))
    (67, [i]) => Unregistered(ident(i))
    (68, [i, r, Object(d), .. a]) =>
      Invocation(ident(i), ident(r), checked(code, d), tail(a))
    (70, [i, Object(d), .. a]) => Yield(ident(i), checked(code, d), tail(a))
    _ => raise ProtocolViolation("message type, length or field type")
  }
}

///|
/// Decode one complete JSON text, independently of session sequencing.
pub fn decode(text : String) -> Message raise ProtocolViolation {
  let msg = parse_frame(text)
  match msg {
    Hello(s, _)
    | Publish(_, _, s, _)
    | Subscribe(_, _, s)
    | Call(_, _, s, _)
    | Register(_, _, s) =>
      if !application_uri(s) {
        raise ProtocolViolation("uri")
      }
    _ => ()
  }
  msg
}

///|
fn number(id : Int64) -> Json raise ProtocolViolation {
  guard id >= 1 && id <= MAX_ID else { raise ProtocolViolation("id") }
  Json::number(id.to_double())
}

///|
fn append(head : Array[Json], p : Payload) -> Array[Json] {
  match p {
    Absent => ()
    Args(a) => head.push(Json::array(a))
    Keywords(a, k) => {
      head.push(Json::array(a))
      head.push(Json::object(k))
    }
    Opaque(s) => head.push(Json::string(s))
  }
  head
}

///|
/// Validate constructed messages too. Preserve explicit empty argument lists.
pub fn Message::encode(self : Message) -> String raise ProtocolViolation {
  let a : Array[Json] = match self {
    Hello(s, d) => [1, Json::string(s), Json::object(d)]
    Welcome(i, d) => [2, number(i), Json::object(d)]
    Abort(d, s, p) => append([3, Json::object(d), Json::string(s)], p)
    Challenge(s, d) => [4, Json::string(s), Json::object(d)]
    Authenticate(s, d) => [5, Json::string(s), Json::object(d)]
    Goodbye(d, s) => [6, Json::object(d), Json::string(s)]
    ErrorReply(t, i, d, s, p) =>
      append(
        [
          8,
          Json::number(t.to_double()),
          number(i),
          Json::object(d),
          Json::string(s),
        ],
        p,
      )
    Publish(i, d, s, p) =>
      append([16, number(i), Json::object(d), Json::string(s)], p)
    Published(i, j) => [17, number(i), number(j)]
    Subscribe(i, d, s) => [32, number(i), Json::object(d), Json::string(s)]
    Subscribed(i, j) => [33, number(i), number(j)]
    Unsubscribe(i, j) => [34, number(i), number(j)]
    Unsubscribed(i) => [35, number(i)]
    Event(i, j, d, p) => append([36, number(i), number(j), Json::object(d)], p)
    Call(i, d, s, p) =>
      append([48, number(i), Json::object(d), Json::string(s)], p)
    ResultReply(i, d, p) => append([50, number(i), Json::object(d)], p)
    Register(i, d, s) => [64, number(i), Json::object(d), Json::string(s)]
    Registered(i, j) => [65, number(i), number(j)]
    Unregister(i, j) => [66, number(i), number(j)]
    Unregistered(i) => [67, number(i)]
    Invocation(i, j, d, p) =>
      append([68, number(i), number(j), Json::object(d)], p)
    Yield(i, d, p) => append([70, number(i), Json::object(d)], p)
  }
  let text = Json::array(a).stringify()
  guard decode(text) == self else { raise ProtocolViolation("lossy JSON") }
  text
}
