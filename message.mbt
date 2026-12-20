///|
/// The largest legal request, resource, session or publication identifier.
pub const MAX_ID : Int64 = 9007199254740992L

///|
/// Positional arguments must be present (possibly empty) before keywords.
/// Opaque represents an encoded envelope, never interpreted as application arguments.
#derive(Eq)
pub(all) enum Payload {
  Absent
  Args(Array[Json])
  Keywords(Array[Json], Dict)
  Opaque(String)
}

///|
pub type Dict = Map[String, Json]

///|
/// Fields follow their wire order. Challenge and Authenticate are codec-only.
#derive(Eq)
pub(all) enum Message {
  Hello(String, Dict)
  Welcome(Int64, Dict)
  Abort(Dict, String, Payload)
  Challenge(String, Dict)
  Authenticate(String, Dict)
  Goodbye(Dict, String)
  ErrorReply(Int32, Int64, Dict, String, Payload)
  Publish(Int64, Dict, String, Payload)
  Published(Int64, Int64)
  Subscribe(Int64, Dict, String)
  Subscribed(Int64, Int64)
  Unsubscribe(Int64, Int64)
  Unsubscribed(Int64)
  Event(Int64, Int64, Dict, Payload)
  Call(Int64, Dict, String, Payload)
  ResultReply(Int64, Dict, Payload)
  Register(Int64, Dict, String)
  Registered(Int64, Int64)
  Unregister(Int64, Int64)
  Unregistered(Int64)
  Invocation(Int64, Int64, Dict, Payload)
  Yield(Int64, Dict, Payload)
}

///|
/// A malformed WAMP message. The text identifies the failing field where possible.
#derive(Eq)
pub(all) suberror ProtocolViolation {
  ProtocolViolation(String)
}

///|
/// Advance a single direction's counter without overflowing the JSON ID range.
pub fn next_id(id : Int64) -> Int64 raise ProtocolViolation {
  guard id >= 1L && id <= MAX_ID else { raise ProtocolViolation("id") }
  if id == MAX_ID {
    1L
  } else {
    id + 1L
  }
}

///|
pub fn valid_uri(uri : String, strict~ : Bool = false) -> Bool {
  @fields.uri(uri, strict~)
}
