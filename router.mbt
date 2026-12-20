///|
/// Transport handles are local to the host, distinct from WAMP session IDs.
#derive(Eq)
pub(all) enum Action {
  Send(Int32, Message)
  Close(Int32)
}

///|
#derive(Eq)
pub(all) enum Phase {
  Fresh
  Opening
  Established
  Closing
  Closed
}

///|
priv struct Peer {
  mut phase : Phase
  mut session : Int64
  mut roles : Dict
  mut incoming : Int64
  mut outgoing : Int64
  subscriptions : Map[Int64, String]
  procedures : Map[Int64, String]
  // A departed caller leaves a tombstone until the callee finishes.
  invocations : Map[Int64, (Int32, Int64)?]
  calls : Map[Int64, Bool]
}

///|
/// A single realm. Drive each instance serially, applying actions in order.
pub struct Router {
  priv realm : String
  priv entropy : () -> UInt64
  priv peers : Map[Int32, Peer]
  priv topics : Map[String, Int64]
  priv registrations : Map[String, (Int32, Int64)]
  priv mut resource : Int64
}

///|
/// Supply independent uniform words. Only the low 53 bits are used.
pub fn Router::new(
  realm : String,
  entropy : () -> UInt64,
) -> Router raise ProtocolViolation {
  guard application_uri(realm) else { raise ProtocolViolation("realm") }
  { realm, entropy, peers: {}, topics: {}, registrations: {}, resource: 1, }
}

///|
pub fn Router::attach(
  self : Router,
  link : Int32,
) -> Unit raise ProtocolViolation {
  guard !self.peers.contains(link) else {
    raise ProtocolViolation("duplicate transport")
  }
  self.peers[link] = {
    phase: Fresh,
    session: 0,
    roles: {},
    incoming: 1,
    outgoing: 1,
    subscriptions: {},
    procedures: {},
    invocations: {},
    calls: {},
  }
}

///|
pub fn Router::phase(self : Router, link : Int32) -> Phase {
  match self.peers.get(link) {
    None => Closed
    Some(peer) => peer.phase
  }
}

///|
fn Router::global_id(self : Router) -> Int64 raise ProtocolViolation {
  for _ in 0..<32 {
    let id = ((self.entropy)() & 0x1fffffffffffffUL).reinterpret_as_int64() + 1
    if !self.peers.values().any(fn(p) { p.session == id }) {
      return id
    }
  }
  raise ProtocolViolation("entropy source repeated an active ID")
}

///|
fn Router::allocate(self : Router) -> Int64 raise ProtocolViolation {
  while true {
    let id = self.resource
    self.resource = next_id(id)
    if !self.peers
      .values()
      .any(fn(p) { p.subscriptions.contains(id) || p.procedures.contains(id) }) {
      return id
    }
  }
  raise ProtocolViolation("resource exhausted")
}

///|
fn failure(code : Int32, id : Int64, reason : String) -> Message {
  ErrorReply(code, id, {}, "wamp.error." + reason, Absent)
}

///|
fn abort_frame(reason : String) -> Message {
  Abort({}, "wamp.error." + reason, Absent)
}

///|
fn farewell() -> Message {
  Goodbye({}, "wamp.close.goodbye_and_out")
}

///|
fn Router::prune(self : Router, topic : String, id : Int64) -> Unit {
  if !self.peers.values().any(fn(other) { other.subscriptions.contains(id) }) {
    self.topics.remove(topic)
  }
}

///|
/// Notify transport loss even when no GOODBYE was received.
pub fn Router::detach(self : Router, link : Int32) -> Array[Action] {
  let out = []
  guard self.peers.remove_and_get(link) is Some(p) else { return out }
  for id, topic in p.subscriptions {
    self.prune(topic, id)
  }
  for proc in p.procedures.values() {
    self.registrations.remove(proc)
  }
  for entry in p.invocations.values() {
    if entry is Some((caller, req)) && self.peers.get(caller) is Some(c) {
      c.calls.remove(req)
      if c.phase == Established {
        out.push(Send(caller, failure(48, req, "cancelled")))
      }
    }
  }
  for other in self.peers.values() {
    for id in other.invocations.keys().to_array() {
      if other.invocations.get(id) is Some(Some((caller, _))) && caller == link {
        other.invocations[id] = None
      }
    }
  }
  out
}

///|
fn Router::end_session(
  self : Router,
  link : Int32,
  last : Message?,
) -> Array[Action] {
  let out : Array[Action] = []
  if last is Some(m) {
    out.push(Send(link, m))
  }
  out.push(Close(link))
  out.append(self.detach(link))
  out
}

///|
/// Begin the router side of a graceful close.
pub fn Router::shutdown(self : Router, link : Int32) -> Array[Action] {
  guard self.peers.get(link) is Some(p) && p.phase == Established else {
    return []
  }
  p.phase = Closing
  [Send(link, Goodbye({}, "wamp.close.system_shutdown"))]
}

///|
/// A framing error follows the same cleanup path as a protocol violation.
pub fn Router::violation(self : Router, link : Int32) -> Array[Action] {
  if !self.peers.contains(link) {
    return []
  }
  self.end_session(link, Some(abort_frame("protocol_violation")))
}

///|
pub fn Router::receive(
  self : Router,
  link : Int32,
  text : String,
) -> Array[Action] {
  guard self.peers.get(link) is Some(p) else { return [] }
  self.step(link, p, parse_frame(text)) catch {
    _ => self.violation(link)
  }
}

///|
fn Router::step(
  self : Router,
  link : Int32,
  p : Peer,
  msg : Message,
) -> Array[Action] raise ProtocolViolation {
  if msg is Abort(_, _, _) {
    return self.end_session(link, None)
  }
  if p.phase == Closing {
    if msg is Goodbye(_, _) {
      return self.end_session(link, None)
    }
    return []
  }
  if p.phase == Fresh {
    guard msg is Hello(realm, d) && d.get("roles") is Some(Object(roles)) else {
      raise ProtocolViolation("HELLO required")
    }
    if !application_uri(realm) {
      return self.end_session(link, Some(abort_frame("invalid_uri")))
    }
    if realm != self.realm {
      return self.end_session(link, Some(abort_frame("no_such_realm")))
    }
    p.session = self.global_id()
    p.phase = Established
    p.roles = roles
    return [
      Send(
        link,
        Welcome(p.session, { "roles": { "broker": {}, "dealer": {} } }),
      ),
    ]
  }
  match msg {
    Goodbye(_, _) => self.end_session(link, Some(farewell()))
    Publish(i, _, _, _)
    | Subscribe(i, _, _)
    | Unsubscribe(i, _)
    | Register(i, _, _)
    | Unregister(i, _)
    | Call(i, _, _, _) => {
      guard p.incoming == i && !p.calls.contains(i) else {
        raise ProtocolViolation("request sequence")
      }
      p.incoming = next_id(i)
      match msg {
        Publish(_, _, _, _) | Subscribe(_, _, _) | Unsubscribe(_, _) =>
          self.broker(link, p, msg)
        _ => self.dealer(link, p, msg)
      }
    }
    Yield(_, _, _) | ErrorReply(68, _, _, _, _) => self.dealer(link, p, msg)
    _ => raise ProtocolViolation("unexpected message")
  }
}

///|
fn Peer::require_role(
  self : Peer,
  role : String,
) -> Unit raise ProtocolViolation {
  guard self.roles.contains(role) else { raise ProtocolViolation(role) }
}

///|
fn exact(opts : Dict) -> Bool {
  opts.get("match") is (None | Some(String("exact")))
}
