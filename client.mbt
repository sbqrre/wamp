///|
/// Application requests. The client owns sequence numbers and correlation.
pub(all) enum Request {
  Publish(String, Payload, acknowledge~ : Bool)
  Subscribe(String)
  Unsubscribe(Int64)
  Call(String, Payload)
  Register(String)
  Unregister(Int64)
}

///|
pub(all) struct Reaction {
  received : Message?
  reply : Message?
}

///|
pub struct Client {
  priv mut state : Phase
  priv mut session : Int64?
  priv mut broker : Bool
  priv mut dealer : Bool
  priv mut outgoing : Int64
  priv mut incoming : Int64
  priv pending : Map[Int64, Request]
  priv subscriptions : Map[Int64, String]
  priv procedures : Map[Int64, String]
  priv invocations : Map[Int64, Bool]
}

///|
pub fn Client::new() -> Client {
  {
    state: Fresh,
    session: None,
    broker: false,
    dealer: false,
    outgoing: 1,
    incoming: 1,
    pending: {},
    subscriptions: {},
    procedures: {},
    invocations: {},
  }
}

///|
pub fn Client::phase(self : Client) -> Phase {
  self.state
}

///|
pub fn Client::session_id(self : Client) -> Int64? {
  self.session
}

///|
pub fn Client::topic(self : Client, id : Int64) -> String? {
  self.subscriptions.get(id)
}

///|
pub fn Client::procedure(self : Client, id : Int64) -> String? {
  self.procedures.get(id)
}

///|
pub fn Client::join(
  self : Client,
  realm : String,
) -> Message raise ProtocolViolation {
  guard self.state == Fresh && application_uri(realm) else {
    raise ProtocolViolation("HELLO")
  }
  self.state = Opening
  Hello(realm, {
    "roles": { "caller": {}, "callee": {}, "subscriber": {}, "publisher": {} },
  })
}

///|
pub fn Client::leave(self : Client) -> Message raise ProtocolViolation {
  guard self.state == Established else { raise ProtocolViolation("GOODBYE") }
  self.state = Closing
  Goodbye({}, "wamp.close.normal")
}

///|
pub fn Client::disconnect(self : Client) -> Unit {
  self.state = Closed
  self.session = None
  self.subscriptions.clear()
  self.procedures.clear()
  self.pending.clear()
  self.invocations.clear()
}

///|
fn Request::code(self : Request) -> Int32 {
  match self {
    Publish(_, _, acknowledge=_) => 16
    Subscribe(_) => 32
    Unsubscribe(_) => 34
    Call(_, _) => 48
    Register(_) => 64
    Unregister(_) => 66
  }
}

///|
/// Local validation happens before allocating a request ID.
pub fn Client::request(
  self : Client,
  req : Request,
) -> Message raise ProtocolViolation {
  guard self.state == Established else {
    raise ProtocolViolation("not established")
  }
  let supported = if req.code() <= 34 { self.broker } else { self.dealer }
  guard supported else { raise ProtocolViolation("router role") }
  let i = self.outgoing
  guard !self.pending.contains(i) else {
    raise ProtocolViolation("request id busy")
  }
  let msg : Message = match req {
    Publish(topic, data, acknowledge~) =>
      Publish(
        i,
        if acknowledge {
          { "acknowledge": true }
        } else {
          {}
        },
        topic,
        data,
      )
    Subscribe(topic) => Subscribe(i, {}, topic)
    Unsubscribe(sub) => Unsubscribe(i, sub)
    Call(proc, data) => Call(i, {}, proc, data)
    Register(proc) => Register(i, {}, proc)
    Unregister(reg) => Unregister(i, reg)
  }
  ignore(msg.encode())
  self.outgoing = next_id(i)
  if !(req is Publish(_, _, acknowledge=false)) {
    // Correlation never needs to retain arbitrary application data.
    self.pending[i] = match req {
      Call(proc, _) => Call(proc, Absent)
      Publish(topic, _, acknowledge~) => Publish(topic, Absent, acknowledge~)
      _ => req
    }
  }
  msg
}

///|
/// Answer an invocation once, with either a YIELD or an invocation ERROR.
pub fn Client::respond(
  self : Client,
  id : Int64,
  data : Payload,
  error_uri? : String,
) -> Message raise ProtocolViolation {
  guard self.state == Established && self.invocations.contains(id) else {
    raise ProtocolViolation("invocation")
  }
  let msg : Message = match error_uri {
    None => Yield(id, {}, data)
    Some(reason) => ErrorReply(68, id, {}, reason, data)
  }
  ignore(msg.encode())
  self.invocations.remove(id)
  msg
}

///|
fn Client::take(
  self : Client,
  i : Int64,
  code : Int32,
) -> Request raise ProtocolViolation {
  guard self.pending.remove_and_get(i) is Some(req) && req.code() == code else {
    raise ProtocolViolation("unmatched reply")
  }
  req
}

///|
fn Client::dispatch(
  self : Client,
  msg : Message,
) -> Unit raise ProtocolViolation {
  match msg {
    Published(i, _) => ignore(self.take(i, 16))
    Subscribed(i, sub) => {
      guard self.take(i, 32) is Subscribe(topic) else {
        raise ProtocolViolation("subscription")
      }
      if self.subscriptions.get(sub) is Some(existing) && topic != existing {
        raise ProtocolViolation("subscription reuse")
      }
      self.subscriptions[sub] = topic
    }
    Unsubscribed(i) => {
      guard self.take(i, 34) is Unsubscribe(sub) else {
        raise ProtocolViolation("unsubscribe")
      }
      self.subscriptions.remove(sub)
    }
    Event(sub, _, _, data) => {
      guard self.subscriptions.contains(sub) && !(data is Opaque(_)) else {
        raise ProtocolViolation("event")
      }
    }
    Registered(i, reg) => {
      guard self.take(i, 64) is Register(proc) && !self.procedures.contains(reg) else {
        raise ProtocolViolation("registration")
      }
      self.procedures[reg] = proc
    }
    Unregistered(i) => {
      guard self.take(i, 66) is Unregister(reg) else {
        raise ProtocolViolation("unregister")
      }
      self.procedures.remove(reg)
    }
    ResultReply(i, _, _) => ignore(self.take(i, 48))
    ErrorReply(code, i, _, _, _) => ignore(self.take(i, code))
    Invocation(i, reg, _, _) => {
      guard i == self.incoming &&
        !self.invocations.contains(i) &&
        self.procedures.contains(reg) else {
        raise ProtocolViolation("invocation")
      }
      self.invocations[i] = true
      self.incoming = next_id(i)
    }
    _ => raise ProtocolViolation("unexpected message")
  }
}

///|
fn Client::step(
  self : Client,
  msg : Message,
) -> Reaction raise ProtocolViolation {
  let delivered : Reaction = { received: Some(msg), reply: None, }
  if msg is Abort(_, _, _) {
    self.disconnect()
    return delivered
  }
  match self.state {
    Opening => {
      guard msg is Welcome(id, d) && d.get("roles") is Some(Object(roles)) else {
        raise ProtocolViolation("WELCOME required")
      }
      self.broker = roles.contains("broker")
      self.dealer = roles.contains("dealer")
      self.session = Some(id)
      self.state = Established
    }
    Established => {
      if msg is Goodbye(_, _) {
        self.disconnect()
        return { received: Some(msg), reply: Some(farewell()), }
      }
      self.dispatch(msg)
    }
    Closing => {
      guard msg is Goodbye(_, _) else {
        return { received: None, reply: None, }
      }
      self.disconnect()
    }
    Fresh | Closed => raise ProtocolViolation("session")
  }
  delivered
}

///|
/// Send any reply before closing the transport when phase() becomes Closed.
pub fn Client::receive(self : Client, text : String) -> Reaction {
  if self.state == Closed {
    return { received: None, reply: None, }
  }
  self.step(decode(text)) catch {
    _ => {
      self.disconnect()
      { received: None, reply: Some(abort_frame("protocol_violation")), }
    }
  }
}
